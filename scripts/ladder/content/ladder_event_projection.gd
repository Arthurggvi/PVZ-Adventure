## 只投影战斗机制，显式剔除主线掉落、地区标记、钥匙和 Boss 剧情推进。
extends RefCounted
class_name LadderEventProjection

## [param source] 是原生阶段，[param floor] 为本层；普通层重排波次事件，讨伐层只保留无波次机制。
static func build(source: StagePhaseDefinition, floor: LadderFloorDefinition) -> Array[StageEventDefinition]:
	var result: Array[StageEventDefinition] = [] # 本局独立事件。
	for original: StageEventDefinition in source.events:
		if original == null or original.action not in [StageEventDefinition.Action.SPAWN_ZOMBIES,
			StageEventDefinition.Action.MODIFY_CARD_COOLDOWN, StageEventDefinition.Action.SPAWN_TOMBSTONES]:
			continue
		if original.trigger in [StageEventDefinition.Trigger.BOSS_EXITED, StageEventDefinition.Trigger.BOSS_HP_THRESHOLD, StageEventDefinition.Trigger.BATTLE_END]:
			continue # 依赖主线遭遇身份的事件不自动复制。
		var event: StageEventDefinition = original.duplicate(true) as StageEventDefinition # 本层拥有自己的触发配置。
		event.event_id = StringName("%s.ladder_%d" % [original.event_id, floor.number])
		if event.trigger in [StageEventDefinition.Trigger.WAVE_BEFORE, StageEventDefinition.Trigger.WAVE_STARTED, StageEventDefinition.Trigger.WAVE_CLEARED]:
			if floor.is_boss() or source.wave_profile == null:
				continue
			if not event.action_transport_stations.is_empty():
				# 空袭只在单旗中段或双旗的两段发生，避免多份主线空袭挤在一起。
				event.wave = 2 if result.is_empty() else 7
				if event.wave > floor.waves or _has_transport_at(result, event.wave):
					continue
			else:
				event.wave = clampi(ceili(float(event.wave) * floor.waves / source.wave_profile.wave_count), 1, floor.waves)
		if event.trigger == StageEventDefinition.Trigger.ELAPSED_TIME and event.elapsed_seconds >= float(floor.limit_ms) / 1000.0:
			continue # 超出时限的主线事件不应成为无效定时器。
		result.append(event)
	return result

## [param events] 中是否已有 [param wave] 的运输舰突袭。
static func _has_transport_at(events: Array[StageEventDefinition], wave: int) -> bool:
	for event: StageEventDefinition in events:
		if event.wave == wave and not event.action_transport_stations.is_empty():
			return true
	return false


## Apply calibrated spawn counts and retain independent event match limits.
static func apply_calibrated(phase: StagePhaseDefinition, floor: LadderFloorDefinition, records: Dictionary) -> Dictionary:
	var limits: Dictionary = {}
	var retained: Array[StageEventDefinition] = []
	for event: StageEventDefinition in phase.events:
		if event.action != StageEventDefinition.Action.SPAWN_ZOMBIES:
			retained.append(event)
			continue
		var key: String = str(event.event_id)
		if not records.has(key):
			continue
		var row: Array = records[key]
		if floor.is_boss():
			var base: int = int(CharacterRegistry.ZombieSpawnPower.get(event.action_zombie_type, 1))
			if int(row[1]) <= 0:
				continue
			event.action_tier_id = &"base"
			event.action_count = maxi(1, int(row[0]) / maxi(1, base))
			limits[event.event_id] = int(row[1])
			if event.trigger == StageEventDefinition.Trigger.LIGHTS_RESTORED:
				event.trigger = StageEventDefinition.Trigger.STATUE_REFRESH
				event.relight_pause_at_final_flag = false
				event.relight_after_first_wave = false
		else:
			event.action_count = int(row[0])
			event.action_tier_id = StringName(row[1])
			limits[event.event_id] = int(row[2])
		if not event.action_transport_stations.is_empty():
			event.action_transport_stations.resize(mini(event.action_count, event.action_transport_stations.size()))
		if event.trigger in [StageEventDefinition.Trigger.LIGHTS_RESTORED, StageEventDefinition.Trigger.STATUE_REFRESH]:
			event.action_statue_live_cap = mini(event.action_statue_live_cap, maxi(1, event.action_count * 2))
			event.action_statue_lane_cap = mini(event.action_statue_lane_cap, event.action_count)
		retained.append(event)
	phase.events.assign(retained)
	if floor.is_boss() and floor.stage_number == 102:
		phase.hold_church_lights_until_boss = true
	return limits
