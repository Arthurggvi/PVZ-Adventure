"""Re-bake the approved finite observer Schwarzschild lens lookup, not enlarged pixels.
Model recovered from Furnace_III_base.txt (original 2026-11-27 source).
Only offline authoring; no SciPy/numba dependency, no runtime geodesic work.
"""
from pathlib import Path
import numpy as np
from PIL import Image
import math, argparse

def geometry(w,h,db=.007,dp=.003):
    obs=39.;incl=math.radians(76);roll=math.radians(27)
    impact=np.arange(0,41+db,db,dtype=np.float32)
    u=np.full_like(impact,1/obs)
    v=np.sqrt(np.maximum(0,1/np.maximum(impact,.045)**2-u*u+2*u**3))
    live=np.ones(len(u),bool)
    n=int(3.7*np.pi/dp)+1
    tab=np.full((n,len(u)),-1,np.float32);tab[0]=u
    for k in range(1,n):
        a=3*u*u-u;un=u+dp*v+.5*dp*dp*a;vn=v+.5*dp*(a+3*un*un-un)
        live&=(un>=0)&(un<.4999)
        u=np.where(live,un,0);v=np.where(live,vn,0)
        tab[k]=np.where(live,u,-1)
    yy,xx=np.mgrid[0:h,0:w].astype(np.float32)
    x=xx+.5-w*.58;y=h*.43-yy-.5
    X=x*np.cos(roll)+y*np.sin(roll);Y=-x*np.sin(roll)+y*np.cos(roll)
    nrm=np.hypot(X,Y);ex=X/np.maximum(nrm,1e-5);ey=Y/np.maximum(nrm,1e-5)
    b=obs/np.sqrt(1-2/obs)*nrm/np.hypot(850*w/1280,nrm)
    si=np.sin(incl);co=np.cos(incl);phi=np.arctan2(co,-si*ey)
    def smooth(a,c,z):
        t=np.clip((z-a)/(c-a),0,1);return t*t*(3-2*t)
    for j in range(2):
        p=phi+j*np.pi;ib=np.minimum(b/db,tab.shape[1]-2);ip=np.minimum(p/dp,tab.shape[0]-2)
        i=ib.astype(np.int32);k=ip.astype(np.int32);f=ib-i;g=ip-k
        a=tab[k,i];c=tab[k,i+1];d=tab[k+1,i];e=tab[k+1,i+1]
        u=(a*(1-f)+c*f)*(1-g)+(d*(1-f)+e*f)*g
        valid=(a>0)&(c>0)&(d>0)&(e>0)&(p/dp<tab.shape[0]-1)
        r=np.where(valid,1/np.maximum(u,.0001),1000).astype(np.float32)
        az=np.arctan2(co*np.sin(p)*ey-si*np.cos(p),np.sin(p)*ex).astype(np.float32)
        env=smooth(5.5,6.9,r)*(1-smooth(29,42,r));valid &= env>.0002
        rr=np.maximum(r,6.05);vel=1/np.sqrt(rr-2)
        dop=np.sqrt(1-2/rr)*np.sqrt(1-vel*vel)/(1+vel*si*np.cos(az))
        energy=np.where(valid,(8.5/rr)**1.65*env*dop**2.7*(.94**j),0)
        q=np.clip(np.log(np.maximum(r,5.2)/5.2)/np.log(42/5.2),0,1)
        yield q,az,energy

def encode(q,az,energy):
    q=np.rint(np.clip(q,0,1)*4095).astype(np.uint16)
    a=np.rint(np.clip((az+np.pi)/(2*np.pi),0,1)*4095).astype(np.uint16)
    e=np.rint(np.sqrt(np.clip(energy/3.3,0,1))*255).astype(np.uint8)
    out=np.stack([q>>4,a>>4,((q&15)<<4)|(a&15),e],axis=-1).astype(np.uint8)
    out[e==0]=0
    return out

def decode(im):
    a=im.astype(np.int32)
    return (16*a[:,:,0]+(a[:,:,2]>>4))/4095, (16*a[:,:,1]+(a[:,:,2]&15))/4095*2*np.pi-np.pi, (a[:,:,3]/255)**2*3.3

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    for j,data in enumerate(geometry(1536,768,db=.0035,dp=.0015)):
        im=Image.fromarray(encode(*data),"RGBA")
        if j==0: im.save(args.output/"lens_0.png",optimize=True)
        else:
            x0,y0,x1,y1=im.getbbox()
            x0=max(0,(x0-4)//4*4);y0=max(0,(y0-4)//4*4)
            x1=min(1536,(x1+7)//4*4);y1=min(768,(y1+7)//4*4)
            im.crop((x0,y0,x1,y1)).save(args.output/"lens_1.png",optimize=True)
            print("lens1_region",x0/1536,y0/768,(x1-x0)/1536,(y1-y0)/768)
