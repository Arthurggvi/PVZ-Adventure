"""乔死亡机械灾难重建：有目的的失速、断路、重燃、断裂、单一主爆、落地和停机。"""
import json
import shutil
from pathlib import Path
import numpy as np
from audio_lib import ROOT, RATE, Mixer, clip, motor, loop, envelope

TIMES = {
    name: {"brace": .45, "coupling_open": 2.85, "restrike": 3.05,
        "shoulder_release": 3.55, "spine_release": 4.65, "main": 6.65,
        "bodyresolved": 8.05, "poweroff": 10.30, "end": 11.60}
    for name in ("joe_death_final", "joe_death_continue")
}

def prepare_project_sources():
    project = ROOT.parents[3]  # tests/adventure/joe_death_reconstruction/audio 的项目根。
    folder = project / "assets/adventure/zombies/arbiter_x/audio"
    for source, target in [("impact_explosion.ogg", "project_impact.ogg"),
                           ("touchdown_scrape.ogg", "project_scrape.ogg")]:
        destination = ROOT / "sources" / target
        if not destination.exists():
            shutil.copyfile(folder / source, destination)

def make(name, times):
    mix = Mixer(times["end"])
    coupling, arc, shoulder, spine = (times[key] for key in
                                     ("coupling_open", "restrike", "shoulder_release", "spine_release"))
    main, ground, off = (times[key] for key in ("main", "bodyresolved", "poweroff"))
    # 失速：实录电机频率逐渐下降，扭矩颗粒增大，断路瞬间切开。
    load = motor("motor_struggle.mp3", coupling - .025, .84, .48, 23.4, 70, 3400)
    load = envelope(load, [(0, .42), (.35, .75), (.78, 1), (1, .94)])
    mix.add("motor_load_stall", 0, load, .34, -.12, .035)
    undercurrent = motor("motor_run.mp3", main - .11, .61, .43, 2, 70, 1800)
    undercurrent = envelope(undercurrent, [(0, .15), (.45, .38), (.85, .80), (1, 1)])
    mix.add("strained_motor_core", .01, undercurrent, .16, 0, .035)
    mix.add("brace_lock", times["brace"], clip("lightclunk1.wav", .65, .40), .37, -.2)
    mix.add("brace_weight", times["brace"] + .014, clip("clank1.wav", .55, .43, high=2400), .24, -.12)
    # 拉开接头有短拖拽和清楚的卡扣；让其与电弧重燃产生可辨别的空隙。
    mix.add("coupling_pull", max(0, coupling - .34),
            clip("mechanical1.wav", .55, .34, .12, 160, 3600), .24, .18)
    mix.add("coupling_latch_open", coupling, clip("lightclunk2.wav", .69, .18, high=5200), .46, .22)
    mix.add("coupling_metal_release", coupling + .018,
            clip("mechanical2.wav", .73, max(.03, arc - coupling - .025), high=3800), .22, .18)
    # 真实雅各布天梯放电；先猛然跨隙，随后成为持续升压的失稳电弧。
    arcjet = clip("zap.mp3", .83, .52, .22, high=5800)
    arcjet = np.tanh(arcjet * 3.8) / np.tanh(3.8)
    mix.add("arc_restrike", arc, arcjet, .36, .18, .055)
    span = main - arc - .12
    arcbed = loop(clip("zap.mp3", .72, .98, .15, 150, 4900), span)
    arcbed = np.tanh(arcbed * 3) / np.tanh(3)
    arcbed = envelope(arcbed, [(0, .24), (.25, .42), (.70, .77), (1, 1)])
    grain = np.arange(len(arcbed)) / RATE
    arcbed *= .85 + .15 * np.sin(2 * np.pi * (7 * grain + 1.8 * grain * grain))
    mix.add("unstable_live_arc", arc + .045, arcbed, .28, .12, .035)
    # 解锁与断裂均是固体应力声，幅度保持低于后续唯一主爆。
    mix.add("shoulder_actuator_release", shoulder, clip("mechanical2.wav", .67, .52), .35, -.28)
    mix.add("shoulder_joint_snap", shoulder + .008,
            clip("heavy_metal.mp3", 1.04, .25, low=230, high=4300), .24, -.28)
    mix.add("spine_fracture", spine, clip("heavy_metal.mp3", .67, .62, high=4600), .47, .06, .065)
    mix.add("spine_shear", spine + .045,
            clip("project_scrape.ogg", .67, .47, low=220, high=4400), .29, .16)
    mix.add("spine_cable_rattle", spine + .09, clip("rattle1.wav", .72, .40, high=3600), .18, -.16)
    # 主爆前保留升压纹理；前 35ms 的下降给主爆瞬态留空间。
    pressure = clip("zap.mp3", .62, .43, .08, 90, 5000)
    pressure = envelope(pressure, [(0, .18), (.55, .60), (.91, 1), (1, 0)])
    mix.add("chamber_pressure_peak", main - .47, pressure, .29, 0, .03)
    # 全曲唯一爆炸。低频体积、可由手机播出的中频冲击、壳体裂纹同时起爆。
    blast = clip("project_impact.ogg", .90, 1.48, high=6800)
    blast *= np.exp(-np.arange(len(blast)) / RATE * 2.7)
    mix.add("MAIN_CHEST_BLAST", main, blast, 1.62, 0, .09)
    mass = clip("project_impact.ogg", .65, 1.80, low=32, high=780)
    mass *= np.exp(-np.arange(len(mass)) / RATE * 2.6)
    mix.add("main_pressure_mass", main + .009, mass, .78, 0, .065)
    mix.add("main_shell_rupture", main + .004,
            clip("heavy_metal.mp3", .73, .94, low=140, high=4200), .90, -.04, .12)
    mix.add("main_close_fracture", main,
            clip("clank1.wav", .76, .20, low=340, high=6500), .22, .08, .08)
    # 落地先听到接触再听到擦动；高频碎片作为较轻的尾声。
    mix.add("body_ground_contact", ground,
            clip("heavy_metal.mp3", .53, min(1.5, times["end"] - ground), high=3100), .37, -.10, .08)
    mix.add("body_steel_contact", ground + .006,
            clip("clank1.wav", .47, .62, low=90, high=2100), .22, -.13, .06)
    mix.add("body_skid", ground + .035,
            clip("project_scrape.ogg", .66, .57, low=180, high=3300), .19, -.12, .045)
    mix.add("shell_settle", ground + .18,
            clip("rattle1.wav", .74, .52, low=280, high=3000), .11, -.18, .04)
    # 主爆后剩余电流越来越短；停止时间由 poweroff 明确约束。
    residue_duration = off - main - .38
    residue = loop(clip("zap.mp3", .78, .71, .30, 220, 4200), residue_duration)
    residue = envelope(residue, [(0, .75), (.4, .44), (.83, .18), (1, 0)])
    pulse = np.arange(len(residue)) / RATE
    residue *= np.maximum(0, np.sin(pulse * 27) * .75 + .3)
    mix.add("residual_arc_decay", main + .38, residue, .15, .24, .025)
    winding = motor("motor_run.mp3", .42, .50, .12, 9, 100, 1800)
    winding = envelope(winding, [(0, 1), (.8, .35), (1, 0)])
    mix.add("motor_final_spin_down", off - .42, winding, .09, -.04, .02)
    mix.add("power_contactor_off", off,
            clip("lightclunk2.wav", 1.2, .095, low=450, high=5200), .19, 0, .02)
    # 新的高压上升、震撼的低频爆轰和长尾，均与同一事件时钟绑定。
    rise = motor("motor_run.mp3", 3.21, .44, 1.18, 8, 65, 3200)
    rise = envelope(rise, [(0,.10),(.22,.34),(.65,.82),(.94,1),(1,0)])
    mix.add("pressure_acceleration", arc+.18, rise, .62, 0, .095)
    for k, at in enumerate((3.57,4.66,5.47,6.03)):
        crack = clip("zap.mp3", .92+k*.08, .28, .1, 230, 6100)
        mix.add("live_circuit_"+str(k), at, crack, .27+k*.07, -.25+k*.13, .07)
    # 一次低频冲击，不反复使用同一爆炸声。带低频下滑和空间尾响。
    x = np.arange(int(2.65*RATE))/RATE
    sub = np.sin(2*np.pi*(35*x+35*(1-np.exp(-x*8))/8))*np.exp(-x*2.7)
    sub *= np.minimum(x/.004,1)
    mix.add("main_sub_pressure", main, sub, .96 if name.endswith("final") else .73, 0, .14)
    echo = clip("project_impact.ogg", .57, 2.35, .10, 38, 1400)
    echo *= np.exp(-np.arange(len(echo))/RATE*1.75)
    mix.add("arena_blast_return", main+.18, echo, .42, -.35, .22)
    for k in range(3):
        ring = clip("clank1.wav", .72+k*.14, .22, low=200, high=4700)
        mix.add("shell_impact_"+str(k), ground+k*.14, ring, .22-.045*k, -.30+.22*k, .07)
    # 临界降噪窗让主峰有真正的声音反差。
    lo=int((main-.18)*RATE);hi=int(main*RATE)
    mix.data[lo:hi]*=np.linspace(1.,.04,hi-lo)[:,None]
    record = mix.export(name)
    record["timeline"] = times
    return record

if __name__ == "__main__":
    prepare_project_sources()
    records = [make(name, times) for name, times in TIMES.items()]
    (ROOT / "timeline.json").write_text(json.dumps(records, ensure_ascii=False, indent=2), encoding="utf-8")
    print("Built V7 two 11.600s scores; stereo 48000Hz; no audio playback.")
