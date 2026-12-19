"""Procedural sound design for furnace. No third party recordings; periodic FFT beds, bounded transients."""
from pathlib import Path
import numpy as np
import subprocess
import wave
import tempfile
R=32000
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/"assets/adventure/wonderland/battle/john_furnace/audio"
OUT.mkdir(exist_ok=True)
rng=np.random.default_rng(592017)
def grid(s):
    return np.arange(round(R*s))/R
def noise(t,lo,hi):
    n=len(t); f=np.fft.rfftfreq(n,1/R)
    z=np.fft.rfft(rng.normal(size=n))
    z*=((1-np.exp(-(f/max(lo,1))**4))*np.exp(-(f/hi)**4))
    y=np.fft.irfft(z,n)
    return y/max(y.std(),1e-9)
def oscill(t,hz,amp=1,phase=0):
    # Quantize fixed tones to integer periods for seamless loop.
    hz=round(hz*len(t)/R)*R/len(t)
    return amp*np.sin(2*np.pi*hz*t+phase)
def peak(y,db):
    # Soft transient control; reserve sum headroom before stream gain.
    y=np.tanh(y*1.03)
    return y/(np.max(np.abs(y))+1e-9)*10**(db/20)
def save(name,y,db,quality):
    y=peak(y,db)
    if y.ndim==1: y=y[:,None]
    with tempfile.TemporaryDirectory(dir=OUT.parent) as tmp:
        f=Path(tmp)/"audio.wav"
        with wave.open(str(f),"wb") as w:
            w.setparams((y.shape[1],2,R,len(y),"NONE","not compressed"))
            w.writeframes((y*32767).astype("<i2").tobytes())
        dest=OUT/(name+".ogg")
        subprocess.run(["ffmpeg","-y","-v","error","-i",str(f),"-c:a","libvorbis","-q:a",str(quality),str(dest)],check=True)
    rms=20*np.log10(np.sqrt(np.mean(y*y)))
    print(name,len(y)/R,"seconds",dest.stat().st_size,"bytes RMS",round(rms,2),"peak",db)
# Continuous deep mechanical chamber: asymmetric stereo with center fundamentals and air that survives phone speakers.
t=grid(16)
breath=.78+.14*oscill(t,.1875)+.08*oscill(t,.4375,phase=1.8)
engine=(.28*noise(t,38,110)+.16*noise(t,100,260)+.12*noise(t,320,1200))
engine+=.095*oscill(t,62)+.085*oscill(t,124,phase=.7)+.055*oscill(t,186)+.045*oscill(t,248,phase=1.1)
pressure=.7+.18*oscill(t,.3125,phase=2)+.12*oscill(t,.6875)
air=(.13*noise(t,220,900)+.095*noise(t,750,3600))*pressure
left=engine*breath+air+.065*noise(t,330,2600)
right=engine*breath+np.roll(air,1031)+.065*noise(t,330,2600)
save("chamber",np.column_stack([left,right]),-8.0,3)
# Non-rhythmic superheated wind, director drives its gain in real time.
t=grid(8)
mid=.21*noise(t,100,380)+.22*noise(t,350,1100)+.16*noise(t,1100,5500)
texture=.8+.12*oscill(t,.375)+.08*oscill(t,.625,phase=.8)
left=mid*texture+.12*noise(t,280,2900)
right=np.roll(mid,791)*texture+.12*noise(t,280,2900)
save("shear",np.column_stack([left,right]),-9.0,3)
# Impact: compressed air crack, heavy body, a bright steel cavity ringing and long decaying pressure.
t=grid(2.8)
rise=1-np.exp(-t*260)
body=rise*np.exp(-t*2.3)
snap=rise*np.exp(-t*24)
tail=rise*np.exp(-t*1.8)
sweep=2*np.pi*(96*t-12*t*t)
x=body*(.42*np.sin(sweep)+.22*np.sin(2*sweep+.6)+.18*noise(t,85,330))
x+=snap*(.45*noise(t,650,5500)+.13*noise(t,1800,9000))
x+=tail*(.22*noise(t,300,1300)+.08*np.sin(2*np.pi*279*t)+.04*np.sin(2*np.pi*613*t))
x+=.13*rise*np.exp(-t*1.3)*noise(t,1250,3800)
wide=.09*tail*noise(t,350,3600)
end=np.clip((2.8-t)/.14,0,1)
save("backfire",np.column_stack([x+wide,x+np.roll(wide,265)])*end[:,None],-2.4,4)
# Local contact: bright steel thump and resonant tail.
t=grid(.82); e=(1-np.exp(-t*480))*np.exp(-t*9)
x=e*(.34*noise(t,110,920)+.24*noise(t,850,4900)+.24*np.sin(2*np.pi*131*t))
x+=(1-np.exp(-t*250))*np.exp(-t*6)*(.14*np.sin(2*np.pi*376*t)+.11*np.sin(2*np.pi*581*t)+.06*np.sin(2*np.pi*1093*t))
save("steel",x*np.clip((.82-t)/.07,0,1),-6,3)
# Ice touching hot metal: separate audible hiss with a short pressure release.
t=grid(1.75); e=(1-np.exp(-t*30))*np.exp(-t*2.5)
x=e*(.30*noise(t,300,1200)+.36*noise(t,1200,6300)+.085*noise(t,85,320))
save("steam",x*np.clip((1.75-t)/.15,0,1),-7,3)
# Wheel scrape: narrow, short, irregular metallic crackle.
t=grid(.45); e=(1-np.exp(-t*130))*np.exp(-t*12)
x=e*(.20*noise(t,230,850)+.30*noise(t,900,6200)+.14*np.sin(2*np.pi*447*t))
save("scrape",x*np.clip((.45-t)/.06,0,1),-9,2)
