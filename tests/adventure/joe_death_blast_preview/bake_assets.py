"""Bake source-aligned armour cut fields. No generated character art or frame atlas."""
from pathlib import Path
import json
import numpy as np
from PIL import Image, ImageDraw
R=Path(__file__).parent
A=R.parents[2]/"assets/adventure/zombies/joe"
rng=np.random.default_rng(6193)
layers={
 "parent":("open_parent.png",(400,600)),
 "right_upper":("open_right_upper.png",(117,170)),
 "right_fore":("open_right_fore.png",(204,185)),
 "left_upper":("open_left_upper.png",(75,89)),
 "left_fore":("open_left_fore.png",(116,113)),
}
# Source-authored polygons in the parent logical coordinate space or limb pixel
# coordinates; only rigid metallic parts and inert coat/boot hardware are expelled.
# G1 glass/casing, G2 cervical conduit, G3 shoulder plates, G4 ring sleeve;
# G0 is main blast only. Chest cover exposes a dark internal recess.
parts={
 "parent":[
 (1,[(123,149),(138,150),(135,174),(119,185),(116,166)],5),
 (1,[(138,150),(155,151),(166,166),(151,178),(135,174)],4),
 (1,[(119,185),(135,174),(151,178),(155,192),(143,201),(123,199)],5),
 (2,[(209,60),(220,65),(232,77),(225,85),(214,77),(206,70)],7),
 (2,[(225,84),(238,78),(251,94),(255,111),(241,111),(232,96)],8),
 (2,[(209,87),(225,83),(238,108),(227,116),(214,103)],6),
 (3,[(207,101),(238,101),(258,113),(247,124),(215,119)],7),
 (3,[(214,121),(247,125),(243,145),(224,151),(207,136)],8),
 (0,[(174,132),(202,122),(207,148),(196,166),(170,156)],6),
 (0,[(173,159),(195,168),(193,197),(173,206),(160,191)],7),
 (0,[(121,202),(144,204),(143,222),(126,228),(116,215)],5),
 (0,[(114,228),(144,226),(161,238),(151,255),(113,255)],7),
 (0,[(169,239),(181,243),(186,260),(175,270),(163,259)],6),
 (0,[(194,267),(206,266),(217,295),(205,304),(192,287)],7),
 (0,[(205,307),(217,304),(225,322),(216,335),(205,327)],7),
 (0,[(99,270),(110,265),(107,294),(96,307),(89,293)],5),
 (0,[(147,382),(164,390),(161,417),(148,433),(141,408)],8),
 (0,[(177,392),(199,385),(197,409),(188,431),(175,420)],8),
 (0,[(179,437),(193,432),(203,452),(193,476),(182,465)],8),
 (0,[(191,489),(202,485),(204,519),(194,530),(185,515)],7),
 (0,[(153,521),(171,525),(182,546),(161,554),(149,540)],7),
 (0,[(184,548),(204,546),(215,569),(205,582),(185,575)],8),
 (0,[(235,356),(263,375),(254,392),(226,378)],3),
 (0,[(269,401),(295,414),(310,435),(286,440),(258,420)],3),
 ],
 "right_upper":[
 (3,[(32,80),(55,70),(77,82),(83,102),(65,111),(40,103)],6),
 (3,[(75,81),(100,72),(113,91),(106,111),(85,120)],7),
 (0,[(32,109),(64,113),(78,134),(60,157),(38,145)],7),
 (0,[(83,121),(109,113),(115,141),(100,155),(81,144)],7)],
 "right_fore":[
 (4,[(58,93),(78,81),(92,89),(93,116),(75,130),(64,118)],8),
 (4,[(23,105),(48,94),(60,109),(54,142),(29,152),(17,133)],7),
 (0,[(1,117),(19,104),(24,136),(16,161),(0,153)],6),
 (0,[(94,94),(113,83),(133,99),(125,119),(108,123)],5),
 (0,[(112,49),(124,29),(137,20),(144,30),(131,56)],4),
 (0,[(151,77),(169,63),(185,57),(194,66),(176,82),(161,91)],4)],
 "left_upper":[
 (0,[(2,24),(24,21),(41,34),(34,53),(13,62),(2,51)],6),
 (0,[(38,25),(63,14),(71,34),(62,55),(44,61),(35,42)],6)],
 "left_fore":[
 (4,[(58,48),(78,43),(89,54),(88,78),(69,85),(57,68)],6),
 (4,[(90,56),(111,46),(115,74),(107,94),(94,83)],6),
 (0,[(15,53),(41,43),(55,58),(44,77),(21,84),(12,71)],4),
 (0,[(26,26),(51,20),(60,36),(48,48),(33,44)],4)]
 }
manifest=[]
for key,(filename,sz) in layers.items():
    im=Image.open(A/filename).convert('RGBA').resize(sz,Image.Resampling.LANCZOS)
    alpha=np.array(im)[:,:,3]
    w,h=sz
    yy,xx=np.mgrid[:h,:w]
    # Distances from actual core/limb center, with independently seeded material grain.
    cx,cy=(143,181) if key=='parent' else (w*.45,h*.60)
    dist=np.sqrt((xx-cx)**2+(yy-cy)**2)/max(w,h)
    grain=rng.random((h,w))
    noise=np.array(Image.fromarray((rng.random((max(4,h//8),max(4,w//8)))*255).astype('uint8')).resize(sz,Image.Resampling.BICUBIC))/255
    delay=np.clip(dist*1.20+noise*.32+grain*.08,0,1)
    groups=np.zeros((h,w),dtype=np.uint8)
    recess=np.zeros_like(groups)
    for group,poly,thick in parts[key]:
        mask=Image.new('L',sz)
        ImageDraw.Draw(mask).polygon(poly,fill=255)
        sel=(np.array(mask)>0)&(alpha>25)
        if sel.sum()<12: continue
        if group:
            groups[sel]=group
            if key=='parent' and group==1: recess[sel]=255
        # Only keep texture-covered shapes; the actual texture alpha remains
        # on the outward face of the projected solid.
        cxp=float(np.mean([x for x,y in poly]))
        cyp=float(np.mean([y for x,y in poly]))
        manifest.append(dict(layer=key,group=group,points=[[x/w,y/h] for x,y in poly],center=[cxp/w,cyp/h],thickness=thick))
    data=np.stack([groups,(delay*255).astype('uint8'),recess,np.full_like(groups,255)],axis=-1)
    Image.fromarray(data).save(R/(key+"_cut.png"))
# Low-cost periodic noise atlas, packed scales; no stock explosion textures.
n=128
channels=[]
for size in (8,20,48):
    # Periodic extension before resampling avoids obvious seams in advected puffs.
    field=(rng.random((size,size))*255).astype('uint8')
    tiled=np.tile(field,(3,3))
    pic=Image.fromarray(tiled).resize((n*3,n*3),Image.Resampling.BICUBIC)
    channels.append(np.array(pic)[n:2*n,n:2*n])
Image.fromarray(np.stack(channels+[np.full((n,n),255,dtype='uint8')],axis=-1)).save(R/'gas_noise.png')
(R/'fracture_catalog.json').write_text(json.dumps({"pieces":manifest},separators=(',',':')),encoding='utf-8')
print('pieces',len(manifest),'maps',len(layers))
