#!/usr/bin/env python3
"""Generate the offline notices and collect checksum-verified Alpine source inputs."""
import argparse
import hashlib
import json
import re
import subprocess
import tarfile
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / 'build/ish-prototype'
NOTICE = ROOT / 'RepoShell/ThirdPartyLicenses/Alpine-PACKAGES.txt'
PINS = json.loads((ROOT / 'Prototypes/Ish/dependencies.json').read_text())
EMBED_REVISION = '6f96f02c71830914c2a608258a26a8ef0833d026'  # ish-arm64-pkg v0.3.3
APORTS = 'https://github.com/alpinelinux/aports'


def verified(path, pin):
    if hashlib.sha256(path.read_bytes()).hexdigest() != pin['sha256']:
        raise ValueError(f'Checksum mismatch: {path}')
    return path


def inventory():
    with tarfile.open(verified(CACHE / 'fs.tar.gz', PINS['rootfs'])) as archive:
        databases = [m for m in archive if m.name.endswith('/lib/apk/db/installed')]
        if not databases:
            raise ValueError('Missing rootfs package database')
        for db in sorted(databases, key=lambda d: len(d.name)):
            for block in archive.extractfile(db).read().decode().strip().split('\n\n'):
                fields = dict(line.split(':', 1) for line in block.splitlines() if ':' in line)
                yield db.name, tuple(fields[key] for key in 'PVLoUc')
    for pin in PINS['packages'] + [PINS['terminfo']]:
        single = pin == PINS['terminfo']
        path = CACHE / ('terminfo-source.apk' if single else 'packages/' + pin['name'])
        data = subprocess.check_output(['tar', '-xOf', verified(path, pin), '.PKGINFO'], text=True)
        fields = dict(line.split(' = ', 1) for line in data.splitlines() if ' = ' in line)
        yield ('Only ' + pin['entry'] if single else 'Offline APKs'), tuple(
            fields[key] for key in ('pkgname', 'pkgver', 'license', 'origin', 'url', 'commit'))


def render():
    groups = {}
    recipes = {}
    for group, row in inventory():
        groups.setdefault(group, set()).add(row)
    lines = ['Alpine Linux • aarch64', 'License identifiers from installed databases and APK metadata.',
             'Source links point to the exact Alpine recipes, patches and upstream download instructions.']
    seen = {}
    for group, rows in groups.items():
        lines += ['', f'{group} ({len(rows)})']
        key = frozenset(rows)
        if key in seen:
            lines.append('Identical package list: ' + seen[key])
            continue
        seen[key] = group
        for name, version, license_id, origin, url, commit in sorted(rows):
            if not re.fullmatch('[0-9a-f]{40}', commit) or not re.fullmatch(r'[a-zA-Z0-9][\w.+-]*', origin):
                raise ValueError((origin, commit))
            recipes[origin, commit] = version
            lines += ['', f'{name} {version}', f'License: {license_id}', f'Origin: {origin}',
                      f'Upstream: {url}', f'Source: {APORTS}/tree/{commit}/main/{origin}']
    return '\n'.join(lines) + '\n', recipes


def fetch(path, urls, checksum=None):
    path.parent.mkdir(parents=True, exist_ok=True)
    def valid(file):
        return file.is_file() and file.stat().st_size and (
            not checksum or hashlib.sha512(file.read_bytes()).hexdigest() == checksum)
    if valid(path):
        return
    with tempfile.NamedTemporaryFile(dir=path.parent) as tmp:
        for url in urls:
            result = subprocess.run(['curl', '-q', '-fsSL', '--proto', '=https', '--retry', '2',
                                     '--max-time', '120', '-o', tmp.name, url])
            if not result.returncode and valid(Path(tmp.name)):
                path.write_bytes(Path(tmp.name).read_bytes())
                return
    raise ValueError(f'Missing or invalid source: {path}')


def collect(item):
    (origin, commit), version = item
    folder = ROOT / 'build/alpine-inputs' / origin / commit
    raw = f'https://raw.githubusercontent.com/alpinelinux/aports/{commit}/main/{origin}/'
    recipe = folder / 'APKBUILD'
    fetch(recipe, [raw + 'APKBUILD'])
    data = recipe.read_text()
    variables = dict(re.findall(r'^(pkgver|pkgrel)=(\S+)$', data, re.M))
    if version != '{pkgver}-r{pkgrel}'.format(**variables):
        raise ValueError(f'Wrong version: {recipe}')
    checks = dict((name, digest) for digest, name in re.findall(r'^([a-f0-9]{128})  (\S+)$', data, re.M))
    if not checks:
        raise ValueError(f'No SHA512 inputs: {recipe}')
    for value in re.findall(r'^(?:install|triggers)="([^"]+)"', data, re.M):
        for token in value.replace('$pkgname', origin).split():
            checks.setdefault(token.split('=')[0], None)
    paths = [recipe]
    for name, digest in checks.items():
        if not re.fullmatch(r'[\w@.+-]+', name) or name in ('.', '..'):
            raise ValueError(name)
        urls = [raw + name]
        if name.endswith(('.gz', '.tgz', '.xz', '.bz2')) or name.startswith(('protocols-', 'services-')):
            urls.insert(0, 'https://distfiles.alpinelinux.org/distfiles/v3.19/' + name)
        if name.startswith(('protocols-', 'services-')):
            base, version_id = name.split('-', 1)
            urls.append(f'https://salsa.debian.org/md/netbase/-/raw/v{version_id}/etc/{base}')
        fetch(folder / name, urls, digest)
        paths.append(folder / name)
    return paths


def sources(recipes):
    with ThreadPoolExecutor(6) as pool:
        return [file for files in pool.map(collect, recipes.items()) for file in files]


def embedding_source(revision):
    # The rootfs includes ishsv in addition to the APK-managed files.
    repo = CACHE / 'IshEmbed'
    if not (repo / '.git').exists():
        repo = CACHE / 'ish-embedding-source'
        subprocess.run(['git', 'init', '-q', repo], check=True)
        if subprocess.run(['git', '-C', repo, 'cat-file', '-e', EMBED_REVISION],
                          stderr=subprocess.DEVNULL).returncode:
            subprocess.run(['git', '-C', repo, 'fetch', '--depth=1', '--no-tags',
                            'https://github.com/Lolendor/ish-arm64-pkg.git', EMBED_REVISION], check=True)
    kernel = subprocess.check_output(['git', '-C', repo, 'rev-parse',
                                      EMBED_REVISION + ':third_party/ish'], text=True).strip()
    if kernel != revision or '/v0.3.3/' not in PINS['rootfs']['url']:
        raise ValueError('Update the embedding source pin for this runtime')
    return repo


def archive(inputs):
    kernel = CACHE / 'IshEmbed/third_party/ish'
    if not (kernel / 'kernel/task.c').exists():
        kernel = CACHE / 'kernel-source'
    revision = PINS['kernelSource']['revision']
    output = ROOT / 'build/Terminal-sources.tar.gz'
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        folder = Path(temp)
        ish = folder / 'ish.tar'
        subprocess.run(['git', '-C', kernel, 'archive', '--format=tar', '--prefix=ish/',
                        '-o', ish, revision], check=True)
        files = {f'Alpine/{p.relative_to(ROOT / "build/alpine-inputs")}': p for p in inputs}
        files[f'ish-{revision}.tar'] = ish
        embed = folder / 'ish-embedding.tar'
        subprocess.run(['git', '-C', embedding_source(revision), 'archive', '--format=tar',
                        '--prefix=ish-embedding/', '-o', embed, EMBED_REVISION], check=True)
        files[f'ish-embedding-{EMBED_REVISION}.tar'] = embed
        for path in [NOTICE, alpine_notices.CATALOG, alpine_notices.LOCK, Path(alpine_notices.__file__),
                     ROOT / 'PUBLISHING.md', ROOT / 'scripts/prepare-terminal-runtime.py', Path(__file__).resolve(),
                     ROOT / 'Vendor/IshRuntime/README.md', *sorted((ROOT / 'Vendor/IshRuntime/Licenses').glob('*')),
                     *sorted((ROOT / 'Prototypes/Ish').glob('*'))]:
            if path.is_file() and path.suffix in {'.txt', '.IOS', '.md', '.py', '.json', '.c', '.h', '.sh', '.sha256'}:
                files[str(path.relative_to(ROOT))] = path
        checksums = folder / 'SHA256SUMS'
        checksums.write_text(''.join(f'{hashlib.sha256(p.read_bytes()).hexdigest()}  {name}\n'
                                     for name, p in sorted(files.items())))
        files['SHA256SUMS'] = checksums
        with tarfile.open(folder / output.name, 'w:gz', compresslevel=1) as bundle:
            for name, path in sorted(files.items()):
                bundle.add(path, arcname=name, recursive=False)
        (folder / output.name).replace(output)
    digest = hashlib.sha256(output.read_bytes()).hexdigest()
    output.with_suffix('.gz.sha256').write_text(f'{digest}  {output.name}\n')
    print(f'{output}  SHA256 {digest}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['generate', 'notices', 'check', 'archive'])
    action = parser.parse_args().action
    body, recipes = render()
    if action == 'generate':
        NOTICE.write_text(body)
    elif NOTICE.read_text() != body:
        raise SystemExit('Stale Alpine inventory. Run python3 scripts/alpine-sources.py generate')
    print(len(recipes), 'Alpine source recipes')
    if action != 'generate':
        import alpine_notices
        inputs = sources(recipes) if action in ('notices', 'archive') else []
        alpine_notices.run(action, list(inventory()), inputs, fetch)
        if action == 'archive':
            archive(inputs)
