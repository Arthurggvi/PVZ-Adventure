"""Offline steel-detail remaster, retaining the exact approved UV layout."""
from pathlib import Path
import argparse
from PIL import Image,ImageDraw
import numpy as np, cv2
S=2
def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def gauss(x,s):return np.exp(-.5*(x/s)**2)
def main(source:Path,out:Path):
    out.mkdir(parents=True,exist_ok=True)
    src=np.array(Image.open(source).convert("RGBA"),np.float32)/255.
    h,w=src.shape[:2];dims=(w*S,h*S)
    alpha=cv2.resize(src[:,:,3],dims,interpolation=cv2.INTER_LINEAR)
    prem=cv2.resize(src[:,:,:3]*src[:,:,3,None],dims,interpolation=cv2.INTER_LANCZOS4)
    base=np.clip(prem/np.maximum(alpha[:,:,None],.02),0,1)
    lum=base@np.array([.2126,.7152,.0722],np.float32)
    blur=cv2.GaussianBlur(lum,(0,0),1.25)
    detail=np.clip((lum-blur)*.85,-.075,.075)*smooth(.5,.99,alpha)
    rgb=base+detail[:,:,None]
    rng=np.random.default_rng(81127)
    expected=np.array([304,406,510,614,717,821,924,1028,1131,1234],np.float32)
    tint=np.array([1.,.67,.39],np.float32)
    # Only evaluate on the actual bridge footprint; no per-fastener full image work.
    for row,top in enumerate([218.,344.,471.,599.]):
        bottom=top+64.
        y0=int(top-9)*S;y1=int(bottom+10)*S
        x0=280*S;x1=1260*S
        y,x=np.mgrid[y0:y1,x0:x1].astype(np.float32)/S
        tile=rgb[y0:y1,x0:x1];al=alpha[y0:y1,x0:x1];ll=lum[y0:y1,x0:x1]
        # Locate the metal fasteners from the actual original color field,
        # bounded within three texels of each measured art anchor.
        chroma=(src[int(top+15):int(bottom-10),:,0]-src[int(top+15):int(bottom-10),:,2]).mean(0)
        chroma=cv2.GaussianBlur(chroma[None,:],(9,1),1.5).ravel()
        xs=[]
        for ex in expected:
            lo=int(ex)-3;hi=int(ex)+4
            xs.append(float(lo+np.argmin(chroma[lo:hi])))
        print("DECK_ANCHORS",row,xs,flush=True)
        rail=smooth(top-5,top-2,y)*(1-smooth(bottom+2,bottom+5,y))
        for j in range(len(xs)-1):
            l,r=xs[j],xs[j+1]
            sx=(x>l+5)&(x<r-5)&(y>top+6)&(y<bottom-5)
            dist1=np.abs((x-l)*(bottom-top)-(y-top)*(r-l))/np.hypot(r-l,bottom-top)
            dist2=np.abs((r-x)*(bottom-top)-(y-top)*(r-l))/np.hypot(r-l,bottom-top)
            mask=sx*smooth(4.0,7.2,dist1)*smooth(4.0,7.2,dist2)*smooth(.91,.995,al)
            mask*=smooth(.055,.18,ll)
            pitch=5.1+float(rng.uniform(-.13,.13))
            z1=(x*.93+(y-top)*1.48+j*.13)/pitch
            z2=(x*.93-(y-top)*1.48+row*.19)/pitch
            d1=np.abs((z1+.5)%1-.5)*pitch
            d2=np.abs((z2+.5)%1-.5)*pitch
            dark=np.maximum(gauss(d1,.45),gauss(d2,.45))
            shine=np.maximum(gauss(np.abs(((z1-.13+.5)%1-.5)*pitch),.26),gauss(np.abs(((z2-.13+.5)%1-.5)*pitch),.26))
            tile*=1-(dark*(.18+.10*smooth(.13,.45,ll))*mask)[:,:,None]
            tile+=(shine*mask*(.028+.065*smooth(.10,.52,ll)))[:,:,None]*tint
        coverage=smooth(xs[0]-2,xs[0]+5,x)*(1-smooth(xs[-1]-5,xs[-1]+2,x))*smooth(.93,.997,al)
        for yy in [top+4.,bottom-2.]:
            rim=gauss(y-yy,.32)*coverage
            shadow=gauss(y-yy-1.05,.54)*coverage
            tile+=rim[:,:,None]*np.array([.063,.047,.035],np.float32)
            tile*=1-shadow[:,:,None]*.12
        for j,c in enumerate(xs):
            bar=rail*smooth(.92,.99,al)
            tile+=(gauss(x-(c-3.7),.37)*bar)[:,:,None]*np.array([.052,.04,.032],np.float32)
            tile*=1-(gauss(x-(c+3.7),.5)*bar*.12)[:,:,None]
            # Paint only the actual bracket footprint, not the empty bridge.
            for cy in [top,bottom]:
                for ox in [-5.4,5.4]:
                    for oy in [-3.8,3.8]:
                        rr=np.hypot(x-(c+ox),y-(cy+oy))
                        weight=smooth(.97,1.,al)
                        core=1-smooth(.65,1.15,rr)
                        ring=gauss(rr-1.27,.29)
                        angle=(cy+oy-y)/np.maximum(rr,.1)
                        tile*=1-(core*weight*.27)[:,:,None]
                        tile+=((ring*(.028+.038*np.maximum(angle,0))*weight)[:,:,None]*np.array([1.,.81,.65],np.float32))
    noise=rng.normal(0,1,(h*S,w*S)).astype(np.float32)
    metal=(1-smooth(.24,.48,np.clip(base[:,:,0]-base[:,:,2],0,1)))*smooth(.12,.35,lum)*smooth(.96,1.,alpha)
    rgb+=np.clip(noise,-2.,2.)[:,:,None]*metal[:,:,None]*.006
    result=np.concatenate([np.clip(rgb,0,1),alpha[:,:,None]],axis=2)
    result=(result*255+.5).astype(np.uint8)
    result[result[:,:,3]==0,:3]=0
    im=Image.fromarray(result,"RGBA")
    # High quality source encoding, avoid oversized random noise in lossless output.
    # Keep the alpha exact; WebP's RGB quality 97 preserves the new material edges.
    im.save(out/"platform.webp",quality=97,method=6,alpha_quality=100,exact=True)
    print("PLATFORM_BAKED",im.size,(out/"platform.webp").stat().st_size,flush=True)
    old=Image.open(source).convert("RGBA").crop((380,214,900,300)).resize((1040,172),Image.Resampling.LANCZOS)
    new=Image.open(out/"platform.webp").convert("RGBA").crop((760,428,1800,600))
    sheet=Image.new("RGB",(1060,396),(23,22,26));d=ImageDraw.Draw(sheet)
    d.text((10,5),"Original, same UV and scale",fill="white")
    sheet.paste(old,(10,20),old)
    d.text((10,204),"Remastered native 2x",fill="white")
    sheet.paste(new,(10,220),new)
    sheet.save(out/"deck_comparison.png")
if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",type=Path,required=True,help="Approved original 1536x768 platform, not already remastered")
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    assert Image.open(args.source).size==(1536,768)
    main(args.source,args.output)
