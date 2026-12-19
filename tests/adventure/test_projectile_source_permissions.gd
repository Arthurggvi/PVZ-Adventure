## 在一个物理步内验证射手、过火与光能来源的真实战局资格，包括可改变战场的未知同步回调。
extends "res://tests/adventure/test_torchwood_original.gd"

## 使用真实的来源快照和独立火炬词条对象。
const Infusion = preload("res://scripts/adventure/research/torchwood_infusion.gd")

## 晨星数据路径保留射手先于词条的原始顺序。
const StarPayload = preload("res://scripts/bullet/repeater_star_payload.gd")

## 模拟可携带副作用的用户伤害词条。
class CustomPerk extends PlantAttackContext:
	var check: Callable ## 记录外部条件的实时查询。
	func is_active() -> bool:
		return bool(check.call())
	func belongs_to_source(_owner: MainGameManager, _round: int, _stage: StagePhaseDefinition) -> bool:
		return true # 即使派生实现自称等价也不可跳过其门禁。

## 模拟具有可观测查询次数的自定义战斗策略。
class CountedPolicy extends BattleModePolicy:
	var result: AdventureCombatContext ## null 委托当前主线会话处理。
	var calls: int = 0 ## 每次查询的实际次数。
	func adventure_context() -> AdventureCombatContext:
		calls += 1
		return result

## 来源只用原生出射入口安装；双方同局时仍实时观察所有可变条件。
func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("torchwood-audit"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _sources()
	print("PROJECTILE_SOURCE_PERMISSIONS failures=", _failures)
	get_tree().quit(int(_failures > 0))

## 不推进仿真帧即暂停、换盘、换轮、切阶段和清场；解除后重新核对当前真实状态。
func _sources() -> void:
	var plant: Plant000Base = _at(0, 1).create_plant(PEA, false, false) # 第一来源。
	var torch: Plant023TorchWood = _torch(1, 2) # 与原植物不同的真实词条来源。
	await _frames(3)
	var shooter := RepeaterShotContext.from_plant(plant) # 固定已发弹的原棋盘和阶段。
	var infusion: RefCounted = Infusion.capture(torch, {"torchwood_detonation": {"bonus": 0.2, "amount": 1.0}}) # 仅采集，避免被其他弹消费。
	var perk := PlantAttackContext.capture(plant, true, 1.0, true) # 扣血词条的同场快照。
	if not _check(shooter != null and infusion != null and perk != null, "three real source snapshots"):
		return
	var bullet := _shot(GREEN, _at(0, 0).global_position, 0) # 不靠携带来源的植物持续存活。
	bullet.set_physics_process(false)
	bullet.attack_source = shooter
	bullet.attack_context = perk
	bullet.torchwood_infusion = infusion
	_check(bullet.is_attack_active(), "same live battle")
	plant.be_shovel_kill()
	torch.be_shovel_kill()
	_check(bullet.is_attack_active(), "source plants may leave")
	var frame: int = Engine.get_physics_frames() # 后续状态变换都在同一帧发生。
	var round_id: int = _game.curr_game_round # 恢复隔离用例原值。
	_game.curr_game_round = round_id + 1
	_check(not bullet.is_attack_active(), "changed round")
	_game.curr_game_round = round_id
	var board: BoardRuntime = _game.board # 同关更换棋盘也会使已发攻击失效。
	_game.board = null
	_check(not bullet.is_attack_active(), "board removed")
	_game.board = board
	var phase: StagePhaseDefinition = AdventureSession.active_phase # 原生实验关可以不属于主线，先保存两个身份。
	var level: ResourceLevelData = AdventureSession.active_level # 使临时阶段对正式 get_active_phase 可见。
	AdventureSession.active_level = _game.game_para
	AdventureSession.active_phase = StagePhaseDefinition.new()
	_check(not bullet.is_attack_active(), "changed adventure phase")
	AdventureSession.active_phase = phase
	AdventureSession.active_level = level
	var pause_key := TreePauseManager.E_PauseFactor.AdventureContinue # 原生续战暂停因子。
	var had_pause: bool = TreePauseManager.curr_pause_factor.has(pause_key) # 保持原字典闭包。
	var previous_pause: bool = TreePauseManager.curr_pause_factor.get(pause_key, false) # 恢复测试前值。
	TreePauseManager.curr_pause_factor[pause_key] = true
	_check(not bullet.is_attack_active(), "continue pause in same tick")
	if had_pause:
		TreePauseManager.curr_pause_factor[pause_key] = previous_pause
	else:
		TreePauseManager.curr_pause_factor.erase(pause_key)
	var progress: MainGameManager.E_MainGameProgress = _game.main_game_progress # 真实结束态不依赖暂停因子先后。
	_game.main_game_progress = MainGameManager.E_MainGameProgress.GAME_OVER
	_check(not bullet.is_attack_active(), "game over progress in same tick")
	_game.main_game_progress = progress
	var over_key := TreePauseManager.E_PauseFactor.GameOver # 结束暂停也能先于状态回写出现。
	var saved_pause: Dictionary = TreePauseManager.curr_pause_factor.duplicate()
	TreePauseManager.curr_pause_factor[over_key] = true
	_check(not bullet.is_attack_active(), "game over pause in same tick")
	TreePauseManager.curr_pause_factor.assign(saved_pause)
	var current: Node = get_tree().current_scene # 实体可能仍在树中，但已经不是当前战场。
	get_tree().current_scene = null
	_check(not bullet.is_attack_active(), "current scene switched")
	get_tree().current_scene = current
	var torch_source: RepeaterShotContext = infusion.shot # 单独制造异代附魔，检验严格双来源。
	torch_source.round_index = round_id + 1
	_check(not bullet.is_attack_active(), "mismatched infusion")
	torch_source.round_index = round_id
	perk._round_index = round_id + 1
	_check(not bullet.is_attack_active(), "mismatched damage context")
	perk._round_index = round_id
	var calls: Array[int] = [0] # 未知回调每次执行，并可同步改变游戏状态。
	bullet.attack_validity = func() -> bool:
		calls[0] += 1
		_game.curr_game_round = round_id + 1
		return true
	_check(not bullet.is_attack_active() and calls[0] == 1, "unknown callback changed round before torch")
	_game.curr_game_round = round_id
	bullet.torchwood_infusion = null
	_check(not bullet.is_attack_active() and calls[0] == 2, "unknown callback changed round without torch")
	_game.curr_game_round = round_id
	bullet.attack_validity = Callable()
	_check(bullet.is_attack_active() and Engine.get_physics_frames() == frame, "restored in original tick")
	_custom_sources(bullet, shooter, perk, infusion)
	_modes(bullet, infusion)
	_check(Engine.get_physics_frames() == frame, "all invalidations completed in one physics tick")
	_game.set_deferred("curr_game_round", round_id + 1)
	await get_tree().process_frame
	_check(not bullet.is_attack_active(), "deferred battle change invalidates next evaluation")
	_game.curr_game_round = round_id
	var detached: MainGameManager = _game # 原场离树后保持短暂对象存活，验证真正的树资格。
	detached.queue_free()
	_check(not bullet.is_attack_active(), "queued battle stops before leaving tree")
	detached.get_parent().remove_child(detached)
	_check(not bullet.is_attack_active(), "battle removed from tree")
	await _frames(2)

## 自定义词条、额外回调和晨星短路的顺序与次数均可观察；撤销与替换在本次查询内生效。
func _custom_sources(bullet: Bullet000NormBase, shooter: RepeaterShotContext,
		perk: PlantAttackContext, infusion: RefCounted) -> void:
	var events: Array[String] = [] # 用户逻辑之间严格有序。
	var custom := CustomPerk.new() # 故意伪装成同局，但每次资格仍必须由此对象给出。
	custom.check = func() -> bool:
		events.append("perk")
		return true
	bullet.attack_context = custom
	bullet.attack_validity = func() -> bool:
		events.append("validity")
		return true
	_check(bullet.is_attack_active() and events == ["perk", "validity"], "unknown damage gate called once before callback")
	events.clear()
	bullet.attack_validity = func() -> bool:
		bullet.attack_source = null
		return true
	_check(not bullet.is_attack_active() and events == ["perk"], "callback cleared current emission")
	bullet.attack_source = shooter
	bullet.attack_validity = func() -> bool:
		bullet.attack_source = infusion.shot
		return true
	_check(not bullet.is_attack_active(), "callback replaced emission during validation")
	bullet.attack_source = shooter
	bullet.attack_validity = Callable()
	custom.check = func() -> bool:
		bullet.attack_source = null
		return true
	_check(not bullet.is_attack_active(), "custom damage gate clears source without null dereference")
	bullet.attack_source = shooter
	custom.check = func() -> bool:
		events.append("perk")
		return false
	_check(not bullet.is_attack_active(), "custom damage gate cannot claim equivalence")
	var star := StarPayload.new() # 晨星原生契约先判发射战场，失效时不能调用用户词条。
	star.shot = shooter
	shooter.attack_context = custom
	shooter.round_index += 1
	events.clear()
	_check(not star.source_active() and events.is_empty(), "inactive star short circuits before custom perk")
	shooter.round_index -= 1
	_check(not star.source_active() and events == ["perk"], "active star invokes custom perk once")
	shooter.attack_context = null
	bullet.attack_context = perk

## 策略每次仍提供实际阶段；空上下文与内容为空的上下文有不同的回退语义。
func _modes(bullet: Bullet000NormBase, infusion: RefCounted) -> void:
	var policy := CountedPolicy.new() # 刻意记录查询，禁止越过用户的策略分派。
	var native_policy: BattleModePolicy = _game.game_para.battle_policy # 测试后恢复原资源策略。
	var saved_level: ResourceLevelData = AdventureSession.active_level # 测试后恢复主线所有权。
	var saved_phase: StagePhaseDefinition = AdventureSession.active_phase # 保持共享会话的原身份。
	_game.game_para.battle_policy = policy
	bullet.torchwood_infusion = infusion
	_check(bullet.is_attack_active() and policy.calls == 3, "custom mode observed by perk, source and torch")
	policy.calls = 0
	bullet.attack_validity = func() -> bool:
		return true
	_check(bullet.is_attack_active() and policy.calls == 3, "unknown validity preserves all three independent mode reads")
	policy.calls = 0
	bullet.attack_validity = func() -> bool:
		policy.result = AdventureCombatContext.new(StagePhaseDefinition.new(), null)
		return true
	_check(not bullet.is_attack_active() and policy.calls == 2, "hidden mode phase replaced in callback rejects before torch")
	policy.result = null
	policy.calls = 0
	var current: Node = get_tree().current_scene # 复核内建字段可提前拒绝，无需调用已经脱离的策略。
	bullet.attack_validity = func() -> bool:
		get_tree().current_scene = null
		return true
	_check(not bullet.is_attack_active() and policy.calls == 1, "scene switch in custom mode stops before second virtual read")
	get_tree().current_scene = current
	bullet.attack_validity = Callable()
	AdventureSession.active_level = _game.game_para
	AdventureSession.active_phase = StagePhaseDefinition.new()
	_check(AdventureSession.get_active_phase(null) == null, "null level has no owner")
	_check(AdventureSession.get_active_phase(ResourceLevelData.new()) == null, "foreign level has no owner")
	_check(AdventureSession.get_active_phase(_game.game_para) == AdventureSession.active_phase, "null context delegates to main campaign")
	policy.result = AdventureCombatContext.new(null, null)
	_check(AdventureSession.get_active_phase(_game.game_para) == null, "context with null phase owns lookup")
	policy.result.phase = StagePhaseDefinition.new()
	_check(AdventureSession.get_active_phase(_game.game_para) == policy.result.phase, "custom phase overrides shared campaign")
	_game.game_para.battle_policy = native_policy
	AdventureSession.active_level = saved_level
	AdventureSession.active_phase = saved_phase
