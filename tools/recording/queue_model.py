"""无外部依赖的有向任务图与资源额度。"""
import re
from pathlib import PureWindowsPath


def validate(manifest: dict) -> dict:
    """启动前拒绝循环依赖、重复产物、非法资源额度及路径碰撞。"""
    if manifest.get("schema") != 1:
        raise ValueError("unsupported recording manifest")
    if not isinstance(manifest.get("revision"), str) or not manifest["revision"]:
        raise ValueError("missing source revision")
    if type(manifest.get("workers", 2)) is not int or not 1 <= manifest.get("workers", 2) <= 16:
        raise ValueError("invalid worker count")
    if type(manifest.get("min_free_gib", 20)) is not int or manifest.get("min_free_gib", 20) < 0:
        raise ValueError("invalid disk reserve")
    capacities = manifest["capacities"]
    if not capacities or any(type(v) is not int or v < 1 for v in capacities.values()):
        raise ValueError("invalid capacities")
    jobs = {}
    outputs = set()
    for job in manifest["jobs"]:
        key = job["id"]
        if not re.fullmatch(r"[A-Za-z0-9_-]{1,80}", key) or key in jobs:
            raise ValueError(f"invalid or duplicate task: {key}")
        if not isinstance(job.get("argv"), list) or not job["argv"] or not all(isinstance(a, str) and a for a in job["argv"]):
            raise ValueError(f"missing argv: {key}")
        if not job.get("outputs") or not 1 <= job.get("timeout_s", 1800) <= 86400:
            raise ValueError(f"invalid output/deadline: {key}")
        if not 1 <= job.get("attempts", 1) <= 3:
            raise ValueError(f"invalid attempt limit: {key}")
        for name, amount in job.get("resources", {}).items():
            if name not in capacities or type(amount) is not int or not 1 <= amount <= capacities[name]:
                raise ValueError(f"resource request exceeds budget: {key}/{name}")
        for output in job["outputs"]:
            raw = PureWindowsPath(output["path"])
            if raw.is_absolute() or raw.drive or ".." in raw.parts or not raw.parts:
                raise ValueError(f"unsafe artifact path: {raw}")
            path = raw.as_posix().lower()
            if path in outputs:
                raise ValueError(f"two tasks own artifact: {path}")
            outputs.add(path)
        jobs[key] = job
    for key, job in jobs.items():
        if any(dep not in jobs for dep in job.get("depends", [])):
            raise ValueError(f"unknown dependency: {key}")
    remaining = set(jobs)
    while remaining:
        ready = {key for key in remaining if not set(jobs[key].get("depends", [])) & remaining}
        if not ready:
            raise ValueError(f"dependency cycle: {sorted(remaining)}")
        remaining -= ready
    return jobs


class Budget:
    """由调度线程统一持有额度，避免工作线程重复抢占。"""
    def __init__(self, limits):
        self.limits = dict(limits)
        self.used = dict.fromkeys(limits, 0)

    def fits(self, request):
        return all(self.used[name] + n <= self.limits[name] for name, n in request.items())

    def reserve(self, request):
        if not self.fits(request):
            raise RuntimeError("resource overcommit")
        for name, n in request.items():
            self.used[name] += n

    def release(self, request):
        for name, n in request.items():
            self.used[name] -= n
            if self.used[name] < 0:
                raise RuntimeError("resource release imbalance")
