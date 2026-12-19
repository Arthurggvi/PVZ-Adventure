"""Windows x64 采样所需的固定 ABI；不读取符号服务器。"""
import ctypes as C
import os
import struct
import sys

if os.name != "nt" or C.sizeof(C.c_void_p) != 8:
    raise RuntimeError("Native sampler requires 64-bit Windows Python")

U16, U32, U64 = C.c_uint16, C.c_uint32, C.c_uint64
I32, BOOL, PTR = C.c_int32, C.c_int32, C.c_void_p
SIZE_T = C.c_size_t
INVALID = C.c_void_p(-1).value
K = C.WinDLL("kernel32", use_last_error=True)


def api(dll, name, args, result):
    fn = getattr(dll, name)
    fn.argtypes, fn.restype = args, result
    return fn


class FILETIME(C.Structure):
    _fields_ = [("low", U32), ("high", U32)]


class THREADENTRY32(C.Structure):
    _fields_ = [("size", U32), ("usage", U32), ("tid", U32),
                ("pid", U32), ("base", I32), ("delta", I32), ("flags", U32)]


class PROCESSENTRY32W(C.Structure):
    _fields_ = [("size", U32), ("usage", U32), ("pid", U32),
                ("heap", SIZE_T), ("module", U32), ("threads", U32),
                ("parent_pid", U32), ("base_priority", I32), ("flags", U32),
                ("exe", C.c_wchar * 260)]


class MODULEENTRY32W(C.Structure):
    _fields_ = [("size", U32), ("module_id", U32), ("pid", U32),
                ("global_usage", U32), ("process_usage", U32), ("base", PTR),
                ("length", U32), ("handle", PTR), ("name", C.c_wchar * 256),
                ("path", C.c_wchar * 260)]


class MEMORY_BASIC_INFORMATION(C.Structure):
    _fields_ = [("BaseAddress", PTR), ("AllocationBase", PTR),
                ("AllocationProtect", U32), ("PartitionId", U16),
                ("RegionSize", SIZE_T), ("State", U32), ("Protect", U32),
                ("Type", U32)]


class CONTEXT(C.Structure):
    _fields_ = [("P%dHome" % i, U64) for i in range(1, 7)] + [
        ("ContextFlags", U32), ("MxCsr", U32),
        ("SegCs", U16), ("SegDs", U16), ("SegEs", U16), ("SegFs", U16),
        ("SegGs", U16), ("SegSs", U16), ("EFlags", U32),
    ] + [(name, U64) for name in (
        "Dr0 Dr1 Dr2 Dr3 Dr6 Dr7 Rax Rcx Rdx Rbx Rsp Rbp Rsi Rdi "
        "R8 R9 R10 R11 R12 R13 R14 R15 Rip").split()] + [("Tail", C.c_ubyte * 976)]


class ADDRESS64(C.Structure):
    _fields_ = [("Offset", U64), ("Segment", U16), ("Mode", I32)]


class KDHELP64(C.Structure):
    _fields_ = [
        ("Thread", U64), ("ThCallbackStack", U32), ("ThCallbackBStore", U32),
        ("NextCallback", U32), ("FramePointer", U32), ("KiCallUserMode", U64),
        ("KeUserCallbackDispatcher", U64), ("SystemRangeStart", U64),
        ("KiUserExceptionDispatcher", U64), ("StackBase", U64), ("StackLimit", U64),
        ("BuildVersion", U32), ("RetpolineStubFunctionTableSize", U32),
        ("RetpolineStubFunctionTable", U64), ("RetpolineStubOffset", U32),
        ("RetpolineStubSize", U32), ("Reserved0", U64 * 2),
    ]


class STACKFRAME64(C.Structure):
    _fields_ = [(name, ADDRESS64) for name in (
        "AddrPC AddrReturn AddrFrame AddrStack AddrBStore").split()] + [
        ("FuncTableEntry", PTR), ("Params", U64 * 4), ("Far", BOOL),
        ("Virtual", BOOL), ("Reserved", U64 * 3), ("KdHelp", KDHELP64),
    ]


class RUNTIME_FUNCTION(C.Structure):
    _fields_ = [("BeginAddress", U32), ("EndAddress", U32), ("UnwindData", U32)]


assert C.sizeof(CONTEXT) == 1232
assert CONTEXT.ContextFlags.offset == 48 and CONTEXT.Rsp.offset == 152
assert CONTEXT.Rbp.offset == 160 and CONTEXT.Rip.offset == 248
assert C.sizeof(ADDRESS64) == 16 and C.sizeof(KDHELP64) == 112
assert C.sizeof(STACKFRAME64) == 264 and STACKFRAME64.KdHelp.offset == 152
assert C.sizeof(MEMORY_BASIC_INFORMATION) == 48
assert C.sizeof(RUNTIME_FUNCTION) == 12

snapshot = api(K, "CreateToolhelp32Snapshot", [U32, U32], PTR)
close = api(K, "CloseHandle", [PTR], BOOL)
open_process = api(K, "OpenProcess", [U32, BOOL, U32], PTR)
open_thread = api(K, "OpenThread", [U32, BOOL, U32], PTR)
suspend = api(K, "SuspendThread", [PTR], U32)
resume = api(K, "ResumeThread", [PTR], U32)
get_context = api(K, "GetThreadContext", [PTR, PTR], BOOL)
query_memory = api(K, "VirtualQueryEx", [PTR, PTR, C.POINTER(MEMORY_BASIC_INFORMATION), SIZE_T], SIZE_T)
read_memory = api(K, "ReadProcessMemory", [PTR, PTR, PTR, SIZE_T, C.POINTER(SIZE_T)], BOOL)
get_exit_code_thread = api(K, "GetExitCodeThread", [PTR, C.POINTER(U32)], BOOL)
get_process_id_of_thread = api(K, "GetProcessIdOfThread", [PTR], U32)
_time_args = [PTR] + [C.POINTER(FILETIME)] * 4
thread_times = api(K, "GetThreadTimes", _time_args, BOOL)
process_times = api(K, "GetProcessTimes", _time_args, BOOL)
thread_first = api(K, "Thread32First", [PTR, C.POINTER(THREADENTRY32)], BOOL)
thread_next = api(K, "Thread32Next", [PTR, C.POINTER(THREADENTRY32)], BOOL)
process_first = api(K, "Process32FirstW", [PTR, C.POINTER(PROCESSENTRY32W)], BOOL)
process_next = api(K, "Process32NextW", [PTR, C.POINTER(PROCESSENTRY32W)], BOOL)
module_first = api(K, "Module32FirstW", [PTR, C.POINTER(MODULEENTRY32W)], BOOL)
module_next = api(K, "Module32NextW", [PTR, C.POINTER(MODULEENTRY32W)], BOOL)


def winerror(operation):
    code = C.get_last_error()
    return OSError(code, "%s: %s" % (operation, C.FormatError(code).strip()))


def _iterate(flag, pid, cls, first, next_fn):
    h = snapshot(flag, pid)
    if h == INVALID:
        raise winerror("CreateToolhelp32Snapshot")
    try:
        entry = cls()
        entry.size = C.sizeof(entry)
        ok = first(h, C.byref(entry))
        while ok:
            yield entry
            entry = cls()
            entry.size = C.sizeof(entry)
            ok = next_fn(h, C.byref(entry))
    finally:
        close(h)


def assert_direct_child(pid):
    """拒绝附加到任意进程；调用者必须亲自 Popen 这个子进程。"""
    for e in _iterate(2, 0, PROCESSENTRY32W, process_first, process_next):
        if e.pid == pid:
            if e.parent_pid != os.getpid():
                raise PermissionError("PID %d is not a direct child of sampler PID %d" % (pid, os.getpid()))
            return {"pid": int(e.pid), "parent_pid": int(e.parent_pid), "exe": e.exe}
    raise ProcessLookupError(pid)


def list_thread_ids(pid):
    return [int(e.tid) for e in _iterate(4, 0, THREADENTRY32, thread_first, thread_next) if e.pid == pid]


def list_modules(pid):
    return sorted((int(e.base), int(e.base) + int(e.length), e.name, e.path)
                  for e in _iterate(8 | 16, pid, MODULEENTRY32W, module_first, module_next))


def read_times(handle, function=thread_times):
    creation, exit_time, kernel, user = [FILETIME() for _ in range(4)]
    if not function(handle, C.byref(creation), C.byref(exit_time), C.byref(kernel), C.byref(user)):
        return None
    def ticks(value):
        return (int(value.high) << 32) | int(value.low)
    k, u = ticks(kernel), ticks(user)
    return ticks(creation), (k + u) / 10_000_000, k / 10_000_000


def read_bytes(handle, address, count):
    if not count:
        return b""
    buf, done = C.create_string_buffer(count), SIZE_T()
    ok = read_memory(handle, PTR(address), buf, count, C.byref(done))
    if not ok or done.value != count:
        raise winerror("ReadProcessMemory(%#x, %d; got %d)" % (address, count, done.value))
    return buf.raw


def aligned_context():
    backing = C.create_string_buffer(C.sizeof(CONTEXT) + 15)
    address = (C.addressof(backing) + 15) & ~15
    context = CONTEXT.from_address(address)
    context.ContextFlags = 0x00100003  # AMD64 | CONTROL | INTEGER
    return backing, context, address


READ_CALLBACK = C.WINFUNCTYPE(BOOL, PTR, U64, PTR, U32, C.POINTER(U32))
FUNCTION_CALLBACK = C.WINFUNCTYPE(PTR, PTR, U64)
MODULE_CALLBACK = C.WINFUNCTYPE(U64, PTR, U64)
SYMBOL_CALLBACK = C.WINFUNCTYPE(BOOL, PTR, U32, U64, U64)


class IMAGEHLP_CBA_READ_MEMORY(C.Structure):
    _fields_ = [("addr", U64), ("buf", PTR), ("bytes", U32),
                ("bytesread", C.POINTER(U32))]


def load_dbghelp():
    """只加载 Windows 系统自带 DbgHelp，避免当前目录 DLL 搜索。"""
    dll = C.WinDLL(os.path.join(os.environ["SystemRoot"], "System32", "dbghelp.dll"), use_last_error=True)
    api(dll, "SymSetOptions", [U32], U32)
    api(dll, "SymGetOptions", [], U32)
    api(dll, "SymInitialize", [PTR, C.c_char_p, BOOL], BOOL)
    api(dll, "SymCleanup", [PTR], BOOL)
    api(dll, "SymRegisterCallback64", [PTR, SYMBOL_CALLBACK, U64], BOOL)
    api(dll, "StackWalk64", [U32, PTR, PTR, C.POINTER(STACKFRAME64), PTR,
                           READ_CALLBACK, FUNCTION_CALLBACK, MODULE_CALLBACK, PTR], BOOL)
    for name in ("SymSetExtendedOption", "SymGetExtendedOption"):
        if hasattr(dll, name):
            api(dll, name, [U32, BOOL] if "Set" in name else [U32], BOOL)
    return dll
