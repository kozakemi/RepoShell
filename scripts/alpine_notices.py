"""Extract reviewed notice files from the pinned Alpine build inputs without executing them."""
import hashlib
import json
import re
import subprocess
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / 'RepoShell/ThirdPartyLicenses/Alpine-Notices.json'
LOCK = Path(__file__).with_name('alpine-notices.sha256')

# Filenames are relative to each source tarball. @ denotes an aports input,
# # selects inclusive line ranges containing upstream headers, + a shared text.
FILES = {
    'alpine-baselayout': '@APKBUILD#1-2 +GPL-2.0',
    'alpine-keys': '@APKBUILD#1-1 +MIT',
    'apk-tools': 'src/apk.c#1-8 AUTHORS LICENSE',
    'brotli': 'LICENSE',
    'busybox': 'libbb/appletlib.c#1-13 AUTHORS LICENSE',
    'c-ares': 'LICENSE.md AUTHORS',
    'ca-certificates': 'certdata.txt#1-4 +MPL-2.0 c_rehash.c#1-9 +MIT',
    'curl': 'COPYING',
    'expat': 'COPYING AUTHORS',
    'git': 'read-cache.c#1-5 COPYING sha1dc/LICENSE.txt xdiff/xdiff.h#1-21 +LGPL-2.1-only',
    'libc-dev': '@sys-queue.h#header @sys-tree.h#header',
    'libedit': 'COPYING',
    'libidn2': 'COPYING AUTHORS COPYINGv2 COPYING.LESSERv3 +GPL-3.0 COPYING.unicode',
    'libpsl': 'COPYING AUTHORS list/public_suffix_list.dat#1-3 +MPL-2.0',
    'libunistring': 'README#45-66 lib/unistr.in.h#1-2 AUTHORS COPYING.LIB COPYING +GPL-2.0',
    'musl': 'COPYRIGHT',
    'nano': 'src/nano.c#header AUTHORS COPYING',
    'ncurses': 'COPYING AUTHORS',
    'nghttp2': 'COPYING AUTHORS',
    'openssh': 'LICENCE',
    'openssl': 'crypto/cryptlib.c#header AUTHORS.md LICENSE.txt',
    'pax-utils': 'scanelf.c#header COPYING',
    'pcre2': 'LICENCE AUTHORS',
    'vim': 'LICENSE runtime/doc/uganda.txt#1-8',
    'zlib': 'LICENSE zlib.h#header',
}
EXTRA = {
    'musl-utils': '@getconf.c#header @getent.c#header @iconv.c#header +GPL-2.0',
    'ncurses-terminfo-base': 'misc/terminfo.src#1-50 misc/terminfo.src#270-289',
    'vim-common': ('runtime/doc/usr_01.txt#162-186 +OPUBL-1.0 '
                   'runtime/pack/dist/opt/editorconfig/LICENSE runtime/pack/dist/opt/editorconfig/LICENSE.PSF'),
    'xxd': 'runtime/doc/xxd.1#author',
}
STANDARDS = {
    'MIT': ('https://raw.githubusercontent.com/spdx/license-list-data/v3.26.0/text/MIT.txt',
            '6d7c9e9d7d12c8d3753bdb24417b84819ba4d6c2f025c37948113d86dc81eef9'),
    'MPL-2.0': ('https://www.mozilla.org/media/MPL/2.0/index.815ca599c9df.txt',
                'fab3dd6bdab226f1c08630b1dd917e11fcb4ec5e1e020e2c16f83a0a13863e85'),
    'LGPL-2.1-only': ('https://raw.githubusercontent.com/spdx/license-list-data/v3.26.0/text/LGPL-2.1-only.txt',
                      '5749785c8bdefafcb5d798270ed0a967036fe2ca63dcedade1627565dfef81d2'),
    'OPUBL-1.0': ('https://raw.githubusercontent.com/spdx/license-list-data/v3.26.0/text/OPUBL-1.0.txt',
                  '82e4552fc0641224de50b710b8cfe78a6e75c9b31d72e494203e10f67e58bf61'),
}


def packages(rows):
    result = []
    base = {row for group, row in rows if group == 'fs/data/lib/apk/db/installed'}
    if not base:
        raise ValueError('Missing main Alpine database')
    for db in {group for group, _ in rows if group.startswith('fs/')}:
        if {row for group, row in rows if group == db} != base:
            raise ValueError('Unreviewed rootfs database: ' + db)
    for group, (name, version, license_id, origin, _, commit) in rows:
        if origin not in FILES:
            raise ValueError(f'Unreviewed Alpine origin: {origin}')
        if group.startswith('fs/') and group != 'fs/data/lib/apk/db/installed':
            # The bundled template may only reuse the main list if it is identical.
            continue
        scope = 'rootfs' if group.startswith('fs/') else 'APK' if group == 'Offline APKs' else 'xterm-256color'
        result.append(dict(name=name, version=version, license=license_id, origin=origin,
                           commit=commit, scope=scope))
    return sorted(result, key=lambda p: (p['name'], p['version'], p['scope']))


def selections(package):
    specs = (FILES[package['origin']] + ' ' + EXTRA.get(package['name'], '')).split()
    if package['origin'] in {'apk-tools', 'busybox', 'git', 'openssl', 'pax-utils', 'nano', 'openssh'}:
        specs.append('C source copyright notices')
    return specs


def excerpt(text, selector):
    if not selector:
        return text
    if selector == 'header':
        start = text.index('/*', 0, text.lower().index('copyright'))
        return text[start:text.index('*/', text.lower().index('copyright')) + 2]
    if selector == 'author':
        return text[text.index('.SH AUTHOR'):]
    first, last = map(int, selector.split('-'))
    lines = text.splitlines()
    if len(lines) < last:
        raise ValueError('Upstream notice range changed')
    return '\n'.join(lines[first-1:last])


def extract(inputs, wanted):
    texts = {}
    credits = {}
    credit_title = 'C source copyright notices'
    # Collect dated copyright lines in C headers, including wrapped holder names.
    pattern = re.compile(r'^\s*(?:/\*|//|\*)?\s*(copyright\b.*(?:19|20)\d\d.*)', re.I)
    for path in inputs:
        if path.suffix not in ('.bz2', '.gz', '.xz', '.tgz'):
            continue
        with tarfile.open(path, 'r|*') as tar:
            for member in tar:
                name = member.name.partition('/')[2]
                if name not in wanted and credit_title in wanted and member.isfile() and name.endswith(('.c', '.h')):
                    head = tar.extractfile(member).read(4096)
                    try:
                        lines = head.decode().splitlines()[:50]
                    except UnicodeDecodeError:
                        lines = head.decode('latin-1').splitlines()[:50]
                    for i, line in enumerate(lines):
                        match = pattern.match(line)
                        if match:
                            credit = match[1].rstrip(' */\t')
                            if re.search(r'\d[,]?$', credit) and i+1 < len(lines):
                                credit += ' ' + lines[i+1].strip(' */\t')
                            credits.setdefault(credit.strip(), name)
                if name in wanted and member.isfile():
                    raw = tar.extractfile(member).read()
                    try:
                        texts[name] = raw.decode()
                    except UnicodeDecodeError:
                        texts[name] = raw.decode('latin-1')
    if credit_title in wanted:
        texts[credit_title] = '\n\n'.join(f'{path}\n{credit}' for credit, path in sorted(credits.items()))
    return texts


def generate(entries, inputs, fetch):
    from collections import defaultdict
    by_recipe = defaultdict(list)
    for path in inputs:
        by_recipe[path.parent.parent.name, path.parent.name].append(path)
    originals = {}
    for (origin, commit), files in by_recipe.items():
        wanted = {s.partition('#')[0] for p in entries if (p['origin'], p['commit']) == (origin, commit)
                  for s in selections(p)}
        original = extract(files, wanted)
        original.update({'@' + p.name: p.read_text() for p in files if '@' + p.name in wanted})
        originals[origin, commit] = original
    shared = {}
    for name, (url, digest) in STANDARDS.items():
        file = ROOT / 'build/alpine-licenses' / (name + '.txt')
        fetch(file, [url])
        if hashlib.sha256(file.read_bytes()).hexdigest() != digest:
            raise ValueError(f'Standard license changed: {file}')
        text = file.read_text()
        if name == 'MIT':
            # Keep the grant verbatim without presenting an unfilled template as a credit.
            text = text[text.index('Permission is hereby granted'):]
        shared['+' + name] = (url, text)
    for name, origin, file in [('GPL-2.0', 'libidn2', 'COPYINGv2'), ('GPL-3.0', 'libunistring', 'COPYING')]:
        source, = [v[file] for (o, _), v in originals.items() if o == origin]
        shared['+' + name] = (origin + '/' + file, source)

    documents = {}
    for package in entries:
        key = package['origin'], package['commit']
        refs = []
        for spec in selections(package):
            path, _, selector = spec.partition('#')
            if path.startswith('+'):
                source, text = shared[path]
            else:
                text = excerpt(originals[key][path], selector)
                source = ('aports/' if path.startswith('@') else '') + spec.lstrip('@')
                if path == '@APKBUILD':
                    text = ('No separate copyright notice was found in these Alpine package inputs. '
                            'The following are packaging credits from APKBUILD.\n\n' + text)
            ref = hashlib.sha256((source + '\n' + text).encode()).hexdigest()
            documents[ref] = dict(source=source, text=text)
            refs.append(ref)
        package['documents'] = refs
    return (json.dumps(dict(packages=entries, documents=documents), indent=2, ensure_ascii=False) + '\n').encode()


def check_apk_files(catalog):
    # Extra notices inside the distributed APKs must survive byte-for-byte.
    for package in catalog['packages']:
        if package['scope'] != 'APK':
            continue
        apk = ROOT / 'build/ish-prototype/packages' / (package['name'] + '-' + package['version'] + '.apk')
        files = subprocess.check_output(['tar', '-tf', apk], text=True).splitlines()
        for path in files:
            if path.endswith('/') or not re.fullmatch(
                    r'(?:licen[cs]e|copying|copyright|notice)(?:[.-].*)?', Path(path).name, re.I):
                continue
            raw = subprocess.check_output(['tar', '-xOf', apk, path])
            if not any(catalog['documents'][ref]['text'].encode() == raw for ref in package['documents']):
                raise ValueError(f'Unmatched license file: {apk.name}/{path}')


def check(data, expected, digest):
    catalog = json.loads(data)
    docs = catalog['documents']
    packages_in_catalog = catalog['packages']
    if [{k: v for k, v in p.items() if k != 'documents'} for p in packages_in_catalog] != expected:
        raise ValueError('Alpine package/version/license mismatch')
    for p in packages_in_catalog:
        if len(p['documents']) != len(selections(p)):
            raise ValueError('Incomplete notices for ' + p['name'])
        for ref in p['documents']:
            doc = docs.get(ref)
            if not doc or not doc['text'].strip() or hashlib.sha256(
                    (doc['source'] + '\n' + doc['text']).encode()).hexdigest() != ref:
                raise ValueError('Missing or modified notice for ' + p['name'])
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError('Notice catalog changed. Review and regenerate it.')


def run(action, rows, inputs, fetch):
    entries = packages(rows)
    if action in ('notices', 'archive'):
        data = generate([dict(p) for p in entries], inputs, fetch)
        if action == 'notices':
            digest = hashlib.sha256(data).hexdigest()
            check(data, entries, digest)
            check_apk_files(json.loads(data))
            CATALOG.write_bytes(data)
            LOCK.write_text(digest + '\n')
        elif data != CATALOG.read_bytes():
            raise ValueError('Notices do not match verified source inputs')
    check(CATALOG.read_bytes(), entries, LOCK.read_text().strip())
    if action != 'notices':
        check_apk_files(json.loads(CATALOG.read_bytes()))
    print(f'Checked {len(entries)} Alpine package notices')
