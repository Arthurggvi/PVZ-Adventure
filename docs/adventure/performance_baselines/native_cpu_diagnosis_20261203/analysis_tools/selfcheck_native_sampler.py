"""仅启动/采样自己的 Python 子进程；不启动 Godot 或触碰其他进程。"""
import argparse
import json
import os
import pathlib
import queue
import subprocess
import sys
import threading
import time


def _child():
    print(json.dumps({"ready": True, "pid": os.getpid(), "counter": 0}), flush=True)
    deadline = time.perf_counter() + 4
    counter = 0

    def inner(value):
        until = time.perf_counter() + .004
        while time.perf_counter() < until:
            value = (value * 1664525 + 1013904223) & 0xffffffff
        return value

    def middle(value):
        return inner(value)

    def outer(value):
        return middle(value)

    next_heartbeat = time.perf_counter()
    while time.perf_counter() < deadline:
        outer(counter)
        counter += 1
        if time.perf_counter() >= next_heartbeat:
            print(json.dumps({"counter": counter, "perf_ns": time.perf_counter_ns()}), flush=True)
            next_heartbeat = time.perf_counter() + .01
    print(json.dumps({"complete": True, "counter": counter}), flush=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--child", action="store_true")
    parser.add_argument("--out", default="selfcheck_native_sampler.json")
    args = parser.parse_args()
    if args.child:
        _child()
        return
    from native_sampler import Sampler
    child = subprocess.Popen([sys.executable, "-u", __file__, "--child"],
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             text=True, encoding="utf-8")
    inbox = queue.Queue()
    heartbeats = []

    def reader():
        for line in child.stdout:
            try:
                row = json.loads(line)
                heartbeats.append(row)
                inbox.put(row)
            except Exception:
                inbox.put({"bad_line": line})

    thread = threading.Thread(target=reader, daemon=True)
    thread.start()
    sampler = None
    report = {"owned_child_pid": child.pid, "sampler_parent_pid": os.getpid()}
    try:
        ready = inbox.get(timeout=5)
        if not ready.get("ready") or ready.get("pid") != child.pid:
            raise RuntimeError("Owned child readiness failed")
        before = max((row.get("counter", 0) for row in heartbeats), default=0)
        sampler = Sampler(child.pid)
        for _ in range(20):
            sampler.sample()
            time.sleep(.006)
        result = sampler.finish()
        finished_ns = time.perf_counter_ns()
        progressed_after_resume = False
        until = time.perf_counter() + 1
        while time.perf_counter() < until:
            row = inbox.get(timeout=1)
            if row.get("perf_ns", 0) > finished_ns and row.get("counter", 0) > before:
                progressed_after_resume = True
                break
        child.wait(timeout=6)
        thread.join(timeout=1)
        errors = []
        if result["sampling_calls"] != 20 or len(result["raw_samples"]) != 20:
            errors.append("missing samples")
        if not result["dbghelp"]["available"]:
            errors.append("StackWalk64 unavailable")
        if result["counters"].get("samples_with_context") != 20:
            errors.append("missing thread contexts")
        if any(result["counters"].get(key, 0) for key in ("resume_failure", "resume_retry_failure", "resume_count_mismatch")):
            errors.append("resume failure or suspend-count mismatch")
        if not progressed_after_resume or child.returncode != 0:
            errors.append("owned child failed to make progress or exit normally")
        mapped = 0
        for sample in result["raw_samples"]:
            for frame in sample.get("frames", []):
                mid = frame["module_id"]
                if mid is None:
                    errors.append("unmapped frame")
                    continue
                module = result["modules"][mid]
                pc, base, end = int(frame["pc"], 16), int(module["base"], 16), int(module["end"], 16)
                if not base <= pc < end or pc - base != int(frame["rva"], 16):
                    errors.append("invalid module/RVA mapping")
                mapped += 1
        deeper = sum(len(row.get("frames", [])) >= 3 for row in result["raw_samples"])
        if deeper < 16:
            errors.append("too few non-leaf stacks")
        report.update(ok=not errors, errors=sorted(set(errors)),
                      child_exit_code=child.returncode, child_progress_after_resume=progressed_after_resume,
                      mapped_frames_checked=mapped, samples_with_at_least_3_frames=deeper,
                      child_final_counter=max((row.get("counter", 0) for row in heartbeats), default=0),
                      result=result)
    except Exception as exc:
        report.update(ok=False, exception="%s: %s" % (type(exc).__name__, exc))
        if sampler and not sampler.closed:
            report["result"] = sampler.finish()
    finally:
        if child.poll() is None:
            child.terminate()
            child.wait(timeout=5)
        report["child_stderr"] = child.stderr.read()
        pathlib.Path(args.out).write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    result = report.get("result", {})
    print(json.dumps({key: report.get(key) for key in (
        "ok", "errors", "exception", "owned_child_pid", "child_exit_code",
        "child_progress_after_resume", "mapped_frames_checked", "samples_with_at_least_3_frames")}
        | {key: result.get(key) for key in ("setup_wall_s", "stack_depth_mean", "stack_depth_max",
            "suspend_resume_roundtrip_sum_s", "suspend_resume_roundtrip_max_s", "sample_wall_sum_s",
            "sample_wall_max_s", "unwind_terminations", "counters", "dbghelp")}, ensure_ascii=False))
    if not report.get("ok"):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
