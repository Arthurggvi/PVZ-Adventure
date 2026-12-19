"""独立图形进程、隔离存档和有界日志；原始结果保存在本轮证据目录。"""
from pathlib import Path
import os,sys,subprocess,time,json,shutil,importlib.util,hashlib,random,argparse,ctypes as C,ctypes.wintypes as W
# 当前诊断唯一目录及官方引擎。
work=Path(r"D:\Dev\PvZ\_review")
root=work/"native_diagnosis_project_20261203"
out=work/"native_diagnosis_20261203"
exe=Path(r"C:\Users\Arthu\Desktop\Godot_v4.7.2-stable_win64.exe")
# 普通对照只读CPU计数；只有显式sample_native分组启用独立栈快照。
monitor=out/"thread_cpu.py"
if not monitor.exists():
    source=Path(r"D:\Dev\PvZ\PVZ-Adventure\docs\adventure\performance_baselines\dense_actor_lab_20261202\dense_actor_native_sampler.py.txt")
    monitor.write_bytes(source.read_bytes())
spec=importlib.util.spec_from_file_location("thread_cpu",monitor)
cpu=importlib.util.module_from_spec(spec)
spec.loader.exec_module(cpu)
# 独立窗口中的可用物理内存和提交量快照。
class Memory(C.Structure):
    _fields_=[("length",W.DWORD),("load",W.DWORD)]+[(n,C.c_uint64) for n in ("total_phys","avail_phys","total_page","avail_page","total_virt","avail_virt","avail_ext")]
def memory():
    value=Memory();value.length=C.sizeof(value)
    C.windll.kernel32.GlobalMemoryStatusEx(C.byref(value))
    return {n:getattr(value,n) for n in ("load","total_phys","avail_phys","total_page","avail_page")}
def save(path,value):
    path.write_text(json.dumps(value,ensure_ascii=False,indent=2),"utf-8")
def run(label,kind,profile,mode="full",engine=None,sample_native=False):
    assert not (profile and sample_native), "Do not combine two invasive profilers"
    selected_engine=Path(engine) if engine else exe
    assert selected_engine.is_file(), selected_engine
    native_module=None
    if sample_native:
        sys.path.insert(0,str(out/"native_sampler_dev"))
        import native_sampler as native_module
    # 每轮拒绝覆盖已有结果和任何玩家档。
    folder=out/label;folder.mkdir(exist_ok=False)
    app=folder/"furnace-review-diagnosis-appdata";local=folder/"local";app.mkdir();local.mkdir()
    env=dict(os.environ,APPDATA=str(app),LOCALAPPDATA=str(local),XDG_DATA_HOME=str(app),XDG_CONFIG_HOME=str(local))
    log=folder/"engine.log";console=folder/"console.log"
    collector=None;collector_log=None
    if profile:
        collector_log=(folder/"collector.log").open("wb")
        command=[sys.executable,str(out/"godot_remote_profiler.py"),"--port","6079","--out",str(folder/"profiler.jsonl"),"--raw",str(folder/"profiler.bin"),"--summary",str(folder/"profiler.summary.json"),"--start-on","diagnosis:ready","--stop-on","diagnosis:end","--max-functions","2048","--visual","--max-seconds","150"]
        collector=subprocess.Popen(command,stdout=collector_log,stderr=subprocess.STDOUT)
        deadline=time.monotonic()+5
        while time.monotonic()<deadline and "LISTENING" not in (folder/"collector.log").read_text("utf-8",errors="replace"):
            if collector.poll() is not None: raise RuntimeError("collector failed")
            time.sleep(.05)
        assert "LISTENING" in (folder/"collector.log").read_text("utf-8",errors="replace")
    command=[str(selected_engine),"--path",str(root),"--audio-driver","Dummy","--log-file",str(log),"--resolution","1066x600","--disable-vsync","--max-fps","0"]
    if profile: command+=["--remote-debug","tcp://127.0.0.1:6079"]
    if kind=="fixed":command+=["--fixed-fps","60"]
    command+=["res://tools/performance/diagnostic_barrage_probe.tscn","--","--profile-furnace"]
    command+=["--visual-ablation="+mode]
    if kind=="free":command+=["--diagnosis-free"]
    if profile:command+=["--native-profile"]
    # 保存命令和隔离环境的实际身份，不含其他环境变量。
    with selected_engine.open("rb") as engine_file:
        engine_hash=hashlib.file_digest(engine_file,"sha256").hexdigest()
    save(folder/"command.json",{"command":command,"user_data":str(app),"engine_sha256":engine_hash,"native_sampling":sample_native,"runner_sha256":hashlib.sha256(Path(__file__).read_bytes()).hexdigest()})
    failure=None;sample=None;native=None;stack=None;stack_result=None
    start=time.monotonic();last="";begin_mem=None;end_mem=None;detected_begin_ns=None;detected_end_ns=None
    # 栈采样器在战斗预热时准备，避免模块枚举进入测量窗口。
    jitter=random.Random(872631);next_log=0.
    with console.open("wb") as stream:
        process=subprocess.Popen(command,env=env,stdout=stream,stderr=subprocess.STDOUT)
        try:
            while process.poll() is None:
                now=time.monotonic()
                if now>=next_log:
                    next_log=now+.025
                    if now-start>150:failure="timeout"
                    if any(p.exists() and p.stat().st_size>8*1024*1024 for p in (log,console,folder/"collector.log")):failure="log_limit"
                    if log.exists():last=log.read_text("utf-8",errors="replace")
                    if "Parse Error" in last or last.count("ERROR:")>=3:failure="script_errors"
                    if sample_native and stack is None and stack_result is None and "DENSE_READY " in last:
                        stack=native_module.Sampler(process.pid,refresh_s=60.0)
                        stack.sample() # 窗口前预热展开器；正式分析按context时间排除此样本。
                    if sample is None and native is None and "DIAG_BEGIN " in last:
                        detected_begin_ns=time.perf_counter_ns()
                        sample=cpu.Sampler(process.pid);begin_mem=memory()
                    if sample is not None and "DIAG_END " in last:
                        detected_end_ns=time.perf_counter_ns()
                        native=sample.finish();sample=None;end_mem=memory()
                        if stack is not None:
                            stack_result=stack.finish();stack=None
                    if failure:process.kill();break
                if sample is not None and stack is not None:
                    stack.sample()
                    # 独立抖动减少与60Hz更新节律发生周期锁定的风险。
                    time.sleep(jitter.uniform(.002,.005))
                else:time.sleep(.005 if sample_native else .025)
        except BaseException as exc:
            failure="runner_exception:"+type(exc).__name__+":"+str(exc)
            if process.poll() is None:process.kill()
        finally:
            code=process.wait()
            if sample is not None:native=sample.finish();sample=None
            if stack is not None:stack_result=stack.finish();stack=None
    # 退出后排空日志用于诊断；不能把迟到发现的END伪装成热窗口边界。
    final_log=log.read_text("utf-8",errors="replace") if log.exists() else ""
    native_window_ok=(not sample_native) or (detected_begin_ns is not None and detected_end_ns is not None and stack_result is not None and any(detected_begin_ns<=row.get("context_perf_ns",-1)<detected_end_ns for row in stack_result.get("raw_samples",[])))
    if not native_window_ok:failure=failure or "native_window_missing_live_marker_or_samples"
    if stack_result is not None:
        stack_result["end_marker_present_in_final_log"]="DIAG_END " in final_log
        stack_result["native_window_ok"]=native_window_ok
        stack_result["window_detection"]={"begin_perf_ns":detected_begin_ns,"end_perf_ns":detected_end_ns,"log_poll_s":.025,"note":"One warmup sample precedes the markers; filter by context_perf_ns. Module refresh is60s, outside the bounded measurement window. Exclude 50ms from both detected ends for conservative steady-window attribution. CPU counters here include sampler warmup; status.cpu_window is the separate measurement window."}
        save(folder/"native_stacks.json",stack_result)
    if collector is not None:
        try:collector.wait(timeout=8)
        except subprocess.TimeoutExpired:collector.kill();collector.wait();failure=failure or "collector_timeout"
        collector_log.close()
    text=log.read_text("utf-8",errors="replace") if log.exists() else console.read_text("utf-8",errors="replace")
    # 原始玩家路径始终位于本轮隔离目录；复制后仅保留必要证据。
    reports=list(app.rglob("diagnosis_report.json"))
    if len(reports)==1:shutil.copy2(reports[0],folder/"report.json")
    traces=list(app.rglob("owner_battle_trace.json"))
    if len(traces)==1:shutil.copy2(traces[0],folder/"battle_trace.json")
    errors=[line for line in text.splitlines() if any(t in line for t in ("SCRIPT ERROR:","ERROR:","ObjectDB instances","resources still in use at exit","RID allocations"))]
    ok=code==0 and not failure and not errors and "DENSE_PASS" in text and len(reports)==1
    if profile:
        summary=folder/"profiler.summary.json"
        if not summary.exists():ok=False
        else:
            data=json.loads(summary.read_text("utf-8"))
            ok=ok and not data["errors"] and data["begin_seen"] and data["end_seen"] and data["selected_unique_frames"]>0
    status={"ok":ok,"label":label,"kind":kind,"profile":profile,"ablation":mode,"revision":5,"native_sampling":sample_native,"native_window_ok":native_window_ok,"engine":str(selected_engine),"exit":code,"failure":failure,"seconds":time.monotonic()-start,"errors":errors[:10],"cpu_window":native,"memory_begin":begin_mem,"memory_end":end_mem,"cpu_window_note":"External log marker detection at25ms polling. Phase events provide precise engine window. Native stack sampling, if enabled, is separately recorded."}
    save(folder/"status.json",status)
    print("DIAG_RUN",json.dumps({k:v for k,v in status.items() if k not in ("cpu_window",)}),flush=True)
    for line in text.splitlines():
        if line.startswith(("DENSE_REPORT ","DENSE_PASS","DIAG_BEGIN ","DIAG_END ")) or "ERROR:" in line:print(line[:1800],flush=True)
    return ok
if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("label");parser.add_argument("kind",choices=["fixed","free"])
    parser.add_argument("profile",nargs="?",default="no",choices=["no","profile"])
    parser.add_argument("mode",nargs="?",default="full")
    parser.add_argument("--engine");parser.add_argument("--sample-native",action="store_true")
    args=parser.parse_args()
    raise SystemExit(0 if run(args.label,args.kind,args.profile=="profile",args.mode,args.engine,args.sample_native) else 1)
