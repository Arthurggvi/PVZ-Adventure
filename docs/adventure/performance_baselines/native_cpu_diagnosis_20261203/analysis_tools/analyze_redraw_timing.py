#!/usr/bin/env python3
"""只读分析v3正文计时；仅在指定本地输出目录保留输入、脚本与结果。"""

import argparse
import csv
import hashlib
import io
import json
from pathlib import Path
import sys
sys.dont_write_bytecode = True
from redraw_timing_core import analyze

NOTES = [
    'draw次数表示CPU侧画布命令重建次数，不能据此推定GPU绘制次数等倍增加。',
    'elapsed_usec是单调墙钟包围原_draw正文调用，包含同步原生调用及可能的调度等待；不是线程独占CPU时间。',
    '记录器写数组的费用不在elapsed_usec内；两次取时钟及额外函数调用仍有固定成本。',
    '完整周期必须由相邻postdraw边界和完整阶段序列共同确认；首尾部分帧不进入逐周期统计。',
    'idle列准确含义为Engine.is_in_physics_frame()==false，通常是idle flush，也可能包含其他非物理回调。',
    '较早重建时间只在每类连接一个CanvasItem时成立；仅表示同帧最终_draw之前已花费的正文时间。',
    '同一process_frame内最终回调之前的命令可能被后续重建替换；不等于可直接获得的帧时间或FPS收益。',
    '假设没有额外显式RenderingServer.draw，且两层没有采样中新增的同类节点；现有计数信号与计时行逐帧交叉核对。',
    '所有分位数采用最近秩；逐周期统计包含零调用周期，不相加各层P95或P99。',
    '计时溢出时只保留已完整记录的前缀周期，排除最后记录帧及其后周期；全窗口保留时间只构成下界。',
]


def digest(data):
    """以原始字节标识输入和分析器版本。"""
    return hashlib.sha256(data).hexdigest()


def write_once(path, data):
    """重复运行可复核相同产物，拒绝覆盖不同内容。"""
    if path.exists():
        if path.read_bytes() != data:
            raise FileExistsError(f'输出内容已不同，请选新目录：{path}')
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def markdown(result):
    """简表只展示可相加的均值和原始总量；完整分布保留在JSON中。"""
    boundary = result['boundary']
    text = ['# _draw正文重建计时', '',
            f"输入SHA-256：`{result['input']['sha256']}`", '',
            f"阶段完整周期 {boundary['valid_cycles']}；计时完整周期 {boundary['timing_complete_cycles']}；"
            f"纳入 {boundary['selected_rows']} / {boundary['retained_rows']} 条保留记录。", '',
            f"溢出 {boundary['overflow_rows']} 条；其他线程阶段事件 {boundary['foreign_thread_events']} 条。", '',
            '| 层 | 完整周期总正文 ms | 正文均值 ms/周期 | 正文 P95 | 正文峰值 | calls/周期 | 较早正文 ms/周期 | 较早正文比例 |',
            '|---|---:|---:|---:|---:|---:|---:|---:|']
    fmt = lambda value: '不可用' if value is None else f'{value:.6f}'
    for name, stats in result['complete_cycles'].items():
        body = stats['body_ms_per_cycle']
        earlier = stats['earlier_ms_per_cycle']
        values = [body['sum'], body['mean'], body['p95'], body['max'], stats['calls_per_cycle']['mean'],
                  earlier['mean'] if earlier else None, stats['earlier_body_fraction']]
        text.append('| ' + name + ' | ' + ' | '.join(map(fmt, values)) + ' |')
    text += ['', '| 层 | physics ms/周期 | idle ms/周期 | 较早physics ms/周期 | 较早idle ms/周期 |',
             '|---|---:|---:|---:|---:|']
    for name, stats in result['complete_cycles'].items():
        values = [stats[key]['mean'] if stats[key] else None for key in
                  ['physics_ms_per_cycle', 'idle_ms_per_cycle', 'earlier_physics_ms_per_cycle', 'earlier_idle_ms_per_cycle']]
        text.append('| ' + name + ' | ' + ' | '.join(map(fmt, values)) + ' |')
    if result['warnings']:
        text += ['', '## 完整性提示', ''] + ['- ' + warning for warning in result['warnings']]
    text += ['', '## 边界与解释', ''] + ['- ' + note for note in NOTES]
    text += ['', '## 重放', '', '```bash',
             'python replay/analyze_redraw_timing.py input_report.json --out ../redraw_replay_output', '```', '',
             '逐周期、逐层以及combined原始总量见cycles.csv；全部分位数、physics/idle拆分、边界排除原因见summary.json。', '']
    return '\n'.join(text).encode('utf-8')


def main():
    """不连接远端、不调用Godot；原报告始终只读。"""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('report', type=Path)
    parser.add_argument('--out', required=True, type=Path)
    args = parser.parse_args()
    source, output = args.report.resolve(), args.out.resolve()
    raw = source.read_bytes()
    result, cycles = analyze(json.loads(raw))
    scripts = {name: Path(__file__).with_name(name).read_bytes() for name in
               ['analyze_redraw_timing.py', 'redraw_timing_core.py', 'redraw_phase_windows.py']}
    result['input'] = {'path': str(source), 'sha256': digest(raw), 'bytes': len(raw), 'retained_copy': 'input_report.json'}
    result['analyzer_sha256'] = {name: digest(data) for name, data in scripts.items()}
    result['notes'] = NOTES
    boundary = result['boundary']
    result['warnings'] = []
    for condition, warning in [
        (boundary['overflow_rows'], '缓冲区溢出：保留时间为下界，完整周期结果仅代表已记录前缀。'),
        (boundary['foreign_thread_events'], '有其他线程阶段事件被探针省略；完整性不能推广至整个窗口。'),
        (boundary['invalid_cycles'], '有阶段不完整或帧计数不连续的周期，已排除并列出原因。'),
        (boundary['excluded_timing_cycles'], '部分阶段完整周期缺少可信计时，已排除并列出原因。'),
        (not all(boundary['singleton_verified'].values()), '未确认每类只有一个节点：相应层较早/最终重建统计不可用。'),
        (boundary['body_exceeds_cycle_wall_frames'], '存在正文时间大于同周期墙钟的矛盾，不能据此推算比例。'),
        (not boundary['begin_marker'] or not boundary['end_marker'], '缺少报告窗口标记；只能依据已记录postdraw边界。'),
        (not boundary['timing_complete_cycles'], '没有可用的完整计时周期。')]:
        if condition:
            result['warnings'].append(warning)
    result['status'] = 'complete_cycles_available' if result['boundary']['timing_complete_cycles'] else 'no_complete_cycles'
    stream = io.StringIO(newline='')
    fields = list(cycles[0]) if cycles else ['process_frame', 'kind', 'body_usec', 'earlier_usec']
    writer = csv.DictWriter(stream, fieldnames=fields)
    writer.writeheader()
    writer.writerows(cycles)
    outputs = {'input_report.json': raw, 'summary.json': (json.dumps(result, ensure_ascii=False, indent=2) + '\n').encode(),
               'summary.md': markdown(result), 'cycles.csv': stream.getvalue().encode()}
    outputs.update({'replay/' + name: data for name, data in scripts.items()})
    for name in outputs:
        if (output / name).resolve() == source:
            raise ValueError('输出文件不能覆盖原始报告')
    for name, data in outputs.items():
        write_once(output / name, data)
    print(json.dumps({'output': str(output), 'input_sha256': result['input']['sha256'],
                      'status': result['status'], 'complete_cycles': result['boundary']['timing_complete_cycles'],
                      'overflow_rows': result['boundary']['overflow_rows']}, ensure_ascii=False))


if __name__ == '__main__':
    main()
