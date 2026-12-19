## 一次逆时草施法的战场事务。只在出手帧选敌，期间保留原实例和波次登记。
extends Node2D

## 本体消隐时释放原种植格，传入光圈的余帧仍由本场完成。
signal bloom_finished

## 与其他植物共享实时阵营、视口和受击层资格。
const Query = preload("res://scripts/battle/plant_target_query.gd")
## 进出场时刻及透明度和图鉴示意共享。
const Timing = preload("res://scripts/battle/thymewarp_timing.gd")
## 只持有演出，不持有移动权限或自己的计时器。
const Portal = preload("res://scripts/fx/thymewarp_portal.gd")
## 施法时刻的卡牌与植物效果和回场时刻的变形分开结算。
const Cast = preload("res://scripts/adventure/research/thymewarp_cast.gd")
## 共用小鬼变形事务，保证原波次不会提前清空。
const ImpTransformation = preload("res://scripts/adventure/research/imp_transformation.gd")
## 除已被水草锁定的终态外，水下、空中和潜地单位也参与全场快照。
const STATES := Zombie000Base.E_BeAttackStatusZombie.IsNorm | Zombie000Base.E_BeAttackStatusZombie.IsJump \
		| Zombie000Base.E_BeAttackStatusZombie.IsDownPool | Zombie000Base.E_BeAttackStatusZombie.IsSky \
		| Zombie000Base.E_BeAttackStatusZombie.IsDownGround | Zombie000Base.E_BeAttackStatusZombie.IsJumpInPool
## 两段源动作均在零基第 1 帧发送声音事件，原片为每秒 30 帧。
const CUE_OFFSET := 1.0 / 30.0
## 起手音包含整段倒放声，按结束事件的停止包络淡出。
const WARP_SOUND: AudioStream = preload("res://assets/adventure/plants/thymewarp/audio/warp.ogg")
## 回场事件的两层原声分别延迟 300 毫秒和 1400 毫秒。
const RETURN_SOUND: AudioStream = preload("res://assets/adventure/plants/thymewarp/audio/return.ogg")
## 三选一的回场尾音，整次传送只抽取一次。
const VOICE: AudioStream = preload("res://assets/adventure/plants/thymewarp/audio/voice.tres")

## 同一目标只在一个场中登记。透明度独立于僵尸自身的等阶与环境染色。
class Traveller:
	## 原生敌人，已被清场或释放时不重建。
	var zombie: Zombie000Base
	## 传出前根节点的透明度，提前结算也要完整恢复。
	var opacity: float
	## 只有定位和传入成功的敌人才能在完全显形后接入 TMC。
	var returned := false

	## [param target] 已经接纳本次离场。
	func _init(target: Zombie000Base) -> void:
		zombie = target
		opacity = target.modulate.a

## 冻结原棋盘、轮次和阶段，不能用新场景替旧敌人收尾。
var _battle: RepeaterShotContext
## 仍由本次施放持有的原实例。
var _travellers: Array[Traveller] = []
## 当前一段的光圈，三秒间隙不保留逐目标动画播放器。
var _portals: Array[Portal] = []
## 母株的原分层播放器，铲除后可能提前释放。
var _flower: AnimationPlayer
## 本体最后一帧的结束时间，从动作长度读取，单位为秒。
var _bloom_end: float
## 唯一战斗时钟，驱动本体、光圈、生命结算和声音。
var _age := 0.0
## 入场声的世界坐标，空场时沿用施法点。
var _return_point: Vector2
## 当前施法独占的选择，原株离场后也不重新读取卡牌。
var _choices: Dictionary[String, Dictionary]
## 逆转时间会移除新植株，因此先把施法骨架交给独立战场时钟。
var _detached_rig: Node2D

## [param battle] 为真实施放快照，[param flower] 从待机切到施法，[param origin] 为世界脚点。
## [param choices] 为本次冻结的转职事件，未转职时为空。
## 零基第 0 帧的 use_action 即刻锁定全场，后来入场的僵尸不参与。
func begin(battle: RepeaterShotContext, flower: AnimationPlayer, origin: Vector2, choices: Dictionary[String, Dictionary] = {}) -> void:
	_battle = battle
	_choices = choices
	global_position = origin
	_return_point = origin
	_flower = flower
	if _choices.has("thymewarp_rewind"):
		_detached_rig = flower.get_parent() as Node2D
		_detached_rig.reparent(self, true)
	_flower.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_flower.play(&"attack")
	_flower.seek(0.0, true)
	_bloom_end = _flower.current_animation_length
	var game := battle.game # 仅在此帧访问一次全场名册，忽略僵王、设施和外部拦截物。
	for target: Character000Base in game.plant_target_query.field(game): # 列表由查询服务持有，不修改。
		if not is_instance_valid(target) or not target is Zombie000Base:
			continue
		var zombie := target as Zombie000Base # 目标身份还需通过原生受击与位移许可。
		if not Query.eligible(zombie, STATES) or not game.is_ancestor_of(zombie) \
				or zombie.is_right_entry_pending() or not game.zombie_manager.is_lane_open(zombie.lane):
			continue
		if AdventurePlantNegativeEffects.apply(zombie, AdventurePlantNegativeEffects.Kind.TIME_WARP, get_instance_id()):
			_travellers.append(Traveller.new(zombie))
	if not _choices.is_empty():
		Cast.apply(_battle, _choices)
	if _choices.has("thymewarp_turbulence"):
		_resolve_turbulence(int(_choices.thymewarp_turbulence.divisor))
	for entry: Traveller in _travellers: # 乱流处决者不会再出现第二次传送。
		if _held(entry.zombie):
			_portals.append(Portal.new(self, entry.zombie, &"warp_out"))

## 每 [param divisor] 只随机处决一只，余数按比例再抽一只。所有候选必须确实已被本次传送接纳。
func _resolve_turbulence(divisor: int) -> void:
	if _travellers.is_empty() or divisor <= 0:
		return
	var count := floori(float(_travellers.size()) / divisor) # 整组数量确定，单只也有相同比例的机会。
	if randi_range(0, divisor - 1) < _travellers.size() % divisor:
		count += 1
	if count == 0:
		return
	_travellers.shuffle()
	for _index: int in count: # 从尾部无放回抽取，死亡回调生成的新敌人不在候选中。
		var entry: Traveller = _travellers.pop_back() # 先撤销离场门禁再走原生处决，确保掉血与死亡仅登记一次。
		var eligible := _battle.is_active() and _held(entry.zombie) # 前一只死亡可能同步改变战局。
		_release(entry)
		if eligible:
			entry.zombie.character_death_disappear()

## [param delta] 为可暂停的战斗秒。按跨越的时刻提交事件，大步长也不会漏播或重复治疗。
func _physics_process(delta: float) -> void:
	if not _battle.is_active():
		_finish()
		return
	if get_tree().paused or not BattlePhasePolicy.execution_open(_battle.game):
		return
	var previous := _age # 本帧所有事件共用半开时间区间。
	_age += delta
	if previous < _bloom_end:
		if is_instance_valid(_flower):
			_flower.seek(minf(_age, _bloom_end), true)
		if _age >= _bloom_end:
			if is_instance_valid(_detached_rig):
				_detached_rig.queue_free()
			bloom_finished.emit()
	if previous < CUE_OFFSET and _age >= CUE_OFFSET:
		SoundManager.play_world_sfx(WARP_SOUND, self, global_position, -8.0, 1.0, &"thymewarp_start")
	if previous < Timing.OUT_SECONDS and _age >= Timing.OUT_SECONDS:
		for portal: Portal in _portals: # 传出动画完成后释放层节点。
			portal.close()
		_portals.clear()
	if previous < Timing.RETURN_AT and _age >= Timing.RETURN_AT:
		_return_to_lanes()
	if not _travellers.is_empty() and _age >= Timing.RETURN_AT and not _portals.is_empty():
		var cue := Timing.RETURN_AT + CUE_OFFSET # 回场事件只按施放计数，避免成群叠音。
		if previous < cue + 0.3 and _age >= cue + 0.3:
			SoundManager.play_world_sfx(RETURN_SOUND, self, _return_point, -8.0, 1.0, &"thymewarp_return")
		if previous < cue + 1.4 and _age >= cue + 1.4:
			SoundManager.play_world_sfx(VOICE, self, _return_point, -4.0, 1.0, &"thymewarp_voice")
	if _age >= Timing.FINISH_AT:
		if _choices.has("thymewarp_tmc"):
			_slow_returning(_choices.thymewarp_tmc)
		_finish()
		return
	_update_visuals()

## 只写入当前光圈的姿态与目标透明度，暂停时保留原画面。
func _update_visuals() -> void:
	var progress := Timing.progress(_age) # 同一批光圈严格同步。
	var opacity := Timing.opacity(_age) # 所有角色保留各自原来的根节点透明度。
	for portal: Portal in _portals: # 只更新当前一段已存在的光圈。
		portal.sample(progress)
	for i: int in range(_travellers.size() - 1, -1, -1): # 外部清场或死亡时立刻归还该实例。
		var entry := _travellers[i] # 原始透明度不能被光圈逐帧乘小。
		if _held(entry.zombie):
			var alpha := entry.opacity * opacity # 完全隐没期间不重复提交渲染属性。
			if not is_equal_approx(entry.zombie.modulate.a, alpha):
				entry.zombie.modulate.a = alpha
		else:
			_release(entry)
			_travellers.remove_at(i)

## 判断 [param zombie] 是否仍为本场持有的活体，不依靠临时关闭的碰撞框判断。
func _held(zombie: Zombie000Base) -> bool:
	return is_instance_valid(zombie) and zombie.is_absent_for(get_instance_id()) and not zombie.is_death \
			and not zombie.is_queued_for_deletion() and not zombie.retiring_from_battle and not zombie.is_hypno \
			and zombie.is_inside_tree() and _battle.game.is_ancestor_of(zombie)

## 读取回场时每行的真实几何。每行只播放一套传入光圈，巨人与普通僵尸同行时选大圈。
func _return_to_lanes() -> void:
	var anchors: Dictionary[int, Zombie000Base] = {} # 每行光圈挂点。
	var positions: Dictionary[int, float] = {} # 只在本次定位中缓存有效行的世界 X。
	for entry: Traveller in _travellers: # 普通回场保留装备破损，变形分支移交原波次。
		var zombie := entry.zombie # 退场者不参与治疗。
		if not _held(zombie) or not _battle.game.zombie_manager.is_lane_open(zombie.lane):
			continue
		var lane := zombie.lane # 活动棋盘可能已移动，不能沿用种下时的固定坐标。
		if not positions.has(lane):
			var bounds := BoardQueries.bounds(_battle.board.row_cells(lane)) # 优先取同行真实边缘。
			if not bounds.has_area():
				bounds = BoardQueries.bounds(_battle.board.cells())
			if not bounds.has_area():
				continue
			var width := _battle.board.cell_width_at(bounds.end, lane) # 让脚点保留在最右格内。
			positions[lane] = bounds.end.x - width * 0.25
		if not zombie.move_component.align_return_position(get_instance_id(), positions[lane]):
			continue
		if _choices.has("thymewarp_imp"):
			var imp := ImpTransformation.replace(_battle, zombie) # 先登记新体再注销旧体，不触发疯狂齿轮。
			if is_instance_valid(imp):
				_release(entry)
				zombie = imp
				entry.zombie = imp
				entry.opacity = imp.modulate.a
				if not imp.begin_temporary_absence(get_instance_id()):
					continue # 新体已被其他出生机制接管，不强行覆盖其行动权限。
				imp.modulate.a = 0.0
		entry.returned = true
		AdventurePlantNegativeEffects.purge_for_time_warp(zombie, get_instance_id())
		var health := zombie.hp_component # 只治疗本体缺口，不触发护具重建或出生奖励。
		health.heal(health.max_hp - health.curr_hp)
		if not anchors.has(lane) or zombie is Zombie024Gargantuar:
			anchors[lane] = zombie
	var center := Vector2.ZERO # 回场声音定位在有效行的平均脚点。
	for zombie: Zombie000Base in anchors.values(): # 同行成群回归也只有一个亮度峰值。
		_portals.append(Portal.new(self, zombie, &"warp_in"))
		center += zombie.global_position
	if not anchors.is_empty():
		_return_point = center / anchors.size()

## 传入结束后才启动 [param effect] 的八秒时钟，传送本身不会提前消耗减速。
func _slow_returning(effect: Dictionary) -> void:
	var targets: Array[Character000Base] = [] # 变形后使用实际小鬼，不包含后来者或死亡单位。
	for entry: Traveller in _travellers: # 归还受击权限后，才能通过行动减速的资格校验。
		if entry.returned and _held(entry.zombie):
			_release(entry)
			targets.append(entry.zombie)
	if not targets.is_empty():
		var tmc: Script = load("res://scripts/adventure/skills/midnight_clockmaker_slow_effect.gd") # 无此分支不引入角色表现资源。
		tmc.slow_returning(_battle, targets, effect.seconds, effect.rate)

## [param entry] 无论正常传入、换轮还是提前退场都只释放自己的暂停和透明度。
func _release(entry: Traveller) -> void:
	if is_instance_valid(entry.zombie) and entry.zombie.is_absent_for(get_instance_id()):
		entry.zombie.modulate.a = entry.opacity
		entry.zombie.end_temporary_absence(get_instance_id())

## 结束时先停止推进，再归还所有目标和仍在播放的母株。
func _finish() -> void:
	set_physics_process(false)
	_release_all()
	if _age < _bloom_end:
		bloom_finished.emit()
	queue_free()

## 战局直接销毁也不能留下透明或失去处理能力的角色。
func _exit_tree() -> void:
	_release_all()

## 主动结束和场景销毁共用同一幂等归还流程。
func _release_all() -> void:
	for entry: Traveller in _travellers: # 先前已经回收的实例不会重复处理。
		_release(entry)
	_travellers.clear()
