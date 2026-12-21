"""Decode the pinned, uncompressed upstream MapLibre glyph PBFs. Python stdlib only."""
from pathlib import Path
import hashlib, json, string, sys
root=Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parent
pin="028c18f713baecad011301ff7a69acc39bcc2ae7"
base="https://github.com/protomaps/basemaps-assets/blob/"+pin+"/fonts/"
expected={
    "0-255":"62c6d49b15fa836eb6aa45e259c7ca6762f44b011b09e47776efbe4a6db1b397",
    "1024-1279":"302231023f7048d9694a7b3f3b737c8bc378f5af0175aed5bb4f2f3b6188919a",
    "8448-8703":"125b49cccfe95ac2f64b6bc2661871fba0081ff1b24f34c20bd29260b9351b57",
}
def varint(buf,offset):
    n=0
    for i in range(10):
        b=buf[offset]; offset+=1; n|=(b&127)<<(7*i)
        if b<128: return n,offset
    raise ValueError("Malformed varint")
def fields(buf):
    offset=0
    while offset<len(buf):
        key,offset=varint(buf,offset)
        if key&7==0:
            val,offset=varint(buf,offset)
        elif key&7==2:
            length,offset=varint(buf,offset)
            if offset+length>len(buf):raise ValueError("Truncated field")
            val=buf[offset:offset+length]; offset+=length
        else: raise ValueError(f"Unsupported glyph PBF wire field: {key}")
        yield key>>3,val
def digest(b): return hashlib.sha256(b).hexdigest()
result={}; all_glyphs={}
for group,sha in expected.items():
    p=root/"Noto Sans Regular"/(group+".pbf")
    b=p.read_bytes()
    assert digest(b)==sha, p
    top=list(fields(b)); assert len(top)==1 and top[0][0]==1
    stack=list(fields(top[0][1])); singles=dict(stack)
    assert singles[1]==b'Sans Regular' and singles[2].decode()==group
    pair=list(map(int,group.split('-')))
    glyphs={}
    for tag,payload in stack:
        if tag!=3: continue
        entry=dict(fields(payload)); g=entry[1]
        assert isinstance(g,int) and pair[0]<=g<=pair[1] and g not in glyphs
        if entry.get(2): assert len(entry[2])==(entry[3]+6)*(entry[4]+6)
        glyphs[g]=entry
    all_glyphs.update(glyphs)
    result[group]={"bytes":len(b),"sha256":sha,"decoded_glyphs":len(glyphs),"path":"Noto Sans Regular/"+p.name,"source":base+"Noto%20Sans%20Regular/"+p.name}
sample="Челябинск / улица / проспект / площадь Революции / № 2 / Chelyabinsk"
letters=string.ascii_letters+string.digits+''.join(chr(x) for x in range(ord('А'),ord('я')+1))+'Ёё№'
for ch in set(sample+letters):
    assert ord(ch) in all_glyphs
    if not ch.isspace(): assert len(all_glyphs[ord(ch)].get(2,b''))>0, ch
# With the optional PMTiles argument, independently check the Unicode cover
# of the actual road/place label strings across the bundled public extract.
if len(sys.argv)>2:
    import gzip
    from mapbox_vector_tile import decode
    from pmtiles.reader import MmapSource, all_tiles
    codes=set()
    with Path(sys.argv[2]).open('rb') as f:
        for _,raw in all_tiles(MmapSource(f)):
            for layer_id,layer in decode(gzip.decompress(raw)).items():
                if layer_id not in ('transportation_name','place'):
                    continue
                for feature in layer['features']:
                    props=feature['properties']
                    label=props.get('name:ru') or props.get('name') or ''
                    codes.update(map(ord,label))
    assert codes, 'No public street/place labels in PMTiles fixture'
    assert codes <= all_glyphs.keys(), sorted(codes - all_glyphs.keys())
    assert all(all_glyphs[c].get(2) for c in codes if not chr(c).isspace())
    print(f'PASS: glyph pack covers all {len(codes)} Unicode code points in the real street/place labels', file=sys.stderr)
license=(root/'OFL.txt').read_bytes()
assert digest(license)=="7713cfc8e3c36d5ec4aa3d6cffe7500a1b3310f8a86d914b8ea09c2a9dee7c2d"
print(json.dumps({"pin":pin,"style_stack":"Noto Sans Regular","pbf_internal_stack":"Sans Regular","license":{"source":base+'OFL.txt',"sha256":digest(license),"bytes":len(license),"id":"OFL-1.1","copyright":"Copyright 2022 The Noto Project Authors (https://github.com/notofonts)"},"files":result,"pbf_bytes":sum(i["bytes"] for i in result.values()),"verified":"three PBFs decoded, SDF bitmap extents and full modern Russian alphabet incl Ё/ё, ASCII Latin letters/digits, № and sample label glyphs verified","sample":sample,"android_render":"NOT_RUN"},ensure_ascii=False,indent=2))
