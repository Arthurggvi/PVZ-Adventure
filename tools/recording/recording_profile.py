"""独立录制进程的用户数据边界。只在指定工作区中分配新目录。"""
from pathlib import Path
import os
import re
import secrets
import uuid


def private_profile(workspace: Path, key: str, *, base_env=None) -> tuple[Path, dict]:
    """每次启动新进程都创建独立 profile；不复用失败尝试的存档。"""
    # key 是任务标签，不允许借标签跳出工作区。
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,80}", key):
        raise ValueError(f"invalid recording profile key: {key!r}")
    # 工作区须由调用方明确指定；真实目录不接受符号链接逃逸。
    workspace = Path(workspace).resolve(strict=True)
    # 即使两个调度器误用同一个 key，随机目录与 mkdir 的排他创建仍保证独立。
    parent = workspace / "users" / key
    parent.mkdir(parents=True, exist_ok=True)
    if not parent.resolve().is_relative_to(workspace):
        raise RuntimeError("recording profile escapes workspace")
    root = parent / uuid.uuid4().hex
    root.mkdir(exist_ok=False)
    # Godot 及其子进程所需的私有 Windows 用户数据目录。
    for name in ("roaming", "local", "temp"):
        (root / name).mkdir()
    token = secrets.token_hex(32)
    (root / ".pvz_recording_lease").write_text(token, encoding="ascii")
    # 环境变量仅传给该子进程，不修改宿主或当前 PowerShell 的全局变量。
    env = dict(os.environ if base_env is None else base_env)
    env.update(APPDATA=str(root / "roaming"), LOCALAPPDATA=str(root / "local"),
               TEMP=str(root / "temp"), TMP=str(root / "temp"),
               PVZ_RECORD_PROFILE_ROOT=str(root), PVZ_RECORD_TOKEN=token,
               PVZ_FILM_USER_DIR=str(root))
    env.pop("PVZ_FILM_LOCK_PORT", None)
    return root, env
