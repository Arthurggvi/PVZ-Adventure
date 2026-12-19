"""Deterministic original city ambience. No external recordings or music.
The station/retail announcements use the locally installed system speech
voices and are deliberately distant, band-limited PA sound, not dialogue.
Requires numpy, ffmpeg and Windows System.Speech to regenerate.
"""
from pathlib import Path
import numpy as np
import subprocess,tempfile,wave
ROOT=Path(__file__).resolve().parents[4]
OUT=ROOT/"assets/adventure/midnight_city/cinema"
RATE=24000
rng=np.random.default_rng(6197)
def time(n):return np.arange(int(n*RATE),dtype=np.float64)/RATE
def periodic_noise(n,low,high):
    f=np.fft.rfftfreq(n,1/RATE)
    raw=np.fft.rfft(rng.normal(size=n))
    # Smooth rolloffs produce periodic, seam-free filtered noise.
    band=(1-np.exp(-(f/max(low,1))**2))*np.exp(-(f/max(high,1))**2)
    x=np.fft.irfft(raw*band,n)
    return x/max(np.std(x),1e-8)
def save(name,y):
    y=np.asarray(y,np.float64)
    y=y/max(1.,np.max(abs(y))/.91)
    pcm=(np.clip(y,-.99,.99)*32767).astype("<i2")
    with tempfile.TemporaryDirectory() as d:
        p=Path(d)/"temp.wav"
        with wave.open(str(p),"wb") as f:
            f.setnchannels(1);f.setsampwidth(2);f.setframerate(RATE);f.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-y","-i",str(p),"-c:a","libvorbis","-q:a","4",str(OUT/(name+".ogg"))],check=True)
def road():
    t=time(16);n=len(t)
    wind=periodic_noise(n,58,3300)*.16
    asphalt=periodic_noise(n,120,1400)*.11
    engine=(np.sin(2*np.pi*48*t)+.4*np.sin(2*np.pi*96*t)+.16*np.sin(2*np.pi*144*t))*.052
    rumble=periodic_noise(n,19,150)*.09
    swell=.82+.10*np.sin(2*np.pi*t/4)+.04*np.cos(2*np.pi*t/1.6)
    save("city_road_air",(wind+asphalt)*swell+engine+rumble)
def traffic():
    t=time(8);n=len(t)
    amp=.75+.14*np.sin(2*np.pi*t/.8)+.07*np.sin(2*np.pi*t/.5)
    combustion=(np.sin(2*np.pi*72*t)*.105+np.sin(2*np.pi*144*t)*.050+np.sin(2*np.pi*216*t)*.023)*amp
    drive=periodic_noise(n,80,1900)*.095
    save("city_vehicle_pass",combustion+drive)
def rail():
    t=time(12);n=len(t)
    mechanical=periodic_noise(n,35,210)*.12+periodic_noise(n,160,1800)*.055
    track=(.6+.4*np.cos(2*np.pi*t*4))**4*periodic_noise(n,180,860)*.062
    hum=np.sin(2*np.pi*60*t)*.044+np.sin(2*np.pi*120*t)*.029
    save("city_rail_rumble",mechanical+track+hum)
def speech(voice,line,dest):
    ps=r"""
Add-Type -AssemblyName System.Speech
$s=New-Object System.Speech.Synthesis.SpeechSynthesizer
$s.SelectVoice($env:PVZ_CITY_VOICE)
$s.Rate=0
$s.Volume=90
$s.SetOutputToWaveFile($env:PVZ_CITY_WAV)
$s.Speak($env:PVZ_CITY_LINE)
$s.Dispose()
"""
    import os
    env=os.environ.copy();env.update(PVZ_CITY_VOICE=voice,PVZ_CITY_WAV=str(dest),PVZ_CITY_LINE=line)
    subprocess.run(["powershell.exe","-NoProfile","-NonInteractive","-Command",ps],env=env,check=True,stdout=subprocess.DEVNULL)
    data=subprocess.check_output(["ffmpeg","-v","error","-i",str(dest),"-ar",str(RATE),"-ac","1","-f","f32le","-"])
    return np.frombuffer(data,dtype="<f4").astype(np.float64)
def retail():
    t=time(24);n=len(t)
    # Remote club rhythm is a texture of the city, not a second foreground BGM.
    pulse=np.exp(-np.mod(t,.48)*10.0)
    pulse2=np.exp(-np.mod(t+.24,.48)*16.0)
    beat=np.sin(2*np.pi*58*t)*pulse*.09+periodic_noise(n,310,2300)*pulse2*.024
    murmur=periodic_noise(n,160,1050)*(.032+.014*np.sin(2*np.pi*t/3))
    y=beat+murmur
    lines=[
      ("Microsoft Zira Desktop","Velvet. Feel something. The midnight collection is available now.",1.1),
      ("Microsoft Huihui Desktop","午夜特惠。全场折扣，欢迎光临。",8.0),
      ("Microsoft Zira Desktop","The last train departs at two forty. The city never stops.",15.4),
    ]
    with tempfile.TemporaryDirectory() as d:
        for i,(voice,line,start) in enumerate(lines):
            x=speech(voice,line,Path(d)/f"pa{i}.wav")
            # Band-limited PA coloration and short reflected tails.
            f=np.fft.rfftfreq(len(x),1/RATE)
            band=(1-np.exp(-(f/300)**2))*np.exp(-(f/2050)**2)
            x=np.fft.irfft(np.fft.rfft(x)*band,len(x))
            x=np.tanh(x*1.75)*.24
            for delay,g in [(0,1),(.17,.25),(.37,.13),(.62,.055)]:
                pos=int((start+delay)*RATE);end=min(n,pos+len(x))
                if end>pos:y[pos:end]+=x[:end-pos]*g
    save("city_commercial_pa",y)
def district_pa():
    specs=[
        ("city_shop_pa",20.,[
           ("Microsoft Zira Desktop","Welcome to the midnight collection. Zero percent financing. Tonight only.",1.7),
           ("Microsoft Huihui Desktop","欢迎光临，午夜特惠，二十四小时营业。",10.2)],(330,1450),False),
        ("city_station_pa",26.,[
           ("Microsoft Zira Desktop","The next train is arriving. Please stand clear of the platform edge.",2.1),
           ("Microsoft Huihui Desktop","末班列车即将发车，请注意站台安全。",15.2)],(410,2100),True),
    ]
    for name,duration,lines,band,station in specs:
        t=time(duration);n=len(t)
        y=periodic_noise(n,180,1150)*(.032 if station else .045)
        if station:
            y+=np.sin(2*np.pi*63*t)*.022
        else:
            # Distant, independent shopping-space rhythm.
            y+=np.sin(2*np.pi*72*t)*np.exp(-np.mod(t,.625)*12)*.050
        with tempfile.TemporaryDirectory() as directory:
            for i,(voice,line,start) in enumerate(lines):
                x=speech(voice,line,Path(directory)/f"pa{i}.wav")
                f=np.fft.rfftfreq(len(x),1/RATE)
                x=np.fft.irfft(np.fft.rfft(x)*(1-np.exp(-(f/band[0])**2))*np.exp(-(f/band[1])**2),len(x))
                x=np.tanh(x*1.35)*.28
                for delay,g in ((0,1),(.14,.24),(.32,.12),(.59,.05)):
                    a=int((start+delay)*RATE);b=min(n,a+len(x))
                    if b>a:y[a:b]+=x[:b-a]*g
        save(name,y)
if __name__=="__main__":
    road();traffic();rail();retail();district_pa()
    print("CITY_SOUNDS_COMPLETE")
