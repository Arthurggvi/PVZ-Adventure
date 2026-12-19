"""Reproject the vehicle's pre-existing detail artwork into the fixed board camera.
The deck plane and chassis retain separate materials and the original game
grid. No generated image or painted full-scene lighting is required.
"""
from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np

ROOT=Path(__file__).resolve().parents[4]
ART=ROOT/"assets/adventure/midnight_city"
OUT=ART/"urban"
def project_coeff(dst,src):
    a=[];b=[]
    for (x,y),(u,v) in zip(dst,src):
        a.append([x,y,1,0,0,0,-u*x,-u*y]); b.append(u)
        a.append([0,0,0,x,y,1,-v*x,-v*y]); b.append(v)
    return np.linalg.solve(a,b)
def neutralize(im,strength):
    a=np.array(im.convert("RGBA"))
    rgb=a[:,:,:3].astype(np.float32)
    l=(rgb[:,:,0]*.26+rgb[:,:,1]*.53+rgb[:,:,2]*.21)[:,:,None]
    a[:,:,:3]=np.clip(rgb*(1-strength)+l*strength,0,255).astype(np.uint8)
    return Image.fromarray(a)
# The original artwork is already an oblique projection. Sample its surface
# through a projective mapping to the documented weak-perspective deck plane.
flat=Image.open(ART/"cinema/flatbed.webp").convert("RGBA")
W,H=795,371
corners=[(24,4),(773,4),(792,369),(12,369)]
src=[(135,246),(1679,246),(1732,444),(57,444)]
coef=project_coeff(corners,src)
soil=neutralize(flat,0.60).transform((W,H),Image.Transform.PERSPECTIVE,coef,Image.Resampling.BICUBIC)
alpha=Image.new("L",(W,H)); ad=ImageDraw.Draw(alpha)
ad.polygon(corners,fill=255)
soil.putalpha(alpha)
d=ImageDraw.Draw(soil)
# Geometry of the metal rail, not a stretched image of the old rail.
d.line([corners[0],corners[1]],fill=(105,105,108,255),width=3)
d.line([corners[0],corners[3]],fill=(98,97,101,255),width=5)
d.line([corners[1],corners[2]],fill=(103,101,106,255),width=5)
d.line([corners[3],corners[2]],fill=(89,88,92,255),width=5)
d.line([(14,367),(790,367)],fill=(146,140,136,255),width=1)
for x in range(27,782,42):
    d.ellipse((x,365,x+2,367),fill=(170,164,157,255))
soil.save(OUT/"vehicle_deck.webp",lossless=True,method=4)
# Retain true chassis details and lamps. Reduce color cast on diffuse surfaces,
# but preserve saturated signal lamps and the intentional teal running light.
chassis=flat.crop((0,452,1774,717))
a=np.array(chassis)
rgb=a[:,:,:3].astype(np.float32)
l=(rgb[:,:,0]*.26+rgb[:,:,1]*.53+rgb[:,:,2]*.21)[:,:,None]
hi=np.max(rgb,axis=2)
sat=np.max(rgb,axis=2)-np.min(rgb,axis=2)
em=np.clip((hi-120)/80,0,1)*np.clip((sat-45)/50,0,1)
factor=(.48*(1-em))[:,:,None]
a[:,:,:3]=np.clip(rgb*(1-factor)+l*factor,0,255).astype(np.uint8)
Image.fromarray(a).save(OUT/"vehicle_chassis.webp",lossless=True,method=4)
# Rectify the cab's longitudinal axle baseline in the existing art. This is
# an affine correction, not a claim that the artwork is a 3D mesh.
atlas=Image.open(ART/"v2/vehicles.webp").convert("RGBA")
cab=atlas.crop((100,132,690,632))
cab=neutralize(cab,.28)
cab=cab.transform((590,650),Image.Transform.AFFINE,(1,0,0,-.232,1,0),Image.Resampling.BICUBIC)
cab=cab.crop(cab.getbbox())
cab.save(OUT/"vehicle_cab.webp",lossless=True,method=4)
print("vehicle",soil.size,chassis.size,cab.size,flush=True)
