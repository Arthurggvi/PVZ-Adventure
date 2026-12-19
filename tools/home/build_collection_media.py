"""烘焙海滨家园电子设备和乐器的原创低带宽音画。"""
import argparse
import math
from pathlib import Path
import subprocess

import numpy as np
from PIL import Image, ImageDraw


FPS = 24
SECONDS = 2
SIZE = (128, 96)
RATE = 24000
TAU = math.tau


def coast(frame):
    """灯塔、浪尖和帆船在同一周期内回到初始构图。"""
    t = frame * TAU / (FPS * SECONDS)
    image = Image.new("RGB", SIZE, "#efb386")
    art = ImageDraw.Draw(image)
    for y in range(52):
        light = y / 52
        art.line((0, y, 127, y), tuple(round(a + (b - a) * light)
                 for a, b in zip((42, 82, 109), (248, 173, 128))))
    art.ellipse((18, 21, 39, 42), fill="#ffdc9c")
    for x, y in ((17, 13), (57, 21), (102, 14), (81, 30)):
        art.line((x, y, x + 12, y), "#eec1aa")
    art.polygon([(0, 48), (18, 43), (39, 48), (54, 43), (72, 49), (127, 51), (127, 65), (0, 65)], fill="#546671")
    for y in range(52, 96):
        fade = (y - 52) / 43
        art.line((0, y, 127, y), tuple(round(a + (b - a) * fade)
                 for a, b in zip((89, 147, 148), (20, 79, 93))))
    for row in range(13):
        y = 55 + row * 3
        for index in range(9):
            x = (index * 19 + row * 11 + round(4 * math.sin(t + row / 2 + index))) % 129
            color = ("#68a5a2", "#9bc5b8", "#4b9295")[index % 3]
            art.line((x, y, x + (3 if row < 5 else 6), y), color)
    art.polygon([(83, 57), (87, 51), (94, 53), (103, 50), (114, 56), (127, 58), (127, 75), (101, 70)], fill="#283c46")
    art.polygon([(91, 55), (94, 33), (101, 33), (104, 55)], fill="#efe1bc")
    art.rectangle((94, 39, 101, 43), fill="#b85148")
    art.rectangle((93, 48, 102, 51), fill="#bc5b48")
    art.rectangle((93, 28, 102, 33), fill="#ffdd89", outline="#864e44")
    art.polygon([(91, 28), (97, 23), (103, 28)], fill="#a34543")
    if math.cos(t) > -.35:
        beam = Image.new("RGBA", SIZE)
        ImageDraw.Draw(beam).polygon([(94, 31), (35, 24 + round(math.sin(t) * 6)), (33, 35), (94, 32)], fill=(255, 232, 137, 42))
        image.paste(beam, (0, 0), beam)
    sail_x = 44 + round(math.sin(t) * 6)
    sail_y = 68 + round(math.cos(t) * 1)
    art.polygon([(sail_x - 7, sail_y), (sail_x + 14, sail_y),
                 (sail_x + 10, sail_y + 3), (sail_x - 4, sail_y + 3)], fill="#5c3d3c")
    art.line((sail_x + 3, sail_y - 14, sail_x + 3, sail_y), "#533e3e")
    art.polygon([(sail_x + 2, sail_y - 13), (sail_x - 6, sail_y - 2), (sail_x + 2, sail_y - 2)], fill="#fff0ce")
    art.polygon([(sail_x + 4, sail_y - 9), (sail_x + 10, sail_y - 2), (sail_x + 4, sail_y - 2)], fill="#cf7759")
    for phase, x, y in ((0, 60, 26), (.9, 71, 21)):
        dx = round(math.sin(t + phase) * 4)
        wing = round(2 * math.sin(2 * t + phase))
        art.line((x - 3 + dx, y + wing, x + dx, y, x + 3 + dx, y + wing), "#405365")
    art.polygon([(0, 83), (11, 80), (19, 86), (31, 91), (30, 96), (0, 96)], fill="#233745")
    art.line((0, 85, 8, 82, 14, 86, 18, 88), "#647c79")
    return image


def arcade(frame):
    """原创投币机演示，海港拾贝的两秒循环。"""
    t = frame * TAU / (FPS * SECONDS)
    image = Image.new("RGB", SIZE, "#142e3b")
    art = ImageDraw.Draw(image)
    art.rectangle((7, 5, 120, 90), outline="#62b9a6")
    art.rectangle((10, 17, 117, 86), fill="#264b56")
    art.text((13, 7), "TIDE RUN", fill="#fce394")
    art.text((84, 7), "DEMO", fill="#9bccbc")
    for row in range(19, 85, 8):
        art.line((11, row, 116, row), "#305961")
    for x, y in ((23, 36), (92, 27), (59, 55), (41, 74), (99, 69)):
        art.rectangle((x - 5, y, x + 8, y + 6), fill="#1b7475")
        art.line((x - 5, y, x + 7, y), "#6ac2ab")
        art.point((x + 2, y + 3), "#a1d1a4")
    for index in range(5):
        x = 18 + index * 21
        y = 58 + round(6 * math.cos(t + index))
        art.polygon([(x - 3, y + 2), (x - 3, y - 1), (x, y - 3),
                     (x + 3, y - 1), (x + 3, y + 2)], fill="#edbb76")
        art.line((x, y - 2, x, y + 1), "#c17c50")
    player = 63 + round(40 * math.sin(t))
    art.polygon([(player - 6, 78), (player, 68), (player + 6, 78),
                 (player + 3, 82), (player - 3, 82)], fill="#ffda8f")
    art.rectangle((player - 2, 73, player + 2, 77), fill="#ce6f62")
    return image


def computer(frame):
    """复古电脑的港口观测图，刻度和值随两秒周期平滑刷新。"""
    t = frame * TAU / (FPS * SECONDS)
    image = Image.new("RGB", SIZE, "#162c38")
    art = ImageDraw.Draw(image)
    art.rectangle((6, 7, 121, 88), outline="#8ab5ba")
    art.rectangle((7, 8, 120, 17), fill="#5e9a9b")
    art.text((11, 8), "HARBOR LOG", fill="#f5e5bc")
    art.text((12, 22), "TIDE STATION 02", fill="#9eceb6")
    for y in range(41, 77, 7):
        art.line((13, y, 114, y), "#254753")
    for x in range(14, 115, 10):
        art.line((x, 39, x, 71), "#254753")
    trace = [(x, 55 + round(9 * math.sin(x * .087 + t))) for x in range(15, 113)]
    art.line(trace, "#e7bc75", width=1)
    indicator = 30 + round(18 * (math.sin(t) + 1))
    art.rectangle((13, 77, 80, 81), outline="#487878")
    art.rectangle((14, 78, 14 + indicator / 2, 80), fill="#83c1a7")
    art.text((88, 76), "SYNC", fill="#a6cbbb")
    return image


def encode(output, args, payload):
    """只保留最终的音视频文件，进程失败返回编码器的有限错误。"""
    result = subprocess.run(["ffmpeg", "-hide_banner", "-v", "error", "-y", *args, str(output)],
                            input=payload, capture_output=True, timeout=24)
    if result.returncode:
        raise RuntimeError(result.stderr.decode("utf-8", "replace")[-2200:])


def videos(dest):
    for title, paint in (("coast", coast), ("arcade", arcade), ("computer", computer)):
        raw = b"".join(paint(frame).resize((256, 192), Image.Resampling.NEAREST).tobytes()
                       for frame in range(FPS * SECONDS))
        encode(dest / f"{title}.ogv", ["-f", "rawvideo", "-pixel_format", "rgb24",
               "-video_size", "256x192", "-framerate", str(FPS), "-i", "-", "-an",
               "-c:v", "libtheora", "-q:v", "6", "-threads", "2"], raw)


def note(t, freq, weights, decay, vibrato=0., attack=.006):
    """根据实际泛音和衰减构成具有独立触感的可听音色。"""
    phase = TAU * freq * t + vibrato * np.sin(TAU * 5.4 * t)
    wave = np.zeros_like(t)
    for harmonic, weight in enumerate(weights, 1):
        wave += weight * np.sin(phase * harmonic) * np.exp(-t * (1 + (harmonic - 1) * .26) / decay)
    return wave * (1 - np.exp(-t / attack))


def mix_note(track, at, end, freq, weights, decay, vibrato=0., attack=.006, gain=1.):
    start = round(at * RATE)
    stop = min(len(track), round(end * RATE))
    t = np.arange(stop - start) / RATE
    envelope = np.clip((t[-1] - t) / .065, 0., 1.)
    track[start:stop] += gain * note(t, freq, weights, decay, vibrato, attack) * envelope


def tune(style):
    """短弹奏与提示曲，基频、泛音、包络和节奏随乐器变化。"""
    profile = {
        "grand_piano": ((1, .35, .22, .10, .074), .50, .003, .004),
        "upright_piano": ((1, .62, .37, .20, .088), .275, .016, .003),
        "acoustic_guitar": ((1, .57, .28, .26, .14, .11), .30, .021, .002),
        "electric_guitar": ((1, .44, .51, .18, .24, .10, .07), .44, .060, .006),
        "violin": ((1, .69, .49, .38, .29, .16), .72, .38, .058),
        "electronic_keyboard": ((1, .095, .285, .12, .29), .47, .012, .026),
        "accordion": ((1, .48, .72, .25, .33, .18), .71, .045, .048),
        "stereo": ((1, .20, .13, .08, .10), .36, .065, .028),
        "gramophone": ((1, .32, .23, .089), .28, .12, .017),
        "floor_speaker": ((1, .30, .27, .22, .14), .29, .035, .012),
    }
    track = np.zeros(round(1.44 * RATE))
    if style == "drum_kit":
        random = np.random.default_rng(814)
        for time, kind in ((.0, "kick"), (.21, "hat"), (.37, "snare"), (.61, "tom"), (.84, "kick")):
            start = round(time * RATE)
            t = np.arange(6400) / RATE
            white = random.normal(0, .65, len(t))
            high = np.diff(white, prepend=white[0])
            if kind in ("kick", "tom"):
                base = 48 if kind == "kick" else 106
                phase = TAU * (base * t + 57 * .038 * (1 - np.exp(-t / .038)))
                hit = np.sin(phase) * np.exp(-t / .074) + high * .13 * np.exp(-t / .008)
            elif kind == "hat":
                hit = .36 * high * np.exp(-t / .041)
            else:
                hit = (.53 * high + .35 * np.sin(TAU * 172 * t)) * np.exp(-t / .058)
            track[start:start+len(t)] += hit
        return track
    weights, decay, vibrato, attack = profile[style]
    if style in ("grand_piano", "upright_piano", "acoustic_guitar", "accordion"):
        pitches = (130.81, 196., 246.94, 329.63, 392.)
        spacing = .031 if style == "accordion" else (.046 if style == "acoustic_guitar" else .067)
        for index, pitch in enumerate(pitches):
            mix_note(track, index * spacing, 1.38, pitch, weights, decay, vibrato, attack, .8)
            if style in ("acoustic_guitar", "accordion"):
                mix_note(track, index * spacing, 1.38, pitch * 1.004, weights, decay, vibrato, attack, .29)
    else:
        notes = (293.66, 349.23, 440., 392.) if style == "violin" else (196., 293.66, 392., 329.63)
        if style in ("gramophone", "stereo", "floor_speaker"):
            notes = (261.63, 329.63, 392., 523.25)
        for i, freq in enumerate(notes):
            mix_note(track, .24 * i, min(1.41, .24 * i + (.32 if style == "violin" else .55)),
                     freq, weights, decay, vibrato, attack, .92)
        if style in ("stereo", "floor_speaker", "gramophone"):
            mix_note(track, .0, .49, 130.81 if style == "gramophone" else 98., weights, decay, vibrato, attack, .30)
            mix_note(track, .48, 1.21, 146.83, weights, decay, vibrato, attack, .36)
    if style == "electric_guitar":
        track = np.tanh(track * 1.76)
        track[1400:] += track[:-1400] * .19
    if style == "gramophone":
        random = np.random.default_rng(403)
        time = np.arange(len(track)) / RATE
        track += random.normal(0., .008, len(track)) * np.minimum(1., time * 15.) * np.clip((1.40-time)*16, 0, 1)
    return track


def sounds(dest):
    styles = ("grand_piano", "upright_piano", "acoustic_guitar", "electric_guitar", "violin",
              "drum_kit", "electronic_keyboard", "accordion", "stereo", "gramophone", "floor_speaker")
    for style in styles:
        rendered = tune(style)
        samples = (rendered * (.76 * 32767 / max(abs(rendered)))).astype("<i2")
        encode(dest / f"{style}.ogg", ["-f", "s16le", "-ar", str(RATE), "-ac", "1",
               "-i", "-", "-c:a", "libvorbis", "-q:a", "4", "-threads", "2"], samples.tobytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="只写入该目录")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    videos(args.output)
    sounds(args.output)
    print("媒体总字节", sum(path.stat().st_size for path in args.output.iterdir() if path.suffix in (".ogg", ".ogv")))


if __name__ == "__main__":
    main()
