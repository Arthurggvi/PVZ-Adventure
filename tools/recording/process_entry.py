"""子进程握手入口：只有进入宿主 Job Object 后才能启动实际命令。"""
import subprocess
import sys


if __name__ == "__main__":
    # 管道 EOF 或非法令牌表示调度器未能接管；不启动任何后代进程。
    if sys.stdin.buffer.read(1) != b"G" or len(sys.argv) < 2:
        raise SystemExit(125)
    raise SystemExit(subprocess.call(sys.argv[1:], stdin=subprocess.DEVNULL))
