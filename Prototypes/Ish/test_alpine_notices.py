"""Offline tests. Release builds additionally check the real installed databases and APKs."""
from collections import Counter
import json
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'scripts'))
import alpine_notices as notices


class AlpineNoticesTests(unittest.TestCase):
    def setUp(self):
        self.data = notices.CATALOG.read_bytes()
        self.catalog = json.loads(self.data)
        self.rows = self.catalog['packages']
        self.expected = [{k: v for k, v in p.items() if k != 'documents'} for p in self.rows]
        self.digest = notices.LOCK.read_text().strip()

    def test_pinned_coverage(self):
        notices.check(self.data, self.expected, self.digest)
        pins = json.loads((notices.ROOT / 'Prototypes/Ish/dependencies.json').read_text())
        self.assertEqual(Counter(p['scope'] for p in self.rows),
                         {'rootfs': 15, 'APK': len(pins['packages']), 'xterm-256color': 1})
        self.assertEqual({f"{p['name']}-{p['version']}.apk" for p in self.rows if p['scope'] == 'APK'},
                         {p['name'] for p in pins['packages']})
        self.assertEqual({p['origin'] for p in self.rows}, set(notices.FILES))
        self.assertEqual({ref for p in self.rows for ref in p['documents']}, set(self.catalog['documents']))

    def test_license_text_and_attribution(self):
        markers = {
            'GPL-2.0-only': ['version 2, june 1991', 'end of terms and conditions'],
            'GPL-2.0-or-later': ['version 2, june 1991'],
            'GPL-3.0-or-later': ['version 3, 29 june 2007'],
            'LGPL-3.0-or-later': ['gnu lesser general public license', 'gnu general public license'],
            'MIT': ['permission is hereby granted', 'without warranty'],
            'X11': ['permission is hereby granted', 'without warranty'],
            'BSD-2-Clause': ['redistribution and use', 'disclaimer'],
            'BSD-3-Clause': ['redistribution and use', 'disclaimer'],
            'MPL-2.0': ['mozilla public license version 2.0', 'exhibit b'],
            'Apache-2.0': ['apache license', 'end of terms and conditions'],
            'SSH-OpenSSH': ['tatu ylonen', 'openssh contains no gpl code'],
            'Vim': ['vim license', 'iv)'],
            'Zlib': ['gailly', 'this notice may not be removed'],
            'curl': ['daniel stenberg', 'permission to use, copy, modify'],
        }
        for p in self.rows:
            with self.subTest(package=p['name'], version=p['version']):
                text = ' '.join(' '.join(self.catalog['documents'][ref]['text']
                                         for ref in p['documents']).lower().split())
                self.assertIn('copyright', text)
                for term in p['license'].split():
                    if term not in ('AND', 'OR'):
                        for phrase in markers[term]:
                            self.assertIn(phrase, text, f"Missing {phrase} in {p['name']}")

    def test_incomplete_mapping_rejected(self):
        self.rows[0]['documents'].pop()
        with self.assertRaisesRegex(ValueError, 'Incomplete'):
            notices.check(json.dumps(self.catalog).encode(), self.expected, self.digest)

    def test_modified_text_rejected(self):
        self.catalog['documents'][self.rows[0]['documents'][0]]['text'] += 'edited'
        with self.assertRaisesRegex(ValueError, 'modified'):
            notices.check(json.dumps(self.catalog).encode(), self.expected, self.digest)

    def test_changed_package_rejected(self):
        self.rows[0]['version'] = 'unknown'
        with self.assertRaisesRegex(ValueError, 'mismatch'):
            notices.check(json.dumps(self.catalog).encode(), self.expected, self.digest)

    def test_different_template_rejected(self):
        with self.assertRaisesRegex(ValueError, 'Unreviewed rootfs'):
            notices.packages([('fs/data/lib/apk/db/installed', ('a',)),
                              ('fs/data/srv/vms/.template/lib/apk/db/installed', ('b',))])
