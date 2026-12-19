"""Check final full/mobile MP4 audio against its source OGG; never plays media."""
import argparse
from fractions import Fraction
import hashlib
import json
import math
from pathlib import Path
import shutil
import subprocess
import numpy as np

RATE = 48000  # 正式音轨采样率；相关分析保留逐采样精度。


def execute(command):
    result = subprocess.run(command, capture_output=True)
    if result.returncode:
        raise RuntimeError(result.stderr.decode("utf-8", errors="replace")[-3000:])
    return result.stdout


def probe(path):
    return json.loads(execute(["ffprobe", "-v", "error", "-show_streams", "-show_format",
                               "-of", "json", str(path)]))


def decode(path, rate=RATE):
    # 输出只进入内存，不打开声卡；浮点解码不会先把过载样本截成整数。
    raw = execute(["ffmpeg", "-nostdin", "-v", "error", "-i", str(path), "-map", "0:a:0",
                   "-ac", "2", "-ar", str(rate), "-c:a", "pcm_f32le", "-f", "f32le", "pipe:1"])
    sound = np.frombuffer(raw, dtype="<f4").reshape(-1, 2)
    if not len(sound) or not np.isfinite(sound).all():
        raise ValueError(f"Empty or non-finite decoded audio: {path}")
    return sound


def db(value):
    return round(20 * math.log10(max(float(value), 1e-10)), 4)


def sound_stats(sound, main_at):
    peaks = np.max(np.abs(sound), axis=1)  # 两声道任一峰值，避免单声道求和抵消。
    start = max(0, int((main_at - .12) * RATE))
    end = min(len(sound), int((main_at + .35) * RATE))
    local_peak = start + int(np.argmax(peaks[start:end]))
    index = int(np.argmax(peaks))
    rms = float(np.sqrt(np.mean(sound.astype(np.float64) ** 2)))
    return {"decoded_samples_per_channel": len(sound), "decoded_duration_s": len(sound) / RATE,
            "sample_peak_dbfs": db(peaks[index]), "global_peak_time_s": index / RATE,
            "clipped_samples": int(np.count_nonzero(np.abs(sound) >= 1.0)), "rms_dbfs": db(rms),
            "main_window_s": [start / RATE, end / RATE], "main_peak_time_s": local_peak / RATE,
            "main_peak_dbfs": db(peaks[local_peak]), "global_peak_near_main": start <= index < end}


def correlate(reference, encoded, event, search_ms):
    # 有效卷积只比较原始采样窗；正lag表示编码音轨相对源音轨延后。
    margin = int(round(search_ms * RATE / 1000))
    first, last = int((event - .08) * RATE), int((event + .37) * RATE)
    first = max(margin, first); last = min(last, len(reference), len(encoded) - margin)
    if last <= first:
        raise ValueError("Insufficient samples for an event correlation window")
    x = reference[first:last].astype(np.float64); x -= x.mean()
    y = encoded[first - margin:last + margin].astype(np.float64)
    energy = float(x @ x)
    if energy < 1e-12:
        raise ValueError("Source event window is silent")
    size = 1 << (len(y) + len(x) - 2).bit_length()
    convolution = np.fft.irfft(np.fft.rfft(y, size) * np.fft.rfft(x[::-1], size), size)
    numerator = convolution[len(x) - 1:len(y)]
    sums = np.r_[0., np.cumsum(y)]; squares = np.r_[0., np.cumsum(y * y)]
    variance = squares[len(x):] - squares[:-len(x)] - (sums[len(x):] - sums[:-len(x)]) ** 2 / len(x)
    values = numerator / np.sqrt(energy * np.maximum(variance, 1e-20))
    best = int(np.argmax(values)); lag = best - margin
    return {"window_s": [first / RATE, last / RATE], "lag_samples": lag,
            "lag_ms": round(lag * 1000 / RATE, 5), "correlation": round(float(values[best]), 6),
            "at_search_edge": best in (0, len(values) - 1)}


def inspect(path, main_at):
    metadata = probe(path); sound = decode(path)
    stats = sound_stats(sound, main_at)
    # 4倍重采样只作采样间过载估计，不冒充专用标准表的认证true-peak测量。
    oversampled = decode(path, RATE * 4)
    stats["oversampled_peak_4x_dbfs"] = db(np.max(np.abs(oversampled)))
    stats["oversampled_overload_samples"] = int(np.count_nonzero(np.abs(oversampled) >= 1.0))
    return {"file": str(path.resolve()), "bytes": path.stat().st_size,
            "sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "ffprobe": metadata,
            "audio": stats}, sound


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--full", type=Path, required=True)
    parser.add_argument("--mobile", type=Path, required=True)
    parser.add_argument("--source", type=Path, required=True, help="The exact OGG used by the packager")
    parser.add_argument("--variant", choices=("final", "continue"), required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--search-ms", type=float, default=80)
    parser.add_argument("--max-lag-ms", type=float, default=10)
    parser.add_argument("--min-correlation", type=float, default=.85)
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()
    if not all(shutil.which(tool) for tool in ("ffmpeg", "ffprobe")):
        raise ValueError("ffmpeg and ffprobe must be on PATH")
    if not (0 <= args.max_lag_ms < args.search_ms < 150 and 0 < args.min_correlation <= 1):
        raise ValueError("Require 0 <= max-lag-ms < search-ms < 150 and 0 < min-correlation <= 1")
    if args.output.suffix.lower() != ".json" or args.output.resolve() in {p.resolve() for p in (args.full, args.mobile, args.source)}:
        raise ValueError("Output must be a separate JSON report; media inputs are read-only")
    if args.output.exists() and not args.force:
        raise FileExistsError("Report exists; choose a new path or explicitly pass --force")
    continuing = args.variant == "continue"  # 两套事件均使用实际秒，不重映射音轨。
    duration, main_at = (5., 2.65) if continuing else (8., 4.4)
    event_times = [.25, 1.10, 2.65, 3.85, 4.40] if continuing else [.30, 2.20, 4.40, 5.80, 6.20]
    events = dict(zip(("brace", "restrike", "main", "ground", "poweroff"), event_times))
    checks = []  # 每项检查独立记录，失败时仍交付完整证据JSON。
    report = {"variant": args.variant, "duration_s": duration, "main_at_s": main_at,
              "scope": "Decoded audio and stream timing; visual event positions still require final-frame review.",
              "lag_sign": "Positive means encoded audio is late relative to source OGG.",
              "thresholds": {"duration_tolerance_s": .06, "lag_ms": args.max_lag_ms,
                             "search_ms": args.search_ms, "min_correlation": args.min_correlation},
              "media": {}, "checks": checks}
    reference = None
    for role, path in (("source", args.source), ("full", args.full), ("mobile", args.mobile)):
        item, sound = inspect(path, main_at); report["media"][role] = item
        audio = next(s for s in item["ffprobe"]["streams"] if s["codec_type"] == "audio")
        stats = item["audio"]
        flags = {"48k_stereo": int(audio["sample_rate"]) == RATE and audio["channels"] == 2,
                 "decoded_duration": abs(stats["decoded_duration_s"] - duration) <= .06,
                 "container_duration": abs(float(item["ffprobe"]["format"]["duration"]) - duration) <= .06,
                 "no_sample_clipping": stats["clipped_samples"] == 0,
                 "no_4x_estimated_overload": stats["oversampled_overload_samples"] == 0,
                 "largest_peak_near_main": stats["global_peak_near_main"]}
        mono = sound.mean(axis=1)  # 源音轨相位相容，以双声道均值做编码相关。
        if role == "source":
            flags["exact_source_samples"] = len(sound) == int(duration * RATE)
            reference = mono
        else:
            video = next(s for s in item["ffprobe"]["streams"] if s["codec_type"] == "video")
            expected_size = (1066, 600) if role == "full" else (854, 480)
            flags["h264_aac"] = video["codec_name"] == "h264" and audio["codec_name"] == "aac"
            flags["dimensions"] = (video["width"], video["height"]) == expected_size
            flags["30fps"] = abs(float(Fraction(video["avg_frame_rate"])) - 30) < .001
            flags["frame_count"] = int(video.get("nb_frames", "0")) == int(duration * 30)
            flags["audio_stream_duration"] = abs(float(audio.get("duration", "0")) - duration) <= .06
            flags["stream_starts_aligned"] = max(abs(float(s.get("start_time", "0"))) for s in (video, audio)) <= .01
            item["event_alignment"] = {name: correlate(reference, mono, at, args.search_ms) for name, at in events.items()}
            matches = list(item["event_alignment"].values())
            flags["event_correlation"] = all(m["correlation"] >= args.min_correlation for m in matches)
            flags["event_alignment"] = all(abs(m["lag_ms"]) <= args.max_lag_ms and not m["at_search_edge"] for m in matches)
            item["lag_spread_ms"] = round(max(m["lag_ms"] for m in matches) - min(m["lag_ms"] for m in matches), 5)
            item["main_peak_delta_ms"] = round((stats["main_peak_time_s"] - report["media"]["source"]["audio"]["main_peak_time_s"]) * 1000, 5)
        checks.extend({"media": role, "check": name, "passed": bool(passed)} for name, passed in flags.items())
    report["passed"] = all(check["passed"] for check in checks)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps({"passed": report["passed"], "report": str(args.output.resolve()),
                      "failed": [check for check in checks if not check["passed"]]}, indent=2))
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, RuntimeError, StopIteration) as error:
        raise SystemExit(f"Verification failed: {error}")
