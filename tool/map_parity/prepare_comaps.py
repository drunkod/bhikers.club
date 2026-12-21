"""Export a clean Android candidate (only tracked code, arm64, matched SDK and MWMs)."""
import argparse
import base64
import hashlib
import json
import shutil
import stat
import subprocess
import tarfile
import tempfile
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[2]
TAG = "0.1.17"
SNAP = 260106
REGION = "Russia_Chelyabinsk Oblast"
SDK_SHA = "f9887e016fc2538cf37b4af01725720c018b45a3acfdd94ab6b222d7aca3e884"
FILES = {
    "World": "ebee92d06f1d926cd649ead80b6d2bff83bd0cabd8acbb32b0afbbb4cc705ca8",
    "WorldCoasts": "58b514816db8ae88cbd5992146f285b79711243059b6e918bd83d7f8772a50bb",
    REGION: "83fb1c1d88084952bfedecb65be5346be9528971396f5cea1068a4341c6f65f0",
}
NATIVE = "android/prebuilt/arm64-v8a/libagus_maps_flutter.so"
LICENSES = ['LICENSE', 'LICENSE.txt', 'NOTICE', 'NOTICE.txt']

def hash_file(path, name="sha256"):
    h = hashlib.new(name)
    with path.open('rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            h.update(chunk)
    return h

def obtain(path, url, expected):
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as t:
            tmp = Path(t.name)
        try:
            with urllib.request.urlopen(url, timeout=120) as src, tmp.open('wb') as out:
                shutil.copyfileobj(src, out, 1024 * 1024)
            if hash_file(tmp).hexdigest() != expected:
                raise ValueError(f'Checksum failed: {path.name}')
            tmp.replace(path)
        finally:
            tmp.unlink(missing_ok=True)
    elif hash_file(path).hexdigest() != expected:
        raise ValueError(f'Existing file differs from pinned release: {path}')
    return path

def rows(d):
    yield d
    for x in d.get('g', []):
        yield from rows(x)

def checked_path(name):
    p = PurePosixPath(name)
    if p.is_absolute() or '..' in p.parts or '\\' in name:
        raise ValueError(f'Invalid SDK path: {name}')
    return p

def extract(sdk, app, home):
    with zipfile.ZipFile(sdk) as z:
        if NATIVE not in z.namelist():
            raise ValueError("No matching official native arm64-v8a library")
        catalog = json.loads(z.read('assets/comaps_data/countries.txt'))
        if catalog.get('v') != SNAP: raise ValueError("Incompatible CoMaps catalog")
        for entry in z.infolist():
            n = entry.filename
            dest = (home if n == NATIVE or n.split('/')[-1] in LICENSES else
                    app if n.startswith('assets/comaps_data/') or n == 'assets/maps/icudt75l.dat' else None)
            if dest is None or entry.is_dir(): continue
            if stat.S_ISLNK(entry.external_attr >> 16): raise ValueError(f'Symlink in SDK: {n}')
            target = dest / checked_path(n)
            target.parent.mkdir(parents=True, exist_ok=True)
            with z.open(entry) as src, target.open('xb') as out:
                shutil.copyfileobj(src, out, 1024 * 1024)
        return {r['id']:r for r in rows(catalog) if r.get('id') in FILES}

def prepare(dest, sdk=None, maps=None):
    if dest.exists(): raise ValueError('Choose a NEW directory; existing checkouts are never overwritten.')
    dest.mkdir(parents=True)
    app = dest / 'app'
    app.mkdir()
    home = dest / 'sdk'
    # Untracked files, old binary assets and user secrets are not imported.
    rev = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    with tempfile.TemporaryFile() as tar:
        subprocess.run(['git', 'archive', 'HEAD', '--', '.', ':(exclude)assets/maps',
                        ':(exclude)assets/comaps_data'], cwd=ROOT, stdout=tar, check=True)
        tar.seek(0)
        with tarfile.open(fileobj=tar) as source:
            source.extractall(app, filter='data')
    cache = dest/'downloads'
    sdk_file = obtain(sdk or cache/'sdk.zip',
      f'https://github.com/agus-works/agus-maps-flutter/releases/download/v{TAG}/agus-maps-sdk-v{TAG}.zip',
      SDK_SHA)
    entries = extract(sdk_file, app, home)
    if set(entries) != set(FILES): raise ValueError('Missing regions in SDK catalog')
    for name, sha in FILES.items():
        filename = name+'.mwm'
        file = obtain((maps or cache)/filename,
             f'https://mapgen-fi-1.comaps.app/maps/{SNAP}/'+urllib.parse.quote(filename), sha)
        entry = entries[name]
        if (file.stat().st_size != entry['s'] or
            base64.b64encode(hash_file(file, 'sha1').digest()).decode() != entry['sha1_base64']):
            raise ValueError('Map differs from SDK catalog: '+name)
        out = app/'assets'/('comaps_parity' if name == REGION else 'maps')/filename
        out.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(file, out)
    # Flutter directory declarations don't include nested files. Declare every
    # actual SDK asset directory, including fonts, localization and symbols.
    pubspec = app/'pubspec.yaml'
    s = pubspec.read_text()
    dirs = sorted({str(f.parent.relative_to(app))+'/' for f in (app/'assets/comaps_data').rglob('*') if f.is_file()})
    s = '\n'.join(line for line in s.split('\n') if not line.strip().startswith('- assets/comaps_data/'))
    pubspec.write_text(s.replace('    - assets/comaps_parity/', '\n'.join('    - '+d for d in dirs)+'\n    - assets/comaps_parity/'))
    (dest/'READY.json').write_text(json.dumps({'git':rev,'agus':TAG,'catalog':SNAP,'files':FILES,'sdk_sha256':SDK_SHA},indent=2)+'\n')

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dest',type=Path)
    parser.add_argument('--sdk',type=Path,help='Existing SDK zip with matching SHA-256')
    parser.add_argument('--maps',type=Path,help='Existing directory holding the three matching map files')
    a=parser.parse_args()
    prepare(a.dest,a.sdk,a.maps)
    print(f'Prepared verified arm64 input: {a.dest}/READY.json\nAGUS_MAPS_HOME={a.dest.resolve()}/sdk')

if __name__ == '__main__': main()
