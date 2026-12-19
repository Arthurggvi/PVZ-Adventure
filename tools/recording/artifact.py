"""录制成品的可验证契约、输入指纹及原子状态写入。"""
from pathlib import Path
import hashlib
import json
import os
import subprocess
import uuid


def atomic_json(path: Path, value):
    """在同一磁盘写临时文件后原子替换，避免半截状态。"""
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + "." + uuid.uuid4().hex + ".tmp")
    try:
        with tmp.open("w", encoding="utf-8") as stream:
            json.dump(value, stream, ensure_ascii=False, indent=2, sort_keys=True)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)


def digest(path: Path) -> str:
    """计算文件内容哈希，用于恢复时拒绝被改写的旧成品。"""
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(4 * 1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def in_workspace(root: Path, rel: str) -> Path:
    """所有产物均必须位于已授权的工作区内。"""
    relative = Path(rel)
    if relative.is_absolute() or relative.drive or ".." in relative.parts:
        raise ValueError(f"unsafe relative path: {rel}")
    path = (root / relative).resolve()
    if not path.is_relative_to(root) or path == root:
        raise ValueError(f"path escapes workspace: {rel}")
    return path


def inspect_output(root: Path, spec: dict) -> dict:
    """校验文件存在性、JSON 证据和媒体参数，返回可持久化证据。"""
    path = in_workspace(root, spec["path"])
    if not path.is_file() or path.stat().st_size < spec.get("min_bytes", 1):
        raise RuntimeError(f"missing or short artifact: {path}")
    media = spec.get("media")
    if media:
        probe = json.loads(subprocess.check_output(
            ["ffprobe", "-v", "error", "-show_streams", "-show_format", "-show_chapters",
             "-of", "json", str(path)], timeout=30))
        video = next((s for s in probe["streams"] if s["codec_type"] == "video"), None)
        audio = next((s for s in probe["streams"] if s["codec_type"] == "audio"), None)
        if video is None:
            raise ValueError(f"no video: {path}")
        for key in ("width", "height", "codec_name"):
            if key in media and video.get(key) != media[key]:
                raise ValueError(f"{path}: unexpected {key}")
        if "chapters" in media and len(probe.get("chapters", [])) != media["chapters"]:
            raise ValueError(f"{path}: invalid chapter count")
        if media.get("audio") and audio is None:
            raise ValueError(f"no audio: {path}")
        if "duration" in media and abs(float(probe["format"]["duration"]) -
                                       float(media["duration"])) > media.get("tolerance", 0.15):
            raise ValueError(f"{path}: invalid duration")
        if "fps" in media:
            num, den = map(int, video["avg_frame_rate"].split("/"))
            if den == 0 or abs(num / den - media["fps"]) > 0.05:
                raise ValueError(f"{path}: invalid frame rate")
    if "json_equals" in spec:
        obj = json.loads(path.read_text(encoding="utf-8"))
        for key, expected in spec["json_equals"].items():
            if obj.get(key) != expected:
                raise ValueError(f"{path}: {key} does not match")
    return {"path": spec["path"], "bytes": path.stat().st_size, "sha256": digest(path)}


def fingerprint(root: Path, task: dict, dependencies: dict, revision: str) -> str:
    """任务配置、输入内容和上游产物身份共同确定缓存有效性。"""
    inputs = []
    for rel in task.get("inputs", []):
        path = in_workspace(root, rel)
        if not path.is_file():
            raise FileNotFoundError(path)
        inputs.append((rel, digest(path)))
    payload = json.dumps([revision, task, inputs, dependencies], sort_keys=True,
                         ensure_ascii=False, separators=(",", ":"))
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def matches(root: Path, evidence: list) -> bool:
    """恢复时先比较尺寸再重新计算哈希，不接受同名损坏文件。"""
    try:
        for item in evidence:
            path = in_workspace(root, item["path"])
            if path.stat().st_size != item["bytes"] or digest(path) != item["sha256"]:
                return False
        return bool(evidence)
    except (OSError, ValueError, KeyError):
        return False
