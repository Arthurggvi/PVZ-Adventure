"""Godot 源码测试的单进程入口，每次调用独占数据目录、日志和超时预算。"""
import argparse
import os
from pathlib import Path
import re
import signal
import sys
import subprocess
import tempfile
import time

from recording.owned_process import OwnedTree

# 引擎日志与控制台合计不超过 8 MiB。
LOG_LIMIT = 8 * 1024 * 1024


def isolated_environment(work: Path) -> dict:
    """在本次运行目录下排他创建数据根，只给 Godot 子进程设置环境。"""
    root = work.resolve() / "pvz-test-user"  # 保留上层目录中的用例标记。
    root.mkdir(parents=True, exist_ok=False)
    local = root / "local"  # 引擎配置和缓存不与别的任务共用。
    local.mkdir()
    return dict(os.environ, APPDATA=str(root), LOCALAPPDATA=str(local),
                XDG_DATA_HOME=str(root), XDG_CONFIG_HOME=str(local),
                XDG_CACHE_HOME=str(local), PVZ_TEST_USER_ROOT=str(root))


def run_isolated(command, work: Path, console: Path, engine: Path, timeout: float, *, cwd=None):
    """运行已指定 --log-file 的命令，返回退出码及超时或日志超限原因。"""
    env = isolated_environment(work)  # 不修改调度器进程环境，线程间互不覆盖。
    deadline = time.monotonic() + timeout  # 包含进程创建时间。
    logs = (engine, console)  # 引擎日志优先保留，其次是进程早期诊断。
    failure = ""  # 即使进程恰好正常退出，超限也不能报告成功。
    tree = OwnedTree()  # Windows 只回收本次启动的进程树。
    try:
        with console.open("wb") as stream, subprocess.Popen(
            command, env=env, cwd=cwd, stdout=stream, stderr=subprocess.STDOUT,
            start_new_session=os.name != "nt",
        ) as child:
            try:
                tree.attach(child)
                while child.poll() is None:
                    if time.monotonic() >= deadline:
                        failure = "timeout"
                        break
                    if sum(path.stat().st_size for path in logs if path.exists()) > LOG_LIMIT:
                        failure = "log_limit"
                        break
                    time.sleep(0.05)
            finally:
                if child.poll() is None:
                    if os.name == "nt":
                        child.kill()
                    else:
                        os.killpg(child.pid, signal.SIGKILL)
                child.wait(timeout=10)
    finally:
        tree.close()
    remaining = LOG_LIMIT  # 处理两次轮询间突增的输出。
    for path in logs:  # 每个文件只读取长度，不把超限内容加载到内存。
        if not path.exists():
            continue
        if path.stat().st_size > remaining:
            failure = failure or "log_limit"
            with path.open("r+b") as stream:
                stream.truncate(remaining)
        remaining -= path.stat().st_size
    return child.returncode, failure


def main():
    """将 -- 后的 Godot 参数传给独立进程。使用用例本身要求的目录标记。"""
    sys.stdout.reconfigure(errors="replace")  # 控制台编码不支持个别字符时仍输出诊断。
    parser = argparse.ArgumentParser(description=__doc__)  # 启动器的参数不传入测试脚本。
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--profile", required=True)
    parser.add_argument("--timeout", type=int, default=120)
    parser.add_argument("arguments", nargs=argparse.REMAINDER)
    args = parser.parse_args()  # 包含场景路径和可选的用户参数。
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,96}", args.profile) or args.timeout <= 0:
        parser.error("invalid profile or timeout")
    # 保留用例自己的第二个参数分隔符。
    flags = args.arguments[1:] if args.arguments[:1] == ["--"] else args.arguments
    if "--log-file" in flags or "--path" in flags:
        parser.error("the launcher owns --log-file and --path")
    project = Path(__file__).resolve().parents[1]  # 复用已有工程和导入缓存。
    base = project.parent / "_review" / args.profile  # 同名任务也使用独立的随机子目录。
    base.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=base) as folder:
        work = Path(folder)  # 输出诊断后回收本次测试档。
        # 引擎文件与进程输出均只属于本次运行。
        engine, console = work / "engine.log", work / "console.log"
        # 统一设置工程与日志位置，保留用例的图形或无头参数。
        command = [str(args.godot.resolve()), "--path", str(project), "--log-file", str(engine), *flags]
        # 保存进程退出码以及超时或超限原因。
        code, failure = run_isolated(command, work, console, engine, args.timeout, cwd=project)
        # 只输出有界尾部，调用方仍须核对用例自己的成功标记。
        report = engine.read_text(encoding="utf-8", errors="replace") if engine.exists() else ""
        early = console.read_text(encoding="utf-8", errors="replace")  # 引擎日志启用前的错误。
        print((report or early)[-24000:])
        if failure or code or re.search(r"(?m)^\s*(?:SCRIPT ERROR|ERROR|FATAL ERROR):", report + "\n" + early):
            print(f"Godot exit={code} {failure}")
            if early and early != report:
                print(early[-2000:])
            return 1
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
