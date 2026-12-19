"""D3 score: two distinct rises, releases and a continuous electrical soundscape.
Source recordings: previously documented CC0 assets in the V7 sound bank.
The native emergency alarm stays in the live scene and is not duplicated here.
"""
from pathlib import Path
import numpy as np, subprocess, json
D=Path(__file__).parent
V7=D.parents[1]/'joe_death_reconstruction/audio'
S=V7/'sources'
RATE=48000
bank={}
for name in ['voltage_flash','voltage_arc','furnace_recording','trailer_hit','deep_rumble']:
 raw=subprocess.check_output(['ffmpeg','-v','error','-i',str(S/(name+'.mp3')),'-ar',str(RATE),'-ac','2','-f','f32le','-'])
 y=np.frombuffer(raw,dtype='<f4').astype(np.float64).reshape(-1,2)
 y-=y.mean(axis=0);bank[name]=y

def band(y,lo,hi):
    f=np.fft.rfftfreq(len(y),1/RATE)
    g=1/np.sqrt(1+(f/hi)**8)
    g*=(f/max(1,lo))**2/np.sqrt(1+(f/max(1,lo))**4)
    return np.fft.irfft(np.fft.rfft(y,axis=0)*g[:,None],n=len(y),axis=0)

def segment(name,duration,offset=0,speed=1,lo=35,hi=7500):
    y=bank[name];pos=np.arange(max(1,round(duration*RATE)))*speed+round(offset*RATE)
    out=np.stack([np.interp(pos,np.arange(len(y)),y[:,i],left=0,right=0) for i in range(2)],axis=1)
    return band(out,lo,hi)

def rms_gain(y,level):return y*(level/max(.001,np.sqrt(np.mean(y*y))))
def peak_gain(y,level):return y*(level/max(.001,np.max(abs(y))))
def envelope(y,points):return y*np.interp(np.linspace(0,1,len(y)),[x for x,_ in points],[v for _,v in points])[:,None]
def peak_at(name,pre=.016):return max(0,np.argmax(np.max(abs(bank[name]),axis=1))/RATE-pre)
def pulse(name,duration,peak,lo,hi,speed=1):
    y=segment(name,duration,peak_at(name,.012),speed,lo,hi)
    return peak_gain(envelope(y,[(0,.38),(.055,1),(.40,.78),(1,0)]),peak)

def render(final):
    cmd,c,l,m,dur=(3.20,8.40,12.65,19.20,26.40) if final else (1.95,4.10,6.95,10.40,15.40)
    out=np.zeros((round(dur*RATE),2),np.float64);events=[]
    def add(at,y,tag,pan=0):
        start=round(at*RATE);end=min(len(out),start+len(y))
        if end<=start:return
        y=y[:end-start].copy()
        y[:,0]*=np.sqrt(1-pan);y[:,1]*=np.sqrt(1+pan)
        out[start:end]+=y;events.append({'time':at,'name':tag,'duration':(end-start)/RATE})
    # Original soundscape starts low and grows at the actual command.
    bed=rms_gain(segment('furnace_recording',l-.57,7.1,1,65,4400),.052 if final else .036)
    add(0,envelope(bed,[(0,.02),(.22,.17),(.38,.57),(.74,.81),(.96,1.4),(1,0)]),'industrial load I')
    add(cmd,pulse('voltage_flash',.74,.26,60,5500,.88),'terminal connection',.17)
    rise=rms_gain(segment('deep_rumble',l-.55-cmd,2.5,.89,27,560),.09 if final else .064)
    add(cmd,envelope(rise,[(0,0),(.22,.18),(.53,.45),(.82,.88),(.96,1.35),(1,0)]),'pressure accumulation')
    current=rms_gain(segment('voltage_arc',l-.60-cmd,3.9,1,170,7300),.061 if final else .044)
    add(cmd,envelope(current,[(0,.06),(.18,.26),(.53,.70),(.82,.98),(.94,1.4),(1,0)]),'inward current')
    for i,at in enumerate([cmd+1.65,c,c+(l-c)*.44,l-1.18]):
        add(at,pulse('voltage_flash',.52,.12+i*.026,120,7600,1.03+i*.09),'insulation stress '+str(i),-.30+i*.19)
    # The pressure chamber compresses the sound before the first release.
    rise2=rms_gain(segment('deep_rumble',l-.58-c,15.2,1.18,42,940),.08)
    add(c,envelope(rise2,[(0,0),(.28,.32),(.63,.85),(.92,1.25),(1,0)]),'constriction')
    # First release: forceful but distinct from the final destruction.
    hit=segment('trailer_hit',2.35,0,1.12,45,4900)
    add(l,peak_gain(envelope(hit,[(0,1),(.31,.85),(.73,.28),(1,0)]),.59 if final else .49),'COLUMN pressure release')
    add(l,pulse('voltage_flash',.89,.36,75,9200,.84),'COLUMN dielectric breakthrough')
    x=np.arange(round(RATE*1.25))/RATE
    bass=np.sin(2*np.pi*(43*x+29*(1-np.exp(-x*8))/8))*np.exp(-x*3.2)*np.minimum(x/.006,1.)
    add(l,np.stack([bass,bass],axis=1)*.21,'COLUMN initial pressure')
    # Continuous massive axial current with an independent rising load.
    dur2=m-l-.62
    column=rms_gain(segment('voltage_arc',dur2,8.1,.96,115,7200),.084 if final else .058)
    add(l+.12,envelope(column,[(0,.72),(.08,1.18),(.25,.72),(.67,.94),(.94,1.38),(1,0)]),'sustained axial discharge')
    bed2=rms_gain(segment('furnace_recording',dur2,23.1,.92,60,3700),.064)
    add(l+.12,envelope(bed2,[(0,.62),(.21,.76),(.54,.95),(.91,1.2),(1,0)]),'industrial load II')
    pressure=rms_gain(segment('deep_rumble',dur2,11.7,.92,25,660),.108 if final else .071)
    add(l+.12,envelope(pressure,[(0,.46),(.27,.56),(.64,.95),(.96,1.4),(1,0)]),'terminal load rise')
    for i,at in enumerate([l+dur2*.40,l+dur2*.72,m-1.35]):
        add(at,pulse('voltage_flash',.58,.18+i*.045,120,7500,.88+i*.12),'containment failure '+str(i),.25-i*.21)
    # Final release: wide cinematic detonation, not a metal impact loop.
    hit=segment('trailer_hit',4.9,0,.85 if final else 1.04,32,6600)
    add(m,peak_gain(envelope(hit,[(0,1),(.24,1),(.52,.66),(.82,.30),(1,0)]),.92),'MAIN detonation')
    add(m,pulse('voltage_flash',.85,.48,62,10000,.78),'MAIN flashover')
    x=np.arange(round(RATE*4.1))/RATE
    bass=np.sin(2*np.pi*(32*x+46*(1-np.exp(-x*7))/7))*np.exp(-x*1.95)*np.minimum(x/.004,1.)
    add(m,np.stack([bass,bass],axis=1)*(.39 if final else .28),'MAIN pressure')
    tail=rms_gain(segment('deep_rumble',min(dur-m,6.6),14.3,.85,25,690),.14 if final else .10)
    add(m,envelope(tail,[(0,.92),(.13,1),(.41,.71),(.77,.26),(1,0)]),'arena tail')
    for i in range(5 if final else 2):
        add(m+.38+i*.36,pulse('voltage_flash',.59,.23*.81**i,140,5900,1.06+i*.065),'cascade '+str(i),.39-i*.17)
    arc=rms_gain(segment('voltage_arc',min(4.6,dur-m-.45),10.1,.89,190,6400),.027)
    add(m+.39,envelope(arc,[(0,.69),(.19,1),(.56,.36),(.83,.10),(1,0)]),'residual breakdown')
    # Two separate hush windows; neither is replaced by repeated clanks.
    for at,span in [(l,.57),(m,.62)]:
        start=int((at-span)*RATE);stop=int((at-.08)*RATE);end=round(at*RATE)
        out[start:stop]*=np.linspace(1,.024,stop-start)[:,None]
        out[stop:end]*=.024
    out=np.tanh(out*1.16);out*=10**(-1.8/20)/max(.001,np.max(abs(out)))
    n=round(.22*RATE);out[-n:]*=np.linspace(1,0,n)[:,None]
    name='final' if final else 'local'
    pcm=(out*32767).astype('<i2').tobytes()
    subprocess.run(['ffmpeg','-y','-v','error','-f','s16le','-ar',str(RATE),'-ac','2','-i','-','-c:a','libvorbis','-q:a','6',str(D/(name+'.ogg'))],input=pcm,check=True)
    def rms(a,b):return float(round(20*np.log10(max(1e-9,np.sqrt(np.mean(out[int(a*RATE):int(b*RATE)]**2)))),2))
    return {'variant':name,'duration':dur,'launch':l,'main':m,'peak_dbfs':float(20*np.log10(np.max(abs(out)))),
        'quiet1':rms(l-.15,l-.03),'launch_rms':rms(l,l+.6),'quiet2':rms(m-.15,m-.03),'main_rms':rms(m,m+.6),'events':events}
if __name__=='__main__':
    reports=[render(True),render(False)]
    (D/'audio_report.json').write_text(json.dumps(reports,indent=2),encoding='utf-8')
    source=V7/'sources_v7.json'
    if source.exists():(D/'sources.json').write_bytes(source.read_bytes())
    print(json.dumps([{k:v for k,v in r.items() if k!='events'} for r in reports]))
