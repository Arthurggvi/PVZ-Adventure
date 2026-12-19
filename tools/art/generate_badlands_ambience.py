"""Deterministic synthetic canyon ambience. No external samples or runtime DSP."""
from pathlib import Path
import subprocess
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[2] / "assets/adventure/wonderland/battle/badlands"
RATE = 24000
RNG = np.random.default_rng(81214)

def noise(seconds, lo, hi, tilt=0.0):
    n = int(RATE * seconds)
    f = np.fft.rfftfreq(n, 1 / RATE)
    spec = RNG.normal(size=len(f)) + 1j * RNG.normal(size=len(f))
    band = (1 - np.exp(-(f / lo) ** 4)) * np.exp(-(f / hi) ** 2)
    band *= (1 + f / 180) ** tilt
    x = np.fft.irfft(spec * band, n)
    return x / max(x.std(), 1e-8)

def write(name, signal):
    out = np.asarray(signal)
    data = np.clip(out, -0.98, 0.98)
    channels = 1 if data.ndim == 1 else data.shape[1]
    with wave.open(str(ROOT / name), "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((data * 32767).astype("<i2").tobytes())
    if name.endswith("_loop.wav"):
        src = ROOT / name
        out_path = src.with_suffix(".ogg")
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(src),
                        "-c:a", "libvorbis", "-q:a", "4", str(out_path)], check=True)
        src.unlink()

def main():
    ROOT.mkdir(parents=True, exist_ok=True)
    t = np.arange(RATE * 16) / RATE
    # Periodic FFT synthesis and integer-period modulation eliminate loop seams.
    modulation = 0.82 + 0.14 * np.sin(2 * np.pi * t / 8) + 0.04 * np.sin(2 * np.pi * t / 2)
    body = 0.078 * noise(16, 42, 520, -0.5)
    air = 0.042 * noise(16, 250, 2600, -0.3)
    whine = 0.013 * noise(16, 650, 1050)
    wind = (body + air + whine) * modulation
    stereo = np.column_stack((wind + 0.018 * noise(16, 80, 1300),
                              wind + 0.018 * noise(16, 80, 1300)))
    write("wind_loop.wav", stereo)
    grit = 0.072 * noise(16, 650, 6500, 0.1)
    grains = (0.35 + 0.65 * (0.5 + 0.5 * np.sin(2*np.pi*t/2)) ** 2)
    write("grit_loop.wav", np.column_stack((grit * grains,
          np.roll(grit, 103) * np.roll(grains, 500))))
    # Three damped irregular iron rattles, not a musical bell.
    t = np.arange(RATE * 2) / RATE
    rattle = np.zeros_like(t)
    for onset in [0.12, 0.26, 0.49, 0.71]:
        u = np.maximum(t - onset, 0)
        tone = sum(np.sin(2*np.pi*f*u)*a for f,a in [(467,0.05),(971,0.045),(1833,0.02),(2849,0.012)])
        rattle += tone * np.exp(-u*22) * (t >= onset) * (1-np.exp(-u*900))
    write("fence_rattle.wav", rattle + noise(2,600,5000)*0.008*np.exp(-t*5))
    # Brief bark/wood crack followed by a grainy scrape.
    crack = np.zeros_like(t)
    n = noise(2, 200, 5400)
    for onset in [0.12,0.19,0.33]:
        u = np.maximum(t-onset,0)
        crack += n * 0.085 * np.exp(-u*45) * (t>=onset) * (1-np.exp(-u*1000))
    write("dry_twig.wav", crack)

if __name__ == "__main__":
    main()
