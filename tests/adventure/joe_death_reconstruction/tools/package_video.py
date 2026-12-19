"""Package the isolated Joe preview; never opens an audio or video device."""
import argparse
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

CONTACTS_FULL = (0, 2.4, 4.3, 4.5, 4.7, 5.0, 5.2, 5.8, 7.5)


def run(command):
    # 命令使用参数数组，避免 Windows 路径或文件名被 shell 解释。
    result = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if result.returncode:
        raise RuntimeError(f"Command failed ({result.returncode}):\n{result.stderr[-4000:]}")
    return result.stdout


def probe(path):
    return json.loads(run(["ffprobe", "-v", "error", "-show_streams", "-show_format",
                           "-of", "json", str(path)]))


def scale_filter(width, height):
    # 等比例缩放后补边，不拉伸棋盘或角色；输出尺寸均为偶数。
    return (f"scale={width}:{height}:force_original_aspect_ratio=decrease:"
            f"force_divisible_by=2:flags=lanczos,pad={width}:{height}:"
            "(ow-iw)/2:(oh-ih)/2,setsar=1")


def validate_video(path, width, height, frames, duration, fps):
    data = probe(path)
    video = next(s for s in data["streams"] if s["codec_type"] == "video")
    sound = next(s for s in data["streams"] if s["codec_type"] == "audio")
    if (video["codec_name"], video["width"], video["height"]) != ("h264", width, height):
        raise ValueError(f"Unexpected video format: {path.name}")
    if sound["codec_name"] != "aac" or int(sound["sample_rate"]) != 48000 or sound["channels"] != 2:
        raise ValueError(f"Unexpected audio format: {path.name}")
    if video.get("nb_frames", "N/A") != "N/A" and int(video["nb_frames"]) != frames:
        raise ValueError(f"Unexpected frame count: {path.name}")
    if abs(float(data["format"]["duration"]) - duration) > max(.06, 1 / fps):
        raise ValueError(f"Unexpected duration: {path.name}")
    data["format"]["filename"] = path.name  # 临时文件发布后改用同名交付文件定位。
    return {"file": path.name, "bytes": path.stat().st_size, "ffprobe": data}


def make_contacts(folder, sources, full, mobile, duration, fps):
    # 一张 JPEG 放同一时刻的原帧、全尺寸编码、手机版编码，共最多九张。
    folder.mkdir()
    records = []
    for number, full_time in enumerate(CONTACTS_FULL, 1):
        requested = full_time * duration / 8  # continue 明确按 final 时刻乘 5/8。
        index = min(len(sources) - 1, int(math.floor(requested * fps + .5)))
        resolved = index / fps  # 取最近的实际视频帧，而非假定任意秒都有整帧。
        name = f"contact_{number:02d}_t{resolved:06.3f}_f{index:04d}_SOURCE-FULL-MOBILE.jpg"
        chains = [f"[{i}:v]{scale_filter(534, 300)}[p{i}]" for i in range(3)]
        chains.append("[p0][p1][p2]hstack=inputs=3[out]")
        run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", str(sources[index]),
             "-ss", str(resolved), "-i", str(full), "-ss", str(resolved), "-i", str(mobile),
             "-filter_complex", ";".join(chains), "-map", "[out]", "-frames:v", "1",
             "-q:v", "2", str(folder / name)])
        records.append({"file": name, "final_reference_s": full_time, "requested_s": requested,
                        "resolved_s": resolved, "relative_frame": index, "source_file": sources[index].name})
    (folder / "CONTACTS.txt").write_text(
        "Panel order: SOURCE | FULL H264 | MOBILE H264. Each panel is 534 x 300.\n"
        "JPEGs are review aids; original PNGs remain the pixel reference.\n"
        "Continue requests are final reference times multiplied by 5/8.\n"
        "The JSON record lists requested and nearest-frame times.\n", encoding="utf-8")
    return records


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--frames", type=Path, required=True)
    parser.add_argument("--audio", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--variant", choices=("final", "continue"), default="final")
    parser.add_argument("--name", help="Output stem; defaults to the audio stem")
    parser.add_argument("--fps", type=float, default=30)
    parser.add_argument("--pattern", default="frame_%04d.png")
    parser.add_argument("--start-number", type=int, default=0)
    parser.add_argument("--mobile-mb", type=float, help="Decimal MB target; default 0.9 per 8 seconds")
    parser.add_argument("--contacts", action="store_true", help="Save up to nine source/full/mobile JPEG triptychs")
    parser.add_argument("--force", action="store_true", help="Explicitly replace this package's existing outputs")
    args = parser.parse_args()
    if not all(shutil.which(tool) for tool in ("ffmpeg", "ffprobe")):
        raise ValueError("ffmpeg and ffprobe must be on PATH")
    duration = 5.0 if args.variant == "continue" else 8.0
    if not math.isfinite(args.fps) or args.fps <= 0 or args.start_number < 0:
        raise ValueError("FPS must be positive and start-number must be nonnegative")
    count = int(round(duration * args.fps))  # 30 fps 时分别为 150 和 240 帧。
    if abs(count / args.fps - duration) > .00001:
        raise ValueError("Duration must contain a whole number of frames")
    pattern = re.fullmatch(r"([^/\\%]*)%0?(\d*)d([^/\\%]*)", args.pattern)
    if not pattern:
        raise ValueError("Pattern must be a filename with one integer placeholder, e.g. frame_%04d.png")
    sources = [args.frames / (args.pattern % i) for i in range(args.start_number, args.start_number + count)]
    matching = re.compile(re.escape(pattern[1]) + r"\d+" + re.escape(pattern[3]) + r"$")
    found = {p.name for p in args.frames.iterdir() if p.is_file() and matching.fullmatch(p.name)}
    if found != {p.name for p in sources} or not all(p.is_file() for p in sources):
        raise ValueError(f"Expected exactly {count} contiguous frames; use a clean final recording folder")
    audio_info = probe(args.audio)
    if abs(float(audio_info["format"]["duration"]) - duration) > 1 / args.fps:
        raise ValueError(f"Audio duration must match the {duration:g}-second variant")
    name = args.name or args.audio.stem
    if not name or Path(name).name != name or name in (".", ".."):
        raise ValueError("Name must be a simple filename stem")
    args.output_dir.mkdir(parents=True, exist_ok=True)
    names = [f"{name}_full.mp4", f"{name}_mobile.mp4", f"{name}_ffprobe.json"]
    if args.contacts:
        names.append(f"{name}_contacts")
    if not args.force and any((args.output_dir / part).exists() for part in names):
        raise FileExistsError("Outputs already exist; choose a new name or explicitly pass --force")
    target_bytes = int((args.mobile_mb if args.mobile_mb is not None else .9 * duration / 8) * 1_000_000)
    # 扣除 AAC 与容器预算；两遍编码控制平均码率，实际文件大小仍写入报告。
    bitrate = int((target_bytes - 28_000 * duration / 8) * 8 / duration - 96_000)
    if bitrate < 160_000:
        raise ValueError("Mobile target is too small for this preset")
    inputs = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-framerate", str(args.fps),
              "-start_number", str(args.start_number), "-i", str(args.frames / args.pattern)]
    video = ["-c:v", "libx264", "-preset", "medium", "-profile:v", "high", "-pix_fmt", "yuv420p"]
    timing = ["-frames:v", str(count), "-t", str(duration)]
    sound = ["-c:a", "aac", "-ar", "48000", "-ac", "2", "-af", "apad"]
    with tempfile.TemporaryDirectory(prefix=f".{name}_", dir=args.output_dir) as temp:
        work = Path(temp)  # 全部编码和验证先在临时目录完成，再发布输出。
        full, mobile = work / names[0], work / names[1]
        audio_inputs = inputs + ["-i", str(args.audio), "-map", "0:v:0", "-map", "1:a:0"]
        run(audio_inputs + ["-vf", scale_filter(1066, 600)] + video + ["-crf", "18"] + timing +
            sound + ["-b:a", "128k", "-movflags", "+faststart", str(full)])
        rate = ["-b:v", str(bitrate), "-passlogfile", str(work / "mobile_pass")]
        small = ["-vf", scale_filter(854, 480)] + video + rate + timing
        run(inputs + small + ["-pass", "1", "-an", "-f", "null", os.devnull])
        run(audio_inputs + small + ["-pass", "2"] + sound +
            ["-b:a", "96k", "-movflags", "+faststart", str(mobile)])
        report = {"variant": args.variant, "fps": args.fps, "frames": count, "duration_s": duration,
                  "source_frames": str(args.frames.resolve()), "source_audio": str(args.audio.resolve()),
                  "audio_probe": audio_info, "mobile_target_bytes": target_bytes,
                  "mobile_video_bitrate": bitrate, "contact_panel_order": ["SOURCE", "FULL", "MOBILE"],
                  "outputs": {"full": validate_video(full, 1066, 600, count, duration, args.fps),
                              "mobile": validate_video(mobile, 854, 480, count, duration, args.fps)}}
        if args.contacts:
            report["contacts"] = make_contacts(work / names[3], sources, full, mobile, duration, args.fps)
        (work / names[2]).write_text(json.dumps(report, indent=2), encoding="utf-8")
        for part in names:
            destination = args.output_dir / part
            if destination.is_dir():
                shutil.rmtree(destination)  # 只有显式 --force 才可能存在同名目录。
            os.replace(work / part, destination)
    print(json.dumps({"outputs": [str(args.output_dir / part) for part in names],
                      "mobile_bytes": report["outputs"]["mobile"]["bytes"]}, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, StopIteration) as error:
        raise SystemExit(f"Packaging failed: {error}")
