"""用实录素材剪辑钟楼的机械声部。需要 Python 3、NumPy 和 ffmpeg。

用法见同目录的录音来源表。只读取本地原素材，写入指定的输出目录。
"""
import argparse
from functools import lru_cache
from pathlib import Path
import subprocess

import numpy as np

HZ = 48000  # 立体声母带采样率。
SOURCES = ('0359', '0503', '0513', '0994', '1133', '1134', '2358', '2359',
           '2360', '2665', '3357', '3446', '3589', '0805', '2751', '0198', '0319', '0361', '2671',
           '0779', '1043', '3426', '1771', '1484', '1022', '1824', '0795', '0235', '1776', '3113',
           '0964', '2655', '1121', '0387', '0840', '0155', '1633', '2790', '0598', '1796', '1798', '1799',
           '0120', '0154', '1485', '1773', '2791', '2891', '3184', '0510', '0148', '1300', '0476')  # BigSoundBank 录音编号。


def samples(seconds):
    """将秒拍定位到最接近的采样点。"""
    return round(seconds * HZ)


def gain(db):
    """从分贝得到线性幅度。"""
    return 10. ** (.05 * db)


def rms(audio):
    """单段母带的双声道均方根。"""
    return max(1e-9, np.mean(audio * audio) ** .5)


def shape(audio, attack, release):
    """淡入淡出仅用于片段接缝，保留原撞击的起振。"""
    for part, duration in ((audio, attack), (audio[::-1], release)):
        n = min(len(part), samples(duration))
        if n:
            part[:n] *= np.sin(np.linspace(0., np.pi*.5, n)) ** 2
    return audio


def loudest(audio):
    """按 50 毫秒窗比较负载声和脉冲声，避免只按最高尖峰配平。"""
    step = samples(.05)
    count = len(audio) // step
    if count == 0:
        return rms(audio)
    return np.mean(audio[:step*count].reshape(count, -1)**2, axis=1).max()**.5


def band(audio, low, high, shelf, tilt):
    """带外滚降与低架均衡。两端填零，不把机械尾响泄漏到下一个起音。"""
    n = 1 << (len(audio) + 2 * HZ // 10 - 1).bit_length()
    f = np.fft.rfftfreq(n, 1./HZ)
    cut = (1.+(low/np.maximum(f, 1.))**6)**-.5 * (1.+(f/high)**6)**-.5
    cut *= gain(shelf/(1.+(f/160.)**2) + tilt*f*f/(f*f + 1550.**2))
    return np.fft.irfft(np.fft.rfft(audio, n) * cut, n)[:len(audio)]


class Library:
    """只解码要用的原始录音。长车间底声截取开头的工作段即可。"""
    def __init__(self, folder, output):
        self.folder = folder
        self.output = output
        output.mkdir(parents=True, exist_ok=True)

    @lru_cache(maxsize=16)
    def raw(self, key):
        src = self.folder / (key + ('.mp3' if key == '0503' else '.wav'))
        if key not in SOURCES or not src.is_file():
            raise FileNotFoundError(src)
        data = subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-i', str(src),
                               '-t', '44' if key == '0994' else '36', '-ac', '1', '-ar', str(HZ), '-f', 'f32le', '-'],
                              check=True, timeout=18, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        return np.frombuffer(data.stdout, '<f4')

    def cut(self, key, start, duration, ratio, low, high, bass, tilt):
        """变速剪辑。先替换采样时钟，再按交付频带选取真实机械泛音。"""
        raw = self.raw(key)
        first = samples(start)
        n = min(samples(duration), int((len(raw)-first-1)/ratio))
        if n < 96:
            raise ValueError((key, start, duration))
        length = int(n*ratio)+1
        clip = np.interp(np.arange(n)*ratio, np.arange(length), raw[first:first+length])
        return band(clip, low, high, bass, tilt)

    def mix(self, duration):
        return Reel(self, duration)

    def write(self, name, buf):
        dst = self.output / (name + '.ogg')
        subprocess.run(['ffmpeg', '-nostdin', '-y', '-v', 'error', '-f', 'f32le',
                        '-ar', str(HZ), '-ac', '2', '-i', '-', '-map_metadata', '-1',
                        '-c:a', 'libvorbis', '-q:a', '7', '-metadata', 'title='+name, str(dst)],
                       input=buf.astype('<f4').tobytes(), stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, check=True, timeout=22)
        # 原生二倍速独立缩短连续行程。保留金属共振音高，切速时可按同一拍位接续。
        if name in ('hoist', 'warp', 'weft', 'armillary'):
            subprocess.run(['ffmpeg', '-nostdin', '-y', '-v', 'error', '-f', 'f32le',
                            '-ar', str(HZ), '-ac', '2', '-i', '-', '-map_metadata', '-1',
                            '-af', 'atempo=2.0', '-c:a', 'libvorbis', '-q:a', '7',
                            str(self.output / (name+'_fast.ogg'))], input=buf.astype('<f4').tobytes(),
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, timeout=22)
        print('%-14s %5.2fs peak %5.1f dB rms %5.1f dB  %7d bytes' %
              (name, len(buf)/HZ, 20*np.log10(np.abs(buf).max()), 20*np.log10(rms(buf)), dst.stat().st_size))


class Reel:
    """按所在物件的声像、机械轨迹和前后距离装配一个动作。"""
    def __init__(self, library, duration):
        self.library = library
        self.bus = np.zeros((samples(duration), 2))

    def add(self, key, source, when, duration, speed, level, pan=0.,
            fades=(.003, .086), eq=(55., 6500., 2., -2.), ramp=None, reverse=False):
        """起音时间、响度与声像跟随机械触点。每根梁保留各自的天然微小差异。"""
        clip = self.library.cut(key, source, duration, speed, *eq)
        if reverse:
            clip = clip[::-1].copy()
        shape(clip, *fades)
        clip *= gain(level)/max(loudest(clip), 1.e-7)
        if ramp:
            clip *= np.interp(np.arange(len(clip))/HZ, *zip(*ramp))
        p0, p1 = pan if isinstance(pan, tuple) else (pan, pan)
        azimuth = np.linspace(p0, p1, len(clip))
        pos = samples(when)
        for ch, sign in enumerate((-1, 1)):
            i = pos + round(HZ*.00036 * max(-sign*p0, 0.))
            n = min(len(clip), len(self.bus)-i)
            if n>0:
                self.bus[i:i+n, ch] += clip[:n] * np.sqrt(1.+sign*azimuth[:n])

    def room(self, wet):
        """左右砖墙的早期反射。尾音从铁闸撞击的实录扩散段卷积，去掉闸体自身较强的共振峰。"""
        dry = self.bus.copy()
        middle = dry.mean(axis=1)
        count = len(middle)
        for channel in (0, 1):
            side = self.bus[:, channel]
            for offset, amplitude in ((.026, .288), (.058, .167), (.094, .118), (.151, .093)):
                delay = samples(offset * (1.087 if channel == 0 else .911))
                side[delay:] += dry[:-delay, 1-channel] * amplitude * wet
            tail = self.library.cut('2360', .843+channel*.101, 2.47, .573+.021*channel, 106., 4700., -3., -4.)
            shape(tail, .021, .89)
            size = 1 << (len(tail)+count-1).bit_length()
            spectrum = np.fft.rfft(tail, size)
            width = max(int(39*size/HZ), 1)
            energy = np.cumsum(np.pad(abs(spectrum)**2, (width+1, width), mode='edge'))
            envelope = (energy[2*width+1:]-energy[:-2*width-1]) / (2*width+1)
            spectrum /= (envelope+np.max(envelope)*.001)**.428
            reverb = np.fft.irfft(spectrum*np.fft.rfft(middle, size), size)
            delay = samples(.061+channel*.0084)
            tail = reverb[:count-delay]
            side[delay:] += tail * (.308 * wet * rms(middle)/rms(tail))

    def print_take(self, name, room=.8, end=.131, drive=1.):
        """统一留出短混音余量，运行时将相对响度交给关卡的 SFX 播放器。"""
        if room:
            self.room(room)
        for side in self.bus.T:
            shape(side, .001, end)
        peak = max(np.abs(self.bus).max(), 1e-7)
        self.bus[:] = np.tanh(drive*self.bus/peak) * gain(-2.17)/np.tanh(drive)
        self.library.write(name, self.bus)


def hoist(bank):
    """吊台上升时窗。两根提升链经过不同张力的滚轮，拉力在第六拍退去。"""
    m = bank.mix(8.21)
    m.add('2751', 16.521, .012, 7.624, 1., -9., .0, (1.27, 1.82), (46, 344, -1., -5))
    m.add('0503', 2.16, 0., 7.73, .729, -7., -.17, (.927, 1.78), (34, 610, .8, -6))
    m.add('0513', 2.57, .067, 7.48, .618, -8., .29, (1.33, 1.49), (44, 920, 5, -6))
    m.add('3357', 3.51, .763, 6.235, .471, -13., -.29, (.581, 1.14), (92, 2260, .0, -4))
    m.add('1133', .17, .086, 6.984, .359, -17.4, -.63, (.193, 1.046), (93, 2150, 6, -8),
          [(0., .71), (1.18, .47), (2.84, .119), (5.17, .19), (6.73, .73)])
    m.add('1134', 6.93, .192, 6.94, .419, -16.8, .642, (.42, .987), (105, 1910, 7, -7),
          [(0., .63), (1.12, .58), (3.83, .098), (5.7, .146), (6.54, .88)])
    for j, start in enumerate([.241, 1.416, 2.68]):
        m.add('2665', start, 4.962+j, .851, .57, -22.+j*1.7, .26*(-1)**j,
              (.006, .211), (90, 6410, 6, -3))
    m.print_take('hoist', .81, .358)

    # 井壁落钩。先卸力放气，再由两侧轴套和止口接触。
    m = bank.mix(2.711)
    m.add('0805', 26.875, .0, 1.182, .372, -18., (.31,-.41), (.138, .874), (201, 3700, 4, -6))
    m.add('0513', 14.987, .123, 1.712, .587, -6., -.298, (.013,.576), (62, 2971, 1, -4))
    m.add('2359', 1.106, .533, 1.936, .471, -6., .263, (.003,.361), (50, 2711, 7, -3))
    m.add('2360', .232, .582, 2.013, .326, -3., .0, (.003,.435), (31, 521, 6, -4))
    m.print_take('mooring', .87)


def bridge(bank):
    """三对联动梁按凸轮的开度依次分轨。纵向向内，横向在两个声道间反向交会。"""
    for across in (False, True):
        m = bank.mix(3.948)
        direction = 1 if across else -1
        for j in range(3):
            lag = .119*j
            pan = (j-1.)*.43*direction
            m.add('3357' if j == 0 else '2665', [.463,1.504,2.696][j], .011+lag,
                  .793, .568+.061*j, -6.-1.63*j, pan, (.001,.211), (73, 4210, 5, -.7))
            m.add('0513', [26.734, 27.371, .471][j], 2.791-lag,
                  .781, .563+.041*j, -6.-1.7*j, -pan, (.002, .149), (54, 3632, 4, -3))
        m.add('0513', .212 if across else 15.02, .035, .814, .493,
              -9., .081, (.031,.22), (42, 894, 6, -3))
        m.add('0503', 13.82 if across else 7.982, .21, 2.46, .577 if across else .746,
              -10., .0, (.546,.547), (33, 649, 3, -6))
        m.add('0513', 19.199 if across else 7.056, .48, 1.994, .521 if across else .678,
              -7., (.423*direction, -.451*direction), (.38,.427), (47, 1563, 3, -4))
        m.add('3357', 5.03 if across else 7.37, .47, 1.994, .731 if across else .612,
              -13., (-.61*direction, .627*direction), (.381,.674), (72, 3780, 2, -7))
        m.add('1134', 4.077 if across else 13.513, .552, 1.851, .343,
              -18., (-.433*direction,.592*direction), (.324,.41), (90, 2510, 6, -5))
        m.add('0805', 13.193 if across else 2.093, 1.89, 1.12, .308, -19., -.181*direction,
              (.391,.673), (138, 3317, 4, -8))
        m.add('2358', 1.834, 2.724, 1.151, .439 if across else .461, -5., .02,
              (.009,.336), (38, 1420, 7, -7))
        m.print_take('weft' if across else 'warp', .734, .262, 1.21)


def armillary(bank):
    """星仪站第七拍开始。盘面翻转与两套铜爪交接共用一条连续母带。"""
    m = bank.mix(8.08)
    # 抬起程序轮的吊索先收紧，落到耳轴上时交给原有的靠站插销。
    m.add('1133', 6.386, .0, .771, .381, -14.7, (-.431, .272), (.152,.198), (85,2483,2,-3))
    m.add('2359', .353, .061, .716, .443, -10.4, .06, (.193,.243), (52,1720,5,-3))
    for half in range(2):
        t = half*3.
        side = 1. if half else -1.
        # 筒内压力和侧轴承均取实录。两次走轮的相位不同，第一组朝中心收，第二组横向铺开。
        m.add('2751', 11.1+half*2.73, t+.64, 2.789, .867, -9., .0,
              (.467,.62), (37,407,1,-4))
        m.add('2358', .542+.13*half, t+1.282, 2.161, .456, -10., (-.36*side,.517*side),
              (.639,.614), (49,1374,2,-3))
        m.add('1133', 2.637+half*4.51, t+1.462, 1.998, .268+half*.059, -13.,
              (.536*side,-.46*side), (.269,.41), (63,2784,4,-3.6))
        m.add('3357', 6.79+half*1.177, t+1.568, 1.812, .516, -16., .259*side,
              (.344,.37), (81,4910,4,-2.7))
        # 主销和三对侧销的间隔使用与运动学同一份 69 毫秒差。两侧用绞线器的不同齿段。
        m.add('3357', (1.536,.457)[half], t+1.465, .703, .71, -5.6, .0,
              (.002,.294), (53,4221,4,-.8))
        for j in range(3):
            for bank_side in (-1,1):
                start = ((.327,.595),(1.427,1.787),(2.748,2.98))[j][(bank_side+1)//2]
                m.add('2665', start, t+1.476+.069*(j+1)+.006*bank_side, .364,
                      .657+.057*j, -11.2-j*.824, bank_side*(.26+.22*j), (.001,.184),
                      (98,5476,4,-2.9))
        # 操纵器抵达九十度止口，横轮在这一击之后才有资格送出下一排。
        m.add('2359', 1.121, t+3.442, .507, .413, -7.7, -.273*side,
              (.002,.297), (48,2867,6,-3))
        m.add('3589', 2.36 if half else .145, t+3.434, .577, .385, -18.8, .293*side,
              (.001,.329), (179,4111,1,-1.4))
    # 一对铜叉的反向咬合。到位时留一点摆钟的高频、铁架的低频和真钟口的余韵。
    for t, hand in ((.946, -1.),(3.949, 1.),(6.931, .0)):
        m.add('2360', .252, t, .94, .412, -5.1, hand*.062, (.005,.536), (32,954,6,-5))
        m.add('3357', 4.732 if hand>0 else .452, t+.016, .661, .847, -7.7 if hand>0 else -6., hand*.368,
              (.001,.351), (91,7230,3,-1.7))
    m.add('3446', .105, 3.99, 3.713, 392./1353.5, -18.6, (-.167,.22),
          (.181,1.303), (138,2764,1,-3.9))
    m.print_take('armillary', .857, .246, 1.124)


def close(bank):
    """刹车钳上提，随后两枚闩靴压实闸座，竖井只留铁器衰减的尾声。"""
    m = bank.mix(1.982)
    m.add('3357', 2.041, 0., 1.845, .47, -9., -.316, (.197,.516), (99, 2340, 7, -4))
    m.add('0513', .186, .275, 1.371, .493, -6., .249, (.113,.591), (43, 1975, 6, -6))
    m.print_take('calipers', .489)
    m = bank.mix(3.91)
    m.add('2360', .236, .0, 3.267, .362, -3.5, 0., (.002,.812), (33, 850, 3, -3))
    m.add('2358', 1.842, .021, 2.473, .581, -6., .201, (.003,.354), (72, 4330, 4, -4))
    m.add('3357', .466, .019, .57, .79, -9.6, -.246, (.001,.19))
    m.add('3589', .13, .042, 3.591, .2575, -16.7, .011, (.002,1.32), (74, 3216, 0, -4))
    m.add('0513', 27.41, .407, 1.21, .709, -14., -.243)
    m.print_take('deadbolt', 1.047, .44, 1.18)
    m = bank.mix(.981)
    m.add('2665', 2.661, 0., .65, .751, -5., -.491, (.002,.159))
    m.add('0513', 27.439, .329, .623, .739, -7., -.216, (.008,.158))
    m.print_take('selector', .66)


def foundry(bank):
    """只在对应楼层发声的装卸、浇注和报时。钟的泛音来自单次报时和大钟的最后一击。"""
    m = bank.mix(3.36)
    m.add('0359', .912, .014, 2.841, .369, -11., (-.44,.17), (.023,.453), (184, 5770, 2, -5))
    m.add('3589', .118, .294, 2.852, .26, -19., .421, (.005,.814), (683, 3580, .0, -5))
    m.add('0513', 25.972, .024, 1.276, .501, -7., .05, (.071,.338), (47, 1107, 8, -7))
    m.print_take('cargo', 1.16, .291)
    m = bank.mix(4.762)
    m.add('0503', 22.49, .0, 3.99, .491, -8., .04, (.434, 1.351), (49, 2205, -3, -1))
    m.add('0805', 24.746, .026, 2.6, .239, -13., (-.69,.317), (.223,2.247), (121, 4561, 0, -6))
    m.add('0805', 7.47, .581, 3.48, .42, -14., (.68,-.27), (.581,2.71), (105, 3802, 4, -5))
    m.add('2751', 10.468, .011, 4.61, 1., -7., .0, (.829,2.72), (47, 320, -2, -3))
    m.print_take('quench', 1.05, .481)
    # 把原曲里听到的 E、B 两音交给两个钟肩。源录音的相邻分音约为 540.3/810.3 和 580.1/870.0 Hz。
    # 取最后一击的完整衰减，左钟先发出 E4，三拍后右钟以 B3 回答。沿墙的反射留在对侧。
    m = bank.mix(9.81)
    m.add('0994', 37.641, .0, 9.7, 329.628/540.3, -4.6, -.436, (.009,1.47), (87,2973,2.9,-1.784))
    m.add('3446', .068, .002, 7.82, 493.883/1353.5, -9.6, -.377, (.003,1.94), (166,3420,1.,.9))
    m.add('3589', .139, .005, 1.69, .428, -21.7, -.486, (.002,1.19), (85,2317,1,-3))
    m.print_take('treble', .96, .537, .97)
    m = bank.mix(11.44)
    m.add('0994', 13.201, .0, 2.19, 246.942/580.1, -6.2, .383, (.008,1.25), (77,730,1.1,-2.7))
    m.add('0994', 37.644, .012, 11.22, 246.942/540.3, -6.7, .316, (.012,2.73), (64,2218,2.6,-.4))
    m.add('3446', .066, .001, 9.21, 369.994/1353.5, -8.8, .43, (.003,2.14), (57,2730,3.8,.75))
    m.add('3589', .139, .002, 1.89, .321, -23.3, .48, (.002,1.44), (58,1740,2.,-2.7))
    m.print_take('vespers', 1.15, .783, .87)
    # 主钟把左钟降低八度。到场后还有柱面反射，完整的衰减可以跨过最后一次吊链起升。
    m = bank.mix(13.16)
    m.add('0994', 37.646, .0, 13.122, 164.814/540.3, -4.7, .017, (.01,4.381), (45,2372,2.7,.9))
    m.add('3446', .063, .004, 12.272, 329.628/1353.5, -8.8, -.161, (.008,2.83), (43,2332,2.,-2.4))
    m.print_take('meridian', 1.104, .87, .72)


def main():
    """参数为单一本地素材库和交付目录。原始文件始终只读。"""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('recordings', type=Path, help='存放编号原录音的目录')
    parser.add_argument('output', type=Path, help='写入钟楼专用的 Ogg Vorbis 母带')
    args = parser.parse_args()
    library = Library(args.recordings, args.output)
    hoist(library)
    bridge(library)
    armillary(library)
    close(library)
    foundry(library)


if __name__ == '__main__':
    main()
