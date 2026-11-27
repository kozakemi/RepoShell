"""Real OpenSSH key-rotation regression, loopback only; no simulator/server fetch."""
from pathlib import Path
import os
import shlex
import signal
import socket
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[2]


class SSHTrustIntegrationTests(unittest.TestCase):
    def test_new_shell_remembers_host_and_rejects_rotated_key(self):
        with tempfile.TemporaryDirectory(dir=ROOT / 'build/HostPolicyTests/tmp') as temporary:
            directory = Path(temporary)
            headers = ROOT / 'build/ish-prototype/kernel/libIshKernel.xcframework/ios-arm64-simulator/Headers'
            # Compile only the production wrapper string; unreachable runtime
            # functions are stripped, exactly as in the host visibility test.
            source = directory / 'wrapper.c'
            source.write_text('#include "RuntimeBridge.c"\nint main(void) { puts(ssh_command); return 0; }\n')
            binary = directory / 'wrapper'
            subprocess.run(['/usr/bin/clang', '-std=gnu11', '-O2', '-fvisibility=hidden',
                            '-I' + str(headers), '-I' + str(ROOT / 'Prototypes/Ish'),
                            '-Wl,-dead_strip', '-Wl,-undefined,dynamic_lookup', str(source), '-o', str(binary)], check=True)
            wrapper = subprocess.check_output([str(binary)], text=True)
            policy = os.environ['GITLING_HOST_POLICY_BINARY']
            base = directory / 'application-support'
            trust = Path(subprocess.check_output([policy, '--trust-directory', str(base)], text=True).strip())
            hosts = trust / 'known_hosts'
            for name in ['original', 'rotated']:
                subprocess.run(['/usr/bin/ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', str(directory / name)], check=True)
            with socket.socket() as probe:
                probe.bind(('127.0.0.1', 0))
                port = probe.getsockname()[1]
            config = directory / 'sshd_config'
            config.write_text(f'Port {port}\nListenAddress 127.0.0.1\nPidFile {directory}/pid\n'
                              'PasswordAuthentication no\nPubkeyAuthentication no\nKbdInteractiveAuthentication no\n'
                              'UsePAM no\nStrictModes no\nLogLevel ERROR\n')
            for index, key in enumerate(['original', 'original', 'rotated']):
                # Recreate the disposable credential directory on every shell.
                credentials = directory / f'credentials-{index}'
                credentials.mkdir()
                script = directory / f'ssh-{index}.sh'
                script.write_text(wrapper.replace('/reposhell-ssh-trust/known_hosts', shlex.quote(str(hosts)))
                                  .replace('/reposhell-cred', str(credentials)))
                Path(subprocess.check_output([policy, '--trust-directory', str(base)], text=True).strip())
                with (directory / 'sshd.log').open('w+') as log:
                    server = subprocess.Popen(['/usr/sbin/sshd', '-D', '-e', '-f', str(config), '-h', str(directory / key)],
                                              stdout=log, stderr=log, start_new_session=True)
                    try:
                        for _ in range(100):
                            if server.poll() is not None:
                                log.seek(0)
                                self.fail('Local sshd exited: ' + log.read())
                            try:
                                with socket.create_connection(('127.0.0.1', port), timeout=0.1):
                                    break
                            except OSError:
                                time.sleep(0.02)
                        result = subprocess.run(['/bin/sh', str(script), '-F', '/dev/null', '-o', 'BatchMode=yes',
                                                 '-o', 'GlobalKnownHostsFile=/dev/null', '-o', 'ConnectTimeout=3',
                                                 '-p', str(port), '127.0.0.1', 'true'],
                                                text=True, capture_output=True, timeout=10,
                                                env={**os.environ, 'PATH': '/usr/bin:/bin', 'LC_ALL': 'C'})
                        # Authentication is intentionally disabled. Host-key
                        # acceptance/rejection happens before authentication.
                        self.assertNotEqual(result.returncode, 0)
                        changed = 'REMOTE HOST IDENTIFICATION HAS CHANGED' in result.stderr
                        self.assertEqual(changed, index == 2, result.stderr)
                        self.assertTrue(hosts.stat().st_size > 0)
                    finally:
                        if server.poll() is None:
                            os.killpg(server.pid, signal.SIGTERM)
                        server.wait(timeout=5)
