"""有界子进程执行。Windows Job Object 隔离并回收本任务的整个进程树。"""
import ctypes as C
from ctypes import wintypes as W
import os
from pathlib import Path
import signal
import subprocess as sp
import sys
import time


# 以下结构与 Windows SDK 的 JOBOBJECT_EXTENDED_LIMIT_INFORMATION 一致。
class _BasicLimit(C.Structure):
    _fields_ = [("PerProcessUserTimeLimit", C.c_longlong),
                ("PerJobUserTimeLimit", C.c_longlong),
                ("LimitFlags", W.DWORD),
                ("MinimumWorkingSetSize", C.c_size_t),
                ("MaximumWorkingSetSize", C.c_size_t),
                ("ActiveProcessLimit", W.DWORD),
                ("Affinity", C.c_size_t),
                ("PriorityClass", W.DWORD),
                ("SchedulingClass", W.DWORD)]


class _IoCounters(C.Structure):
    _fields_ = [(name, C.c_ulonglong) for name in (
        "ReadOperationCount", "WriteOperationCount", "OtherOperationCount",
        "ReadTransferCount", "WriteTransferCount", "OtherTransferCount")]


class _ExtendedLimit(C.Structure):
    _fields_ = [("BasicLimitInformation", _BasicLimit),
                ("IoInfo", _IoCounters),
                ("ProcessMemoryLimit", C.c_size_t),
                ("JobMemoryLimit", C.c_size_t),
                ("PeakProcessMemoryUsed", C.c_size_t),
                ("PeakJobMemoryUsed", C.c_size_t)]


class OwnedTree:
    """每个队列任务拥有一个 Windows Job；关闭句柄仅回收其成员。"""
    def __init__(self):
        self.handle = None
        self.kernel = None
        if os.name != "nt":
            return
        k = self.kernel = C.WinDLL("kernel32", use_last_error=True)
        k.CreateJobObjectW.argtypes = [C.c_void_p, W.LPCWSTR]
        k.CreateJobObjectW.restype = W.HANDLE
        k.SetInformationJobObject.argtypes = [W.HANDLE, C.c_int, C.c_void_p, W.DWORD]
        k.SetInformationJobObject.restype = W.BOOL
        k.AssignProcessToJobObject.argtypes = [W.HANDLE, W.HANDLE]
        k.AssignProcessToJobObject.restype = W.BOOL
        k.CloseHandle.argtypes = [W.HANDLE]
        k.CloseHandle.restype = W.BOOL
        # JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE，宿主终止时回收孤儿。
        info = _ExtendedLimit()
        info.BasicLimitInformation.LimitFlags = 0x2000
        self.handle = k.CreateJobObjectW(None, None)
        if not self.handle:
            raise C.WinError(C.get_last_error())
        if not k.SetInformationJobObject(self.handle, 9, C.byref(info), C.sizeof(info)):
            err = C.get_last_error()
            self.close()
            raise C.WinError(err)

    def attach(self, child: sp.Popen):
        if self.handle and not self.kernel.AssignProcessToJobObject(
                self.handle, W.HANDLE(int(child._handle))):
            raise C.WinError(C.get_last_error())

    def close(self):
        if self.handle:
            self.kernel.CloseHandle(self.handle)
            self.handle = None


def run_owned(argv, log_path: Path, timeout_s: float, *, env=None, cwd=None,
              log_limit=8 * 1024 * 1024, stop=None):
    """无 shell 地执行命令；超时、日志溢出、取消均回收任务子树。"""
    # 核心控制器不能向 stdout 无限输出；每个任务写独立文件。
    log_path = Path(log_path)
    log_path.parent.mkdir(parents=True, exist_ok=True)
    deadline = time.monotonic() + timeout_s
    tree = OwnedTree()
    child = None
    try:
        with log_path.open("wb") as log:
            command = [str(x) for x in argv]
            # Windows 先启动等待握手的 Python，保证实际程序不会在绑定 Job
            # 之前产生不受管理的孙进程。Unix 直接使用独立进程组。
            wrapped = [sys.executable, str(Path(__file__).with_name("process_entry.py")), *command] if os.name == "nt" else command
            child = sp.Popen(wrapped, cwd=cwd, env=env, stdout=log,
                             stderr=sp.STDOUT, stdin=sp.PIPE if os.name == "nt" else sp.DEVNULL,
                             start_new_session=os.name != "nt")
            try:
                tree.attach(child)
                if child.stdin is not None:
                    child.stdin.write(b"G")
                    child.stdin.flush()
                    child.stdin.close()
            except BaseException:
                if child.poll() is None:
                    child.kill()
                    child.wait()
                raise
            while child.poll() is None:
                if time.monotonic() >= deadline:
                    raise TimeoutError(f"task timeout: {log_path}")
                if stop is not None and stop.is_set():
                    raise InterruptedError(f"task cancelled: {log_path}")
                if log_path.stat().st_size > log_limit:
                    raise RuntimeError(f"log budget exceeded: {log_path}")
                time.sleep(0.2)
            if log_path.stat().st_size > log_limit:
                raise RuntimeError(f"log budget exceeded: {log_path}")
            if child.returncode:
                raise RuntimeError(f"exit {child.returncode}: {log_path}")
    finally:
        if os.name == "nt":
            # 即使主进程已退出，其尚未退出的 FFmpeg/Godot 子进程也会被回收。
            tree.close()
        elif child is not None and child.poll() is None:
            os.killpg(child.pid, signal.SIGKILL)
        if child is not None and child.poll() is None:
            child.wait(timeout=10)
