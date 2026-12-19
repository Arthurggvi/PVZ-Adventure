#!/usr/bin/env python3
"""只读采集安卓游戏图层的呈现间隔。先 --list，再用 --layer 指定完整名称。"""

import argparse
import bisect
import heapq
import json
import math
import shlex
import subprocess
import sys
import threading
import time

## 安卓发行预设中的包名，只列出游戏的候选表面。
PACKAGE = "io.github.arthurggvi.pvzadventure"
## FrameTracker 中时间戳仍未就绪的标志。
PENDING = (1 << 63) - 1
## 单次查询上限，单位为秒。
TIMEOUT = 5
## 单次接收的标准输出和错误合计上限，单位为字节。
LIMIT = 256 * 1024


## 只运行 [param command] 对应的本地查询，限时限量，失败不回显设备信息。
def read_command(command):
    with subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT) as child:
        # 覆盖阻塞读和进程退出两个阶段。
        watchdog = threading.Timer(TIMEOUT, child.kill)
        watchdog.start()
        try:
            # 多取一个字节识别截断，禁止使用部分历史。
            result = child.stdout.read(LIMIT + 1)
            if len(result) > LIMIT:
                raise RuntimeError("adb 输出超过上限，未采信部分结果")
            if child.wait() != 0:
                raise RuntimeError("adb 超时或查询失败，请检查序列号、连接和授权")
        finally:
            watchdog.cancel()
            if child.poll() is None:
                child.kill()
    return result.decode("utf-8")


## 在 [param args] 选定的设备运行 [param query]，不经过本机命令解释器。
def shell(args, query):
    return read_command([args.adb, "-s", args.serial, "shell", query])


## 解析 [param text] 中的刷新周期和单个图层已呈现时间，两者均为纳秒。
def parse(text):
    # 第一行是屏幕周期，后面的历史按从旧到新排列。
    lines = [line.split() for line in text.splitlines() if line.strip()]
    if not lines or len(lines[0]) != 1 or not 2 <= len(lines) <= 128:
        raise ValueError("未获得唯一图层的历史，检查图层名称和系统支持")
    # 屏幕周期不代表游戏帧率。
    period = int(lines[0][0])
    if not 0 < period <= 1_000_000_000:
        raise ValueError("刷新周期无效")
    # 跳过尚未填满的开头和仍在等待的末尾，拒绝中间断档。
    presented = []
    # 已出现过未完成的尾部。
    pending = False
    for row in lines[1:]:  # 三列分别为期望、实际呈现和准备时间。
        if len(row) != 3:
            raise ValueError("图层历史格式不符")
        # 只用 SurfaceFlinger 的实际呈现时间。
        _, actual, _ = map(int, row)
        if not 0 < actual < PENDING:
            pending = bool(presented)
            continue
        if pending or (presented and actual <= presented[-1]):
            raise ValueError("呈现时间断档、重复或回退")
        presented.append(actual)
    if not presented:
        raise ValueError("该图层没有有效的呈现时间")
    return period, presented


## 统计 [param intervals] 的最近秩分位数和连续长帧，纳秒换算为毫秒。
def summary(intervals):
    # 用于分位数的有序样本，保留原始序列查找连续长帧。
    ordered = sorted(intervals)
    # 未四舍五入的时间跨度。
    duration = sum(ordered) / 1e9
    # 连续超过 20 毫秒的当前次数与最大次数。
    streak = longest = 0
    for delta in intervals:  # 相邻呈现的间隔。
        streak = streak + 1 if delta > 20_000_000 else 0
        longest = max(streak, longest)
    # 输出最少的复核指标，不把某个刷新周期直接当成 60 Hz。
    stats = {
        "intervals": len(ordered),
        "duration_s": round(duration, 4),
        "fps": round(len(ordered) / duration, 3),
        "max_ms": round(ordered[-1] / 1e6, 3),
        "over_20ms": sum(delta > 20_000_000 for delta in ordered),
        "over_33_33ms": sum(delta > 33_330_000 for delta in ordered),
        "longest_over_20ms": longest,
        "at_least_100ms": sum(delta >= 100_000_000 for delta in ordered),
    }
    for pct in (50, 95, 99):  # 最近秩百分位。
        stats[f"p{pct}_ms"] = round(ordered[math.ceil(len(ordered) * pct / 100) - 1] / 1e6, 3)
    return stats


## 读取 [param args] 指定的图层。只统计首次查询之后的新帧，要求历史连续覆盖整个窗口。
def capture(args):
    # adb 将 shell 子命令转交设备端，名称必须作为一个参数。
    query = "dumpsys SurfaceFlinger --latency " + shlex.quote(args.layer)
    # 初始刷新周期及旧记录，不计入统计。
    period, history = parse(shell(args, query))
    # 每次必须再次观测到上一轮的尾部，否则可能已覆盖尚未读取的记录。
    last = history[-1]
    # 观测到的周期变化次数、最短和最长周期。
    changes = 0
    minimum = maximum = period
    # 从第二次读取中第一个新帧起算，丢弃启动前的残余间隔。
    stamps = []
    # 窗口结束后允许短暂等待最后一次呈现。
    deadline = time.monotonic() + args.seconds + TIMEOUT
    while time.monotonic() < deadline:
        time.sleep(0.5)
        # 下一次周期和历史快照。
        current, history = parse(shell(args, query))
        changes += current != period
        period = current
        minimum, maximum = min(minimum, period), max(maximum, period)
        if last not in history:
            raise ValueError("两次观测不连续，图层已切换或历史被覆盖")
        for stamp in history[history.index(last) + 1:]:  # 仅处理尚未纳入统计的呈现。
            if not stamps:
                # 在确认收到新帧之后再提示，进关操作不会落入已丢弃的历史区间。
                print("已收到新的呈现帧，可以开始操作。", file=sys.stderr, flush=True)
            stamps.append(stamp)
            last = stamp
            if last - stamps[0] >= args.seconds * 1_000_000_000:
                return report(args.seconds, stamps, minimum, maximum, changes)
    raise RuntimeError("图层停更或观测未覆盖请求时长")


## 将 [param stamps] 按实际时间分段，记录 [param seconds] 请求时长和
## [param minimum]、[param maximum] 周期范围及 [param changes] 变化次数。
def report(seconds, stamps, minimum, maximum, changes):
    if len(stamps) < 2:
        raise ValueError("没有可统计的呈现间隔")
    # 跨越时间中点的间隔归后段。
    split = max(0, bisect.bisect_left(stamps, (stamps[0] + stamps[-1]) // 2) - 1)
    # 从相邻的实际呈现时间求间隔，分段不重复统计。
    intervals = [b - a for a, b in zip(stamps, stamps[1:])]
    # 只保留最长的八处停顿。时间从首个新呈现帧算起，便于和进关、选卡、部署的操作记录对齐。
    indices = heapq.nlargest(8, (i for i, gap in enumerate(intervals) if gap >= 100_000_000),
                             key=intervals.__getitem__)
    # 保留短采样原有字段。首个间隔跨过半程时仍应报告这次卡顿，不虚构前半段帧率。
    result = {
        "requested_s": seconds,
        "period_ns_min": minimum, "period_ns_max": maximum,
        "period_changes": changes,
        "total": summary(intervals),
        "gaps_100ms": [
            {"start_ms": round((stamps[i] - stamps[0]) / 1e6, 3), "gap_ms": round(intervals[i] / 1e6, 3)}
            for i in indices  # 从停顿最长的间隔开始，并列时较早发生的排在前面。
        ],
        "first_half": summary(intervals[:split]) if split > 0 else {"intervals": 0},
        "second_half": summary(intervals[split:]),
    }
    if seconds > 60:
        result["by_minute"] = []
        # 上一窗口的右边界，跨分钟的长帧完整计入其起始窗口。
        left = 0
        for start in range(0, seconds, 60):  # 本窗口相对首个呈现时刻的起点，单位为秒。
            # 最后一个窗口可以不足一分钟。
            end = min(start + 60, seconds)
            # 恰好在边界开始的帧归入下一分钟，最后一个时间戳不再产生新区间。
            right = min(len(intervals), bisect.bisect_left(stamps, stamps[0] + end * 1_000_000_000))
            # 整分钟没有新帧时明确保留空窗口，不填入虚构的分位数或帧率。
            row = summary(intervals[left:right]) if left < right else {"intervals": 0}
            result["by_minute"].append({"start_s": start, "end_s": end, **row})
            left = right
    return result


## 解析 [param argv]，必须明确指定设备和一次操作。
def arguments(argv):
    # 只读诊断入口，禁止自动挑选连接中的设备。
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--serial", required=True)
    parser.add_argument("--seconds", type=int, default=30, help="采样 10 至 1800 秒")
    # 列表与采样两个互斥模式。
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--list", action="store_true", help="列出游戏的 SurfaceView")
    action.add_argument("--layer", help="从列表复制完整图层名称")
    # 采样配置。
    args = parser.parse_args(argv)
    if not args.serial.strip() or not 10 <= args.seconds <= 1800:
        parser.error("需要设备序列号且采样时间须为 10 至 1800 秒")
    return args


## 列出 [param args] 的游戏图层或对指定图层采样，输出不含设备序列号。
def main(args):
    # 只选实际的 SurfaceView，跳过同一包的窗口和启动页。
    layers = [name for name in shell(args, "dumpsys SurfaceFlinger --list").splitlines()
              if PACKAGE + "/" in name and "SurfaceView" in name]
    if not layers:
        raise ValueError("没有游戏 SurfaceView，请确认已进场且系统允许查询")
    if args.list:
        print("\n".join(layers))
    elif layers.count(args.layer) != 1:
        raise ValueError("指定的图层不存在或不唯一，请重新 --list")
    else:
        print(json.dumps(capture(args), indent=2))


if __name__ == "__main__":
    try:
        main(arguments(sys.argv[1:]))
    except (OSError, ValueError, RuntimeError) as error:
        sys.exit(f"采样失败，{error}")
