"""不改动原画尺寸和像素，只保留原有透明度、标注同名关节点及可见区域。"""
from pathlib import Path
import json
import numpy as np
from PIL import Image,ImageDraw
from idle_pose_geometry import ANCHORS,REGIONS,VISIBILITY
from extra_landmarks import EXTRA
ROOT=Path('/workspace/scratch/4b48522cb018/joe_reconstruction')
OUT=ROOT/'assets'
source=Path('/workspace/scratch/4b48522cb018/references/chat_files/5c971e13535c57a9f6f38ed497647e451c6082478a777f7e5e1c3799bbf5ab7b/image-1')
im=Image.open(source).convert('RGBA');im.save(OUT/'joe_pose_00.png')
ids_def={'background':0,'head_neck':1,'chest':2,'pelvis_legs':3,'near_upperarm':4,'near_forearm':5,'far_upperarm':6,'far_forearm':7,'coat':8,'spine':9}
ids=Image.new('L',im.size,8);d=ImageDraw.Draw(ids)
for name,poly in REGIONS.items():d.polygon(poly,fill=ids_def[name])
a=np.array(ids);a[np.array(im)[:,:,3]<128]=0
Image.fromarray(a,'L').save(OUT/'joe_pose_00_regions.png')
colors=np.array([[0,0,0],[246,189,96],[250,113,111],[89,191,166],[113,139,231],[80,200,245],[187,107,218],[240,137,206],[126,93,168],[241,229,102]],dtype=np.uint8)
region=Image.fromarray(colors[a],'RGB').convert('RGBA');region.putalpha(im.getchannel('A'));region.save(OUT/'joe_pose_00_regions_color.png')
ANCHORS.update(EXTRA[0]);VISIBILITY.update({k:{'visible':True,'confidence':0.85} for k in EXTRA[0]})
meta={'source_origin':[0,0],'canvas':list(im.size),'footline':958,'support_baseline':958,'anchors':ANCHORS,'visibility':VISIBILITY,'notes':['原始640×960透明原画，无缩放、无重绘、未修复原图现有微小边缘色点。','远侧手臂和近侧手掌被身体遮挡，visibility=false的点为占位估计，配准时应排除或降权。'],'silhouette_bbox':list(im.getbbox()),'region_ids':ids_def}
(OUT/'joe_pose_00_anchors.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2))
base=Image.new('RGBA',im.size,(61,63,69,255));base.alpha_composite(im);d=ImageDraw.Draw(base)
for k,(x,y) in ANCHORS.items():
 c='#ff785e' if not VISIBILITY[k]['visible'] else '#ffff8a';d.ellipse((x-3,y-3,x+3,y+3),fill=c)
base.convert('RGB').save(ROOT/'assets_work'/'pose_00_check.png')
print(json.dumps({'pose':0,'canvas':im.size,'anchors':len(ANCHORS),'output':str(OUT)},ensure_ascii=False))
