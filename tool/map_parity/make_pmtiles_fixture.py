"""Synthetic, redistributable vector basemap (NOT a real map of Chelyabinsk).
Rebuild: pip install pmtiles==3.7.0 mapbox-vector-tile==2.2.0; python <this file>.
"""
import gzip, math, sys
from pathlib import Path
import mapbox_vector_tile as mvt
from shapely.geometry import LineString, box, mapping
from pmtiles.reader import Reader, MmapSource
from pmtiles.writer import write
from pmtiles.tile import Compression, TileType, zxy_to_tileid

OUT = Path(__file__).resolve().parents[2] / 'assets/map_parity/basemap/city-sample.pmtiles'
LON, LAT = 61.40259, 55.160026

def xy(lon,lat):
    return ((lon+180)/360, (1-math.asinh(math.tan(math.radians(lat)))/math.pi)/2)

def check():
    with OUT.open('rb') as f:
        read = Reader(MmapSource(f)); assert read.header()['tile_type']==TileType.MVT
        for z in range(9,15):
            x,y=[int(v*2**z) for v in xy(LON,LAT)]
            layers=mvt.decode(read.get(z,x,y)); assert 'transportation' in layers and layers['transportation']['features']
        print('PASS: PMTiles v3 -> six centre MVTs (z9–14), synthetic roads; bytes',OUT.stat().st_size)
if '--check' in sys.argv:
    check(); sys.exit(0)

# Three purpose-built features near the shared test camera. x/y in Web Mercator.
geometry=[('transportation','cycleway',LineString([xy(LON-.016,LAT-.006),xy(LON,LAT),xy(LON+.018,LAT+.008)])),('water','river',LineString([xy(LON-.02,LAT+.002),xy(LON+.016,LAT+.001)]).buffer(.000002)),('building','synthetic',box(*[*xy(LON+.002,LAT+.003),*xy(LON+.003,LAT+.002)]))]
tiles=[]
for z in range(9,15):
    n=2**z
    minx,miny=xy(LON-.025,LAT+.015); maxx,maxy=xy(LON+.025,LAT-.015)
    for x in range(int(minx*n),int(maxx*n)+1):
        for y in range(int(miny*n),int(maxy*n)+1):
            bounds=(x/n,y/n,(x+1)/n,(y+1)/n); tile=[]
            for layer,cls,shape in geometry:
                clipped=shape.intersection(box(*bounds))
                if not clipped.is_empty and clipped.geom_type in ('LineString','Polygon'):
                    tile.append({'name':layer,'features':[{'geometry':mapping(clipped),'properties':({'class':'path','subclass':'cycleway'} if cls=='cycleway' else {'class':cls})}]})
            if tile:
                tiles.append((zxy_to_tileid(z,x,y),mvt.encode(tile,default_options={'quantize_bounds':bounds,'y_coord_down':True})))
with write(str(OUT)) as writer:
    for idx, data in sorted(tiles):writer.write_tile(idx,data)
    writer.finalize({'tile_type':TileType.MVT,'tile_compression':Compression.NONE,'min_lon_e7':int((LON-.025)*1e7),'min_lat_e7':int((LAT-.015)*1e7),'max_lon_e7':int((LON+.025)*1e7),'max_lat_e7':int((LAT+.015)*1e7),'center_lon_e7':int(LON*1e7),'center_lat_e7':int(LAT*1e7),'center_zoom':13},{'name':'Bhikers local synthetic vector coverage','vector_layers':[{'id':k,'fields':{'class':'String'},'minzoom':9,'maxzoom':14} for k,_,_ in geometry]})
check()
