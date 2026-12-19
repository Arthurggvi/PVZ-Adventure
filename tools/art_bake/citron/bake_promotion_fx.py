"""Bake reusable straight-alpha electric VFX textures. No gameplay RNG or per-particle textures."""
from pathlib import Path
import numpy as np
from PIL import Image
N=256
y,x=np.mgrid[0:N,0:N].astype(np.float32)
x=(x+0.5-N/2)/(N/2);y=(y+0.5-N/2)/(N/2)
r=np.hypot(x,y);a=np.arctan2(y,x)
def g(z,w): return np.exp(-np.square(z/np.maximum(w,1e-6)))
def clamp(v): return np.clip(v,0,1)
def feather(z,lo,hi):
 t=clamp((z-lo)/(hi-lo));return t*t*(3-2*t)
def glow(z,core,wide): return .78*g(z,core)+.22*g(z,wide)
def composite(*layers):
 rgb=np.zeros((N,N,3),np.float32);alpha=np.zeros((N,N),np.float32)
 for col,opacity in layers:
  opacity=clamp(opacity)
  rgb=np.array(col,np.float32)[None,None,:]*opacity[...,None]+rgb*(1-opacity[...,None])
  alpha=opacity+alpha*(1-opacity)
 rgb/=np.maximum(alpha[...,None],1e-6)
 return Image.fromarray(np.round(clamp(np.dstack([rgb,alpha]))*255).astype('uint8'),'RGBA')
white=(1,1,1); cyan=(.34,.84,1); blue=(.10,.36,1); purple=(.53,.28,1); amber=(1,.67,.22)
edge=1-feather(r,.81,.99)
glow_tex=composite((blue,g(r,.50)*.45*edge),(cyan,g(r,.24)*.65*edge),(white,g(r,.10)*.90))
# A distorted expanding electrical shell, white crests on a blue translucent shock front.
rr=.64+.035*np.sin(a*11+.4)+.018*np.sin(a*23+1.8)
d=r-rr
segment=.58+.42*np.power(.5+.5*np.sin(a*5+1.3),2)
ring=composite((blue,g(d,.115)*.40*edge),(cyan,g(d,.043)*.83*segment),(white,g(d,.011)*(.6+.4*np.sin(a*13)**2)),(purple,g(d+.14,.028)*.35*(.5+.5*np.sin(a*7))))
# Energy discharge with narrow diffraction cross and a dense core, without opaque square edges.
cross=(g(y,.025)*g(x,.69)+g(x,.021)*g(y,.65))*.7
diag=g((x+y)*.707,.032)*g((x-y)*.707,.44)+g((x-y)*.707,.033)*g((x+y)*.707,.44)
star=composite((blue,g(r,.54)*.5*edge),(cyan,(cross+diag*.35)*edge),(white,(g(r,.125)*.98+cross*.7)*edge))
# Tapered plasma wake: movement to the right; leading cap at x=.70.
t=clamp((x+.96)/1.76)
envelope=feather(t,0,.14)*(1-feather(t,.82,1))
width=.04+.33*t**1.75
ribbon=g(y,width)*envelope
fiber=np.maximum(g(y-.12*np.sin(x*6),width*.17),g(y+.10*np.sin(x*9+1.3),width*.14))*envelope
tail=composite((blue,ribbon*.36),(cyan,g(y,width*.5)*envelope*.72),(white,fiber*.80),(white,g(y,width*.16)*envelope*.78))
# Diamond shaped fast sparks, no square highlights.
spark=composite((blue,g(np.hypot(x*.75,y*2.8),.48)*.52),(cyan,g(np.hypot(x*.85,y*4.8),.34)*.8),(white,clamp(1-abs(x)*1.25-abs(y)*7)**2))
# Shattered corona: irregular branches radiate from the center; bright edges decay outward.
phase=a+3.2*r
veins=np.power(.5+.5*np.sin(phase*9+.5*np.sin(a*17)),16)
veins2=np.power(.5+.5*np.sin(a*17-5*r+.6*np.sin(a*7)),24)
blast=composite((purple,g(r-.44,.26)*.37*edge),(blue,(veins+veins2*.5)*g(r-.47,.33)*.74*edge),(cyan,veins*g(r-.40,.35)*.92*edge),(white,(g(r,.17)+veins2*g(r-.33,.27)*.62)*edge))
# Condensing charge shell with gaps, moving via sprite transforms.
d=r-(.61+.026*np.sin(a*8)+.018*np.sin(a*19))
gap=feather(.5+.5*np.sin(a*3+.7*np.sin(a*5)),.17,.44)
aura=composite((blue,g(d,.11)*.42),(cyan,g(d,.035)*.89*gap),(white,g(d,.008)*gap),(amber,g(d+.17,.027)*.53*(.5+.5*np.sin(a*4+1))))
# Warm plasma launch texture bridges the orange source art and the blue electric family.
muzzle=composite((blue,g(r,.5)*.40*edge),(amber,g(r,.28)*.80),(white,g(r,.15)*.94),(cyan,(cross*.65+diag*.2)*edge),(white,cross*.6*edge))
atlas=Image.new('RGBA',(N*4,N*2))
for i,img in enumerate([glow_tex,ring,star,tail,spark,blast,aura,muzzle]):atlas.paste(img,((i%4)*N,(i//4)*N))
root=Path(__file__).resolve().parents[3]
out=root/'assets/adventure/plants/citron/promotion_fx.png'
atlas.save(out,optimize=True)
print(out, out.stat().st_size)
