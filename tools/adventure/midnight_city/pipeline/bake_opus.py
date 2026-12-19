"""离线提取《辉煌》的四轨能量，制作指挥灯具、换幕和离场的独立拟音。参数为数据盘上的临时目录。"""
import sys
from math import tau
from pathlib import Path
import subprocess as sp
import numpy as np
from bake_resonance import ROOT, OUT, RATE, seconds
sys.path.insert(0, str(ROOT/"tools/recording"))
from owned_process import run_owned

FPS = 30  # 视觉帧频。每秒仅存 120 字节，无需运行时 FFT。
RNG = np.random.default_rng(20917)  # 固定扩散延时，保证再次烘焙一致。


def analyze():
    """使用播放器零点为时间原点，居中分析各频带，保留乐曲中的速度与重音变化。"""
    source = ROOT/"resources/adventure/audio/midnight_city_boss.ogg"  # 原声不改写。
    cmd = ["ffmpeg", "-nostdin", "-v", "error", "-i", str(source), "-vn", "-ac", "1", "-ar", "18000", "-t", "300", "-f", "f32le", "pipe:1"]
    pcm = np.frombuffer(sp.run(cmd, stdin=sp.DEVNULL, stdout=sp.PIPE, stderr=sp.DEVNULL,
                               timeout=20, check=True).stdout, dtype="<f4")  # 单声道分析用波形。
    hop = 18000 // FPS  # 每帧 600 采样点，100 ms 窗覆盖低频。
    windows = np.lib.stride_tricks.sliding_window_view(np.pad(pcm, (900,899), mode="wrap"), 1800)[::hop]
    bands = []  # 分块，避免一次展开整首曲子的复数频谱。
    for i in range(0, len(windows), 384):
        power = np.abs(np.fft.rfft(windows[i:i+384] * np.hanning(1800), axis=1)) ** 2
        bands.append(np.stack([np.sqrt(power[:,a:b].sum(1)) for a,b in ((3,13),(14,132),(268,830))], axis=1))
    energy = np.vstack(bands)
    energy = np.clip((energy - np.percentile(energy, 7, axis=0)) / np.maximum(.1,np.ptp(np.percentile(energy,[7,98],axis=0),axis=0)), 0., 1.)
    onset = np.maximum(energy - np.roll(energy, 2, axis=0), 0.) @ np.array([1.,.38,.16])  # 低频主击，强人声可带动少量灯。
    peaks = np.clip(onset / max(.05, np.percentile(onset,99)), 0., 1.)
    levels = np.column_stack([energy,peaks])
    decay = np.array([.81, .922, .56, .74])  # 车架的低音回弹慢于灯丝，雾光又更长。
    for i in range(1,len(levels)):
        levels[i] = np.maximum(levels[i], levels[i-1]*decay)
    body = ','.join(str(b) for b in np.rint(levels*255.).astype('uint8').flat)
    header = '[gd_resource type="Resource" load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://scripts/adventure/midnight_city/heart/marquee_score.gd" id="1"]\n\n[resource]\nscript = ExtResource("1")\n'
    (OUT/'marquee_score.tres').write_text(header+f"frequency = {FPS}\nchannels = PackedByteArray({body})\n",encoding="utf8",newline="\n")
    print('score',len(levels), round(len(pcm)/18000.,3))


def fog(t, center, width):
    """合成连续的窄带风噪，最低频留给底鼓和心音。"""
    freq = np.fft.rfftfreq(t.size, 1/RATE)
    spectrum = np.fft.rfft(RNG.normal(size=t.size))
    spectrum *= np.exp(-.5*((freq-center)/width)**2) * np.clip(freq/60., 0., 1.)**2
    mono = np.fft.irfft(spectrum, n=t.size)
    return mono/max(.00001, mono.std())


def strike(t, at, hz, decay, dive=0., stiffness=44.):
    """先弯曲衰减再落入共振频率的灯壳碰撞。"""
    x = np.maximum(t-at, 0.)
    return np.sin(tau*(x*hz + dive*(1.-np.exp(-x*stiffness)))) * (-np.expm1(-x*1100.))*np.exp(-x*decay)


def pan(wave, side=0.):
    """等功率声像，负数在左。"""
    return np.stack((wave*np.sqrt(1.-side),wave*np.sqrt(1.+side)), axis=-1)


def shutter(t, at, f=1.):
    """快门、触点抖动、铜罩余振。"""
    x = t-at
    return (.9*strike(x,0.,205*f,35,.9)+.37*strike(x,.012,902*f,22,.48)
            +.11*strike(x,.056,1889*f,9,.28) + .25*fog(t,2107,1700)*(
            np.exp(-np.abs(x-.004)*180)+.48*np.exp(-np.abs(x-.051)*125)))


def space(dry, depth, tail):
    """三次立面早反射和两侧独立的稀疏混响。"""
    left = len(dry)
    stereo = dry.copy()
    for delay, value in ((.043,.24),(.099,.16),(.227,.11)):
        k = int(delay*RATE)
        stereo[k:] += dry[:-k,::-1]*value*depth
    t = seconds(tail)
    for side in range(2):
        impulse = fog(t, 820., 1700.) * (RNG.random(len(t))>.83)
        impulse *= np.exp(-5*t/tail)*np.clip((t-.044)*16.,0.,1.)
        impulse *= depth*.36/np.linalg.norm(impulse)
        n = 1 << (left+len(t)-1).bit_length()
        stereo[:,side] += np.fft.irfft(np.fft.rfft(impulse,n)*np.fft.rfft(dry[:,side],n),n)[:left]
    return stereo


def takeover(t):
    """信号切换、桨风扫过，第一下完整重拍点亮机械阵列。"""
    # 亮灯由实机光闸触发，这条轨只负责新闻机收音和舞台升起。
    wind = fog(t,174,110)*(.50+.27*np.cos(tau*(24*t-1.6*t*t)))
    wind += .12*fog(t,1974,970)
    pulse = pan(wind*np.exp(-2.*abs(t-1.74)),.91*np.tanh((t-1.42)*2.))
    for delay, level in ((2.365,1.),(3.50,.52)):
        pulse += pan(level*(1.7*strike(t,delay,49,4,1.8)+.7*strike(t,delay+.031,98,3,.2)
                      +.26*strike(t,delay+.089,293.67,1.5)+.16*strike(t,delay+.133,584.,2.2)))
    return pulse


def crown(t):
    """钢索从两侧拉紧，4.18 秒曝光。下潜后只有离耳很近的水滴与耳鸣。"""
    peak = 4.18
    rise = np.clip(t/peak,0.,1.)**2.15 * np.exp(-np.maximum(0.,t-peak)*26)
    dry = pan(.62*strike(t,0.,62,1.5,1.) + .5*shutter(t,.06))
    for side in (-1.,1.):
        note = np.sin(tau*((72+side*.5)*t+9.93*t*t))*.32
        note += .1*np.sin(tau*((292+side)*t+39.72*t*t))
        dry += pan((note+.32*fog(t,343,230)+.08*fog(t,3200,900))*rise,side*.91)
    dry += pan(1.95*strike(t,peak,39,4.1,2.05)+.77*strike(t,peak+.04,78,4.6,.54)
               +.105*strike(t,peak+.20,1480,1.95))
    for dt, side, f in ((.95,.56,910.),(1.42,-.79,620.),(1.59,-.47,1130.)):
        dry += pan(.17*strike(t,peak+dt,f,22.,-6.,32),side)
    dry += pan(1.25*strike(t,6.18,57,3.3,1.9)+.51*shutter(t,6.21,.72))
    return dry


def farewell(t):
    """单膝落在湿钢板，随后化为雨声。断电时序交给场上各盏灯。"""
    dry = pan(strike(t,.0,44,3.4,1.71)+.31*fog(t,320,190)*np.exp(-t*5))
    knee = .62*strike(t,1.416,85,17,.38)+.21*strike(t,1.437,154,18,.26)
    splash = fog(t,1170,750)*np.exp(-abs(t-1.451)*21)
    dry += pan(knee+.15*splash,.44)
    for i in range(12):
        dry += pan(.021*strike(t,1.44+.26*RNG.random(),RNG.uniform(940.,2500.),51),.24+RNG.random()*.44)
    air = .097*fog(t,620,276)*np.exp(-abs(t-3.58)*4.34)
    dry += pan(air+.19*strike(t,3.21,61,8.9,.73),.62)
    return dry


def voice(t, kind):
    """五盏灯的物理重音分别取玻璃碎裂、蒸汽、升降机、倒流和信号丢帧。"""
    if kind == 0:
        dry = pan(strike(t,0.,57,4.2,2.29)+.42*fog(t,350,201)*np.exp(-t*9))
        for i in range(27):
            dry += .16*pan(strike(t,.02+.57*RNG.random()**2,RNG.uniform(1000.,5600.),RNG.uniform(6.,18.)),RNG.uniform(-.94,.94))
        return dry
    if kind == 1:
        steam = (.22*fog(t,2014,1197)+.39*fog(t,270,170))*np.exp(-2.*np.abs(t-.54))
        return pan(steam,-.86*np.cos(np.minimum(t,1.5)*2.1))+pan(shutter(t,.02,.73))
    if kind == 2:
        return (pan(shutter(t,.03,.73))+pan(.54*strike(t,.107,110,4,1.8))
                +sum(pan(.31*strike(t,.156+.096*i,hz,2.36),.56*(-1)**i) for i,hz in enumerate((440.,659.26,880.))))
    if kind == 3:
        return pan(.7*strike(t,.08,69,5,1.8)+.36*shutter(t,.03,.51)) + pan(
            .39*fog(t,631,280)*np.exp(-abs(t-.61)*5)+.23*strike(t,.6,880.,4.,.6)[::-1],np.tanh(6.*(.6-t))*.93)
    # 绿灯保留断续失谐的收讯声，去掉与实际灯数无关的连续快门。
    static = fog(t,1370,890)*(.5+.5*np.sin(t*39.))**3
    return pan((.26*static+.53*strike(t,.035,294.,6.8,.72))*np.exp(-t*3.7),np.sin(t*7.)*.57)


def piston(t, at, pitch=1., mass=1.):
    """接触器、铝挡片和灯箱。三种振动分别从触点、叶片撞止挡和外壳传来。"""
    x = t-at
    tap = fog(t, 3830, 1820)*np.exp(-abs(x-.002)*460.)
    spring = .58*strike(x,.0,1169*pitch,54,.53) + .29*strike(x,.004,2783*pitch,64,.36)
    case = strike(x,.008,162*pitch,26,1.05) + .41*strike(x,.012,364*pitch,19,.45)
    drag = fog(t,640,390)*np.exp(-abs(x-.018)*48.)
    return .36*tap + spring + mass*(case+.34*drag)


def open_lens(t, bank=False):
    """起弧先白响，触点弹回之后光腔在雨中留下低沉的电流余韵。成组点亮时带少量时差。"""
    shell = piston(t,.002,.84 if bank else 1.03)
    shell += .51*piston(t,.047,1.29,.32)
    if bank:
        shell += .57*piston(t,.025,.78) + .46*piston(t,.079,1.09)
    arc = (.26*fog(t,1720,910)+.14*fog(t,4960,2540))*np.exp(-abs(t-.045)*33)
    body = .79*strike(t,.016,87 if bank else 118,8.1,1.34,26)
    glow = (1.-np.exp(-t*26.))*np.exp(-t*5.9)
    hum = .24*np.sin(tau*(198*t-1.14*np.exp(-t*24)))+.12*np.sin(tau*(401*t+.04*np.sin(93.*t)))
    return shell+arc+body+glow*(hum+.44*fog(t,460,157)+.078*fog(t,2920,471))


def close_lens(t, final=False):
    """闭合先卸压后碰止挡。最后一盏留下更长、更暗的一次楼面反射。"""
    drop = .74 if final else 1.
    rush = (.37*fog(t,567,341)+.088*fog(t,2379,833))*np.exp(-abs(t-.037)*33.)
    brake = np.sin(tau*drop*(148*t+7.6*(1.-np.exp(-t*49.))))*np.exp(-t*21)
    latch = .34*piston(t,.004,1.52*drop,.14)+.88*piston(t,.042,.84*drop,.88)
    latch += .32*piston(t,.058,1.05*drop,.17)
    if final:
        latch += .81*strike(t,.046,63,7,1.28)+.12*strike(t,.058,599,6,.42)
        latch += .17*piston(t,.177,.76,.39)
    return rush + .49*brake + latch


def motor(t, prime=False):
    """转台蓄力与匀速横扫。减速箱齿频和扫过湿路面的气流分开包络。"""
    phase = np.clip(t/(.65 if prime else 3.25),0.,1.)
    speed = phase**1.38 if prime else np.sin(phase*np.pi)**.73
    spin = tau*np.cumsum(82.+speed*121.)/RATE
    wheel = np.sin(spin)+.31*np.sin(2.*spin)+.16*np.sin(6.*spin+.4*np.sin(spin*.16))
    drive = wheel*.16 + fog(t,290,192)*.48 + .092*fog(t,2170,1370)
    drive *= (.21+.79*speed)*np.clip((1.-phase)*9.,0.,1.)*np.minimum(1.,t*28.)
    if prime:
        drive += .42*piston(t,.004,1.32,.61)
    else:
        drive += .17*fog(t,815,451)*np.exp(-abs(t-1.61)*1.87)
    return drive


def bake(folder):
    """只覆盖本脚本负责的拟音，不改动原版音轨。"""
    folder.mkdir(exist_ok=True, parents=True)
    recipes = [('take',5.64,takeover,.96), ('crown',7.9,crown,.82), ('farewell',5.58,farewell,.62)]
    for i, key in enumerate(('glass','vapor','brass','reverse','relay')):
        recipes.append((key,2.12,lambda t, k=i: voice(t,k),.72))
    # 独立单声道素材，由场景内的转台决定声像。同帧成组的灯共用一次楼面反射。
    recipes += [('iris',1.07,open_lens,.76), ('bank',1.29,lambda t: open_lens(t,True),.89),
                ('shut',.86,close_lens,.67), ('dark',1.34,lambda t: close_lens(t,True),1.08),
                ('charge',.81,lambda t: motor(t,True),.43), ('slew',3.48,motor,.44)]
    for name, length, render, depth in recipes:
        t = seconds(length)
        dry = render(t)
        moving = dry.ndim == 1
        sound = space(pan(dry) if moving else dry,depth,1.66 if length>3. else .87)
        if moving:
            sound = sound.mean(axis=1,keepdims=True)
        sound *= (np.clip((length-t)/.178,0.,1.)*np.clip(t/.002,0.,1.))[:,None]
        sound = np.tanh(sound * (.42/np.maximum(np.percentile(abs(sound),99.45),.1)))
        sound *= .80/np.max(abs(sound))
        cache = folder / "opus-voice.f32"
        sound.astype('<f4').tofile(cache)
        name = "opus_" + name
        run_owned(["ffmpeg","-nostdin","-v","error","-y","-f","f32le","-ar",str(RATE),"-ac",str(sound.shape[1]),"-i",cache,
                   "-map_metadata","-1","-c:a","libvorbis","-q:a","6","-fflags","+bitexact",OUT/(name+".ogg")],
                  folder/"opus-encode.log",12,log_limit=180000)
        print(name, round(20*np.log10(sound.std()),1), "dB rms")
        cache.unlink()


if __name__ == "__main__":
    analyze()
    bake(Path(sys.argv[1]))
