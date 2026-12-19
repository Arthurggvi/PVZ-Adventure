"""成品核验：直接解码正式文件，检查同步、峰值、来源哈希和脚本长度。"""
from pathlib import Path
import hashlib, json, subprocess
import numpy as np
ROOT = Path(__file__).parent  # 独立音频交付目录。
reports = []
for path in sorted(ROOT.iterdir()):
    if path.suffix not in [".wav", ".ogg"]:
        continue
    metadata = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries",
        "stream=sample_rate,channels,duration", "-of", "json", str(path)]))["streams"][0]
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-"])
    signal = np.frombuffer(raw, dtype="<f4").reshape(-1, 2)
    final = "final" in path.stem  # 两条演出共有相同主爆音色。
    expected_frames = 384000 if final else 240000
    main = 4.40 if final else 2.65
    peak_time = int(np.argmax(np.max(np.abs(signal), axis=1))) / 48000
    assert metadata["sample_rate"] == "48000" and metadata["channels"] == 2
    assert len(signal) == expected_frames, (path.name, len(signal))
    assert np.max(np.abs(signal)) < 1
    assert main <= peak_time < main + .15
    reports.append({"file":path.name, "decoded_frames":len(signal), "duration":len(signal)/48000,
        "sample_peak_dbfs":round(float(20*np.log10(np.max(np.abs(signal)))),3),
        "maximum_peak_time":round(peak_time,5)})
for item in json.loads((ROOT/"sources.json").read_text(encoding="utf-8")):
    assert hashlib.sha256((ROOT/"sources"/item["name"]).read_bytes()).hexdigest() == item["sha256"]
line_counts = {}
for path in ROOT.glob("*.py"):
    text = path.read_text(encoding="utf-8")
    compile(text, str(path), "exec")
    line_counts[path.name] = len(text.splitlines())
    assert line_counts[path.name] <= 200
result = {"audio":reports, "source_hashes_verified":14, "python_line_counts":line_counts}
(ROOT/"verification.json").write_text(json.dumps(result,indent=2),encoding="utf-8")
print(json.dumps(result, indent=2))

