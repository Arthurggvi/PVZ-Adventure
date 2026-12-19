## 乔的真实战斗适配：只消费既有动作事件和共享上下文，不重新计时或选择技能。
extends Node

## 主线熔炉数值表；非主线保持原生技能。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")

## 真实掉落Sun、余额和原生灼烧的独立执行器。
const VoltageHit=preload("res://scripts/character/zombie_boss/joe/joe_voltage_hit.gd")
## 只读本场独立遭遇的电压参数。
const EncounterRules = preload("res://scripts/character/zombie_boss/joe/joe_encounter_rules.gd")
const Stellar = preload("res://scripts/character/zombie_boss/joe/joe_stellar_combat.gd")
## Board临时碰撞源与原生最终伤害来源的生命周期。
const Boundary = preload("res://scripts/character/zombie_boss/joe/joe_boundary_combat.gd")
## 按施法阶段准备原生巨人并在落地时交还战斗。
const Summon = preload("res://scripts/character/zombie_boss/joe/joe_summon_combat.gd")
## 原生灼烧首次建立的既有特效，交给同一动作资源批次提前准备。
const BURN_RESOURCE: String = "res://scenes/fx/fire_pea_impact.tscn"
## 实际出战Boss，本适配器随其释放。
var _boss: ZB000Base
## 唯一动作时钟及关键帧信号提供者。
var _presentation: Node
## 本体与特效共用的上下文，电压命中不临时换株。
var _context: RefCounted
## 本角色所属的真实战场，不跨场读取Global。
var _game: MainGameManager
## 为空时电压释放使用正式战场的原有数值。
var _rules: EncounterRules
## 恒星只持有当前在途真实阳光。
var _stellar: Stellar = Stellar.new()
## 边界只保留本来源的真实区域成员。
var _boundary: Boundary = Boundary.new()
## 容器由表现准备实体持有，落地后的巨人由ZombieManager持有。
var _summon: Summon
## 当前或最后一次正式动作，停止时保留用于验收。
var _action: StringName = &"idle"
## 准备期间为false；只在真实action_started之后处理连续技能。
var _running: bool = false
## 当前生命周期结果，失败不伪装为已完成。
var _status: StringName = &"idle"
## 当前动作的有限事件记录，至多32条，不逐帧打印。
var _events: Array[Dictionary] = []
## 每个实际电压目标的原生眩晕接纳结果，不编造不存在的第五株。
var _voltage_hits: Array[Dictionary] = []
## 容器释放后保留小型数值快照，不持有演员或资源。
var _summon_metrics: Dictionary = {}

## 构造时不运行；父角色显式配置并真正开始动作后才消费时钟。
func _init() -> void:
	set_process(false)
	set_physics_process(false)

## [param boss]须为正式角色；[param presentation]提供原生信号；[param context]必须为其同一上下文。
## [param rules] 可选，仅覆盖本次遭遇的常规电压释放。
func configure(boss: ZB000Base, presentation: Node, context: RefCounted, rules: EncounterRules = null) -> bool:
	if _boss != null or not is_instance_valid(boss) or boss.character_init_type != Character000Base.E_CharacterInitType.IsNorm \
			or not is_instance_valid(presentation) or context == null:
		return false
	var ancestor: Node = boss.get_parent() # 只认本实例祖先中的实际战场。
	while ancestor != null and not ancestor is MainGameManager:
		ancestor = ancestor.get_parent()
	if ancestor == null:
		return false
	for event: StringName in [&"action_started", &"action_cue", &"action_finished", &"action_failed"]: # 缺任何生命周期信号均拒绝半接入。
		if not presentation.has_signal(event):
			return false
	_boss = boss; _presentation = presentation; _context = context; _game = ancestor as MainGameManager
	_rules = rules
	_stellar.configure(_game, boss, context)
	_boundary.configure(_game, context, boss)
	presentation.connect(&"action_started", _on_started)
	presentation.connect(&"action_cue", _on_cue)
	presentation.connect(&"action_finished", _on_finished)
	presentation.connect(&"action_failed", _on_failed)
	boss.signal_character_death.connect(stop)
	return true

## 返回 [param request] 的正式机制依赖，调用方仍使用既有ResourceLoadBatch，不同步回退load。
func resource_paths(request: StringName) -> PackedStringArray:
	if request == &"summon":
		return Summon.resource_paths(Summon.tier_for(_game, _boss), _game)
	return PackedStringArray([BURN_RESOURCE]) if request == &"stellar" else PackedStringArray()

## 原生完整巨人场景的权威路径，供上层从已完成批次中取得同一PackedScene。
func summon_scene_path() -> String:
	return Summon.SCENE

## [param ctx]与FX共用；[param prepared_scene]由同一批次提供；返回已配置、尚未入树的容器。
func create_summon(ctx: Dictionary, prepared_scene: PackedScene) -> Node2D:
	if is_instance_valid(_summon):
		_summon.stop()
	var driver: Summon = Summon.new() # 正式演员只由这个容器准备一次。
	if not driver.configure(_game, ctx, prepared_scene, Summon.tier_for(_game, _boss), false, _boss):
		driver.free()
		return null
	_summon = driver
	_summon_metrics = {}
	return driver

## [param action]已经在表现控制器公开；准备耗时不会消耗任何持续效果。
func _on_started(action: StringName) -> void:
	_action = action; _running = true; _status = &"running"
	_events.clear(); _voltage_hits.clear()

## [param cue]为既有视觉越界事件；每次只结算同一命中的正式效果。
func _on_cue(cue: StringName) -> void:
	if not _running:
		return
	var t: float = float(_presentation.get("elapsed")) # 只读同一时钟，记录低帧率下实际事件交付点。
	if _events.size() < 32:
		_events.append({"cue": String(cue), "elapsed": t})
	match cue:
		&"stellar_birth":
			_stellar.begin(); _stellar.advance(t)
		&"stellar_burst":
			_stellar.burst() # 包含截至22秒的第20次余额扣除。
		&"boundary_raise":
			if _boundary.begin(): set_physics_process(true)
			else: push_error("乔的真实屏障注册失败，未提交防弹或减伤。")
		&"boundary_break":
			_boundary.stop(); set_physics_process(false)
		_:
			var label: String = String(cue) # 动态额外道路沿同一命名协议解析，不另建时刻表。
			if label.begins_with("summon_land_") and is_instance_valid(_summon):
				_summon.land(int(label.trim_prefix("summon_land_")) - 1)
			elif label.begins_with("voltage_hit_"):
				_voltage_hit(int(label.trim_prefix("voltage_hit_")) - 1, t)

## [param index]固定到原视觉弱引用；[param t]记录实际事件时间，缺株或免疫不改为命中另一目标。
func _voltage_hit(index: int, t: float) -> void:
	var data: Dictionary = _context.get("data") # 视觉链只有实际选中的目标数量。
	var points: PackedVector2Array = data.get("targets", PackedVector2Array()) # 不以五条固定cue制造假碰撞。
	if index < 0 or index >= points.size():
		return
	var plant: Plant000Base = _context.call("target_at", index) as Plant000Base # 同一目标死亡后返回null。
	var accepted: bool = false # 原生免疫与合法出战身份由公共状态入口决定。
	if plant != null:
		var enraged: bool = bool(_boss.get("phase_two_authority")) # 接管演出交还本体后才使用狂暴数值。
		var damage: int = (MainlineBalance.VOLTAGE_DAMAGE if MainlineBalance.active(_game) else 800) if enraged else 0 # 原生阶段伤害。
		var stun_seconds: float = VoltageHit.STUN_SECONDS # 原生命中时长，独立遭遇可增加秒数。
		if _rules != null:
			damage = _rules.phase_two_voltage_damage if enraged else _rules.voltage_damage
			stun_seconds += _rules.voltage_stun_bonus
		accepted = VoltageHit.hit(_boss, plant, damage, stun_seconds)
		if enraged and damage > 0:
			print("JOE_PHASE2_VOLTAGE_HIT damage=", damage, " index=", index)
	_voltage_hits.append({"index": index, "target_id": plant.get_instance_id() if plant != null else 0, "stun_applied": accepted, "elapsed": t})

## [param t]由本体锚点采样后、特效采样前传入；真阳光与拖尾不落后一帧。
func sample(t: float) -> void:
	if not _running:
		return
	if not is_instance_valid(_boss) or _boss.is_death or _boss.is_queued_for_deletion() \
			or not is_instance_valid(_game) or not _game.zombie_manager.is_game_running() \
			or StringName(_presentation.get("action")) != _action:
		stop()
		return
	if _action == &"stellar":
		_stellar.advance(t)

## [param _delta]遵循战场物理暂停；源变化只发生在真实角色进出区域时。
func _physics_process(_delta: float) -> void:
	if _running:
		_boundary.update()

## 正常结束的 [param action] 在表现恢复idle后发送；计数保留供验收导出。
func _on_finished(action: StringName) -> void:
	stop()
	_action = action; _status = &"completed"

## 准备失败的 [param action] 不伪装为已经发动或完成的技能。
func _on_failed(action: StringName) -> void:
	stop()
	_action = action; _status = &"failed"

## 可在清Context之前同步调用；不清已发出的原生灼烧/眩晕，也不删除已落地真巨人。
func stop() -> void:
	_running = false
	set_process(false); set_physics_process(false)
	_stellar.stop(); _boundary.stop()
	if is_instance_valid(_summon):
		_summon_metrics = _summon.metrics.duplicate(true)
		_summon.stop()
	_summon = null
	if _status == &"running": _status = &"stopped"

## 返回有界、纯数值的实际结算报告，不暴露强节点引用或复制纹理。
func combat_report() -> Dictionary:
	return {"action": String(_action), "status": String(_status), "active": _running, "events": _events.duplicate(true),
		"stellar": _stellar.metrics.duplicate(true), "boundary": _boundary.metrics.duplicate(true),
		"summon": _summon.metrics.duplicate(true) if is_instance_valid(_summon) else _summon_metrics.duplicate(true),
		"voltage_hits": _voltage_hits.duplicate(true)}

## 直接删除Boss或切换战场时同样撤回唯一墙源、减伤和未落地演员。
func _exit_tree() -> void:
	stop()
