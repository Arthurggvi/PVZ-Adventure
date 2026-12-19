"""Source-only asset processing: no new painted or generated art."""
from pathlib import Path
import json
import numpy as np
from PIL import Image,ImageDraw
D=Path(__file__).resolve().parent
P=D.parents[3]
A=P/'assets/adventure/zombies/joe'
# Each polygon is a specific structure in the actual source canvas.
# Parent coordinates are in the native 400x600 logical canvas.
pieces={
'parent':[
 (1,'shoulder_epaulette',[(198,97),(223,99),(244,103),(258,119),(240,126),(212,121),(197,114)],8),
 (2,'spine_outer_bracket',[(217,42),(235,45),(247,61),(251,79),(245,99),(236,99),(233,72),(218,64)],6),
 (3,'chamber_left_frame',[(117,140),(130,144),(128,162),(122,184),(126,205),(115,211),(108,195),(111,169)],8),
 (3,'chamber_right_frame',[(153,145),(167,146),(175,159),(165,182),(158,204),(144,207),(145,193),(156,167)],7),
 (3,'chamber_lower_collar',[(121,200),(143,200),(151,211),(143,223),(121,221),(115,212)],7),
 (4,'hip_assembly',[(148,229),(171,231),(184,249),(184,264),(161,269),(145,254)],8),
 (4,'spine_lower_mount',[(211,178),(231,169),(240,182),(222,199),(210,201)],7),
],
'right_upper':[(1,'near_shoulder_shell',[(32,82),(56,70),(78,81),(83,104),(65,114),(41,104)],7)],
'right_fore':[(3,'near_arm_ring',[(54,101),(75,91),(94,96),(96,122),(78,139),(61,127)],7),(4,'near_arm_casing',[(10,110),(37,98),(55,110),(53,139),(30,153),(14,141)],7)],
'left_fore':[(4,'far_arm_ring',[(58,48),(78,43),(89,54),(88,78),(69,85),(57,68)],6)],
'left_upper':[]
}
names={'parent':'open_parent.png','left_upper':'open_left_upper.png','left_fore':'open_left_fore.png','right_upper':'open_right_upper.png','right_fore':'open_right_fore.png'}
rows=[]
for key,filename in names.items():
 im=Image.open(A/filename).convert('RGBA')
 w,h=im.size
 logical=(400,600) if key=='parent' else (w,h)
 sx,sy=w/logical[0],h/logical[1]
 alpha=np.array(im)[:,:,3]
 out=np.zeros((h,w,4),np.uint8);out[:,:,3]=255
 for group,n,poly,thick in pieces[key]:
  points=[(x*sx,y*sy) for x,y in poly]
  mask=Image.new('L',(w,h));ImageDraw.Draw(mask).polygon(points,fill=255)
  select=(np.array(mask)>0)&(alpha>8)
  if select.sum()<30:continue
  out[:,:,0][select]=group
  rows.append(dict(layer=key,id=n,group=group,points=[[x/w,y/h] for x,y in points],
   center=[float(np.mean([x for x,y in points]))/w,float(np.mean([y for x,y in points]))/h],thickness=thick))
 Image.fromarray(out).save(D/(key+'_mask.png'),optimize=True)
(D/'catalog.json').write_text(json.dumps(rows,indent=2),encoding='utf-8')
# Use the exact native phase-two shader and add only geometry and source-region fracture.
source=(P/'scripts/character/zombie_boss/joe/phase_two/joe_body.gdshader').read_text(encoding='utf-8-sig')
source=source.replace('uniform sampler2D idle_art', '#include "res://tests/adventure/joe_death_d2/body/deform.gdshaderinc"\n#include "res://tests/adventure/joe_death_d2/body/fracture.gdshaderinc"\nuniform sampler2D idle_art',1)
source=source.replace('void vertex(){world_pos=', 'void vertex(){VERTEX=deform_body(VERTEX);world_pos=',1)
source=source.replace('vec2 alpha_gradient=furnace_skill_gradient(alpha,world_pos);','vec4 damaged=fracture_surface(vec4(rgb,alpha),ub);rgb=damaged.rgb;alpha=damaged.a;\n vec2 alpha_gradient=furnace_skill_gradient(alpha,world_pos);',1)
(D/'native_death_body.gdshader').write_text(source,encoding='utf-8')
source=(P/'scripts/character/zombie_boss/joe/phase_two/joe_limb.gdshader').read_text(encoding='utf-8-sig')
source=source.replace('varying vec2 world_pos;', '#include "res://tests/adventure/joe_death_d2/body/fracture.gdshaderinc"\nvarying vec2 world_pos;',1)
source=source.replace('vec4 art=texture(TEXTURE,UV);','vec4 art=fracture_surface(texture(TEXTURE,UV),UV);',1)
(D/'native_death_limb.gdshader').write_text(source,encoding='utf-8')
print('D2_SOURCE_ASSETS',len(rows),'plates; shader derivatives use original sources')
