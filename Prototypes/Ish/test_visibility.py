from pathlib import Path
import subprocess
import tempfile
import unittest
import prepare


class VisibilityControlTests(unittest.TestCase):
    def test_resume_does_not_wait_for_blocked_pty_writer(self):
        headers = prepare.CACHE / 'kernel/libIshKernel.xcframework/ios-arm64-simulator/Headers'
        with tempfile.TemporaryDirectory(dir=prepare.CACHE) as temporary:
            binary = Path(temporary) / 'visibility'
            subprocess.run([
                '/usr/bin/clang', '-std=gnu11', '-O2', '-fvisibility=hidden',
                '-I' + str(headers), '-I' + str(prepare.ROOT / 'Prototypes/Ish'),
                '-Wl,-dead_strip', '-Wl,-undefined,dynamic_lookup',
                str(prepare.ROOT / 'Prototypes/Ish/test_visibility.c'), '-o', str(binary)
            ], check=True)
            subprocess.run([str(binary)], check=True, timeout=10)
