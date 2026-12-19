"""不日城车组的原创拟音，运行时使用分轨的 Ogg。参数为数据盘上的临时编译目录。"""
import sys
from pathlib import Path
from math import tau
import numpy as np

RATE=48000  # 与原生混音器的采样率一致。
ROOT=Path(__file__).resolve().parents[4]  # 工程数据盘上的源目录。
OUT=ROOT/"assets/adventure/midnight_city/cinema"  # 仅写这四个声部。
rng=np.random.default_rng(341007)  # 每座舱内的雨点位置可重现。


def seconds(length):
    """取 [param length] 秒的样本时间，末端样本不重复。"""
    return np.arange(round(RATE*length))/RATE


def color(t,bands):
    """在 [param t] 的傅里叶频点上叠加 [param bands] 指定的峰心、半宽和增益。"""
    f=np.fft.rfftfreq(len(t),1/RATE)  # 实数频谱正频率。
    response=sum(gain*np.exp(-.5*((f-center)/width)**2) for center,width,gain in bands)  # 表面共振。
    response*=np.minimum(1.,f/60.)**3  # 抑制次声。
    noise=np.fft.irfft(np.fft.rfft(rng.normal(size=len(t)))*response,n=len(t))  # 环形滤波。
    return noise/np.std(noise)


def drive():
    """整周期的电驱轴承、低频扭矩和逆变器窄谐波，音高留给实际车速。"""
    t=seconds(6)  # 六秒整数周期，低频连续。
    phi=tau*60*t+.21*np.sin(tau*t/3)+.08*np.sin(5*tau*t/6)  # 轻微扭转负载。
    motor=.67*np.sin(phi)+.32*np.sin(2*phi+.68)+.14*np.sin(3*phi+.21)+.076*np.sin(7*phi+np.sin(tau*t/6))  # 齿槽谐波。
    gust=.58*color(t,[(98,31,1),(289,109,.15),(936,308,.027)])  # 主体行驶噪声。
    bed=(motor+gust)*(.94+.06*np.sin(2*tau*t/3))  # 路面起伏。
    return np.column_stack([bed+.16*color(t,[(195,101,1),(565,78,.17)]) for _ in range(2)])


def canopy():
    """玻璃、铝板及排水槽的三种脉冲响应。稀疏重滴的分布随阵风聚散。"""
    t=seconds(7)  # 不与 6 秒传动声同时回卷。
    mix=np.zeros((len(t),2))  # 驾驶室两侧收音。
    for channel in range(2):  # 独立的泄水薄膜。
        mix[:,channel]=.064*color(t,[(950,340,.71),(3440,1380,.43),(6220,660,.19)])
    s=seconds(.098)  # 单颗水滴的余响。
    for _ in range(1620):  # 随机撞击与二次滴落。
        pos=rng.uniform(0.,7.)  # 入射时间。
        amp=rng.uniform(.13,.65)**1.7*(.79+.21*np.cos(pos*tau*3/7))  # 聚集性雨阵。
        freq=rng.choice([493.,912.,2133.])*rng.uniform(.74,1.36)  # 三类底材。
        env=(1-np.exp(-s*5700))*np.exp(-s*rng.uniform(88,341))  # 快起短衰。
        hit=(rng.normal(size=len(s))*.44+np.sin(tau*freq*(s-.0018*np.exp(-381*s)))+.35*np.sin(tau*freq*1.672*s))*env  # 水滴空腔向下扫频。
        pan=rng.uniform(.1,.90)  # 两侧等功率声像。
        indices=(round(pos*RATE)+np.arange(len(s)))%len(t)  # 尾音绕回开头。
        mix[indices]+=amp*hit[:,None]*np.sqrt([1.-pan,pan])
    return mix


def joint():
    """伸缩缝橡胶挤压、底梁余震和卡榫碰撞。不使用突兀的硬切。"""
    t=seconds(.39)  # 短促衰减。
    seat=np.sin(tau*64*t-5.*np.exp(-36*t))*np.exp(-t*15.)  # 轮胎共振。
    frame=color(t,[(138,44,1),(608,288,.39),(3710,740,.15)])  # 铝梁与卡舌。
    knock=(seat+.55*frame*np.exp(-t*38)+.12*np.sin(2550*t)*np.exp(-20*t))*(1-np.exp(-t*850))  # 底盘低音。
    return knock*np.minimum(1.,np.maximum(.0,.39-t)*42.)


def call():
    """深水般的合成长鸣和一次较远的应答。频率、气声、尾音和回声独立包络。"""
    t=seconds(5.43)  # 投影从前方到身后的可听窗口。
    signal=np.zeros_like(t)  # 单声道干声，交给实际发射器做空间定位。
    for onset,base,span,strength in [(0.,101.,3.85,1.),(1.64,157.,2.25,.38)]:  # 先到的胸音与延迟的应答。
        u=np.clip((t-onset)/span,0.,1.)  # 发声行程比例。
        f=base*(.81+.46*np.sin(np.pi*u**.77)-.27*u+.008*np.sin(7*t)+.006*np.cos(13*t))  # 呼气时滑向低频。
        phase=tau*np.cumsum(f)/RATE  # 积分避免跳相。
        breath=color(t,[(354,166,1.),(877,142,.46),(2230,372,.13)])  # 水汽散射。
        voice=.65*np.sin(phase)+np.sin(phase*2.006)+(.18+.22*u)*np.sin(phase*3.017)+.15*np.sin(4.98*phase+.54*np.sin(9*t))  # 轻微离散的泛音。
        signal+=strength*(voice+.083*breath)*np.sin(np.pi*u)**1.7
    for lag,level in [(.231,.25),(.39,.17),(.747,.096),(.961,.044)]:  # 楼体反射延迟。
        index=round(lag*RATE)  # 对应的样本时差。
        signal[index:]+=signal[:-index]*level
    return signal*np.clip((5.43-t)*2,0.,1.)


def bake(work):
    """由 [param work] 里的有界中间片生成 Ogg，失败时保留一份诊断。"""
    sys.path.insert(0,str(ROOT/"tools/recording"))
    from owned_process import run_owned
    for name,generate in [("drive",drive),("canopy",canopy),("joint",joint),("call",call)]:  # 每次仅合成一条。
        data=generate()  # 浮点混音。
        data=np.tanh(data*min(.27/max(np.std(data),.01),1.35/max(abs(data).max(),.01)))  # 为叠加留余量。
        raw=work/"resonance.f32"  # 复用同一个暂存文件。
        data.astype("<f4").tofile(raw)
        dest=OUT/("drift_"+name+".ogg")  # 该声部的源文件。
        run_owned(["ffmpeg","-nostdin","-v","error","-y","-f","f32le","-ar",RATE,"-ac",data.ndim,
                   "-i",raw,"-c:a","libvorbis","-q:a",6,dest],work/"resonance.log",18,log_limit=262144)
        print(name,dest.stat().st_size,round(20*np.log10(np.std(data)),2))


if __name__=="__main__":
    bake(Path(sys.argv[1]).resolve(strict=True))
