"""Deterministic, hand-authored geometric resin assets. No generative image model."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
N=256
y,x=np.mgrid[0:N,0:N].astype(np.float32)
x=(x+0.5-N/2)/(N/2);y=(y+0.5-N/2)/(N/2)
r=np.hypot(x,y);a=np.arctan2(y,x)
def g(z,w):return np.exp(-np.square(z/np.maximum(w,1e-5)))
def cl(v):return np.clip(v,0,1)
def smooth(v,lo,hi):
 t=cl((v-lo)/(hi-lo));return t*t*(3-2*t)
def combine(*layers):
 rgb=np.zeros((N,N,3),np.float32);alpha=np.zeros((N,N),np.float32)
 for color,opacity in layers:
  op=cl(opacity);rgb=np.array(color,dtype=np.float32)[None,None,:]*op[...,None]+rgb*(1-op[...,None]);alpha=op+alpha*(1-op)
 rgb/=np.maximum(alpha[...,None],1e-6)
 return Image.fromarray(np.round(cl(np.dstack([rgb,alpha]))*255).astype('uint8'),'RGBA')
honey=(1,.57,.13);dark=(.37,.105,.016);gold=(1,.8,.37);cream=(1,.94,.68)
# Sculpted translucent droplet with curved internal highlight.
rr=np.hypot(x/.57,(y+.04)/.82)
drop=combine((dark,(1-smooth(rr,.85,1.0))*.7),(honey,(1-smooth(rr,.76,.96))*.98),(gold,g(np.hypot((x+.12)/.25,(y+.19)/.40),.7)*.88),(cream,g(np.hypot((x+.16)/.12,(y+.30)/.21),.7)*.91),(dark,g(rr-.91,.04)*.65))
# Elastic footprint: irregular smear with sharp side lighting.
rr=np.hypot(x/(.93+.035*np.sin(y*25)),y/(.53+.05*np.sin(x*17)))
smear=combine((dark,(1-smooth(rr,.82,1.03))*.86),(honey,(1-smooth(rr,.70,.94))*.93),(gold,g(rr-.71,.055)*(.5+.5*np.sin(a+1.0))*0.65),(cream,g(y+.15+.045*np.sin(x*6),.035)*g(x,.48)*.75))
# Amber pulse, irregular wavefront; not a neon halo.
d=r-(.65+.026*np.sin(a*11)+.017*np.sin(a*7))
ring=combine((dark,g(d,.13)*.27),(honey,g(d,.085)*.74),(gold,g(d+.025,.037)*.87),(cream,g(d+.024,.012)*(.45+.55*np.sin(a*5)**2)))
# Transparent faceted amber shell. The existing zombie remains readable through it.
S=1024
canvas=Image.new('RGBA',(S,S))
def poly(points,fill,stroke=None,width=1):
 d=ImageDraw.Draw(canvas);pts=[(int(px*S),int(py*S)) for px,py in points]
 d.polygon(pts,fill=fill)
 if stroke:d.line(pts+[pts[0]],fill=stroke,width=width,joint='curve')
outer=[(.20,.91),(.105,.66),(.13,.32),(.27,.12),(.57,.045),(.83,.17),(.91,.46),(.89,.76),(.71,.94),(.38,.98)]
poly(outer,(117,51,10,90),(95,38,6,245),16)
inner=[(.235,.89),(.155,.65),(.175,.34),(.30,.16),(.57,.095),(.79,.205),(.86,.47),(.845,.735),(.68,.895),(.39,.935)]
poly(inner,(244,139,22,119),(255,180,45,225),12)
for pts,fill in [
 ([(.155,.65),(.175,.34),(.30,.16),(.34,.46),(.27,.73)],(255,184,50,132)),
 ([(.30,.16),(.57,.095),(.79,.205),(.56,.25),(.34,.46)],(255,217,101,149)),
 ([(.79,.205),(.86,.47),(.845,.735),(.70,.60),(.56,.25)],(195,88,8,128)),
 ([(.27,.73),(.34,.46),(.56,.25),(.70,.60),(.61,.84),(.39,.935)],(255,160,34,85)),
 ([(.61,.84),(.70,.60),(.845,.735),(.68,.895),(.39,.935)],(151,60,7,132)),
 ([(.235,.89),(.155,.65),(.27,.73),(.39,.935)],(255,174,44,92))]:
 poly(pts,fill,(255,190,78,84),7)
d=ImageDraw.Draw(canvas)
d.line([(int(px*S),int(py*S)) for px,py in [(.17,.60),(.19,.34),(.30,.17),(.53,.10)]],fill=(255,240,169,245),width=17,joint='curve')
d.line([(int(px*S),int(py*S)) for px,py in [(.60,.13),(.78,.23),(.83,.46)]],fill=(255,213,105,195),width=9,joint='curve')
d.line([(int(px*S),int(py*S)) for px,py in [(.29,.86),(.40,.91),(.67,.875)]],fill=(255,180,46,160),width=12,joint='curve')
crystal=canvas.resize((N,N),Image.Resampling.LANCZOS)
# Bright glass fragments in flight, angular silhouette and a dark edge.
canvas=Image.new('RGBA',(S,S))
poly([(.08,.50),(.37,.12),(.91,.33),(.76,.80),(.44,.90)],(91,32,6,240))
poly([(.12,.49),(.39,.17),(.86,.35),(.72,.75),(.44,.85)],(250,150,22,240))
poly([(.39,.17),(.86,.35),(.48,.55),(.12,.49)],(255,226,120,242))
poly([(.48,.55),(.86,.35),(.72,.75),(.44,.85)],(160,65,6,215))
shard=canvas.resize((N,N),Image.Resampling.LANCZOS)
# Soft localized warm light at a resin impact.
glow=combine((honey,g(r,.57)*.30),(gold,g(r,.31)*.60),(cream,g(r,.14)*.92))
atlas=Image.new('RGBA',(N*3,N*2))
for i,im in enumerate([drop,smear,ring,crystal,shard,glow]):atlas.paste(im,((i%3)*N,(i//3)*N))
root=Path(__file__).resolve().parents[3]
out=root/'assets/adventure/plants/sapfling/promotion_fx.png'
atlas.save(out,optimize=True)
print(out.stat().st_size)
