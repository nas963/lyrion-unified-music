#!/usr/bin/env python3
"""Builds the installation package: python build-release.py <version>

The result is the dist/ folder with unifiedmusic.zip (first installation via get.sh), its checksum, the script
get.sh and UnifiedMusic-<version>.zip (plugin only, for the Lyrion repository), and repo.xml in the repo root
(GitHub Pages: https://nas963.github.io/lyrion-unified-music/repo.xml). Through repo.xml Lyrion updates the
plugin itself; the repo.xml of exactly the zip being published is committed (every build changes the SHA-1).
"""
import hashlib
import pathlib
import re
import sys
import time
import zipfile
from xml.sax.saxutils import escape

ROOT = pathlib.Path(__file__).resolve().parent.parent
PLUGIN = ROOT / 'src' / 'UnifiedMusic'
NAME = 'UnifiedMusic'
GITHUB = 'https://github.com/nas963/lyrion-unified-music'
# Build time, not a fixed date: LMS refreshes its strings cache only when strings.txt becomes newer.
BUILD_TIME = time.localtime()[:6]
TEXT_SUFFIXES = {'','.pm', '.txt', '.html', '.js', '.xml', '.sh', '.md', '.svg'}


def lf_bytes(path):
    data = path.read_bytes()
    if path.suffix in TEXT_SUFFIXES and b'\r' in data:
        raise SystemExit(f'CRLF in file: {path}')
    return data


def main():
    if len(sys.argv) != 2 or not re.fullmatch(r'\d+\.\d+\.\d+', sys.argv[1]):
        raise SystemExit(__doc__)
    version = sys.argv[1]

    dist = ROOT / 'dist'
    dist.mkdir(exist_ok=True)
    top = f'unifiedmusic-{version}'
    # A fixed name makes the address /releases/latest/download/unifiedmusic.zip possible.
    target = dist / 'unifiedmusic.zip'
    with zipfile.ZipFile(target, 'w', zipfile.ZIP_DEFLATED) as out:
        for name in ('install.sh', 'uninstall.sh', 'lms-repo.py', 'README.md', 'README.en.md'):
            out.writestr(f'{top}/{name}', lf_bytes(ROOT / 'packaging' / name))
        out.writestr(f'{top}/LICENSE', lf_bytes(ROOT / 'LICENSE'))
        plugin_files = []
        for path in sorted(PLUGIN.rglob('*')):
            if path.is_dir():
                continue
            data = lf_bytes(path)
            if path.name == 'install.xml' and path.parent == PLUGIN:
                data = re.sub(rb'<version>[^<]*</version>', b'<version>' + version.encode() + b'</version>', data)
            out.writestr(f'{top}/UnifiedMusic/{path.relative_to(PLUGIN).as_posix()}', data)
            plugin_files.append((path.relative_to(PLUGIN).as_posix(), data))
    digest = hashlib.sha256(target.read_bytes()).hexdigest()
    (dist / 'unifiedmusic.zip.sha256').write_text(f'{digest}  unifiedmusic.zip\n', encoding='ascii', newline='\n')
    (dist / 'get.sh').write_bytes(lf_bytes(ROOT / 'packaging' / 'get.sh'))
    print(target)

    # Zip for the Lyrion repository: the UnifiedMusic/ folder (the same files as in the package), and repo.xml
    lms_zip = dist / f'{NAME}-{version}.zip'
    with zipfile.ZipFile(lms_zip, 'w', zipfile.ZIP_DEFLATED) as out:
        for rel, data in plugin_files + [('LICENSE', lf_bytes(ROOT / 'LICENSE'))]:
            info = zipfile.ZipInfo(f'{NAME}/{rel}', date_time=BUILD_TIME)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            out.writestr(info, data)
    sha1 = hashlib.sha1(lms_zip.read_bytes()).hexdigest()
    title, desc = strings('PLUGIN_UNIFIEDMUSIC'), strings('PLUGIN_UNIFIEDMUSIC_DESC')
    lines = [
        '<?xml version="1.0" encoding="utf-8"?>',
        '<extensions>',
        '  <details>',
        f'    <title lang="EN">{escape(title.get("EN", NAME))}</title>',
        '  </details>',
        '  <plugins>',
        f'    <plugin name="{NAME}" version="{version}" minTarget="8.0" maxTarget="*">',
    ]
    lines += [f'      <title lang="{l}">{escape(t)}</title>' for l, t in title.items()]
    lines += [f'      <desc lang="{l}">{escape(t)}</desc>' for l, t in desc.items()]
    lines += [
        '      <creator>nas963</creator>',
        '      <category>musicservices</category>',
        f'      <link>{GITHUB}</link>',
        f'      <url>{GITHUB}/releases/download/v{version}/{lms_zip.name}</url>',
        f'      <sha>{sha1}</sha>',
        '    </plugin>',
        '  </plugins>',
        '</extensions>',
        '',
    ]
    (ROOT / 'repo.xml').write_bytes(NL.join(lines).encode('utf-8'))
    print(f'{lms_zip}  sha1 {sha1}')


NL = chr(10)


def strings(key):
    """Text of one key from strings.txt, by language."""
    out, cur = {}, None
    for line in (PLUGIN / 'strings.txt').read_text(encoding='utf-8').splitlines():
        if line and not line[0].isspace():
            cur = line.strip()
        elif cur == key and line.strip():
            parts = line.strip().split(None, 1)
            if len(parts) == 2:
                out[parts[0]] = parts[1].strip()
    return out


if __name__ == '__main__':
    main()
