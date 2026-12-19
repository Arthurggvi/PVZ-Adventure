"""音频处理工具：加工公开素材及项目既有音效，不向声卡输出。"""
from pathlib import Path
import subprocess
import numpy as np

RATE = 48000  # 统一采样率。
ROOT = Path(__file__).parent  # 所有中间文件及成品均限于本目录。
CACHE = {}  # 解码后的单声道素材，避免重复调用解码器。

def read(name, trim=True):
    key = (name, trim)
    if key not in CACHE:
        path = ROOT / "sources" / name
        raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path),
                                      "-f", "f32le", "-ac", "1", "-ar", str(RATE), "-"])
        data = np.frombuffer(raw, dtype="<f4").astype(np.float64)
        data -= np.mean(data)
        if trim:
            energy = np.convolve(data * data, np.ones(240) / 240, mode="valid")
            audible = np.flatnonzero(energy > max(1e-8, np.max(energy) * .20))
            if len(audible):
                data = data[max(0, audible[0] - 96):]
        data /= max(.001, np.max(np.abs(data)))
        CACHE[key] = data
    return CACHE[key].copy()

def band(data, low=35, high=7000):
    padding = 2048  # 滤波缓冲，减轻首尾环绕。
    signal = np.pad(data, (padding, padding))
    frequencies = np.fft.rfftfreq(len(signal), 1 / RATE)
    response = 1 / np.sqrt(1 + (frequencies / high) ** 8)
    response *= (frequencies / max(1, low)) ** 2 / np.sqrt(1 + (frequencies / max(1, low)) ** 4)
    return np.fft.irfft(np.fft.rfft(signal) * response, n=len(signal))[padding:-padding]

def fade(data, attack=.005, release=.045):
    data = data.copy()
    first, last = min(int(attack * RATE), len(data)), min(int(release * RATE), len(data))
    if first:
        data[:first] *= np.linspace(0, 1, first)
    if last:
        data[-last:] *= np.linspace(1, 0, last)
    return data

def clip(name, speed=1, length=None, start=0, low=35, high=7000, trim=True):
    data = read(name, trim)[int(start * RATE):]
    positions = np.arange(0, len(data) - 1, speed)
    data = np.interp(positions, np.arange(len(data)), data)
    if length is not None:
        data = data[:int(length * RATE)]
    data = band(data, low, high)
    data /= max(.001, np.max(np.abs(data)))
    return fade(data)

def motor(name, duration, initial=.8, final=.45, start=2, low=70, high=4200):
    source = read(name, False)
    times = np.linspace(0, 1, int(duration * RATE))
    positions = start * RATE + np.cumsum(initial + (final - initial) * times)
    data = np.interp(positions, np.arange(len(source)), source)
    data = band(data, low, high)
    data *= .23 / max(.005, np.sqrt(np.mean(data * data)))
    return fade(data, .035, .025)

def loop(data, duration, crossfade=.07):
    count = int(duration * RATE)
    overlap = min(int(crossfade * RATE), len(data) // 3)
    result = data.copy()
    while len(result) < count:
        blend = np.linspace(0, 1, overlap)
        result[-overlap:] = result[-overlap:] * (1 - blend) + data[:overlap] * blend
        result = np.concatenate((result, data[overlap:]))
    return fade(result[:count], .02, .04)

def envelope(data, points):
    positions = np.linspace(0, 1, len(data))
    return data * np.interp(positions, [p[0] for p in points], [p[1] for p in points])

class Mixer:
    def __init__(self, duration):
        self.data = np.zeros((int(duration * RATE), 2), dtype=np.float64)
        self.events = []

    def add(self, label, at, data, gain=1, pan=0, room=.05):
        data = data * gain
        start = round(at * RATE)
        length = min(len(data), len(self.data) - start)
        if length <= 0:
            return
        for channel, level in enumerate((np.sqrt((1 - pan) / 2), np.sqrt((1 + pan) / 2))):
            self.data[start:start + length, channel] += data[:length] * level
        for delay, direction, wet in [(.043, -.35, room), (.079, .38, room * .68)]:
            offset = start + round(delay * RATE)
            length = min(len(data), len(self.data) - offset)
            if length > 0:
                self.data[offset:offset + length, 0] += data[:length] * wet * (1 - direction)
                self.data[offset:offset + length, 1] += data[:length] * wet * (1 + direction)
        self.events.append({"name": label, "time": at, "duration": len(data) / RATE, "gain": gain})

    def export(self, name):
        peak = np.max(np.abs(self.data))
        self.data *= (10 ** (-1.8 / 20)) / max(.001, peak)
        tail = min(int(.08 * RATE), len(self.data))
        self.data[-tail:] *= np.linspace(1, 0, tail)[:, None]
        pcm = (np.clip(self.data, -1, 1) * 32767).astype("<i2").tobytes()
        path = ROOT / (name + ".wav")
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(RATE),
                        "-ac", "2", "-i", "-", "-c:a", "pcm_s16le", str(path)], input=pcm, check=True)
        for suffix, codec, quality in [(".ogg", "libvorbis", "6"), (".mp3", "libmp3lame", "3")]:
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(path), "-c:a", codec,
                            "-q:a", quality, "-ar", str(RATE), str(ROOT / (name + suffix))], check=True)
        return {"name": name, "duration": len(self.data) / RATE, "events": self.events}
