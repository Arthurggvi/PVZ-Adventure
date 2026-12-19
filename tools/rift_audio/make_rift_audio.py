"""Rebuild the four 48 kHz Rift loops directly from the original AAC recordings.
Usage: python make_rift_audio.py SOURCE_DIRECTORY OUTPUT_DIRECTORY
Offline tools: Python 3, NumPy, FFmpeg (libvorbis, rubberband) and ffprobe.
"""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

import numpy as np

RATE = 48000
BPM = 131
BEATS = 32
LENGTH = round(RATE * 60 * BEATS / BPM)
FILES = dict(F="完整版", B="Bassline", D="鼓组", O="交响乐版本")
START = dict(F=290592, B=233313, D=278914, O=867553)
GAIN = dict(F=1., B=1.045, D=1.09, O=1.)
RAW = ["-f", "f32le", "-ar", str(RATE), "-ac", "2"]

def ff(args, data=None, capture=False):
    command = ["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "info" if capture else "error"] + args
    proc = subprocess.run(command, input=data, capture_output=True, timeout=100)
    if proc.returncode:
        raise RuntimeError(proc.stderr[-2000:].decode(errors="replace"))
    return proc.stderr.decode(errors="replace") if capture else proc.stdout

def pcm(data):
    return np.frombuffer(data, dtype="<f4").reshape(-1, 2)

def measure(samples):
    raw = np.ascontiguousarray(samples, dtype="<f4").tobytes()
    log = ff(RAW+["-i", "-", "-af", "loudnorm=print_format=json", "-f", "null", "-"], raw, True)
    stats = json.JSONDecoder().raw_decode(log[log.rfind("{"):])[0]
    return dict(lufs=float(stats["input_i"]), true_peak_dbtp=float(stats["input_tp"]),
                lra=float(stats["input_lra"]))

def db(value):
    return float(20*np.log10(max(float(value), 1e-12)))

def build(source, dest):
    dest.mkdir(parents=True, exist_ok=True)
    tracks, report = {}, {}
    for key, name in FILES.items():
        path = source / (name+".mp4")
        audio = pcm(ff(["-i", str(path), "-map", "0:a:0", *RAW, "-"]))
        start = START[key]
        s = np.where(np.max(np.abs(audio),axis=1)>.001)[0]
        record = dict(source=path.name, source_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                      source_samples=len(audio), source_peak_dbfs=db(np.abs(audio).max()),
                      source_clipped_values=int(np.count_nonzero(np.abs(audio)>=1)),
                      source_active_at_minus60=[int(s[0]),int(s[-1])], source_meter=measure(audio),
                      offset_samples=start-START["F"], source_start_sample=start,
                      source_bpm=134 if key=="O" else BPM, loop_start_sample=0,
                      loop_end_sample=LENGTH, loop_samples=LENGTH, bpm=BPM, beats_per_bar=4,
                      phrase_bars=[0,4,8], channels=2, sample_rate=RATE)
        if key=="O":
            # Stretch only the selected phrase plus context, keeping pitch and stereo coupling.
            preroll=2*RATE
            region=audio[start-preroll:start+round(LENGTH*131/134)+preroll]
            stretched=pcm(ff(RAW+["-i","-","-af","rubberband=tempo=0.9776119402985075:pitch=1:channels=together:transients=crisp",*RAW,"-"],region.tobytes()))
            start=round(preroll*134/131)
            audio=stretched
            # Select a quiet stereo zero crossing within two milliseconds of the mapped downbeat.
            radius=96
            candidates=audio[start-radius:start+radius+1]
            shift=int(np.argmin(np.max(np.abs(candidates),axis=1)))-radius
            start+=shift
            record["stretched_cut_adjustment_samples"]=shift
            record["source_end_sample"]=START[key]+round((LENGTH+shift)*131/134)
            record["transition_mode"]="pitch-preserved 134 to 131; 1 bar into D; enter on bar 1 or 5; 2-bar smoothstep from D to 0.70 O"
        else:
            record["source_end_sample"]=start+LENGTH
        record["coherent_with_F"]=(key!="O")
        end=start+LENGTH
        loop=audio[start:end].copy()
        # Replace only the final 12 ms with a ramp into the real pre-downbeat ambience.
        seam=576
        ramp=(.5-.5*np.cos(np.linspace(0,np.pi,seam)))[:,None]
        loop[-seam:]=loop[-seam:]*(1-ramp)+audio[start-seam:start]*ramp
        if key=="O":
            # Neutralize Vorbis boundary padding inside the pre-attack (2.5 ms per side).
            taper=(.5-.5*np.cos(np.linspace(0,np.pi,120)))[:,None]
            loop[:120]*=taper
            loop[-120:]*=taper[::-1]
        tracks[key]=loop
        report[key]=record
    gain_db=-17.0-measure(tracks["F"])["lufs"]
    for key,loop in tracks.items():
        adjustment=gain_db + db(GAIN[key])
        if key=="O":
            adjustment=-17.1-measure(loop)["lufs"]
        gain=10**(adjustment/20)
        path=dest/("rift_"+key.lower()+".ogg")
        ff(RAW+["-i","-","-map_metadata","-1","-c:a","libvorbis","-q:a","5.5","-y",str(path)],(loop*gain).astype("<f4").tobytes())
        decoded=pcm(ff(["-i",str(path),*RAW,"-"]))
        if len(decoded)!=LENGTH:
            raise ValueError(f"{key} decoded {len(decoded)} frames, expected {LENGTH}")
        tracks[key]=decoded
        report[key].update(gain_db=round(adjustment,4), meter=measure(decoded), bytes=path.stat().st_size,
                           mono_level_change_db=round(db(np.std(decoded.mean(1))/np.std(decoded)),3),
                           boundary_step_dbfs=round(db(np.abs(decoded[0]-decoded[-1]).max()),2))
    for case,weights in dict(route=(1,.2,0,0), shop=(1,.35,0,0), forge=(1,.055,0,0),
                             preparation=(1,.70,0,0),BD=(1,1,0,0),mid_F=(.5,.5,.5,0),
                             mid_O=(0,.5,0,.35), boss=(0,0,0,.70), victory=(1,.18,0,0)).items():
        mix=sum(tracks[k]*v for k,v in zip("BDFO",weights))
        report[case]=dict(weights_BDFO=weights, meter=measure(mix))
    (dest/"audio_metrics.json").write_text(json.dumps(report,indent=2,ensure_ascii=False),encoding="utf-8")

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path)
    parser.add_argument("dest",type=Path)
    args=parser.parse_args()
    build(args.source,args.dest)
