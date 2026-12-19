## 只核验正式战斗观察证据；所有返回结果来自原生对象，不改变任何角色或动作。
extends RefCounted

## 屏障覆盖生效初期、中期、结束前及结束后；召唤只做三个有限落地后快照。
const SAMPLES: Dictionary = {&"boundary": [1.6, 8.0, 16.4, 16.6], &"summon": [2.75, 4.0, 5.4]}

## 返回[param action]的[param report]中全部确定失败项；缺失证据明确失败，不补造状态。
static func evaluate(action: StringName, report: Dictionary) -> PackedStringArray:
	var errors: Array[String] = [] # 引用数组集中收集全部失败，返回时才打包成报告值。
	var final: Dictionary = report.final # 生产Manager与适配器结束快照。
	var combat: Dictionary = final.combat # 适配器只读实际累计。
	_expect(combat.get("status", "") == "completed" and not bool(combat.get("active", true)), "Action did not complete naturally", errors)
	_expect(bool(report.shot_coverage.complete), "Requested native shots missing: " + str(report.shot_coverage.missing), errors)
	match action:
		&"stellar":
			_expect(int(combat.stellar.drain_ticks) == 20 and int(combat.stellar.balance_stolen) == 500 and int(combat.stellar.claimed_suns) >= 12 and int(combat.stellar.burn_applied) > 0, "Stellar native Sun/balance/burn evidence incomplete", errors)
		&"boundary": _boundary(report, errors)
		&"summon": _summon(report, errors)
		&"voltage":
			_expect(combat.voltage_hits.size() == 5, "Voltage did not deliver five native target hits", errors)
			for hit: Dictionary in combat.voltage_hits: # 原生状态门面实际接纳结果。
				_expect(bool(hit.stun_applied), "Voltage stun rejected for target " + str(hit.target_id), errors)
	return PackedStringArray(errors)

## [param report]必须含四个真实倍率观察；[param errors]同时保留cue与窗口失败。
static func _boundary(report: Dictionary, errors: Array[String]) -> void:
	var result: Dictionary = report.final.combat.boundary # 原生产墙源的真实命中与成员累计。
	_expect(bool(result.wall_registered) and not bool(result.active) and int(result.projectiles_absorbed) > 0 and int(result.peak_protected) > 0, "Boundary native wall/hit/member evidence incomplete", errors)
	_expect(is_equal_approx(float(report.final.boss_multiplier), 1.0), "Boundary final multiplier was not released", errors)
	var samples: Array = report.samples # 仅每个阈值第一次可观察到的自然帧。
	_expect(samples.size() == SAMPLES[&"boundary"].size(), "Boundary observation thresholds missing", errors)
	for index: int in samples.size(): # 前三个在保护窗口，最后一个在break后。
		var row: Dictionary = samples[index] # 同帧实际时钟、倍率和适配器活性。
		var expected: float = 0.5 if float(row.requested) < 16.5 else 1.0 # 用户要求的真实最终倍率。
		var same_window: bool = float(row.actual) < 16.5 if expected < 1.0 else float(row.actual) >= 16.5 # 掉帧越过窗口不能拿后态补前态。
		_expect(same_window, "Boundary missed requested protection window at " + str(row.requested) + "; actual=" + str(row.actual), errors)
		_expect(is_equal_approx(float(row.state.boss_multiplier), expected), "Boundary wrong actual multiplier at " + str(row.requested), errors)
		_expect(bool(row.state.combat.boundary.active) == (expected < 1.0), "Boundary source activity mismatch at " + str(row.requested), errors)
	for cue: String in ["boundary_raise", "boundary_break", "boundary_clear"]: # 事件观察订阅在生产适配器之后。
		var event: Dictionary = _event(report, cue) # 不存在时明确失败，不填默认成功值。
		_expect(not event.is_empty(), "Boundary missing cue: " + cue, errors)
		if event.is_empty(): continue
		_expect(is_equal_approx(float(event.state.boss_multiplier), 0.5 if cue == "boundary_raise" else 1.0), "Boundary cue multiplier mismatch: " + cue, errors)

## [param report]按同一实际ID连接落地与后续快照；[param errors]接收三阶、恢复和位移失败。
static func _summon(report: Dictionary, errors: Array[String]) -> void:
	var result: Dictionary = report.final.combat.summon # 生产入场驱动实际成功计数。
	_expect(int(result.expected) == 4 and int(result.landed) == 4, "Summon native landing count mismatch", errors)
	_expect(report.landings.size() == 4 and report.final.giants.size() == 4, "Summon did not preserve four native identities", errors)
	_expect(report.samples.size() == SAMPLES[&"summon"].size(), "Summon post-landing observations missing", errors)
	var final_by_id: Dictionary[int, Dictionary] = _by_id(report.final.giants) # 不以同物种替身补原实例。
	var proofs: Array[Dictionary] = [] # 每只独立记录原落点和最大真实横向位移。
	var moved: int = 0 # 至少远离植物的巨人必须确实恢复行走。
	var seen: Dictionary[int, bool] = {} # 一名巨人不能计成两次落地。
	for landing: Dictionary in report.landings: # 落地cue后的当帧实际根坐标。
		var original: Dictionary = landing.actor # 根身份与初始落点。
		var identity: int = int(original.id) # 后续所有证据只关联这一个ID。
		_expect(not seen.has(identity), "Summon duplicated landing identity " + str(identity), errors)
		seen[identity] = true
		_expect(final_by_id.has(identity), "Summon landing actor was replaced or lost: " + str(identity), errors)
		if not final_by_id.has(identity): continue
		var final: Dictionary = final_by_id[identity] # 完整动作结束后仍属Manager的同一真巨人。
		_expect(String(original.tier) == "elite" and String(final.tier) == "elite", "Summon actor is not native elite: " + str(identity), errors)
		_expect(bool(final.processing) and not bool(final.idle) and bool(final.animation_active), "Summon actor stayed frozen after landing: " + str(identity), errors)
		for component: String in ["attack", "move", "hurt", "detect"]: # 组件可能无目标但必须具有正常出战资格。
			_expect(bool(final[component].enabled) and bool(final[component].prepare_clear), "Summon component not restored: " + str(identity) + "/" + component, errors)
		_expect(bool(final.hurt_monitorable) and bool(final.detection_monitorable), "Summon native hurt areas were not restored: " + str(identity), errors)
		var max_dx: float = absf(float(final.feet[0]) - float(original.feet[0])) # 后续真实横向距离，单位世界像素。
		var attacking: bool = bool(final.attacking) # 邻接植物时允许原生攻击占用行走。
		for sample: Dictionary in report.samples: # 最多三个时段，不逐帧搜树。
			var actors: Dictionary[int, Dictionary] = _by_id(sample.state.giants) # 同一快照里的权威登记身份。
			if not actors.has(identity): continue
			max_dx = maxf(max_dx, absf(float(actors[identity].feet[0]) - float(original.feet[0])))
			attacking = attacking or bool(actors[identity].attacking)
		if max_dx > 0.5: moved += 1
		_expect(max_dx > 0.5 or attacking, "Summon actor neither moved nor attacked after landing: " + str(identity), errors)
		proofs.append({"id": identity, "lane": original.lane, "landing_feet": original.feet, "final_feet": final.feet, "max_dx": max_dx, "attacking_observed": attacking})
	_expect(moved > 0, "No summoned giant resumed native movement", errors)
	report.summon_movement = proofs

## 把[param actors]只按实际实例ID索引，不复制纹理、节点或状态。
static func _by_id(actors: Array) -> Dictionary[int, Dictionary]:
	var result: Dictionary[int, Dictionary] = {} # 当前快照的有限身份表。
	for actor: Dictionary in actors: result[int(actor.id)] = actor # 同一实例只对应一个数值快照。
	return result

## 返回[param report]中[param cue]的原生事件，未观察到时返回空字典。
static func _event(report: Dictionary, cue: String) -> Dictionary:
	for event: Dictionary in report.events: # 当前四招至多六个事件。
		if String(event.cue) == cue: return event
	return {}

## [param condition]失败时向[param errors]追加[param message]，不提前丢掉其他证据。
static func _expect(condition: bool, message: String, errors: Array[String]) -> void:
	if not condition: errors.append(message)
