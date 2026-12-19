"""在独立工作区用真实 Godot MovieWriter 验证并发、恢复和依赖阻断。"""
from pathlib import Path
import argparse
import json
import os
import socket
import subprocess
import sys
import time

from artifact import atomic_json

HERE = Path(__file__).resolve().parent
QUEUE = HERE / "record_queue.py"


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("engine", type=Path)
    p.add_argument("workspace", type=Path)
    args = p.parse_args()
    root = args.workspace.resolve()
    root.mkdir(parents=True, exist_ok=False)
    game = root / "game"
    game.mkdir()
    (game / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="PVZ Recording Smoke"\n'
        '[display]\nwindow/size/viewport_width=320\nwindow/size/viewport_height=180\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8")
    (game / "gate.gd").write_bytes((HERE / "recording_gate.gd").read_bytes())
    (game / "runner.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://runner.gd" id="1"]\n'
        '[node name="RecordingSmoke" type="Node2D"]\nscript=ExtResource("1")\n', encoding="utf-8")
    (game / "runner.gd").write_text('''extends Node2D
const Gate = preload("res://gate.gd")
var tick: int = 0
func _ready() -> void:
	if not Gate.acquire():
		get_tree().quit(9)
		return
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var proof := FileAccess.open(args[0], FileAccess.WRITE)
	proof.store_string(JSON.stringify({"passed": true, "user": OS.get_user_data_dir(), "port": Gate._listener.get_local_port()}))
	proof.close()
func _process(_delta: float) -> void:
	tick += 1
	queue_redraw()
	if tick >= 46:
		Gate.release()
		get_tree().quit()
func _draw() -> void:
	draw_rect(Rect2(0,0,320,180), Color(0.08,0.12,0.18))
	draw_circle(Vector2(20.0 + tick*6.0, 90), 16.0, Color(0.9,0.8,0.3))
''', encoding="utf-8")
    jobs = []
    for key in ("native_a", "native_b"):
        jobs.append({"id": key, "argv": [str(args.engine), "--path", str(game),
                     "--resolution", "320x180", "--windowed", "--fixed-fps", "30",
                     "--write-movie", "{attempt}/movie.avi", "res://runner.tscn",
                     "--", "{attempt}/proof.json"], "resources": {"gpu": 1},
                     "timeout_s": 90, "outputs": [
                         {"path": key + ".avi", "attempt_path": "movie.avi",
                          "media": {"width": 320, "height": 180, "fps": 30, "duration": 1.5, "tolerance": .15}},
                         {"path": key + ".json", "attempt_path": "proof.json", "json_equals": {"passed": True}}]})
    verify = """import json,pathlib
r=pathlib.Path.cwd()
a=json.loads((r/'native_a.json').read_text())
b=json.loads((r/'native_b.json').read_text())
assert a['user']!=b['user'] and a['port']!=b['port'] and a['port']!=43871 and b['port']!=43871
(r/'verified.json').write_text(json.dumps({'passed':True,'ports':[a['port'],b['port']]}))
"""
    jobs.append({"id":"verify","depends":["native_a","native_b"],
                 "argv":[sys.executable,"-c",verify],"outputs":[{"path":"verified.json","json_equals":{"passed":True}}]})
    manifest = {"schema":1,"revision":"smoke-v1","workers":2,"capacities":{"gpu":2},"min_free_gib":1,"jobs":jobs}
    atomic_json(root/"jobs.json",manifest)
    # 独立录制不应受发行版的固定端口影响。若已有正式进程占用，也不触碰它。
    with socket.socket() as gate:
        try:
            gate.bind(("127.0.0.1",43871))
            gate.listen()
            print("SMOKE_OFFICIAL_PORT_RESERVED",flush=True)
        except OSError:
            print("SMOKE_OFFICIAL_PORT_ALREADY_IN_USE",flush=True)
        command = [sys.executable,str(QUEUE),str(root/"jobs.json")]
        subprocess.run(command,check=True,timeout=180)
        before = json.loads((root/".recording/state.json").read_text(encoding="utf-8"))
        mtimes = [(root/(k+".avi")).stat().st_mtime_ns for k in ("native_a","native_b")]
        subprocess.run(command,check=True,timeout=90)
        assert mtimes == [(root/(k+".avi")).stat().st_mtime_ns for k in ("native_a","native_b")]
        assert before == json.loads((root/".recording/state.json").read_text(encoding="utf-8"))
    # 故障任务不能让下游交付成功。使用独立子工作区，避免污染真实成品。
    failed = root/"failure"
    failed.mkdir()
    atomic_json(failed/"jobs.json",{"schema":1,"revision":"failure","workers":2,"capacities":{"gpu":2},"min_free_gib":1,
        "jobs":[{"id":"bad","argv":[sys.executable,"-c","raise SystemExit(7)"],"outputs":[{"path":"never.json"}]},
                {"id":"downstream","depends":["bad"],"argv":[sys.executable,"-c","raise SystemExit(0)"],"outputs":[{"path":"final.json"}]}]})
    result=subprocess.run([sys.executable,str(QUEUE),str(failed/"jobs.json")],timeout=60)
    state=json.loads((failed/".recording/state.json").read_text(encoding="utf-8"))
    assert result.returncode != 0 and state["bad"]["status"]=="failed" and state["downstream"]["status"]=="blocked"
    assert not (failed/"final.json").exists()
    print("RECORDING_SMOKE_PASS",flush=True)


if __name__ == "__main__":
    main()
