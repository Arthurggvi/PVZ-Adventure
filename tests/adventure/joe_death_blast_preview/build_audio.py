"""Mix existing project explosion recordings with short pressure/metal layers.
The score is synchronized to score.gd; no new music, no external assets.
"""
from pathlib import Path
import subprocess
import numpy as np
R=Path(__file__).parent
P=R.parents[2]
RATE=48000
rng=np.random.default_rng(32849)
samples={
 "backfire":"assets/adventure/wonderland/battle/john_furnace/audio/backfire.ogg",
 "heavy":"assets/adventure/zombies/arbiter_x/audio/impact_explosion.ogg",
 "crash":"assets/adventure/zombies/arbiter_x/audio/crash.ogg",
 "glass":"assets/audio/SFX/item/vase_breaking.ogg",
 "thunder":"assets/audio/sounds/thunder.ogg",
 "boss":"assets/audio/SFX/zombie/bossexplosion.ogg"
}
def decode(key):
    data=subprocess.check_output(["ffmpeg","-v","error","-i",str(P/samples[key]),"-f","f32le","-ac","1","-ar",str(RATE),"-"])
    y=np.frombuffer(data,dtype='<f4').astype(np.float64)
    if not len(y):return y
    threshold=max(abs(y))*.045
    first=np.flatnonzero(abs(y)>threshold)
    if len(first):y=y[max(0,first[0]-int(.008*RATE)):]
    return y/max(.001,np.max(abs(y)))
S={k:decode(k) for k in samples}
def shaped_noise(t,low,high):
    n=rng.standard_normal(len(t)); f=np.fft.rfftfreq(len(n),1/RATE)
    lp=1/np.sqrt(1+(f/high)**6)
    hp=np.ones_like(f) if low<=0 else (f/low)**2/np.sqrt(1+(f/low)**4)
    q=np.fft.irfft(np.fft.rfft(n)*lp*hp,n=len(n))
    return q/max(.01,np.max(abs(q)))
def hiss(dur):
    t=np.arange(int(RATE*dur))/RATE
    e=np.minimum(t/.023,1)*np.exp(-t*(4.5/dur))*(1+.17*np.sin(t*45.))
    return (.64*shaped_noise(t,650,8200)+.30*shaped_noise(t,150,1000))*e
def low_hit(dur,freq=43.):
    t=np.arange(int(RATE*dur))/RATE
    phase=2*np.pi*(freq*t+35*(1-np.exp(-t*10))/10)
    return (.70*np.sin(phase)+.55*shaped_noise(t,22,180))*np.exp(-t*5.9)*np.minimum(t/.004,1)
def pressure(dur):
    t=np.arange(int(RATE*dur))/RATE; x=t/dur
    y=.25*shaped_noise(t,90,450)+.17*shaped_noise(t,650,4200)
    y+=.12*np.sin(2*np.pi*(58*t+32*t*t/dur))
    return y*np.sin(np.pi*x)**.65*(.35+.65*x)*np.clip((dur-t)/.09,0,1)
def make(p2):
    dur=7.10 if p2 else 5.45
    out=np.zeros((int(RATE*dur),2),dtype=np.float64)
    def add(at,y,gain,pan=0,cut=None,decay=None):
        y=np.array(y,copy=True)
        if cut is not None:y=y[:int(RATE*cut)]
        if decay is not None:y*=np.exp(-np.arange(len(y))/RATE*decay)
        ramp=min(int(.012*RATE),len(y)//2)
        if ramp:y[-ramp:]*=np.linspace(1,0,ramp)
        start=int(at*RATE);end=min(len(out),start+len(y))
        if end<=start:return
        y=y[:end-start]*gain
        out[start:end,0]+=y*np.sqrt((1-pan)*.5)
        out[start:end,1]+=y*np.sqrt((1+pan)*.5)
    def small(at,g,pan=.24):
        add(at,S["backfire"],g*.48,pan,.33,4.)
        add(at,S["glass"],g*.25,pan,.30,3.)
        add(at+.025,hiss(.49),g*.26,pan)
        add(at,low_hit(.39,67.),g*.32,pan)
    small(.08,.56)
    add(.28,pressure(.95),.42,.20)
    if p2:
        for at,g,pan in [(.72,.65,.14),(1.36,.55,.35),(2.02,.80,.43),(2.63,.68,.38)]:small(at,g,pan)
        add(2.89,pressure(.61),.75,.1)
        main=3.78
    else:
        small(1.48,.82,.39);small(2.13,.58,.11)
        add(2.20,pressure(.43),.65,.10)
        main=2.86
    # Transients are aligned to the same first frame as the physical break.
    add(main,S["heavy"],1.0 if p2 else .83,.10,1.70,1.35)
    add(main,S["boss"],.32 if p2 else .23,.07,1.3,2.0)
    add(main,S["backfire"],.41 if p2 else .30,.18,.85,2.4)
    add(main,low_hit(1.50 if p2 else .95,35. if p2 else 49.),.92 if p2 else .64,.05)
    add(main+.06,S["glass"],.34,.30,.52,1.1)
    add(main+.15,S["crash"],.29 if p2 else .21,-.06,1.8,1.4)
    if p2:
        add(3.93,S["heavy"],.48,-.25,1.0,2.7)
        add(4.13,S["backfire"],.48,-.37,.64,3.0)
        add(3.99,S["thunder"],.27,-.13,1.5,1.7)
    for i in range(7 if p2 else 4):
        add(main+.23+i*.135,S["glass"],(.10-.008*i),(-.6+.17*i),.17,5.)
    add(main+.45,hiss(1.8 if p2 else 1.3),.17,-.30)
    out=np.tanh(out*.95)
    out*=.88/max(.001,np.max(abs(out)))
    (R/("phase2.pcm" if p2 else "phase1.pcm")).write_bytes((out*32767).astype("<i2").tobytes())
if __name__=="__main__":
    make(False);make(True)
