"""Build Native sprite atlases from the six shared reference SVGs (Inkscape + Pillow)."""
from pathlib import Path
import subprocess, io, json
from PIL import Image
R=Path(__file__).resolve().parents[2]; dest=R/'assets/map_parity/sprites'; dest.mkdir(parents=True,exist_ok=True)
for scale in (1,2):
    p=24*scale; h=28*scale; gap=2*scale
    mapping={'online':'now','meetups':'event','newcomers':'users','parking':'park','workshops':'master','shops':'shop'}
    atlas=Image.new('RGBA',(len(mapping)*(p+gap),h)); desc={}
    for i,(id,name) in enumerate(mapping.items()):
        png=subprocess.check_output(['inkscape',str(R/f'src/resources/community_map/icons/{name}.svg'),'--export-type=png','--export-filename=-',f'--export-width={p}',f'--export-height={h}'])
        img=Image.open(io.BytesIO(png)).convert('RGBA'); assert img.getchannel('A').getbbox()
        x=i*(p+gap);atlas.paste(img,(x,0));desc[id]={'width':p,'height':h,'x':x,'y':0,'pixelRatio':scale}
    stem='pins' if scale==1 else 'pins@2x';atlas.save(dest/(stem+'.png'));(dest/(stem+'.json')).write_text(json.dumps(desc,separators=(',',':'))+'\n')
