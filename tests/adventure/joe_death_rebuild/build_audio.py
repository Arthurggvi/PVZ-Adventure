"""Deterministic, procedural death sound design. 48k stereo signed PCM; no music."""
from pathlib import Path
import numpy as np

import math

R=48000
ROOT=Path(__file__).parent
rng=np.random.default_rng(20261128)

def noise(t, lo, hi):
    n=rng.standard_normal(len(t))
    f=np.fft.rfftfreq(len(n),1/R)
    low=1/np.sqrt(1+(f/hi)**4)
    high=np.ones_like(f) if lo<=0 else (f/np.maximum(lo,1))**2/np.sqrt(1+(f/np.maximum(lo,1))**4)
    return np.fft.irfft(np.fft.rfft(n)*low*high,n=len(n))

def sound(dur, typ, amp=1.):
    t=np.arange(int(R*dur))/R
    if typ=='metal':
        y=.65*np.sin(2*np.pi*(66*t+43*(1-np.exp(-t*14))/14))*np.exp(-t*8)
        y+=.25*noise(t,120,2400)*np.exp(-t*19)
        for f,a in [(179,.23),(379,.15),(709,.10),(1347,.06)]:
            y+=a*np.sin(2*np.pi*f*t)*np.exp(-t*(9+f/420))
        y*=np.minimum(t/.004,1)
    elif typ=='servo':
        freq=120+115*np.exp(-t*3.3)
        ph=np.cumsum(freq)*2*np.pi/R
        env=np.minimum(t/.045,1)*(1-t/dur)**1.7
        y=(.27*np.sin(ph)+.15*np.sin(ph*2.03)+.09*np.sin(ph*4.1)+.32*noise(t,190,1800))*env
    elif typ=='arc':
        y=(.72*noise(t,950,7400)+.28*noise(t,95,420))*np.exp(-t*22)
        y+=.16*np.sin(2*np.pi*(140*t-30*t*t))*np.exp(-t*13)
        y*=np.minimum(t/.003,1)
    elif typ=='thunder':
        y=.72*np.sin(2*np.pi*(42*t+26*(1-np.exp(-t*9))/9))*np.exp(-t*4.8)
        y+=.75*noise(t,35,190)*np.exp(-t*3.5)
        y+=.68*noise(t,600,7800)*np.exp(-t*26)
        y+=.31*noise(t,110,1600)*np.exp(-t*5)
        y*=np.minimum(t/.004,1)
    elif typ=='rise':
        x=t/dur
        env=np.sin(np.pi*np.clip(x,0,1)*.75)**2
        ph=2*np.pi*(31*t+39*t*t/dur)
        y=(.32*np.sin(ph)+.11*np.sin(ph*2.001)+.14*noise(t,35,210)+.10*noise(t,250,2200))*env
        y*=1-.32*np.sin(2*np.pi*(2.4*t+1.8*t*t/dur))
        y*=np.clip((dur-t)/.13,0,1)
    else: # wind / low pressure draw
        x=t/dur
        y=(noise(t,65,700)*.43+noise(t,800,3200)*.11+np.sin(2*np.pi*(49*t-12*t*t/dur))*.14)*np.sin(np.pi*x)**1.3
    return y*amp

def make(p2):
    duration=10.65 if p2 else 7.45
    out=np.zeros((int(R*duration),2),dtype=np.float64)
    def add(at,dur,typ,amp,pan=0):
        y=sound(dur,typ,amp)
        start=int(at*R);end=min(len(out),start+len(y));y=y[:end-start]
        gains=(math.sqrt((1-pan)*.5),math.sqrt((1+pan)*.5))
        out[start:end,0]+=y*gains[0];out[start:end,1]+=y*gains[1]
    add(.01,.62,'metal',.60,.18)
    add(.16,.76,'servo',.42,.15)
    if not p2:
        add(.77,.48,'servo',.32,.2)
        add(1.04,.20,'arc',.28,.2)
        add(2.63,.28,'arc',.60,.18)
        add(2.67,.57,'servo',.45,.2)
        add(3.48,.92,'metal',.67,.25)
        add(4.15,2.65,'wind',.52,.1)
    else:
        add(1.38,.63,'servo',.35,.2)
        add(1.66,3.36,'rise',.85,.05)
        for at,pan,amp in [(2.1,-.35,.17),(2.55,.45,.20),(3.02,-.5,.25),(3.61,.55,.33),(4.1,.14,.48),(4.57,-.12,.60)]:
            add(at,.20,'arc',amp,pan)
        add(5.28,1.8,'thunder',1.28,.15)
        for i in range(5):
            add(5.40+i*.23,.71,'thunder',.48-.045*i,.48-i*.22)
        add(6.16,.82,'metal',.70,.25)
        add(7.40,2.7,'wind',.48,.03)
    # Soft saturation retains transients without clipping the game's SFX bus.
    out=np.tanh(out*.85)
    peak=max(.001,np.max(np.abs(out)))
    out*=.82/peak
    (ROOT/('phase2.pcm' if p2 else 'phase1.pcm')).write_bytes((out*32767).astype('<i2').tobytes())
if __name__=='__main__':
    make(False);make(True)
