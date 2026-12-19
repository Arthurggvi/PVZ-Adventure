"""V7: licensed real electrical and cinema audio. No metal-pipe-dominant design.
Sources are CC0 high quality public previews, with source URLs recorded below.
The stereo master has a single dominant explosion and a restrained acoustic tail.
"""
from pathlib import Path
import json, subprocess
import numpy as np
from audio_lib import RATE, ROOT, band, fade
SOURCES={
 "voltage_flash":("jensfelger",367451,"high-voltage 1.2MV field recording"),
 "voltage_arc":("jensfelger",367455,"high-voltage Jacob's ladder field recording"),
 "furnace_recording":("jose9",746179,"industrial electric arc furnace recording"),
 "trailer_hit":("Wakerone",513110,"cinematic trailer impact, designed"),
 "deep_rumble":("swiftoid",184313,"cinematic bass texture, designed")
}
def stereo(name):
    path=ROOT/"sources"/(name+".mp3")
    data=subprocess.check_output(["ffmpeg","-v","error","-i",str(path),"-ar",str(RATE),"-ac","2","-f","f32le","-"])
    y=np.frombuffer(data,dtype="<f4").astype(np.float64).reshape(-1,2)
    y-=np.mean(y,axis=0)
    return y
BANK={name:stereo(name) for name in SOURCES}
def filt(y,lo,hi):
    return np.stack([band(y[:,i],lo,hi) for i in range(2)],axis=1)
def segment(name,duration,offset=0,speed=1,lo=40,hi=7500):
    src=BANK[name]
    pos=np.arange(int(RATE*duration))*speed+int(offset*RATE)
    y=np.stack([np.interp(pos,np.arange(len(src)),src[:,i],left=0,right=0) for i in range(2)],axis=1)
    return filt(y,lo,hi)
def peak_offset(name,pre=.025):
    src=BANK[name]
    k=np.argmax(np.max(np.abs(src),axis=1))
    return max(0,k/RATE-pre)
def gain_peak(y,target):
    return y*(target/max(.001,np.max(np.abs(y))))
def gain_rms(y,target):
    return y*(target/max(.001,np.sqrt(np.mean(y*y))))
def env(y,points):
    x=np.linspace(0,1,len(y))
    return y*np.interp(x,[v[0] for v in points],[v[1] for v in points])[:,None]
def render(final):
    out=np.zeros((int(11.6*RATE),2))
    events=[]
    def add(at,y,tag,pan=0):
        n=round(at*RATE);end=min(len(out),n+len(y))
        if end<=n:return
        y=y[:end-n].copy()
        y[:,0]*=np.sqrt(1-pan);y[:,1]*=np.sqrt(1+pan)
        out[n:end]+=y
        events.append({"at":at,"name":tag,"duration":(end-n)/RATE})
    # The sound of active current (not repeated metal impacts).
    a=segment("furnace_recording",6.48,8.3,1,70,4500)
    a=gain_rms(a,.034)
    a=env(a,[(0,.05),(.14,.68),(.38,.82),(.44,.06),(.48,.85),(.84,1.2),(1,0)])
    add(0,a,"industrial current pressure")
    low=segment("deep_rumble",6.47,3.2,1,32,500)
    low=gain_rms(low,.09 if final else .065)
    add(0,env(low,[(0,0),(.15,.16),(.44,.26),(.48,.40),(.80,.81),(.96,1),(1,0)]),"pressure rise")
    # Real arc texture gets louder after contactor restrike.
    arc=segment("voltage_arc",3.52,4.4,1,180,7600)
    arc=gain_rms(arc,.058 if final else .045)
    add(3.05,env(arc,[(0,.50),(.10,.80),(.34,.64),(.76,1.2),(.92,1.4),(1,0)]),"continuous arc restrike",.14)
    # One sharply localized recorded transient on initial re-strike and shoulder failure.
    flash=segment("voltage_flash",.52,peak_offset("voltage_flash"),1,110,7800)
    add(3.05,gain_peak(env(flash,[(0,.65),(.08,1),(.45,.35),(1,0)]),.25),"restrike snap",.22)
    add(4.65,gain_peak(env(flash,[(0,.52),(.09,1),(.45,.40),(1,0)]),.20),"spine arc rupture",-.15)
    # Main: recorded high-voltage flash provides the immediate crack.
    # Long cinematic hit provides the body; trim its brightest metallic ring.
    hit=segment("trailer_hit",4.65,0,.94,38,3900)
    hit=gain_peak(env(hit,[(0,1),(.28,.9),(.7,.48),(1,0)]),.86 if final else .77)
    add(6.65,hit,"cinematic blast body")
    crack=segment("voltage_flash",.72,peak_offset("voltage_flash",.010),.83,75,8600)
    add(6.65,gain_peak(env(crack,[(0,.75),(.08,1),(.6,.28),(1,0)]),.38),"real HV blast transient",.05)
    mass=segment("deep_rumble",4.55,8.4,.93,27,480)
    mass=gain_rms(mass,.11 if final else .082)
    add(6.65,env(mass,[(0,.9),(.05,1),(.30,.72),(.72,.36),(1,0)]),"arena low frequency decay")
    # The remaining live arc goes from widespread to broken and finally to zero.
    tail=segment("voltage_arc",3.48,9.2,.94,220,5400)
    tail=gain_rms(tail,.022)
    u=np.arange(len(tail))/RATE
    tail*=np.clip(.55+.55*np.sin(u*17+np.sin(u*7)),.08,1)[:,None]
    add(7.03,env(tail,[(0,.5),(.16,1),(.45,.46),(.85,.22),(1,0)]),"residual short circuits")
    # No repeated steel-tube sample. Landing is a low dull pressure impact.
    contact=segment("trailer_hit",.68,.08,.70,65,560)
    add(8.05,gain_peak(env(contact,[(0,.65),(.12,1),(.56,.22),(1,0)]),.16),"low shell contact",-.14)
    # Near-silence preceding the shock, continuous master tail.
    lo=int(6.40*RATE);hi=int(6.64*RATE)
    out[lo:hi]*=np.linspace(1,.035,hi-lo)[:,None]
    out[int(6.64*RATE):int(6.65*RATE)]*=.035
    out=np.tanh(out*1.10)
    out*=10**(-1.7/20)/max(.001,np.max(abs(out)))
    out[-int(.12*RATE):]*=np.linspace(1,0,int(.12*RATE))[:,None]
    name="joe_death_final" if final else "joe_death_continue"
    pcm=(out*32767).astype("<i2").tobytes()
    for ext,args in [("wav",["-c:a","pcm_s16le"]),("ogg",["-c:a","libvorbis","-q:a","6"])]:
        subprocess.run(["ffmpeg","-y","-v","error","-f","s16le","-ar",str(RATE),"-ac","2","-i","-",*args,str(ROOT/(name+"."+ext))],input=pcm,check=True)
    # Report spectral/level measurements only; not a substitute for human listening.
    def rms(a,b):
        x=out[int(a*RATE):int(b*RATE)]
        return round(20*np.log10(max(1e-9,np.sqrt(np.mean(x*x)))),2)
    report={"variant":name,"duration":11.6,"peak_dbfs":round(20*np.log10(np.max(abs(out))),2),
            "rms_dbfs":{"quiet":rms(6.5,6.64),"rise":rms(4.6,6.3),"blast":rms(6.65,7.25),"tail":rms(8.6,10.3)},"events":events}
    return report
if __name__=="__main__":
    records=[render(True),render(False)]
    provenance=[{"file":k+".mp3","author":v[0],"url":f"https://freesound.org/people/{v[0]}/sounds/{v[1]}/","license":"CC0","description":v[2],"download":"public HQ preview"} for k,v in SOURCES.items()]
    (ROOT/"sources_v7.json").write_text(json.dumps(provenance,indent=2),encoding="utf-8")
    (ROOT/"audio_v7_report.json").write_text(json.dumps(records,indent=2),encoding="utf-8")
    print(json.dumps(records,indent=2))
