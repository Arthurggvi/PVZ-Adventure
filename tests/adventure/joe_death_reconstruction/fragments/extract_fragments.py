"""从同一pose04源纹理分离最多六件机械罩/框，生成不重叠的精确删除遮罩及审片。"""
from pathlib import Path
import json,hashlib
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from scipy.ndimage import label
from fragment_geometry import PARTS

ROOT=Path('/workspace/scratch/4b48522cb018/joe_reconstruction')
OUT=ROOT/'fragments';SOURCE=ROOT/'assets'/'joe_pose_04.png'
im=Image.open(SOURCE).convert('RGBA');src=np.array(im);h,w=src.shape[:2]
used=np.zeros((h,w),bool);parts=[];images=[];weights=[]
COLORS=['#f0c96b','#f58b75','#af9af5','#77d6c2','#8cc7fa','#efa3d3']

def raster(poly):
    m=Image.new('L',(w,h));ImageDraw.Draw(m).polygon(poly,fill=255)
    return np.array(m)>0

def centered_bounds(mask):
    yy,xx=np.nonzero(mask)
    return [int(xx.min()),int(yy.min()),int(xx.max()+1),int(yy.max()+1)]

def background():
    yy,xx=np.indices((h,w));q=(xx//20+yy//20)%2
    return Image.fromarray(np.where(q[:,:,None],np.array([50,53,60]),np.array([43,46,53])).astype('uint8'),'RGB').convert('RGBA')

for idx,p in enumerate(PARTS):
    own=raster(p['polygon'])
    for hole in p['holes']:own&=~raster(hole)
    own&=(src[:,:,3]>0)&~used;used|=own
    alpha=np.where(own,src[:,:,3],0).astype('uint8');rgba=src.copy();rgba[:,:,3]=alpha
    cut=Image.fromarray(rgba,'RGBA');cut.save(OUT/f"{p['id']}_rgba.png")
    Image.fromarray(alpha,'L').save(OUT/f"{p['id']}_alpha.png")
    Image.fromarray((own*255).astype('uint8'),'L').save(OUT/f"{p['id']}_ownership.png")
    bbox=centered_bounds(own);cut.crop(bbox).save(OUT/f"{p['id']}_tight.png")
    mass=float(alpha.sum()/255);yy,xx=np.indices((h,w));cx=float((xx*alpha).sum()/alpha.sum());cy=float((yy*alpha).sum()/alpha.sum())
    cc,n=label(alpha>=16);sizes=np.bincount(cc.ravel())[1:];significant=int((sizes>=3).sum())
    weights.append(mass*p['thickness']);images.append(cut)
    part={k:v for k,v in p.items() if k not in ('polygon','holes','thickness','direction','depth')}
    part.update({'canvas':[w,h],'source_bbox':bbox,'bbox_center':[(bbox[0]+bbox[2]-1)/2,(bbox[1]+bbox[3]-1)/2],'alpha_centroid':[round(cx,3),round(cy,3)],'effective_area_px':round(mass,3),'depth_hint':p['depth'],'preferred_eject_direction_xyz':p['direction'],'source_polygon':[list(q) for q in p['polygon']+[p['polygon'][0]]],'source_holes':[[list(q) for q in hole+[hole[0]]] for hole in p['holes']],'connected_components_ge3px':significant,'rgba_file':f"{p['id']}_rgba.png",'alpha_file':f"{p['id']}_alpha.png",'ownership_file':f"{p['id']}_ownership.png",'tight_file':f"{p['id']}_tight.png"})
    parts.append(part)
for p,m in zip(parts,weights):p['mass_relative']=round(m/sum(weights),4)
deletion=(used*255).astype('uint8');Image.fromarray(deletion,'L').save(OUT/'total_delete_mask.png')
Image.fromarray(np.where(used,src[:,:,3],0).astype('uint8'),'L').save(OUT/'total_fragment_alpha.png')
remaining=src.copy();remaining[:,:,3]=np.where(used,0,src[:,:,3]);body=Image.fromarray(remaining,'RGBA');body.save(OUT/'pose04_after_separation.png')
recombined=body.copy()
for cut in images:recombined=Image.alpha_composite(recombined,cut)
rr=np.array(recombined);visible=src[:,:,3]>0
assert np.array_equal(rr[:,:,3],src[:,:,3]) and np.array_equal(rr[:,:,:3][visible],src[:,:,:3][visible])
assert all(np.array_equal(np.array(cut)[:,:,:3][np.array(cut)[:,:,3]>0],src[:,:,:3][np.array(cut)[:,:,3]>0]) for cut in images)
meta={'source':'../assets/joe_pose_04.png','source_sha256':hashlib.sha256(SOURCE.read_bytes()).hexdigest(),'canvas':[w,h],'alpha_mode':'straight','pixel_ownership':'binary non-overlapping selections; rgba alpha preserves source alpha exactly','total_delete_mask':'total_delete_mask.png','total_fragment_alpha':'total_fragment_alpha.png','remaining_body':'pose04_after_separation.png','coordinates':'source pixels; +x right, +y down, +z toward camera','mass_model':'relative animation hints: visible alpha area × author thickness hint, normalized; no physical unit','depth_model':'author ordering hint only; negative behind torso, positive toward viewer','runtime_mapping':'Evaluate fragment source polygon vertices through the same live pose04 mesh; sample this source texture. Do not treat source bbox as a fixed screen-space box.','recomposition_pixel_exact':True,'parts':parts}
(OUT/'fragment_manifest.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2))
before=background();before.alpha_composite(im);after=background();after.alpha_composite(body)
board=Image.new('RGB',(1024,520),(24,27,33));board.paste(before,(0,40));board.paste(after,(512,40));d=ImageDraw.Draw(board)
d.text((18,15),'SOURCE: POSE 04 / EXISTING PIXELS',fill='white');d.text((530,15),'AFTER: SIX MECHANICAL SURFACES REMOVED',fill='white');board.save(OUT/'before_after_comparison.png')
annot=background();annot.alpha_composite(im);d=ImageDraw.Draw(annot)
for i,(p,c) in enumerate(zip(PARTS,COLORS),1):
    d.line(p['polygon']+[p['polygon'][0]],fill=c,width=1)
    for hole in p['holes']:d.line(hole+[hole[0]],fill=c,width=1)
    x,y=parts[i-1]['alpha_centroid'];d.text((x+3,y-4),str(i),fill=c,stroke_width=1,stroke_fill='#11151a')
annot.resize((1024,960)).save(OUT/'source_polygons_review.png')
sheet=Image.new('RGB',(1200,700),(31,34,41));d=ImageDraw.Draw(sheet)
for i,p in enumerate(parts):
    col=i%3;row=i//3;x=col*400;y=row*350;b=p['source_bbox'];tile=images[i].crop(b);scale=min(300/tile.width,250/tile.height);tile=tile.resize((round(tile.width*scale),round(tile.height*scale)),Image.Resampling.NEAREST)
    sheet.paste(tile,(x+200-tile.width//2,y+40),tile);d.text((x+15,y+10),p['id'],fill=COLORS[i]);d.text((x+15,y+310),f"native {b[2]-b[0]}x{b[3]-b[1]} px | area {p['effective_area_px']:.0f} px",fill='white')
sheet.save(OUT/'fragment_contact_sheet.png')
exploded=background();exploded.alpha_composite(body);ed=ImageDraw.Draw(exploded)
for i,(p,cut) in enumerate(zip(parts,images),1):
    direction=p['preferred_eject_direction_xyz'];amount=32 if i<4 else 24;dx=round(direction[0]*amount);dy=round(direction[1]*amount)
    exploded.alpha_composite(cut,dest=(dx,dy));x,y=p['alpha_centroid'];ed.text((x+dx+4,y+dy-5),str(i),fill=COLORS[i-1],stroke_width=1,stroke_fill='#141820')
ex=Image.new('RGB',(1024,520),(24,27,33));ex.paste(before,(0,40));ex.paste(exploded,(512,40));de=ImageDraw.Draw(ex);de.text((18,15),'SOURCE: SIX VISIBLE MECHANICAL SURFACES',fill='white');de.text((530,15),'SEPARATION REVIEW / TRANSLATION ONLY',fill='white');ex.save(OUT/'exploded_review.png')
print(json.dumps({'parts':len(parts),'exact_recomposition':True,'details':[{'id':p['id'],'bbox':p['source_bbox'],'components':p['connected_components_ge3px'],'area':p['effective_area_px']} for p in parts]},ensure_ascii=False))
