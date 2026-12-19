## 敌方难度独立配置；只消费已接入原生出生投影的参数。
extends Resource
class_name RiftDifficultyProfile

## 普通本体、防具、Boss最大生命倍率及相对开战的出场时间倍率。
@export var body_factor: float = 1.0
@export var armor_factor: float = 1.0
@export var boss_factor: float = 1.0
@export var spawn_time_factor: float = 1.0
## 0 表示不设上限；仅约束预计普通敌军预算，Boss独立。
@export var max_encounter_threat: int=0
@export var max_lane_threat: int=0
@export var max_window_threat: int=0
@export var max_window_entries: int=0
## 预计重叠与出场压力窗口，单位战斗秒。
@export var threat_window_seconds: float=RiftEnemyThreatReport.DEFAULT_WINDOW

## 仅接受有限正倍率；原生试炼仍按自己的规则叠加。
func is_valid() -> bool:
	for value: float in [body_factor,armor_factor,boss_factor,spawn_time_factor]: # 真实出生投影倍率。
		if not is_finite(value) or value <= 0.0 or value > 1000.0:
			return false
	return max_encounter_threat>=0 and max_lane_threat>=0 and max_window_threat>=0 and max_window_entries>=0 and is_finite(threat_window_seconds) and threat_window_seconds>0.0

## [param entries] 独立遭遇副本；正倍率保持原出场顺序，不改写共享资源。
func project_spawn_times(entries: Array[Dictionary]) -> void:
	if is_equal_approx(spawn_time_factor,1.0):
		return
	for entry: Dictionary in entries: # 相对开战的真实出场秒数。
		entry.time = float(entry.time) * spawn_time_factor

## [param report] 同一威胁模块的账单。限制约束预计生成方案，不改变原生技能。
## 返回拒绝原因，空表示接受；持续召唤在有分数预算时必须明确预计额外子体。
func threat_rejection(report: Dictionary) -> String:
	if report.is_empty():
		return "威胁配置无效"
	var limited: bool=max_encounter_threat>0 or max_lane_threat>0 or max_window_threat>0
	if limited and int(report.unreserved_count)>0:
		return "存在未估算的持续召唤"
	if max_encounter_threat>0 and int(report.total)>max_encounter_threat:
		return "超出遭遇威胁预算"
	if max_lane_threat>0:
		if int(report.uncertain_positions)>0:
			return "特殊入场尚不能验证分行预算"
		for cost: int in report.lane_totals.values(): # 分行压力单独核验。
			if cost>max_lane_threat:
				return "超出单行威胁预算"
	if max_window_threat>0 and int(report.peak_window_score)>max_window_threat:
		return "超出出场窗口威胁预算"
	if max_window_entries>0 and int(report.peak_window_entries)>max_window_entries:
		return "超出出场窗口数量"
	return ""
