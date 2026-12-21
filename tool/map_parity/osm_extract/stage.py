"""Repackage the completed upstream sample. No network. Standard compact Android viewport."""
import json, sys
from pathlib import Path
import extract as e
from pmtiles.reader import MmapSource,Reader
from pmtiles.writer import write
from pmtiles.tile import zxy_to_tileid
FULL=e.DEST
compact='--compact' in sys.argv
wide='--viewport' in sys.argv
if compact: e.BBOX=(61.392,55.149,61.413,55.171)
if wide: e.BBOX=(61.380,55.136,61.426,55.184)
out=Path(__file__).resolve().with_name('chelyabinsk-central-28.pmtiles' if wide else 'chelyabinsk-central.pmtiles')
with FULL.open('rb') as f, write(str(out)) as w:
    r=Reader(MmapSource(f)); md=r.metadata(); md['bounds']=','.join(map(str,e.BBOX))
    for tileid,pos in sorted((zxy_to_tileid(*p),p) for p in e.expected()):
        block=r.get(*pos)
        if block is None: raise ValueError(f'No map tile {pos}')
        w.write_tile(tileid,block)
    w.finalize(e.bounds_header(),md)
proof=e.validate(out)
(out.parent/('verification-28.json' if wide else 'verification.json')).write_text(json.dumps(proof,indent=2,ensure_ascii=False)+'\n')
