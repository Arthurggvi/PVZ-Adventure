"""严格提取完整postdraw周期；不启动引擎，不修改任何输入。"""

from collections import Counter


def unpack(block, key, columns):
    """保留原始整数与记录顺序，不静默截断或把小数转换为整数。"""
    if block.get('columns') != columns:
        raise ValueError(f'{key}列定义不符：{block.get("columns")}')
    flat = block[key]
    if not isinstance(flat, list) or len(flat) % len(columns):
        raise ValueError(f'{key}不是完整的平铺数组')
    if any(type(value) is not int for value in flat):
        raise ValueError(f'{key}包含非整数')
    return [tuple(flat[i:i + len(columns)]) for i in range(0, len(flat), len(columns))]


def complete_cycles(report):
    """相邻5→5之间必须是连续物理0/1对、普通2/3及提交4/5。"""
    block = report['phase_events']
    events = unpack(block, 'events', ['usec', 'phase', 'physics_frame', 'process_frame'])
    if any(min(event) < 0 or event[1] > 5 for event in events):
        raise ValueError('阶段事件取值越界')
    if any(b[0] < a[0] or b[2] < a[2] or b[3] < a[3] for a, b in zip(events, events[1:])):
        raise ValueError('阶段时钟或帧计数倒退')
    anchors = [i for i, event in enumerate(events) if event[1] == 5]
    valid, rejected = {}, []
    for left, right in zip(anchors, anchors[1:]):
        segment = events[left:right + 1]
        start, end = segment[0], segment[-1]
        steps = sum(event[1] == 0 for event in segment[1:-1])
        sequence = [5] + [code for _ in range(steps) for code in (0, 1)] + [2, 3, 4, 5]
        reasons = []
        if [event[1] for event in segment] != sequence:
            reasons.append('phase_sequence')
        if end[3] != start[3] + 1 or any(event[3] != end[3] for event in segment[1:]):
            reasons.append('process_frame_not_one_complete_iteration')
        if end[2] - start[2] != steps:
            reasons.append('physics_step_count')
        expected = [start[2] + index + 1 for index in range(steps) for _ in (0, 1)]
        if [event[2] for event in segment if event[1] in (0, 1)] != expected:
            reasons.append('physics_pair_counters')
        if any(event[2] != end[2] for event in segment[1:] if event[1] in (2, 3, 4, 5)):
            reasons.append('idle_draw_physics_counter')
        if end[0] <= start[0]:
            reasons.append('nonpositive_cycle')
        begin = report.get('begin_marker', {}).get('tick_usec', start[0])
        finish = report.get('end_marker', {}).get('tick_usec', end[0])
        if start[0] < begin or end[0] > finish:
            reasons.append('outside_report_markers')
        cycle = {'process_frame': end[3], 'start_usec': start[0], 'end_usec': end[0],
                 'wall_usec': end[0] - start[0], 'physics_steps': steps,
                 'start_physics_frame': start[2], 'end_physics_frame': end[2]}
        if reasons:
            rejected.append(dict(cycle, reasons=reasons))
        else:
            valid[end[3]] = cycle
    first = events[anchors[0]] if anchors else None
    last = events[anchors[-1]] if anchors else None
    metadata = {'event_count': len(events), 'postdraw_count': len(anchors),
                'candidate_intervals': max(0, len(anchors) - 1), 'valid_cycles': len(valid),
                'invalid_cycles': rejected, 'foreign_thread_events': block.get('foreign_thread_events', 0),
                'first_postdraw': first, 'last_postdraw': last,
                'phase_histogram': dict(Counter(event[1] for event in events)),
                'prefix_events_before_first_postdraw': anchors[0] if anchors else len(events),
                'suffix_events_after_last_postdraw': len(events) - anchors[-1] - 1 if anchors else 0,
                'begin_marker': report.get('begin_marker'), 'end_marker': report.get('end_marker')}
    return valid, metadata
