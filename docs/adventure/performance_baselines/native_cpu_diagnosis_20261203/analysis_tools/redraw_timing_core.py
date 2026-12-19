"""对原_draw正文计时做只读归组；较早重建是覆盖候选，不是收益预测。"""

from collections import Counter, defaultdict
import math
from redraw_phase_windows import complete_cycles, unpack

KINDS = {0: 'torchwood_pass_visual', 1: 'cactus_effect_layer'}
FIELDS = ['calls', 'body_usec', 'physics_calls', 'physics_usec', 'idle_calls', 'idle_usec',
          'earlier_calls', 'earlier_usec', 'earlier_physics_calls', 'earlier_physics_usec',
          'earlier_idle_calls', 'earlier_idle_usec', 'final_calls', 'final_usec']


def distribution(values, scale=1):
    """最近秩分位数；零调用周期仍参与逐周期分布，不相加不同分位数。"""
    values = sorted(values)
    count = len(values)
    result = {'count': count, 'sum': sum(values) / scale,
              'mean': sum(values) / count / scale if count else None}
    for name, q in [('p50', .5), ('p95', .95), ('p99', .99), ('max', 1)]:
        result[name] = values[max(0, math.ceil(count * q) - 1)] / scale if count else None
    return result


def metrics(rows, singleton):
    """数组追加顺序就是回调结束顺序；只有单节点层才能确定同层最终一次。"""
    result = dict.fromkeys(FIELDS, 0)
    for prefix, chosen in [('', rows), ('earlier_', rows[:-1]), ('final_', rows[-1:])]:
        result[prefix + 'calls'] = len(chosen)
        result['body_usec' if not prefix else prefix + 'usec'] = sum(row[4] for row in chosen)
        if prefix == 'final_':
            continue
        for phase, flag in [('physics', 1), ('idle', 0)]:
            part = [row for row in chosen if row[2] == flag]
            result[prefix + phase + '_calls'] = len(part)
            result[prefix + phase + '_usec'] = sum(row[4] for row in part)
    if not singleton:
        for key in FIELDS:
            if key.startswith(('earlier_', 'final_')):
                result[key] = None
    return result


def summarize(frames, rows):
    """分开报告单次调用和每完整周期；帧间均值以全部入选周期为分母。"""
    result = {}
    for field in FIELDS:
        values = [frame[field] for frame in frames]
        key = field.replace('_usec', '_ms_per_cycle') if field.endswith('_usec') else field + '_per_cycle'
        result[key] = distribution(values, 1000 if field.endswith('_usec') else 1) if all(v is not None for v in values) else None
    total = sum(frame['body_usec'] for frame in frames)
    eligible = all(frame['earlier_usec'] is not None for frame in frames)
    result['earlier_body_fraction'] = sum(frame['earlier_usec'] for frame in frames) / total if total and eligible else None
    for phase in ['physics', 'idle']:
        phase_total = sum(frame[phase + '_usec'] for frame in frames)
        result['earlier_' + phase + '_body_fraction'] = sum(frame['earlier_' + phase + '_usec'] for frame in frames) / phase_total if phase_total and eligible else None
    call_total = sum(frame['calls'] for frame in frames)
    result['earlier_call_fraction'] = sum(frame['earlier_calls'] for frame in frames) / call_total if call_total and eligible else None
    result['calls_per_cycle_histogram'] = dict(sorted(Counter(frame['calls'] for frame in frames).items()))
    result['single_call_ms'] = distribution([row[4] for row in rows], 1000)
    result['top_body_cycles'] = sorted(frames, key=lambda frame: frame['body_usec'], reverse=True)[:10]
    result['top_earlier_cycles'] = sorted(frames, key=lambda frame: frame['earlier_usec'], reverse=True)[:10] if eligible else []
    return result


def analyze(report):
    """同时核对phase边界、缓冲区容量、原draw信号及计时行，拒绝补零缺失计时。"""
    if 'timing' not in report.get('redraw_counts', {}):
        raise ValueError('报告没有redraw_counts.timing；不得从旧draw计数推算正文耗时')
    redraw = report['redraw_counts']
    timing = redraw['timing']
    rows = unpack(timing, 'rows', ['process_frame', 'physics_frame', 'in_physics_frame', 'kind', 'elapsed_usec'])
    if timing.get('units') != 'microseconds' or timing.get('row_width') != 5:
        raise ValueError('计时单位或行宽不符')
    overflow, capacity = timing['overflow_rows'], timing['row_capacity']
    if type(overflow) is not int or overflow < 0 or timing['row_count'] != len(rows) or len(rows) > capacity:
        raise ValueError('计时行数、容量或溢出元数据不符')
    if any(min(row) < 0 or row[2] not in (0, 1) or row[3] not in KINDS for row in rows):
        raise ValueError('计时行取值越界')
    if any(b[0] < a[0] or b[1] < a[1] for a, b in zip(rows, rows[1:])):
        raise ValueError('计时行帧序倒退')
    signals = unpack(redraw, 'events', ['process_frame', 'physics_frame', 'kind'])
    cycles, boundary = complete_cycles(report)
    by_frame, signal_counts, row_counts = defaultdict(list), defaultdict(Counter), defaultdict(Counter)
    for row in rows:
        by_frame[row[0]].append(row)
        row_counts[row[0]][(row[1], row[3])] += 1
    for frame, physics, kind in signals:
        if kind in KINDS:
            signal_counts[frame][(physics, kind)] += 1
    singleton = {kind: redraw.get('connected_nodes', {}).get(str(kind)) == 1 for kind in KINDS}
    cutoff = rows[-1][0] if overflow and rows else (-1 if overflow else None)
    selected, excluded = {}, []
    for frame, cycle in cycles.items():
        reason = None
        if cutoff is not None and frame >= cutoff:
            reason = 'overflow_prefix_boundary_or_later'
        elif signal_counts[frame] != row_counts[frame]:
            reason = 'draw_signal_timer_count_mismatch'
        elif any(not cycle['start_physics_frame'] <= row[1] <= cycle['end_physics_frame'] for row in by_frame[frame]):
            reason = 'row_physics_counter_outside_cycle'
        if reason:
            excluded.append({'process_frame': frame, 'reason': reason,
                             'signal_calls': sum(signal_counts[frame].values()), 'timer_calls': len(by_frame[frame])})
        else:
            selected[frame] = cycle
    cycle_rows, kind_frames = [], defaultdict(list)
    for frame, cycle in selected.items():
        parts = []
        for kind, name in KINDS.items():
            values = metrics([row for row in by_frame[frame] if row[3] == kind], singleton[kind])
            entry = dict(cycle, kind=kind, name=name, **values)
            cycle_rows.append(entry)
            kind_frames[kind].append(entry)
            parts.append(values)
        combined = {key: sum(part[key] for part in parts) if all(part[key] is not None for part in parts) else None for key in FIELDS}
        entry = dict(cycle, kind=-1, name='combined', **combined)
        cycle_rows.append(entry)
        kind_frames[-1].append(entry)
    chosen = [row for row in rows if row[0] in selected]
    wall = sum(cycle['wall_usec'] for cycle in selected.values())
    sections = {}
    for kind, name in KINDS.items():
        sections[name] = summarize(kind_frames[kind], [row for row in chosen if row[3] == kind])
    sections['combined'] = summarize(kind_frames[-1], chosen)
    raw = {name: metrics([row for row in rows if row[3] == kind], False) for kind, name in KINDS.items()}
    boundary.update({'timing_complete_cycles': len(selected), 'excluded_timing_cycles': excluded,
                     'selected_process_frames': list(selected), 'selected_wall_ms': wall / 1000,
                     'selected_cycle_wall_ms': distribution([cycle['wall_usec'] for cycle in selected.values()], 1000),
                     'selected_physics_steps_histogram': dict(Counter(cycle['physics_steps'] for cycle in selected.values())),
                     'retained_rows': len(rows), 'selected_rows': len(chosen), 'excluded_rows': len(rows) - len(chosen),
                     'excluded_row_frames': dict(Counter(row[0] for row in rows if row[0] not in selected)),
                     'overflow_rows': overflow, 'overflow_frame_cutoff': cutoff, 'row_capacity': capacity,
                     'connected_nodes': redraw.get('connected_nodes'), 'singleton_verified': singleton,
                     'body_exceeds_cycle_wall_frames': [entry['process_frame'] for entry in kind_frames[-1] if entry['body_usec'] > entry['wall_usec']]})
    return {'boundary': boundary, 'all_retained_rows': raw, 'complete_cycles': sections,
            'retained_time_is_lower_bound': overflow > 0,
            'body_elapsed_fraction_of_selected_wall': sum(row[4] for row in chosen) / wall if wall else None}, cycle_rows
