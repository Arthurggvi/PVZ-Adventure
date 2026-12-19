"""离线验证时长、响度、真峰、动态及事件能量；不播放。"""
from pathlib import Path
import json, re, subprocess
import numpy as np
from audio_lib import ROOT, RATE, band

def db(value):
    return float(20 * np.log10(max(1e-10, value)))

reports = []
for record in json.loads((ROOT / "timeline.json").read_text(encoding="utf-8")):
    path = ROOT / (record["name"] + ".wav")
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-"])
    signal = np.frombuffer(raw, dtype="<f4").reshape(-1, 2).astype(np.float64)
    loudness = subprocess.run(["ffmpeg", "-hide_banner", "-i", str(path), "-af",
        "loudnorm=I=-16:TP=-1:LRA=11:print_format=json", "-f", "null", "-"],
        capture_output=True, text=True, check=True).stderr
    measure = json.loads(re.search(r'\{\s*"input_i".*?\}', loudness, re.S).group(0))
    times = record["timeline"]
    def window(at, duration):
        data = signal[round(at * RATE):round((at + duration) * RATE)]
        return {"peak_dbfs": round(db(np.max(np.abs(data))), 2),
                "rms_dbfs": round(db(np.sqrt(np.mean(data * data))), 2)}
    rms = np.sqrt(np.mean(signal * signal))
    mono = signal.mean(axis=1)
    phone = band(mono, 250, 4000)
    entry = {"name":record["name"], "sample_rate":RATE, "channels":2,
             "duration_seconds":len(signal) / RATE, "sample_peak_dbfs":round(db(np.max(np.abs(signal))), 2),
             "true_peak_dbtp":float(measure["input_tp"]), "integrated_lufs":float(measure["input_i"]),
             "loudness_range_lu":float(measure["input_lra"]), "rms_dbfs":round(db(rms), 2),
             "crest_db":round(db(np.max(np.abs(signal))) - db(rms), 2),
             "stereo_correlation":round(float(np.corrcoef(signal.T)[0, 1]), 4),
             "phone_band_energy_fraction":round(float(np.mean(phone * phone) / np.mean(mono * mono)), 4),
             "pre_main":window(0, times["main"] - .015),
             "main_150ms":window(times["main"], .15),
             "body_contact_150ms":window(times["bodyresolved"], .15),
             "last_80ms":window(times["end"] - .08, .08),
             "events":{key:window(value, .10) for key,value in times.items() if key != "end"}}
    reports.append(entry)
(ROOT / "audio_metrics.json").write_text(json.dumps(reports, indent=2), encoding="utf-8")
print(json.dumps(reports, indent=2))

