"""Resume the selected Sketchfab GLB downloads. Run with --check for offline validation."""
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import sys
import tempfile
from urllib.error import HTTPError
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent
DEST = ROOT / 'vehicles'
ROSTER = ROOT.parent / 'documentation/vehicles/ROSTER.md'


def inspect(path, number, uid):
    with path.open('rb') as stream:
        magic, version, size, length, kind = struct.unpack('<4sIII4s', stream.read(20))
        if (magic, version, size, kind) != (b'glTF', 2, path.stat().st_size, b'JSON') or length > size:
            raise ValueError('invalid GLB header')
        model = json.loads(stream.read(length))
        meta = model['asset']['extras']
        expected = 'CC-BY-NC-SA-4.0 ' if number == '189' else 'CC-BY-4.0 '
        if not meta['source'].endswith(uid) or not meta['license'].startswith(expected):
            raise ValueError('listing or license mismatch')
        binary, tag = struct.unpack('<I4s', stream.read(8))
        if (tag != b'BIN\0' or binary + length + 28 != size or binary < model['buffers'][0]['byteLength']
                or not model['meshes'] or not model['scenes']):
            raise ValueError('invalid GLB data')
        stream.seek(0)
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    return dict(id=number, file=f'v{number}.glb', bytes=size, sha256=digest,
                **{key: meta[key] for key in ('author', 'license', 'source', 'title')})


def download(number, uid, token):
    request = Request(f'https://api.sketchfab.com/v3/models/{uid}/download')
    request.add_unredirected_header('Authorization', 'Token ' + token)
    with urlopen(request, timeout=45) as response:
        archive = json.load(response)['glb']
    if not archive['url'].startswith('https://'):
        raise ValueError('expected HTTPS')
    with tempfile.NamedTemporaryFile(dir=DEST) as temp:
        with urlopen(archive['url'], timeout=120) as response:
            while block := response.read(1024 * 1024):
                temp.write(block)
                if temp.tell() > 512 * 1024**2:
                    raise ValueError('unexpected file size')
        temp.flush()
        info = inspect(Path(temp.name), number, uid)
        os.link(temp.name, DEST / info['file'])
        return info


def main():
    check = sys.argv[1:] == ['--check']
    prompt = sys.argv[1:] == ['--prompt']
    if not check and not prompt and sys.argv[1:]:
        sys.exit('Use --check, --prompt or no arguments')
    manifest = DEST / 'manifest.json'
    entries = json.loads(manifest.read_text())
    records = {item['id']: item for item in entries}
    if len(records) != len(entries):
        sys.exit('Duplicate manifest IDs')
    seen = {}
    pending = []
    for line in ROSTER.read_text().splitlines():
        match = re.match(r'^\|(\d{3})\|.*?sketchfab.com/3d-models/[^)]*-([0-9a-f]{32})\)', line)
        if not match:
            continue
        number, uid = match.groups()
        if number in seen or uid in seen.values():
            sys.exit(f'{number} duplicate roster entry')
        seen[number] = uid
        target = DEST / f'v{number}.glb'
        if target.exists():
            item = inspect(target, number, uid)
            if records.get(number) != item:
                sys.exit(f'{number} manifest mismatch')
        elif number in records or '[Definition]' not in line:
            pending.append((number, uid))
    if not seen or records.keys() - seen.keys():
        sys.exit('Check roster and manifest IDs')
    print(f'{len(records)} manifest entries, {len(pending)} pending', flush=True)
    if check and pending:
        sys.exit('Missing files for ' + ', '.join(n for n, _ in pending))
    if check or not pending:
        return
    secret = Path.home() / '.config/race-theory/sketchfab-token'
    if prompt:
        from getpass import getpass
        token = getpass('Sketchfab token: ').strip()
    elif not secret.is_file() or secret.stat().st_mode & 0o077 or secret.stat().st_uid != os.getuid():
        sys.exit('Missing owner-only Sketchfab token file')
    else:
        token = secret.read_text().strip()
    if not token or not token.isalnum():
        sys.exit('Check the local token format')
    failed = []
    for number, uid in pending:
        try:
            records[number] = download(number, uid, token)
        except HTTPError as error:
            failed.append(number)
            print(number, 'HTTP', error.code, flush=True)
            if error.code in (401, 403, 429):
                sys.exit(1)
            continue
        except Exception as error:
            failed.append(number)
            print(number, type(error).__name__, flush=True)
            continue
        temp = manifest.with_suffix('.tmp')
        temp.write_text(json.dumps([records[k] for k in sorted(records)], indent=2, ensure_ascii=False) + '\n')
        temp.replace(manifest)
        print(number, 'verified', flush=True)
    if failed:
        sys.exit('Pending downloads ' + ', '.join(failed))


if __name__ == '__main__':
    main()
