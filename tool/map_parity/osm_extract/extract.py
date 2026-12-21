"""Bhikers OpenFreeMap extract. Python3, pmtiles==3.7.0 mapbox-vector-tile==2.2.0.
No XYZ/CDN requests. From a versioned *bulk archive*, reads only directories + tiles.
Offline validation: python extract.py --check [FILE]. Build: python extract.py [--build].
"""
from __future__ import annotations
import collections, functools, gzip, hashlib, json, math, sys
from pathlib import Path
from urllib.request import Request, urlopen
from pmtiles.reader import MmapSource, Reader, all_tiles
from pmtiles.tile import Compression, TileType, zxy_to_tileid,deserialize_directory,find_tile
from pmtiles.writer import write
from mapbox_vector_tile import decode
from mapbox_vector_tile.Mapbox import vector_tile_pb2 as pb

ROOT=Path(__file__).resolve().parent
DEST=ROOT/'chelyabinsk-centre-20261214.pmtiles'
URL='https://btrfs.openfreemap.com/areas/planet/20261220_080001_pt/tiles.pmtiles'
ETAG='"10cbb6cdbf56d0ee57a01825b383bbdd-9340"'
TOTAL=88134557153
BBOX=(61.345,55.122,61.465,55.200)
CENTER=(61.402590,55.160026); ZOOM=range(9,15)
ALLOWED={'transportation','transportation_name','building','park','landuse','landcover','waterway','water','place'}
ATTR='OpenFreeMap © OpenMapTiles. Data © OpenStreetMap contributors (ODbL 1.0).'
netbytes=0; calls=0
# Every archive member (incl headers/directories compressed inside pmtiles v3 Python)
# is reproducible irrespective of current time. No private data is fetched/saved.
_gzip=gzip.compress
gzip.compress=lambda data,compresslevel=9,mtime=0:_gzip(data,compresslevel=compresslevel,mtime=mtime)
@functools.lru_cache(maxsize=256)
def get_range(offset,length):
    global netbytes,calls
    if not (0<length<1_500_000 and 0<=offset<TOTAL and netbytes+length<12_000_000 and calls<120):
        raise ValueError(f'Range budget exceeded: offset={offset}, length={length}, requested={netbytes}, calls={calls}')
    wanted=f'{offset}-{offset+length-1}'
    with urlopen(Request(URL,headers={'Range':'bytes='+wanted,'If-Match':ETAG,'Accept-Encoding':'identity','User-Agent':'BhikersClub-Offline-QA/1.0 (+https://github.com/drunkod/bhikers.club)'}),timeout=45) as r:
        if r.status!=206 or r.headers.get('Content-Range')!=f'bytes {wanted}/{TOTAL}' or r.headers.get('ETag')!=ETAG:
            raise RuntimeError(f'Unexpected HTTP range/version; did not fetch body: {r.status} {r.headers.get("Content-Range")} {r.headers.get("ETag")}')
        buf=r.read(length+1)
        if len(buf)!=length: raise RuntimeError('truncated range')
    netbytes+=length; calls+=1
    return buf
def grid(lon,lat,z):
    return int(2**z*(lon+180)/360),int(2**z*(1-math.asinh(math.tan(math.radians(lat)))/math.pi)/2)
def expected():
    west,south,east,north=BBOX
    for z in ZOOM:
        x0,y0=grid(west,north,z); x1,y1=grid(east,south,z)
        for x in range(x0,x1+1):
            for y in range(y0,y1+1): yield z,x,y
def filter_tile(raw):
    old=pb.tile(); old.ParseFromString(raw); new=pb.tile()
    for source in old.layers:
        if source.name not in ALLOWED: continue
        target=new.layers.add(); target.name=source.name;target.version=source.version;target.extent=source.extent
        keys={}; vals={}
        kept={'class','subclass'}|({'name','name:ru'} if source.name in ('place','transportation_name','waterway') else set())
        for feature in source.features:
            out=target.features.add();out.type=feature.type;out.geometry.extend(feature.geometry)
            for i,j in zip(feature.tags[::2],feature.tags[1::2]):
                key=source.keys[i]
                if key not in kept:continue
                if i not in keys:keys[i]=len(target.keys);target.keys.append(key)
                if j not in vals:vals[j]=len(target.values);target.values.add().CopyFrom(source.values[j])
                out.tags.extend([keys[i],vals[j]])
    return new.SerializeToString()
def bounds_header():
    west,south,east,north=BBOX
    return dict(tile_type=TileType.MVT,tile_compression=Compression.GZIP,min_lon_e7=round(west*1e7),min_lat_e7=round(south*1e7),max_lon_e7=round(east*1e7),max_lat_e7=round(north*1e7),center_lon_e7=round(CENTER[0]*1e7),center_lat_e7=round(CENTER[1]*1e7),center_zoom=13)
def build():
    src=Reader(get_range); head=src.header()
    assert head['tile_type']==TileType.MVT and head['tile_compression']==Compression.GZIP
    meta=src.metadata()
    tiles=sorted((zxy_to_tileid(*pos),pos) for pos in expected()); refs=[]
    for tileid,pos in tiles:
        off,size=head['root_offset'],head['root_length']
        for _ in range(4):
            entry=find_tile(deserialize_directory(get_range(off,size)),tileid)
            if entry is None: raise ValueError(f'missing tile: {pos}')
            if entry.run_length:
                refs.append((head['tile_data_offset']+entry.offset,entry.length,tileid,pos));break
            off,size=head['leaf_directory_offset']+entry.offset,entry.length
        else: raise ValueError('bad tree')
    # Coalesce consecutive object byte ranges to avoid tiny repeated HTTP reads.
    groups=[]
    for off,size,tileid,pos in sorted(refs):
        if not groups or off-(groups[-1][0]+groups[-1][1])>1024 or off+size-groups[-1][0]>600_000:
            groups.append([off,size,[]])
        group=groups[-1];group[1]=max(group[1],off+size-group[0]);group[2].append((off,size,tileid,pos))
    out=[]
    for idx,(start,total,items) in enumerate(groups,1):
        block=get_range(start,total)
        for off,size,tileid,pos in items:
            out.append((tileid,gzip.compress(filter_tile(gzip.decompress(block[off-start:off-start+size])))))
        print('ranges',idx,'/',len(groups),'tiles',len(out),'/',len(refs),flush=True)
    metadata={'name':'Chelyabinsk centre, QA cutout (OpenFreeMap/OpenMapTiles)','description':'Real public geography in a small bounded area, not an entire city. Sample for Android QA; original OpenMapTiles geometry; no house numbers, contributor metadata or private locations. Only public geographic names retained.','attribution':ATTR,'version':meta.get('version'),'source_url':URL,'osm_date':'2026-12-14','source_etag':ETAG,'bounds':','.join(map(str,BBOX)),'vector_layers':[{**v,'fields':{k:t for k,t in v.get('fields',{}).items() if k in ('class','subclass','name','name:ru') and (k not in ('name','name:ru') or v['id'] in ('place','waterway','transportation_name'))}} for v in meta['vector_layers'] if v['id'] in ALLOWED]}
    with write(str(DEST)) as writer:
        for i,b in sorted(out): writer.write_tile(i,b)
        writer.finalize(bounds_header(),metadata)
    print('network:',calls,'requests,',netbytes,'bytes')
def validate(path):
    occ=collections.Counter(); counts=collections.Counter(); names=set(); sees_centre=set(); all_positions=set()
    with path.open('rb') as f:
        source=MmapSource(f); rdr=Reader(source); header=rdr.header(); md=rdr.metadata()
        assert header['tile_type']==TileType.MVT and header['tile_compression']==Compression.GZIP and tuple(header[k] for k in ('min_zoom','max_zoom'))==(9,14)
        assert md['source_url']==URL and md['osm_date']=='2026-12-14'
        for pos, compressed in all_tiles(source):
            all_positions.add(pos);z,x,y=pos;counts[z]+=1
            layers=decode(gzip.decompress(compressed))
            assert set(layers)<=ALLOWED
            for k,v in layers.items():
                occ[k]+=len(v['features'])
                for feat in v['features']:
                    props=feat['properties'];assert set(props)<={'class','subclass','name','name:ru'}
                    if k not in ('place','transportation_name','waterway'):assert 'name' not in props and 'name:ru' not in props
                    if k=='transportation_name' and z==14 and grid(*CENTER,z)==(x,y): names.add(props.get('name:ru') or props.get('name',''))
            if (x,y)==grid(*CENTER,z) and layers.get('transportation',{}).get('features'): sees_centre.add(z)
        assert set(expected())==all_positions and set(ZOOM)==sees_centre
    assert path.stat().st_size<=5*1024*1024 and sum(occ.values())>100 and len(names-{''})>2 and occ['building'] and occ['water']
    proof={'bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'source':URL,'bbox':BBOX,'center':CENTER,'osm_date':'2026-12-14','tiles_per_zoom':dict(counts),'tile_layer_feature_occurrences_including_overlap':dict(occ),'z14_centre_street_sample':sorted(names-{''})[:12],'verified':'complete expected XYZ coverage and decoded all tile geometries using mapbox-vector-tile; no Android runtime or glyphs verified'}
    print(json.dumps(proof,indent=2,ensure_ascii=False));return proof
if __name__=='__main__':
    if '--check' in sys.argv:
        check_path=Path(sys.argv[2]) if len(sys.argv)>2 else DEST
        with check_path.open('rb') as f:
            candidate=tuple(map(float,Reader(MmapSource(f)).metadata()['bounds'].split(',')))
        if candidate not in (BBOX,(61.380,55.136,61.426,55.184),(61.392,55.149,61.413,55.171)): raise ValueError('unexpected declared coverage')
        BBOX=candidate
        validate(check_path)
    else:
        build(); report=validate(DEST);(ROOT/'verification.json').write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n')
