"""自有 Windows x64 子进程：短暂栈快照、恢复后展开、离线解析地址。

用法：child = subprocess.Popen(...); s = Sampler(child.pid)
      s.sample(); ...; result = s.finish()

这里记录的是墙钟时刻的线程栈，不是调度器确认的 CPU 独占样本。
禁止把叶子命中比例换算成 CPU 自耗时。CPU 时间另外由 Windows 计数器读取。
"""
import bisect
import collections
import ctypes as C
import os
import struct
import threading
import time

import win64_native_api as W

_DBGHELP_LOCK = threading.RLock()
_DBGHELP_ACTIVE = False


class _Module:
    def __init__(self, index, row, hprocess):
        self.index = index
        self.base, self.end, self.name, self.path = row
        self.entries = None
        self.begins = []
        self.pdata_rva = self.pdata_size = 0
        self.error = None
        try:
            head = W.read_bytes(hprocess, self.base, min(4096, self.end - self.base))
            if head[:2] != b"MZ":
                raise ValueError("missing MZ")
            nt = struct.unpack_from("<I", head, 60)[0]
            if nt > 1024 * 1024:
                raise ValueError("invalid NT header offset")
            if nt + 264 > len(head):
                head = W.read_bytes(hprocess, self.base, nt + 264)
            if head[nt:nt + 4] != b"PE\0\0":
                raise ValueError("missing PE")
            if struct.unpack_from("<H", head, nt + 4)[0] != 0x8664:
                raise ValueError("not AMD64 PE")
            optional = nt + 24
            if struct.unpack_from("<H", head, optional)[0] != 0x20b:
                raise ValueError("not PE32+")
            if struct.unpack_from("<I", head, optional + 108)[0] <= 3:
                return
            self.pdata_rva, self.pdata_size = struct.unpack_from("<II", head, optional + 112 + 3 * 8)
            if not self.pdata_rva or not self.pdata_size:
                return
            if (self.pdata_size % 12 or self.pdata_size > 32 * 1024 * 1024 or
                    self.pdata_rva + self.pdata_size > self.end - self.base):
                raise ValueError("invalid exception directory")
            data = W.read_bytes(hprocess, self.base + self.pdata_rva, self.pdata_size)
            count = len(data) // 12
            self.entries = (W.RUNTIME_FUNCTION * count).from_buffer_copy(data)
            self.begins = [int(row.BeginAddress) for row in self.entries]
            if any(a > b for a, b in zip(self.begins, self.begins[1:])):
                raise ValueError("unsorted exception directory")
        except Exception as exc:
            self.entries, self.begins = None, []
            self.error = "%s: %s" % (type(exc).__name__, exc)

    def function_pointer(self, address):
        if self.entries is None:
            return 0
        rva = address - self.base
        index = bisect.bisect_right(self.begins, rva) - 1
        if index < 0 or rva >= self.entries[index].EndAddress:
            return 0  # 没有表项也可能是合法叶子函数，由展开器处理。
        return C.addressof(self.entries) + index * C.sizeof(W.RUNTIME_FUNCTION)

    def report(self):
        return {"id": self.index, "base": hex(self.base), "end": hex(self.end),
                "name": self.name, "path": self.path, "size": self.end - self.base,
                "exception_rva": hex(self.pdata_rva), "exception_size": self.pdata_size,
                "runtime_function_entries": len(self.begins), "metadata_error": self.error}


class Sampler:
    """仅接受本 Python 进程直接创建的子进程 PID；默认采样最早创建的线程。"""
    def __init__(self, pid, *, max_frames=96, stack_bytes=256 * 1024,
                 max_unwind_ms=6.0, refresh_s=1.0):
        global _DBGHELP_ACTIVE
        if max_frames < 2 or stack_bytes < 8192 or stack_bytes > 4 * 1024 * 1024:
            raise ValueError("invalid frame or stack-snapshot limit")
        self.pid = int(pid)
        self.ownership = W.assert_direct_child(self.pid)
        self.h = self.hprocess = W.open_process(0x1000 | 0x400 | 0x10, False, self.pid)
        if not self.h:
            raise W.winerror("OpenProcess")
        self.closed = False
        self._finished = None
        self.threads = {}
        self._thread_seen_at = {}
        self._all_modules = []
        self._module_by_key = {}
        self._current_modules = []
        self._bases = []
        self._image_pages = {}
        self._image_page_limit = 4096
        self._active_snapshot = None
        self._callback_faults = collections.Counter()
        self._callback_totals = collections.Counter()
        self.counters = collections.Counter()
        self.terminations = collections.Counter()
        self.samples = collections.Counter()
        self.addresses = collections.Counter()
        self.raw_samples = []
        self.calls = 0
        self.pause = self.max_pause = 0.0
        self.sample_wall_sum = self.sample_wall_max = 0.0
        self.max_frames = int(max_frames)
        self.stack_bytes = int(stack_bytes)
        self.max_unwind_s = float(max_unwind_ms) / 1000
        self.refresh_s = float(refresh_s)
        self.start = self.startperf = time.perf_counter()
        self.start_perf_ns = time.perf_counter_ns()
        self.start_unix_ns = time.time_ns()
        self.begin = W.read_times(self.h, W.process_times)
        self._stack_buffer = C.create_string_buffer(self.stack_bytes)
        self._context_backing, self._context, self._context_addr = W.aligned_context()
        self._dbg = None
        self._dbg_session = False
        self._dbg_claim = False
        self.dbghelp_info = {"available": False, "network_search": False,
                             "symbol_modules_loaded": False, "search_path": "",
                             "custom_pe_exception_tables": True}
        try:
            self._refresh_threads()
            if not self.threads:
                raise RuntimeError("No accessible threads in owned child")
            self.main = min(self.threads, key=lambda tid: self.threads[tid][1][0])
            self._refresh_modules()
            self._last_refresh = time.perf_counter()
            self._read_cb = W.READ_CALLBACK(self._read_callback)
            self._function_cb = W.FUNCTION_CALLBACK(self._function_callback)
            self._module_cb = W.MODULE_CALLBACK(self._module_callback)
            self._symbol_cb = W.SYMBOL_CALLBACK(self._symbol_callback)
            with _DBGHELP_LOCK:
                if _DBGHELP_ACTIVE:
                    raise RuntimeError("Only one native Sampler session per Python process is supported")
                _DBGHELP_ACTIVE = True
                self._dbg_claim = True
                try:
                    self._dbg = W.load_dbghelp()
                    self._old_options = self._dbg.SymGetOptions()
                    options = 0x4 | 0x80 | 0x200 | 0x1000 | 0x20000 | 0x80000 | 0x200000 | 0x02000000
                    self._dbg.SymSetOptions(options)
                    self.dbghelp_info["options"] = hex(options)
                    if hasattr(self._dbg, "SymSetExtendedOption") and hasattr(self._dbg, "SymGetExtendedOption"):
                        self._old_network_option = bool(self._dbg.SymGetExtendedOption(4))
                        self._dbg.SymSetExtendedOption(4, True)
                        self.dbghelp_info["disallow_network_paths"] = bool(self._dbg.SymGetExtendedOption(4))
                    # False：不扫描模块，也不加载/查找 PDB；表项来自我们自己的 .pdata。
                    if not self._dbg.SymInitialize(self.h, b"", False):
                        raise W.winerror("SymInitialize")
                    self._dbg_session = True
                    if not self._dbg.SymRegisterCallback64(self.h, self._symbol_cb, 0):
                        raise W.winerror("SymRegisterCallback64")
                    self.dbghelp_info["available"] = True
                except Exception as exc:
                    self.dbghelp_info["fallback_error"] = "%s: %s" % (type(exc).__name__, exc)
                    self.counters["dbghelp_initialization_failure"] += 1
            self.setup_wall_s = time.perf_counter() - self.start
        except Exception:
            self._close()
            raise

    def _refresh_threads(self):
        for tid in W.list_thread_ids(self.pid):
            if tid in self.threads:
                continue
            handle = W.open_thread(0x40 | 0x2 | 0x8, False, tid)
            if not handle:
                self.counters["thread_open_failure"] += 1
                continue
            # 快照到 OpenThread 之间 TID 可能复用；校验实际句柄，绝不暂停他进程线程。
            if W.get_process_id_of_thread(handle) != self.pid:
                W.close(handle)
                self.counters["thread_owner_mismatch"] += 1
                continue
            values = W.read_times(handle)
            if values is None:
                W.close(handle)
                self.counters["thread_times_failure"] += 1
                continue
            self.threads[tid] = (handle, values)
            self._thread_seen_at[tid] = time.perf_counter() - self.start

    def _refresh_modules(self):
        current = []
        for row in W.list_modules(self.pid):
            key = row
            module = self._module_by_key.get(key)
            if module is None:
                module = _Module(len(self._all_modules), row, self.h)
                self._all_modules.append(module)
                self._module_by_key[key] = module
                if module.error:
                    self.counters["module_metadata_failure"] += 1
            current.append(module)
        self._current_modules = current
        self._bases = [m.base for m in current]
        # 兼容旧 runner 中的只读字段。
        self.mods = [(m.base, m.end, m.name, m.path) for m in current]
        self.bases = list(self._bases)

    def _module(self, address):
        i = bisect.bisect_right(self._bases, address) - 1
        if i >= 0 and address < self._current_modules[i].end:
            return self._current_modules[i]
        return None

    def _image_bytes(self, module, address, count):
        """恢复后只读取已知 PE 映像；包括展开尾声所需的 .text。"""
        if address < module.base or address + count > module.end:
            raise ValueError("image read crossed module boundary")
        chunks = []
        while count:
            page = max(module.base, address & ~4095)
            size = min(4096, module.end - page)
            key = module.index, page
            data = self._image_pages.get(key)
            if data is None:
                data = W.read_bytes(self.h, page, size)
                self._callback_totals["image_page_reads"] += 1
                if len(self._image_pages) >= self._image_page_limit:
                    self._image_pages.clear()
                    self._callback_totals["image_cache_clears"] += 1
                self._image_pages[key] = data
            take = min(count, len(data) - (address - page))
            if take <= 0:
                raise ValueError("empty image page")
            chunks.append(data[address - page:address - page + take])
            address += take
            count -= take
        return b"".join(chunks)

    def _read_callback(self, hprocess, address, buffer, count, bytes_read):
        if bytes_read:
            bytes_read[0] = 0
        self._callback_totals["read_requests"] += 1
        try:
            snap = self._active_snapshot
            if snap is None:
                self._callback_faults["read_without_snapshot"] += 1
                return 0
            if count == 0:
                return 1
            if not buffer or count > 1024 * 1024:
                self._callback_faults["invalid_read_request"] += 1
                return 0
            start, end = snap["stack_start"], snap["stack_end"]
            if start <= address and address + count <= end:
                C.memmove(buffer, C.addressof(self._stack_buffer) + address - start, count)
                self._callback_totals["snapshot_reads"] += 1
            else:
                # 任何栈区间之外的读都只能来自已知映像；绝不读恢复后的活动栈。
                module = self._module(address)
                if module is None:
                    reason = "stack_snapshot_limit" if snap["stack_region_start"] <= address < snap["stack_region_end"] else "non_image_non_snapshot_read"
                    self._callback_faults[reason] += 1
                    return 0
                data = self._image_bytes(module, address, count)
                C.memmove(buffer, data, count)
            if bytes_read:
                bytes_read[0] = count
            return 1
        except Exception as exc:
            self._callback_faults["read_exception:" + type(exc).__name__] += 1
            return 0

    def _function_callback(self, hprocess, address):
        self._callback_totals["function_lookups"] += 1
        try:
            module = self._module(address)
            if module is None:
                self._callback_faults["function_unknown_module"] += 1
                return 0
            if module.error:
                self._callback_faults["function_module_metadata_error"] += 1
                return 0
            pointer = module.function_pointer(address)
            if not pointer:
                self._callback_totals["no_runtime_function_entry"] += 1
            return pointer
        except Exception as exc:
            self._callback_faults["function_exception:" + type(exc).__name__] += 1
            return 0

    def _module_callback(self, hprocess, address):
        module = self._module(address)
        return module.base if module else 0

    def _symbol_callback(self, hprocess, action, data, user_context):
        if action != 6 or not data:  # CBA_READ_MEMORY
            return 0
        request = W.IMAGEHLP_CBA_READ_MEMORY.from_address(data)
        return self._read_callback(hprocess, request.addr, request.buf, request.bytes, request.bytesread)

    def _capture(self, record):
        ctx = self._context
        C.memset(self._context_addr, 0, C.sizeof(W.CONTEXT))
        ctx.ContextFlags = 0x00100003
        mbi, done = W.MEMORY_BASIC_INFORMATION(), W.SIZE_T()
        handle = self.threads[self.main][0]
        previous = None
        resume_failure = False
        begun = time.perf_counter_ns()
        record["suspend_request_perf_ns"] = begun
        try:
            previous = W.suspend(handle)
            if previous == 0xffffffff:
                previous = None
                record["capture_error"] = "SuspendThread:%d" % C.get_last_error()
                self.counters["suspend_failure"] += 1
                return False
            record["previous_suspend_count"] = int(previous)
            if previous:
                self.counters["already_suspended"] += 1
            if not W.get_context(handle, W.PTR(self._context_addr)):
                record["capture_error"] = "GetThreadContext:%d" % C.get_last_error()
                self.counters["context_failure"] += 1
                return False
            record["context_perf_ns"] = time.perf_counter_ns()
            record["leaf_pc"], record["rsp"] = hex(ctx.Rip), hex(ctx.Rsp)
            if not W.query_memory(self.h, W.PTR(ctx.Rsp), C.byref(mbi), C.sizeof(mbi)):
                record["capture_error"] = "VirtualQueryEx:%d" % C.get_last_error()
                self.counters["stack_query_failure"] += 1
                return False
            region_start = int(mbi.BaseAddress or 0)
            region_end = region_start + int(mbi.RegionSize)
            if mbi.State != 0x1000 or mbi.Protect & (0x100 | 0x1):
                record["capture_error"] = "stack_not_committed_readable"
                self.counters["stack_protection_failure"] += 1
                return False
            start = max(region_start, int(ctx.Rsp) & ~4095)
            count = min(self.stack_bytes, region_end - start)
            if count <= 0:
                record["capture_error"] = "empty_stack_region"
                return False
            if not W.read_memory(self.h, W.PTR(start), self._stack_buffer, count, C.byref(done)) or done.value != count:
                record["capture_error"] = "ReadProcessMemory(stack):%d:%d/%d" % (C.get_last_error(), done.value, count)
                self.counters["stack_copy_failure"] += 1
                return False
            record.update(stack_start=hex(start), stack_bytes=int(done.value),
                          stack_region_bytes=region_end - region_start,
                          stack_snapshot_truncated=start + count < region_end)
            self._active_snapshot = {"stack_start": start, "stack_end": start + count,
                                     "stack_region_start": region_start, "stack_region_end": region_end}
            return True
        finally:
            if previous is not None:
                resumed = W.resume(handle)
                if resumed == 0xffffffff:
                    self.counters["resume_failure"] += 1
                    record["resume_error"] = C.get_last_error()
                    # 失败没有扣减 suspend count；仅重试一次，绝不清空其他人的暂停计数。
                    resumed = W.resume(handle)
                    if resumed == 0xffffffff:
                        self.counters["resume_retry_failure"] += 1
                        code = W.U32()
                        exit_known = bool(W.get_exit_code_thread(handle, C.byref(code)))
                        record["resume_failure_thread_exit_code"] = int(code.value) if exit_known else None
                        # 只有已确认线程结束才能免除恢复；状态未知也必须报致命错误。
                        resume_failure = not exit_known or code.value == 259
                    else:
                        self.counters["resume_retry_success"] += 1
                elif resumed != previous + 1:
                    self.counters["resume_count_mismatch"] += 1
            ended = time.perf_counter_ns()
            record["resume_perf_ns"] = ended
            elapsed = (ended - begun) / 1e9
            record["suspend_resume_s"] = elapsed
            self.pause += elapsed
            self.max_pause = max(self.max_pause, elapsed)
            if resume_failure:
                raise RuntimeError("ResumeThread failed twice; owned target thread is alive or its exit state is unknown")

    def _frame(self, pc, sp, leaf):
        module = self._module(pc)
        result = {"pc": hex(pc), "sp": hex(sp), "module_id": None, "rva": None, "lookup_rva": None}
        if module:
            rva = pc - module.base
            result.update(module_id=module.index, rva=hex(rva),
                          lookup_rva=hex(rva if leaf else max(0, rva - 1)))
        return result

    def _walk(self, record, captured):
        ctx = self._context
        if not ctx.Rip:
            return [], "no_context", 0
        frames = [self._frame(int(ctx.Rip), int(ctx.Rsp), True)]
        if not captured:
            return frames, "leaf_only_capture_failure", 0
        if not self.dbghelp_info["available"]:
            return frames, "leaf_only_dbghelp_unavailable", 0
        if frames[0]["module_id"] is None:
            return frames, "leaf_only_unknown_module", 0
        if self._all_modules[frames[0]["module_id"]].error:
            self._callback_faults["function_module_metadata_error"] += 1
            return frames, "leaf_only_module_metadata_failure", 0
        # 原始上下文不让 StackWalk64 改写，便于保留准确叶子 PC。
        backing, work, address = W.aligned_context()
        C.memmove(address, self._context_addr, C.sizeof(W.CONTEXT))
        frame = W.STACKFRAME64()
        frame.AddrPC.Offset, frame.AddrPC.Mode = ctx.Rip, 3
        frame.AddrStack.Offset, frame.AddrStack.Mode = ctx.Rsp, 3
        frame.AddrFrame.Offset, frame.AddrFrame.Mode = ctx.Rbp, 3
        seen = {(int(ctx.Rip), int(ctx.Rsp))}
        deadline = time.perf_counter() + self.max_unwind_s
        steps = 0
        termination = "frame_limit"
        with _DBGHELP_LOCK:
            while len(frames) < self.max_frames:
                if time.perf_counter() >= deadline:
                    termination = "unwind_time_budget"
                    break
                steps += 1
                ok = self._dbg.StackWalk64(0x8664, self.h, self.threads[self.main][0],
                                          C.byref(frame), W.PTR(address), self._read_cb,
                                          self._function_cb, self._module_cb, None)
                if self._callback_faults:
                    # 失败表项不能冒充合法叶子函数。丢弃本轮推导帧，保留此前可靠前缀。
                    termination = "callback_read_or_metadata_failure"
                    break
                if not ok:
                    termination = "stackwalk_false"  # 文档不保证 GetLastError 有意义。
                    break
                pc, sp = int(frame.AddrPC.Offset), int(frame.AddrStack.Offset)
                if not pc:
                    termination = "zero_pc"
                    break
                pair = pc, sp
                if pair in seen:
                    if steps == 1:
                        # 部分 DbgHelp 版本首轮仅返回输入叶子。
                        if not frame.AddrReturn.Offset:
                            termination = "zero_return"
                            break
                        continue
                    termination = "repeated_frame"
                    break
                if sp < int(frames[-1]["sp"], 16):
                    termination = "nonmonotonic_stack"
                    break
                seen.add(pair)
                frames.append(self._frame(pc, sp, False))
                if frames[-1]["module_id"] is None:
                    termination = "unknown_module_frame"
                    break
                if not frame.AddrReturn.Offset:
                    termination = "zero_return"
                    break
        return frames, termination, steps

    def sample(self):
        if self.closed:
            raise RuntimeError("Sampler has finished")
        begin = time.perf_counter_ns()
        record = {"index": self.calls, "request_perf_ns": begin,
                  "t_rel_s": (begin - self.start_perf_ns) / 1e9, "main_tid": self.main}
        self.calls += 1
        if time.perf_counter() - self._last_refresh >= self.refresh_s:
            try:
                self._refresh_modules()
                self._refresh_threads()
            except Exception as exc:
                self.counters["refresh_failure:" + type(exc).__name__] += 1
            self._last_refresh = time.perf_counter()
        self._callback_faults = collections.Counter()
        self._active_snapshot = None
        try:
            captured = self._capture(record)
            walk_begin = time.perf_counter_ns()
            frames, termination, steps = self._walk(record, captured)
            record.update(frames=frames, unwind_status=termination, stackwalk_steps=steps,
                          unwind_wall_s=(time.perf_counter_ns() - walk_begin) / 1e9,
                          unwind_read_faults=dict(self._callback_faults))
            self.terminations[termination] += 1
            self.counters.update(self._callback_faults)
            if self._callback_faults:
                self.counters["unwind_fault_samples"] += 1
            if len(frames) <= 1:
                self.counters["leaf_only_samples"] += 1
            if frames:
                self.counters["samples_with_context"] += 1
                module_id, rva = frames[0]["module_id"], frames[0]["rva"]
                if module_id is None:
                    self.samples["unknown"] += 1
                else:
                    name = self._all_modules[module_id].name
                    self.samples[name] += 1
                    self.addresses[(module_id, int(rva, 16))] += 1
            main_times = W.read_times(self.threads[self.main][0])
            record["main_cpu_s"] = main_times[1] if main_times else None
            record["cpu_counter_perf_ns"] = time.perf_counter_ns()
            return record
        finally:
            self._active_snapshot = None
            ended = time.perf_counter_ns()
            record["sample_done_perf_ns"] = ended
            elapsed = (ended - begin) / 1e9
            record["sample_wall_s"] = elapsed
            self.sample_wall_sum += elapsed
            self.sample_wall_max = max(self.sample_wall_max, elapsed)
            self.raw_samples.append(record)

    def _close(self):
        global _DBGHELP_ACTIVE
        if self.closed:
            return
        with _DBGHELP_LOCK:
            if self._dbg_session:
                if not self._dbg.SymCleanup(self.h):
                    self.counters["symcleanup_failure"] += 1
                self._dbg_session = False
            if self._dbg is not None and hasattr(self, "_old_options"):
                self._dbg.SymSetOptions(self._old_options)
                if hasattr(self, "_old_network_option"):
                    self._dbg.SymSetExtendedOption(4, self._old_network_option)
            if self._dbg_claim:
                _DBGHELP_ACTIVE = False
                self._dbg_claim = False
        for handle, _ in self.threads.values():
            W.close(handle)
        if self.h:
            W.close(self.h)
        self.closed = True

    def finish(self):
        if self._finished is not None:
            return self._finished
        wall = time.perf_counter() - self.start
        end = W.read_times(self.h, W.process_times)
        thread_rows = []
        for tid, (handle, initial) in self.threads.items():
            now = W.read_times(handle)
            if now:
                thread_rows.append({"id": tid, "main": tid == self.main,
                                    "cpu_s": now[1] - initial[1], "kernel_s": now[2] - initial[2],
                                    "first_observed_rel_s": self._thread_seen_at[tid]})
            else:
                self.counters["finish_thread_times_failure"] += 1
        self._close()
        depths = [len(row.get("frames", [])) for row in self.raw_samples]
        self._finished = {
            "schema": "native_wall_stack_snapshot_v1", "pid": self.pid,
            "ownership": self.ownership, "wall_s": wall, "setup_wall_s": self.setup_wall_s,
            "start_perf_ns": self.start_perf_ns, "start_unix_ns": self.start_unix_ns,
            "process_cpu_s": end[1] - self.begin[1] if end and self.begin else None,
            "process_kernel_s": end[2] - self.begin[2] if end and self.begin else None,
            "main_tid": self.main, "main_thread_selection": "earliest_creation_time",
            "threads": sorted(thread_rows, key=lambda row: -row["cpu_s"]),
            "module_wall_samples": dict(self.samples),
            "hot_rvas": [{"module_id": key[0], "module": self._all_modules[key[0]].name,
                          "rva": hex(key[1]), "samples": value}
                         for key, value in self.addresses.most_common(100)],
            "sampling_calls": self.calls, "suspended_sum_s": self.pause,
            "max_sample_context_s": self.max_pause,
            "suspend_resume_roundtrip_sum_s": self.pause,
            "suspend_resume_roundtrip_max_s": self.max_pause,
            "sample_wall_sum_s": self.sample_wall_sum,
            "sample_wall_max_s": self.sample_wall_max,
            "stack_depth_mean": sum(depths) / len(depths) if depths else 0,
            "stack_depth_max": max(depths, default=0),
            "unwind_terminations": dict(self.terminations), "counters": dict(self.counters),
            "callback_counters": dict(self._callback_totals), "dbghelp": self.dbghelp_info,
            "limits": {"max_frames": self.max_frames, "stack_bytes": self.stack_bytes,
                       "unwind_wall_budget_s": self.max_unwind_s, "module_refresh_s": self.refresh_s},
            "modules": [m.report() for m in self._all_modules], "raw_samples": self.raw_samples,
            "limitations": [
                "Wall-time thread snapshots, including waits; not scheduler-confirmed on-CPU samples or CPU-exclusive time.",
                "CPU counters measure intervals separately; they do not prove that the sampled leaf was running.",
                "Only the earliest-created thread is stack-sampled; CPU counters cover discovered threads and the process.",
                "Context and bounded stack are copied while suspended; all StackWalk64 work occurs after ResumeThread.",
                "No live stack fallback. Truncated snapshots, failed reads, unknown/JIT code, missing PE unwind metadata and stack switches can stop unwinding.",
                "PE image bytes are read/cached after resume; concurrent module unload/reload or code patching is unsupported.",
                "Return frames retain raw return PCs; lookup_rva subtracts one only for offline call-site attribution. Inline/tail-call frames may be absent.",
                "Suspend/resume roundtrip includes both API calls; Windows API latency has no hard upper bound. Sampling itself perturbs scheduling.",
                "Thread enumeration is periodic; short-lived threads may be absent from per-thread rows. Process CPU still includes their accounted time.",
                "No symbols are downloaded or loaded. Resolve RVAs later against the exact diagnostic executable, not the official differently-built binary.",
            ],
        }
        return self._finished

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc_value, traceback):
        self.finish()
