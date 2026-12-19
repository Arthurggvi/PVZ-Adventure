"""确定性裁取既有姿态图，输出透明RGBA、分区ID、锚点和供人工检查的联系表。"""
from pathlib import Path
import json
import numpy as np
from PIL import Image, ImageDraw
from pose_geometry import POSES
from extra_landmarks import EXTRA

ROOT=Path('/workspace/scratch/4b48522cb018/joe_reconstruction')
SOURCE=Path('/workspace/scratch/4b48522cb018/generated_images/exec-dfc88e62-79dd-422e-8df0-70c2ec459c12.png')
OUT=ROOT/'assets'; OUT.mkdir(exist_ok=True)
SIZE=(512,480); SCALE=4
IDS={'background':0,'head_neck':1,'chest':2,'pelvis_legs':3,'near_upperarm':4,'near_forearm':5,'far_upperarm':6,'far_forearm':7,'coat':8,'spine':9}
COLORS=np.array([[0,0,0],[246,189,96],[250,113,111],[89,191,166],[113,139,231],[80,200,245],[187,107,218],[240,137,206],[126,93,168],[241,229,102]],dtype=np.uint8)
source=Image.open(SOURCE).convert('RGB')

def polygon_mask(points,aa=True):
    s=SCALE if aa else 1
    m=Image.new('L',(SIZE[0]*s,SIZE[1]*s),0)
    ImageDraw.Draw(m).polygon([(round(x*s),round(y*s)) for x,y in points],fill=255)
    return m.resize(SIZE,Image.Resampling.LANCZOS) if aa else m

def checker():
    yy,xx=np.indices((480,512)); q=((xx//20+yy//20)%2)
    c=np.where(q[:,:,None],np.array([74,76,82]),np.array([57,59,65]))
    return Image.fromarray(c.astype('uint8'),'RGB')

all_meta={'canvas':list(SIZE),'coordinate_system':'源图像素坐标减 source_origin；无缩放、无拉伸','partition_ids':IDS,'poses':{}}
checks=[]
for num,p in sorted(POSES.items()):
    p['anchors'].update(EXTRA[num])
    x,y=p['origin']; rgb=source.crop((x,y,x+512,y+480))
    alpha=np.array(polygon_mask(p['outline']))
    for h in p.get('holes',[]):
        alpha=np.minimum(alpha,255-np.array(polygon_mask(h)))
    rgba=rgb.convert('RGBA');rgba.putalpha(Image.fromarray(alpha))
    rgba.save(OUT/f'joe_pose_{num:02d}.png')
    ids=np.full((480,512),IDS['coat'],dtype=np.uint8)
    for name,poly in p['regions'].items():
        r=np.array(polygon_mask(poly,False))>0;ids[r]=IDS[name]
    ids[alpha<128]=0
    Image.fromarray(ids,'L').save(OUT/f'joe_pose_{num:02d}_regions.png')
    color=Image.fromarray(COLORS[ids],'RGB').convert('RGBA');color.putalpha(Image.fromarray(alpha))
    color.save(OUT/f'joe_pose_{num:02d}_regions_color.png')
    base=checker();base.paste(rgba,(0,0),rgba)
    draw=ImageDraw.Draw(base)
    for name,(ax,ay) in p['anchors'].items():
        draw.ellipse((ax-2,ay-2,ax+2,ay+2),fill='#ffff86',outline='#101014')
    draw.text((10,450),f'POSE {num:02d} | 512 x 480 | source crop, no rescale',fill='white')
    base.save(ROOT/'assets_work'/f'pose_{num:02d}_check.png')
    checks.append((base,color))
    footline=max(p['anchors']['near_sole_contact'][1],p['anchors']['far_sole_contact'][1])
    meta={'source_origin':p['origin'],'canvas':list(SIZE),'footline':footline,'support_baseline':footline,'anchors':p['anchors'],'notes':p['notes'],'silhouette_bbox':list(rgba.getbbox()),'region_ids':IDS}
    (OUT/f'joe_pose_{num:02d}_anchors.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2))
    all_meta['poses'][str(num)]=meta
if (OUT/'joe_pose_00_anchors.json').exists():
    all_meta['poses']['0']=json.loads((OUT/'joe_pose_00_anchors.json').read_text())
(OUT/'joe_pose_anchors.json').write_text(json.dumps(all_meta,ensure_ascii=False,indent=2))
sheet=Image.new('RGB',(1024,len(checks)*480),(30,31,35))
for row,(a,b) in enumerate(checks):
    sheet.paste(a,(0,row*480));sheet.paste(b,(512,row*480),b)
sheet.save(ROOT/'assets_work'/'pose_contact_sheet.png')
print(json.dumps({'written_poses':list(POSES),'canvas':SIZE,'output':str(OUT)},ensure_ascii=False))
