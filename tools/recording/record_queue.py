"""录制任务图：资源预算、独立进程、断点续录、失败阻断与证据交付。"""
from concurrent.futures import ThreadPoolExecutor, wait, FIRST_COMPLETED
from contextlib import contextmanager
from pathlib import Path
import argparse
import json
import os
import shutil
import threading
import time
import uuid

from artifact import atomic_json, fingerprint, inspect_output, in_workspace, matches
from owned_process import run_owned
from recording_profile import private_profile
from queue_model import Budget, validate


@contextmanager
def exclusive_queue(path):
    """文件锁随进程退出自动释放；禁止同一工作区启动两个写调度器。"""
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a+b") as stream:
        stream.seek(0, 2)
        if stream.tell() == 0:
            stream.write(b"0")
            stream.flush()
        stream.seek(0)
        if os.name == "nt":
            import msvcrt
            msvcrt.locking(stream.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(stream.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        try:
            yield
        finally:
            stream.seek(0)
            if os.name == "nt":
                msvcrt.locking(stream.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                fcntl.flock(stream.fileno(), fcntl.LOCK_UN)


def run_task(root, task, stop):
    """单个任务使用隔离尝试目录；子进程退出后才校验所有产物。"""
    key = task["id"]
    profile, env = private_profile(root, key)
    attempt = profile.parent / ("attempt-" + profile.name)
    attempt.mkdir()
    # 通用执行器不假设游戏场景、分辨率或剪辑工具；argv 仅做显式占位替换。
    replacements = {"{workspace}": str(root), "{profile}": str(profile),
                    "{attempt}": str(attempt)}
    argv = []
    for arg in task["argv"]:
        for marker, value in replacements.items():
            arg = arg.replace(marker, value)
        argv.append(arg)
    log = attempt / "process.log"
    run_owned(argv, log, task.get("timeout_s", 1800), env=env, cwd=root, stop=stop)
    # 若任务采用独立临时输出，先校验完整结果，再移动到最终路径。
    # 兼容已使用原子提交的既有工具（不需要重复编码或复制视频）。
    pending = []
    for spec in task["outputs"]:
        if "attempt_path" in spec:
            candidate = in_workspace(attempt, spec["attempt_path"])
            evidence = inspect_output(attempt, dict(spec, path=spec["attempt_path"]))
            dest = in_workspace(root, spec["path"])
            dest.parent.mkdir(parents=True, exist_ok=True)
            pending.append((candidate, dest, evidence))
        else:
            inspect_output(root, spec)
    for candidate, dest, _ in pending:
        os.replace(candidate, dest)
    evidence = [inspect_output(root, spec) for spec in task["outputs"]]
    return {"outputs": evidence, "log": str(log.relative_to(root))}


def schedule(root: Path, manifest: dict, *, adopt=False):
    """仅调度已满足依赖的任务；失败不会制造伪造的成功或终版文件。"""
    jobs = validate(manifest)
    budget = Budget(manifest["capacities"])
    state_path = root / ".recording" / "state.json"
    state = json.loads(state_path.read_text(encoding="utf-8")) if state_path.exists() else {}
    state = {key: value for key, value in state.items() if key in jobs}
    pending = list(jobs)
    running = {}
    terminal = {}
    stop = threading.Event()
    min_free = int(manifest.get("min_free_gib", 20)) * 1024 ** 3

    def commit(key, **value):
        state[key] = value
        atomic_json(state_path, state)
        print(json.dumps({"event": value["status"], "id": key, **value},
                         ensure_ascii=True), flush=True)

    pool = ThreadPoolExecutor(max_workers=manifest.get("workers", 2))
    try:
        while pending or running:
            progressed = False
            for key in pending[:]:
                task = jobs[key]
                deps = task.get("depends", [])
                if any(terminal.get(dep) in ("failed", "blocked") for dep in deps):
                    commit(key, status="blocked", error="dependency failed")
                    pending.remove(key); terminal[key] = "blocked"; progressed = True
                    continue
                if not all(terminal.get(dep) == "done" for dep in deps):
                    continue
                inputs = {dep: state[dep]["outputs"] for dep in deps}
                try:
                    fp = fingerprint(root, task, inputs, manifest["revision"])
                except Exception as exc:
                    commit(key, status="failed", error=str(exc))
                    pending.remove(key); terminal[key] = "failed"; progressed = True
                    continue
                prior = state.get(key, {})
                if prior.get("status") == "done" and prior.get("fingerprint") == fp and matches(root, prior["outputs"]):
                    terminal[key] = "done"; pending.remove(key); progressed = True
                    continue
                # 仅在迁移旧队列时显式允许接管已有、通过校验的成品。
                if adopt and not prior and task.get("adopt_existing"):
                    try:
                        evidence = [inspect_output(root, spec) for spec in task["outputs"]]
                    except Exception:
                        pass
                    else:
                        commit(key, status="done", fingerprint=fp, outputs=evidence, adopted=True)
                        terminal[key] = "done"; pending.remove(key); progressed = True
                        continue
                request = task.get("resources", {})
                if len(running) >= manifest.get("workers", 2) or not budget.fits(request):
                    continue
                if shutil.disk_usage(root).free < min_free:
                    if running:
                        continue
                    commit(key, status="failed", error="disk reserve reached")
                    terminal[key] = "failed"; pending.remove(key); progressed = True
                    continue
                attempt_no = 1
                if prior.get("fingerprint") == fp and prior.get("status") == "retry":
                    attempt_no = prior.get("attempt", 0) + 1
                budget.reserve(request)
                commit(key, status="running", fingerprint=fp, attempt=attempt_no)
                future = pool.submit(run_task, root, task, stop)
                running[future] = (key, fp, request, attempt_no)
                pending.remove(key); progressed = True
            if running:
                completed, _ = wait(running, timeout=0.5, return_when=FIRST_COMPLETED)
                for future in completed:
                    key, fp, request, attempt_no = running.pop(future)
                    budget.release(request)
                    try:
                        result = future.result()
                    except Exception as exc:
                        if attempt_no < jobs[key].get("attempts", 1):
                            commit(key, status="retry", fingerprint=fp, attempt=attempt_no, error=str(exc))
                            pending.append(key)
                        else:
                            commit(key, status="failed", fingerprint=fp, error=str(exc))
                            terminal[key] = "failed"
                    else:
                        commit(key, status="done", fingerprint=fp, **result)
                        terminal[key] = "done"
                    progressed = True
            elif not progressed and pending:
                raise RuntimeError("queue cannot make progress")
    finally:
        stop.set()
        pool.shutdown(wait=True, cancel_futures=True)
    print(json.dumps({"event": "queue_end", "done": sum(v == "done" for v in terminal.values()),
                      "failed": [k for k, v in terminal.items() if v != "done"]}), flush=True)
    return int(any(v != "done" for v in terminal.values()))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("manifest", type=Path)
    p.add_argument("--adopt-existing", action="store_true")
    args = p.parse_args()
    root = args.manifest.resolve().parent
    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    # 全机同一用户只有一个录制调度器，避免不同视频各自超配显卡。
    host_lock = Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / "PVZRecording" / "host.lock"
    with exclusive_queue(host_lock), exclusive_queue(root / ".recording" / "queue.lock"):
        return schedule(root, manifest, adopt=args.adopt_existing)


if __name__ == "__main__":
    raise SystemExit(main())
