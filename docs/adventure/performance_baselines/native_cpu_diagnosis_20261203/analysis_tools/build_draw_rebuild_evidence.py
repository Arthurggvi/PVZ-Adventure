#!/usr/bin/env python3
"""汇总六组既有_draw计时；只读输入并保存可重放证据，不运行Godot。"""

import argparse
from collections import Counter, defaultdict
import csv
import hashlib
import io
import json
from pathlib import Path
from statistics import median
import sys
sys.dont_write_bytecode = True
from draw_rebuild_render import render

RUNS = [f'timer_{mode}{i:02d}' for mode in ['fixed', 'free'] for i in range(1, 4)]
KINDS = {0: 'torchwood_pass_visual', 1: 'cactus_effect_layer', -1: 'combined'}
FIELDS = ['body_usec', 'earlier_usec', 'final_usec', 'physics_usec', 'idle_usec',
          'earlier_physics_usec', 'earlier_idle_usec', 'calls', 'earlier_calls', 'physics_calls', 'idle_calls']
RUNNER_SHA256 = '3149d41b7785670564a1fddeba8945d9c076b2b3040f4ed4b7b1559618131255'


def digest(data):
    """摘要针对原始文件字节；HP比较另外使用规范JSON摘要。"""
    return hashlib.sha256(data).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':')).encode()


def once(path, data):
    """相同输出允许重放，不覆盖不同内容。"""
    if path.exists() and path.read_bytes() != data:
        raise FileExistsError(f'请选新的输出目录：{path}')
    path.parent.mkdir(parents=True, exist_ok=True)
    if not path.exists():
        path.write_bytes(data)


def stat_key(field):
    return field.replace('_usec', '_ms_per_cycle') if field.endswith('_usec') else field + '_per_cycle'


def audit_counts(report, frames):
    """独立核对全窗口计数；不只检查已纳入的完整周期。"""
    block = report['redraw_counts']
    flat, events = block['timing']['rows'], block['events']
    rows = [tuple(flat[i:i + 5]) for i in range(0, len(flat), 5)]
    signals = Counter(tuple(events[i:i + 3]) for i in range(0, len(events), 3) if events[i + 2] in (0, 1))
    timed = Counter((row[0], row[1], row[3]) for row in rows)
    grouped = defaultdict(list)
    for row in rows:
        if row[0] in frames:
            grouped[(row[0], row[3])].append(row)
    bad = [list(key) for key, group in grouped.items() if group[-1][2] != 0 or any(row[2] != 1 for row in group[:-1])]
    return {'all_window_signal_timer_equal': signals == timed,
            'missing_timer_calls': sum((signals - timed).values()),
            'extra_timer_calls': sum((timed - signals).values()),
            'physics_before_one_final_idle_violations': bad}


def aggregate(runs, frame_rows):
    """先累加整数微秒再除周期数；另算每运行分位数的中位数。"""
    combined = [row for row in frame_rows if row['kind'] == -1]
    result = {'runs': [run['name'] for run in runs], 'complete_cycles': len(combined),
              'covered_wall_ms': sum(row['wall_usec'] for row in combined) / 1000,
              'physics_steps': sum(row['physics_steps'] for row in combined),
              'physics_steps_histogram': dict(sorted(Counter(row['physics_steps'] for row in combined).items())),
              'retained_rows': sum(run['boundary']['retained_rows'] for run in runs),
              'selected_rows': sum(run['boundary']['selected_rows'] for run in runs), 'layers': {}}
    for kind, name in KINDS.items():
        chosen = [row for row in frame_rows if row['kind'] == kind]
        stats = {}
        for field in FIELDS:
            key = stat_key(field)
            scale = 1000 if field.endswith('_usec') else 1
            values = [row[field] for row in chosen]
            per_run = [run['layers'][name][key] for run in runs]
            stats[key] = {'total': sum(values) / scale, 'weighted_mean': sum(values) / len(values) / scale,
                          'run_mean_min': min(item['mean'] for item in per_run), 'run_mean_max': max(item['mean'] for item in per_run),
                          'run_mean_median': median(item['mean'] for item in per_run), 'observed_max': max(values) / scale,
                          'run_quantile_medians': {q: median(item[q] for item in per_run) for q in ['p50', 'p95', 'p99']}}
        body, earlier = sum(row['body_usec'] for row in chosen), sum(row['earlier_usec'] for row in chosen)
        stats['earlier_body_fraction'] = earlier / body
        stats['body_fraction_of_cycle_wall'] = body / sum(row['wall_usec'] for row in combined)
        stats['earlier_fraction_of_cycle_wall'] = earlier / sum(row['wall_usec'] for row in combined)
        stats['calls_histogram'] = dict(sorted(Counter(row['calls'] for row in chosen).items()))
        result['layers'][name] = stats
    return result


def main():
    """固定输入名对应三次重复；缺失任何一组时停止，不悄悄降为部分汇总。"""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, required=True)
    parser.add_argument('--runner', type=Path, required=True)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    root, output = args.root.resolve(), args.out.resolve()
    inputs, reports, per_run, all_frames = {}, {}, [], {}
    def read(relative):
        data = (root / relative).read_bytes()
        inputs[relative] = data
        return data
    baseline = json.loads(read('ab_full_fixed01/report.json'))
    for name in RUNS:
        raw = read(name + '/report.json')
        report, status = json.loads(raw), json.loads(read(name + '/status.json'))
        summary = json.loads(read(name + '_draw/summary.json'))
        csv_rows = list(csv.DictReader(io.StringIO(read(name + '_draw/cycles.csv').decode())))
        frames = [{k: int(v) if k != 'name' else v for k, v in row.items()} for row in csv_rows]
        assert digest(raw) == summary['input']['sha256'], name + ':报告摘要不一致'
        assert status['ok'] and not status['profile'] and not status['native_sampling'] and status['revision'] == 4
        assert status['ablation'] == 'full' and status['cpu_window']['sampling_calls'] == 0
        assert not summary['warnings'] and len(frames) == summary['boundary']['timing_complete_cycles'] * 3
        counters = audit_counts(report, set(summary['boundary']['selected_process_frames']))
        assert counters['all_window_signal_timer_equal'] and not counters['physics_before_one_final_idle_violations']
        layers = {kind: {stat_key(field): values[stat_key(field)] for field in FIELDS} for kind, values in summary['complete_cycles'].items()}
        record = {'name': name, 'mode': report['mode'], 'runner_revision': status['revision'], 'engine': status['engine'],
                  'boundary': summary['boundary'], 'counts_audit': counters, 'layers': layers,
                  'events': {key: report[key] for key in ['trace_sha256', 'shots', 'hits', 'fire', 'physics_steps']},
                  'hp_sha256': digest(canonical(report['hp'])), 'input_sha256': digest(raw)}
        per_run.append(record)
        reports[name], all_frames[name] = report, frames
    required = ['trace_sha256', 'hp', 'shots', 'hits']
    fixed = [name for name in RUNS if '_fixed' in name]
    matching = {name: {key: reports[name][key] == baseline[key] for key in required} for name in fixed}
    assert all(all(fields.values()) for fields in matching.values()), 'fixed事件或HP与对照不一致'
    runner = args.runner.read_bytes()
    assert digest(runner) == RUNNER_SHA256, 'runner不是本次已核对的revision4源码'
    groups = {mode: aggregate([r for r in per_run if r['mode'] == mode],
                             [row for name in RUNS if f'_{mode}' in name for row in all_frames[name]]) for mode in ['fixed', 'free']}
    scripts = {name: Path(__file__).with_name(name).read_bytes() for name in ['build_draw_rebuild_evidence.py', 'draw_rebuild_render.py']}
    evidence = {'format_version': 1, 'runner': {'revision': 4, 'path': str(args.runner.resolve()), 'sha256': digest(runner),
                'remote_byte_match': True, 'remote_path': 'D:/Dev/PvZ/_review/native_diagnosis_20261203/run_diagnosis.py',
                'profile': False, 'native_sampling': False, 'ablation': 'full'},
                'input_hashes': {name: {'sha256': digest(data), 'bytes': len(data)} for name, data in inputs.items()},
                'builder_hashes': {name: digest(data) for name, data in scripts.items()}, 'groups': groups, 'runs': per_run,
                'fixed_equivalence': {'baseline': 'ab_full_fixed01', 'checked_fields': required, 'matches': matching,
                    'all_equal': True, 'trace_comparison': 'report.trace_sha256', 'raw_trace_rehashed': False,
                    'trace_sha256': baseline['trace_sha256'], 'hp_sha256': digest(canonical(baseline['hp'])),
                    'hp': baseline['hp'], 'shots': baseline['shots'], 'hits': baseline['hits']},
                'free_event_match_claim': False,
                'method': {'means': 'sum integer microseconds / sum complete cycles', 'quantiles': 'median of three per-run nearest-rank quantiles',
                           'times': 'CPU-side body elapsed wall time; not CPU-exclusive time or total rendering CPU',
                           'counts': 'Canvas command rebuild callbacks; not GPU draw count',
                           'earlier': 'body calls before the final draw of the same singleton layer/process_frame; not realized optimization gains'}}
    once(output / 'draw_rebuild_evidence.json', (json.dumps(evidence, ensure_ascii=False, indent=2) + '\n').encode())
    once(output / 'draw_rebuild_evidence.md', render(evidence).encode())
    for name, data in inputs.items():
        once(output / 'draw_rebuild_replay/inputs' / name, data)
    for name, data in scripts.items():
        once(output / 'draw_rebuild_replay' / name, data)
    once(output / 'draw_rebuild_replay/runner/run_diagnosis.py', runner)
    print(json.dumps({'fixed': groups['fixed']['layers']['combined'], 'free': groups['free']['layers']['combined'],
                      'fixed_equivalence': evidence['fixed_equivalence']['all_equal']}, ensure_ascii=False))


if __name__ == '__main__':
    main()
