"""不日城都市之心：原创心音、断电、钨丝与散场尾音。命令行参数为隔离的临时目录。"""
import sys
from math import tau
from pathlib import Path
import numpy as np
from bake_resonance import ROOT, OUT, RATE, seconds

rng=np.random.default_rng(21430)  # 用固定噪声种子生成空气与电流。


def pulse(t,delay,frequency,decay):
    """产生延迟的自然衰减振膜。"""
    x=np.maximum(0,t-delay)  # 起振后的时间。
    return np.sin(tau*(frequency*x+.96*(1-np.exp(-33*x))))*(1-np.exp(-124*x))*np.exp(-x*decay)


def rain(t,width):
    """双滑动平均得到雨雾般的高频声场。"""
    src=rng.normal(size=len(t)+width).cumsum()  # 平滑的差分噪声。
    return (src[width:]-src[:-width])/np.sqrt(width)


def beat(t):
    """低频双心搏和很小的继电器咔嗒声。"""
    return (pulse(t,.0,54,10)+.68*pulse(t,.205,66,15)+.32*pulse(t,.02,105,19)
            +.13*rain(t,14)*np.exp(-t*46)+.07*rain(t,4)*np.exp(-abs(t-.202)*60))


def lamp(t):
    """金属灯罩、短促击穿与弥散残响。"""
    return (.25*rain(t,41)*np.exp(-t*10)+.45*pulse(t,0,170,13)+.15*pulse(t,.03,1070,11)
            +.08*pulse(t,.057,2124,9)+.32*pulse(t,.02,83,9))


def shift(t):
    """随凌空升高的长泛音，白闪后留下被水包围的低音。"""
    arc=np.clip(t/2.88,0,1)  # 两秒八的渐升段。
    swell=arc**1.7*np.exp(-np.maximum(t-2.88,0)*10)
    return (swell*(.27*rain(t,27)+.24*np.sin(tau*(112*t+14*t*t))+.065*np.sin(tau*(662*t+37*t*t)))+
            pulse(t,2.86,45,3)+.45*pulse(t,2.92,89,3)+.12*pulse(t,2.98,1321,1.65))


def coda(t):
    """灯灭后延长一个悬而未决的和弦。"""
    chord=sum(pulse(t,.11*i,hz,.84-.06*i) for i,hz in enumerate((146.83,220.,329.63,493.88)))  # 只保留五度与九度。
    return .26*chord+.28*rain(t,150)*np.exp(-t*1.9)+.19*pulse(t,1.7,440.,1.45)+.29*beat(t)


def build(folder):
    """逐条生成，复用唯一的裸流文件。"""
    sys.path.insert(0,str(ROOT/"tools/recording"))
    from owned_process import run_owned
    for name,span,make in [("pulse",1.05,beat),("spark",.87,lamp),("ascend",4.98,shift),("coda",5.5,coda)]:
        t=seconds(span)  # 声部时钟。
        dry=make(t)*np.minimum(1.,(span-t)*7.)
        stereo=np.column_stack([dry,dry])  # 仅对残响做立体声延时散射。
        for i in range(6):
            delay=round(RATE*(.109+.0803*i))
            stereo[delay:,i%2]+=dry[:-delay]*.14*(.73**i)
        path=folder/"heart.f32"
        (stereo*(.82/np.max(abs(stereo)))).astype("<f4").tofile(path)
        run_owned(["ffmpeg","-nostdin","-v","error","-y","-f","f32le","-ar",RATE,"-ac",2,"-i",path,
                   "-c:a","libvorbis","-q:a",6,OUT/("heart_"+name+".ogg")],folder/"voice.log",22,log_limit=262144)


if __name__=="__main__":
    build(Path(sys.argv[1]).resolve(strict=True))
