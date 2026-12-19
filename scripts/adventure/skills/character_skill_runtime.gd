## 冒险战场常驻的角色技能控制器。已学主动各自计时，已学被动按触发条件兑现。
## 冷却使用有效游戏时间，普通、噩梦与终末衔接时保留。
extends Node
class_name CharacterSkillRuntime

## 和植物、首波外观共用每帧预算，不新增阻塞的开战条件。
const Preparation = preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
## 批次只在倒计时里持有本局必读的原始定义和依赖。
const ResourceBatch = preload("res://scripts/ui/transitions/resource_load_batch.gd")

## [param slot] 的技能装配、冷却或可用性变化时通知对应 HUD。
signal state_changed(slot: int)
## [param slot] 的 [param skill] 已获准播放演出；瞬发在结算后通知，有起手的技能在接触前通知。
signal cast_accepted(slot: int, skill: CharacterSkillDefinition)
## [param skill] 为借用的原生定义，[param context] 是同级且经本场授权的临时施放身份。
signal borrowed_cast_accepted(skill: CharacterSkillDefinition, context: CharacterSkillContext)
## [param slot] 的 [param skill] 已真实结算并进入冷却，供命中后表现使用。
signal cast_committed(slot: int, skill: CharacterSkillDefinition)
## [param targets] 为真实净化或治疗的植物 ID；[param cleansed] 为其中成功移除状态的植物。
signal plant_purified(targets: PackedInt64Array, cleansed: PackedInt64Array)
## [param minimum] 和 [param duration] 为不凋花的当前有效参数；零值表示已经结束。
signal plant_floor_changed(minimum: int, duration: float)
## [param plant] 的本体伤害确实受生命下限限制。
signal plant_floor_intercepted(plant: Plant000Base)
## 伊芙新增技能的只读演出接口；真实伤害已经通过本场受击入口结算。
signal eve_meteor_impact(center: PlantCell, cells: Array[PlantCell], split: bool)
signal eve_slice_committed(path: PackedVector2Array, targets: PackedInt64Array, remaining_cuts: int)
## 实际落点与五次本体流失回执，供正式演出及功能验收。
signal don_justice_impact(center: PlantCell, cells: Array[PlantCell])
signal don_bloodlust_tick(tick: int, actual_loss: int, points: PackedVector2Array)

## 一个主动槽的战场状态。空槽无需保存定义或启动计时。
class ActiveState:
	## 该槽在本场冻结的已学技能定义及有效冷却。
	var skill: CharacterSkillDefinition
	## 冷却剩余的有效游戏秒。
	var remaining: float = 0.0
	## 起手已被接纳但尚未完成接触的施放上下文；同槽只占用一次。
	var pending: CharacterSkillContext

## 周期被动独立记住距离下一次兑现的游戏秒，续战时继续本场节拍。
class PeriodicState:
	## 被动技能的稳定 ID，使用入场快照验证作用资格。
	var id: StringName
	## 到时调用的共用战斗机制。
	var effect: CharacterSkillRoster.Effect
	## 单次效果值。
	var amount: float
	## 一个完整的周期，以战斗秒计。
	var interval: float
	## 距下一次兑现的战斗秒。
	var remaining: float

## 当前唯一战斗场景，不跨玩家档案与场景保留。
var _game: MainGameManager
## 按固定技能槽索引存储，独立计时，未学习的槽保持空值。
var _actives: Array[ActiveState] = []
## 按目录顺序保存已学的触发式被动及本场效果值。
var _passives: Array[Dictionary] = []
## 只为有周期被动的出战角色装配独立计时。
var _periodic: Array[PeriodicState] = []
## 已装配的寒冷承伤比例，0 时跳过承伤路径上的状态查询。
var _cold_vulnerability: float = 0.0
## 施加一次限时寒冷时增加的游戏秒，按开战快照固定。
var _cold_duration: float = 0.0
## 友方阳光生产计时器的基础周期乘数，由出战角色的持续被动固定。
var _solar_interval_scale: float = 1.0
## 友方灰烬植物的出战伤害乘数，只在本场已装配相应被动时改变。
var _ash_damage_scale: float = 1.0
## 本场掉落金币价值乘数，不改变奖励数量或掉率。
var _coin_drop_scale: float = 1.0
## 护甲类敌人额外承伤比例，按入场等级固定。
var _armor_vulnerability: float = 0.0
## 按出战快照固定的卡牌冷却恢复速度额外比例。
var _card_recovery_bonus: float = 0.0
## 出战角色对Boss的额外伤害比例。
var _boss_vulnerability: float = 0.0
## 出战角色对寒冰类友方弹丸的额外伤害比例。
var _cold_projectile_bonus: float = 0.0
## 本局冻结的常驻植物攻速与种植后主动减CD。
var _plant_attack_bonus: float = 0.0
var _planting_recharge: float = 0.0
## 已学余香对普通友方战斗伤害的独立末乘；其他角色为1。
var _friendly_damage_scale: float = 1.0
## 启明星仅对真实出战角色的技能伤害追加独立魅惑概率。
var _eve_charm_chance: float = 0.0
## 血宴以整数伤害积分合并同帧多目标命中；未学技能无需治疗扫描。
var _don_heal_per_packet: int = 0
var _don_blood_credit: int = 0
var _don_pending_heal: int = 0
var _don_heal_queued: bool = false
var _don_blood_source: RepeaterShotContext
## 同时只允许一个星图绘制窗口。
var _eve_slice: Node
## 净化和保命共享的惰性舞台节点。
var _tiramisu_art: Node2D
## 不凋花的唯一战斗秒窗口；新种植者与已有植物均查询此来源。
var _plant_floor: int = 0
var _plant_floor_remaining: float = 0.0
var _plant_floor_source: RepeaterShotContext
## 绽放仅对受伤且仍活跃的植株保存不足1点的治疗余数。
var _regen_credit: Dictionary[int, float] = {}
var _regen_source: RepeaterShotContext
## 只有学会回溯或可借用回溯的信函角色才保存历史；其他角色为空。
var _plant_history: Node
## 只有实际施放契约后才创建单场使用账本。
var _time_contract: Node
## 限时主动的额外恢复速度，来源离树时同步撤销。
var _card_recovery_boost: float = 0.0
## 限时来源的实例 ID 与战局身份；旧节点退出不得撤销更新后的来源。
var _card_recovery_owner: int = 0
## 当前限时加速的来源战局。
var _card_recovery_source: RepeaterShotContext
## 防止重复主战斗事件重新装配技能、刷新冷却或重复兑现开战被动。
var _bound: bool = false
## 任何技能正在结算时锁住所有输入，防止效果同步回调重入施放。
var _casting: bool = false

## 由 [param battle] 初始化，在整个主战场的生命周期内保留。
func setup(battle: MainGameManager) -> void:
	_game = battle
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_physics_process(false)

## 选卡确认后利用原生倒计时拆分读取。正式装配从不等待预读，仍由 bind_loadout 唯一触发被动和冷却。
func prepare_loadout() -> void:
	if _bound or DisplayServer.get_name() == "headless" or not AdventureSession.owns_battle(_game.game_para):
		return
	var batch := ResourceBatch.new(true) # 到点可能立即同步读取剩余资源，不让同一依赖有尚未结束的后台请求。
	var started := false # 在首个有预算的帧才枚举路径，不增加选卡确认和退场帧的工作。
	while is_inside_tree() and not _bound:
		await get_tree().process_frame
		if not is_inside_tree() or _bound or _game != Global.main_game or _game.is_queued_for_deletion() \
				or _game.main_game_progress != MainGameManager.E_MainGameProgress.PREPARE:
			break
		var work := Preparation.current(_game) # 和同一战场已接纳的准备任务共享剩余额度。
		if not started:
			if Preparation.allowance(work, &"skill_assets") <= 0:
				continue
			var before := Time.get_ticks_usec() # 依赖枚举与批次路径校验也要计入本帧。
			var paths := CharacterSkillCatalog.preparation_paths(AdventureSession.character_skill_loadout_for(_game.game_para)) # 冻结装配。
			started = not paths.is_empty() and batch.start(paths) == OK
			Preparation.charge(work, before)
			if not started:
				return
		elif batch.is_running() and batch.poll(work, &"skill_assets") == ResourceLoader.THREAD_LOAD_FAILED:
			break
		# 全部命中后只保留引用到正式装配，不再读取、记账或重新检查资源。
	batch.abandon()

## 首次进入可操作阶段时装配 [param loadout]，同时兑现本场开战被动。
## 只有首次成功装配有效角色才返回 true，宿主据此装配新学习的按钮。
func bind_loadout(loadout: CharacterSkillLoadout, ready_on_start: bool = false) -> bool:
	if _bound:
		return false
	_bound = true
	if loadout == null:
		return false
	var character_id: StringName = loadout.character_id() # 单场使用冻结身份。
	var source: CharacterSkillDefinition = CharacterSkillCatalog.original_for(loadout.outfit_id()) # 演出按本局冻结外观解析。
	if source == null:
		return false
	var skills: Array[Dictionary] = CharacterSkillRoster.skills_for(loadout.outfit_id()) # 皮肤与本体的槽位和等级一致。
	var recharge: float = _bind_passives(skills, loadout) # 被动减免同时用于初始和后续冷却。
	var has_cooldown: bool = false # 仅有技能需要计时时才启用物理处理。
	_actives.resize(CharacterSkillRoster.active_count(character_id))
	for slot: int in _actives.size(): # 槽位顺序独立于学习顺序。
		var spec: Dictionary = skills[slot] # 目录中的主动技能配置。
		var skill: CharacterSkillDefinition = CharacterSkillCatalog.active_definition(
			spec, loadout.rank_for(spec.id), source, recharge) # 未学习主动返回空，且不加载图标。
		if skill == null:
			continue
		var state := ActiveState.new() # 每个技能独立保存剩余冷却。
		state.skill = skill
		state.remaining = skill.cooldown_seconds if skill.starts_on_cooldown and not ready_on_start else 0.0
		_actives[slot] = state
		has_cooldown = has_cooldown or state.remaining > 0.0
		state_changed.emit(slot)
	set_physics_process(has_cooldown or not _periodic.is_empty())
	_setup_clockmaker_support(loadout)
	if character_id == &"lilizi" and definition(0) != null:
		# 仅隐藏角色真正装配时加载彩蛋。普通角色不分配节点、不加载资源。
		var eggs: Script = load("res://scripts/adventure/skills/lilizi_easter_host.gd")
		var host: Node = eggs.new(_game, self)
		host.name = "LiliziEasterEggs"
		add_child(host)
	_apply_passives(CharacterSkillRoster.Trigger.START)
	return definition() != null

## 读取 [param skills] 里的已学被动及 [param loadout] 的有效等级，返回总主动冷却减免比例。
func _bind_passives(skills: Array[Dictionary], loadout: CharacterSkillLoadout) -> float:
	var recharge: float = 0.0 # 被动配置使用百分数，本方法返回比例。
	for spec: Dictionary in skills: # 主动走装配流程，未学习被动不产生战斗写入。
		var rank: int = loadout.rank_for(spec.id) # 本局升级数据不随档案改写。
		if rank == 0 or spec.trigger == CharacterSkillRoster.Trigger.ACTIVE:
			continue
		var amount: float = CharacterSkillRoster.potency(spec, rank) # 全部触发使用相同解析值。
		match spec.trigger:
			CharacterSkillRoster.Trigger.COOLDOWN:
				recharge += amount / 100.0
			CharacterSkillRoster.Trigger.PERSISTENT:
				match spec.effect:
					CharacterSkillRoster.Effect.COLD_VULNERABILITY:
						_cold_vulnerability += amount / 100.0
					CharacterSkillRoster.Effect.COLD_DURATION:
						_cold_duration += amount
					CharacterSkillRoster.Effect.SOLAR_PRODUCTION:
						_solar_interval_scale *= clampf(1.0 - amount / 100.0, 0.10, 1.0)
						_refresh_sun_producers(spec.id)
					CharacterSkillRoster.Effect.ASH_DAMAGE:
						_ash_damage_scale += amount / 100.0
					CharacterSkillRoster.Effect.COIN_DROP_BONUS:
						_coin_drop_scale += amount / 100.0
					CharacterSkillRoster.Effect.ARMOR_VULNERABILITY:
						_armor_vulnerability += amount / 100.0
					CharacterSkillRoster.Effect.CARD_RECOVERY_SPEED:
						_card_recovery_bonus += amount / 100.0
					CharacterSkillRoster.Effect.BOSS_VULNERABILITY:
						_boss_vulnerability += amount / 100.0
					CharacterSkillRoster.Effect.COLD_PROJECTILE_DAMAGE:
						_cold_projectile_bonus += amount / 100.0
					CharacterSkillRoster.Effect.PLANT_ATTACK_SPEED:
						_plant_attack_bonus += amount / 100.0
					CharacterSkillRoster.Effect.PLANTING_SKILL_RECHARGE:
						_planting_recharge += amount
					CharacterSkillRoster.Effect.FRIENDLY_DAMAGE_REDUCTION:
						_friendly_damage_scale *= 1.0 - amount / 100.0
					CharacterSkillRoster.Effect.EVE_CHARM:
						_eve_charm_chance = amount / 100.0
					CharacterSkillRoster.Effect.DON_BLOODFEAST:
						_don_heal_per_packet = roundi(amount)
			CharacterSkillRoster.Trigger.PERIODIC:
				var interval: float = CharacterSkillRoster.periodic_interval(spec, rank) # 解析等级缩短的周期；非法配置不启用。
				if is_finite(interval) and interval > 0.0:
					var periodic := PeriodicState.new() # 槽位之间从不共享剩余时间。
					periodic.id = spec.id
					periodic.effect = spec.effect
					periodic.amount = amount
					periodic.interval = interval
					periodic.remaining = interval
					_periodic.append(periodic)
			_:
				_passives.append({"id": spec.id, "trigger": spec.trigger, "effect": spec.effect, "amount": amount})
	return clampf(recharge, 0.0, 0.75)

## 角色回溯或信函按需订阅同一场植物历史，逆时草也可在卡组提交后独立启用。
func _setup_clockmaker_support(loadout: CharacterSkillLoadout) -> void:
	if loadout.rank_for(&"koro_mainspring_rewind") > 0 or loadout.rank_for(&"miro_express_postage") > 0:
		ensure_plant_history().required_by_skills = true
	if _plant_attack_bonus <= 0.0 or _game.board == null:
		return
	for cell: PlantCell in _game.board.cells():
		for plant: Plant000Base in cell.living_plants():
			if plant.plant_cell == cell:
				_apply_plant_attack_bonus(plant)

## [param plant] 已真实提交种植，[param player_placed] 仅表示本次玩家放置而非复生/读档/自动召唤。
static func on_plant_committed(plant: Plant000Base, player_placed: bool) -> void:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not is_instance_valid(game.character_skill_runtime):
		return
	var runtime: CharacterSkillRuntime = game.character_skill_runtime
	if runtime._plant_attack_bonus <= 0.0 and runtime._planting_recharge <= 0.0:
		return
	if not game.is_ancestor_of(plant) or AdventureSession.character_skill_loadout_for(game.game_para) == null:
		return
	runtime._apply_plant_attack_bonus(plant)
	if player_placed and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
		runtime._recharge_from_planting()

## [param plant] 用原生独立攻速源，不改产阳光、成长、移动等角色时钟。
func _apply_plant_attack_bonus(plant: Plant000Base) -> void:
	if _plant_attack_bonus <= 0.0 or not is_instance_valid(plant) or plant.is_death:
		return
	plant.apply_character_skill_attack_bonus(get_instance_id(), _plant_attack_bonus)

## 只减少已进入冷却的主动技能；已就绪和未完成起手均不变。
func _recharge_from_planting() -> void:
	if _planting_recharge <= 0.0:
		return
	for slot: int in range(_actives.size()):
		var state: ActiveState = _actives[slot]
		if state != null and state.remaining > 0.0:
			state.remaining = maxf(0.0, state.remaining - _planting_recharge)
			state_changed.emit(slot)

## 首次需要回溯时创建本局唯一的采样器。重复订阅不会清空已经记录的五秒。
func ensure_plant_history() -> Node:
	if not is_instance_valid(_plant_history) or _plant_history.is_queued_for_deletion():
		var history_script: Script = load("res://scripts/adventure/skills/clockmaker_plant_history.gd") # 按需加载。
		_plant_history = history_script.new(_game)
		add_child(_plant_history)
	return _plant_history

## 仅清空已学习的主动技能剩余冷却。保留待选目标、正在施放的预约和被动技能节拍。
func refresh_active_cooldowns() -> void:
	for slot: int in _actives.size(): # 使用实际技能槽数量，包含扩展角色。
		var state: ActiveState = _actives[slot] # 未学技能没有独立冷却。
		if state != null and state.remaining > 0.0:
			state.remaining = 0.0
			state_changed.emit(slot)

## 返回本场唯一五秒植物历史，未订阅时为空。
func plant_history() -> Node:
	return _plant_history

## [param context] 授予三次不同卡牌的冷却借用；旧契约不叠加次数。
func grant_time_contract(context: CharacterSkillContext, repayment: float) -> bool:
	if context == null or not context.is_active():
		return false
	if not is_instance_valid(_time_contract):
		var contract_script: Script = load("res://scripts/adventure/skills/clockmaker_time_contract.gd")
		_time_contract = contract_script.new(_game, context.outfit_id())
		add_child(_time_contract)
	return bool(_time_contract.grant(context.state_source(), repayment))

## [param card] 当前是否可绕过正在恢复的冷却；仅实际契约存在时查询。
static func can_borrow_card_cooldown(card: Card) -> bool:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not is_instance_valid(game.character_skill_runtime):
		return false
	var contract: Node = game.character_skill_runtime._time_contract
	return is_instance_valid(contract) and bool(contract.can_borrow(card))

## [param card] 已成功种植，[param remaining] 为真实尚未恢复的秒数，只消耗一次契约名额。
static func consume_card_cooldown_debt(card: Card, remaining: float) -> float:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not is_instance_valid(game.character_skill_runtime):
		return 0.0
	var contract: Node = game.character_skill_runtime._time_contract
	return float(contract.consume(card, remaining)) if is_instance_valid(contract) else 0.0

## [param loss] 只接收本角色主动技能的真实本体损血回执。每10点兑换一份治疗。
func credit_don_bloodfeast(context: CharacterSkillContext, loss: int) -> void:
	if _don_heal_per_packet <= 0 or loss <= 0 or context == null or not context.is_active():
		return
	if _don_blood_source == null or not _don_blood_source.is_same_battle():
		_don_blood_credit = 0
		_don_pending_heal = 0
		_don_blood_source = context.state_source()
	_don_blood_credit += loss
	var packets: int = _don_blood_credit / 10
	_don_blood_credit %= 10
	_don_pending_heal += packets * _don_heal_per_packet
	if _don_pending_heal > 0 and not _don_heal_queued:
		_don_heal_queued = true
		_flush_don_bloodfeast.call_deferred(context)

## 同一批命中只遍历一次真实植物，不为各个敌人分别遍历全场。
func _flush_don_bloodfeast(context: CharacterSkillContext) -> void:
	_don_heal_queued = false
	var amount: int = _don_pending_heal
	_don_pending_heal = 0
	if amount <= 0 or context == null or not context.is_active():
		return
	for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(context):
		if is_instance_valid(plant) and not plant.is_death and not plant.is_zombie_mode and is_instance_valid(plant.hp_component):
			plant.hp_component.heal(amount)

## 本场启明星的冻结概率；借用技能不继承原角色被动。
func eve_charm_chance() -> float:
	return _eve_charm_chance

## [param context] 有效时创建独立输入窗口；不重叠多个斩切控制器。
func grant_eve_slice(context: CharacterSkillContext, duration: float, damage: int) -> bool:
	if context == null or not context.is_active() or is_instance_valid(_eve_slice):
		return false
	var script: Script = load("res://scripts/adventure/skills/eve_slice_window.gd")
	_eve_slice = script.new(context, duration, damage)
	_game.canvas_layer_ui.add_child(_eve_slice)
	return true

## 是否已存在斩切窗口，防止借用或快速重复起手。
func has_eve_slice() -> bool:
	return is_instance_valid(_eve_slice)

## [param target] 为实际承伤者，余香只对当前正式友方战斗单位生效。
static func friendly_damage_scale_for(target: Character000Base) -> float:
	if not (target is Plant000Base or target is FriendlyBattleBarrier or (target is Zombie000Base and target.is_hypno)):
		return 1.0
	var game: MainGameManager = Global.main_game # 敌方热路径不会触及角色运行时。
	if not is_instance_valid(game) or not is_instance_valid(game.character_skill_runtime):
		return 1.0
	var runtime: CharacterSkillRuntime = game.character_skill_runtime # 未学余香直接退出。
	if runtime._friendly_damage_scale >= 1.0:
		return 1.0
	if not is_instance_valid(target) or target.is_death or target.is_show or (target is Plant000Base and target.is_zombie_mode):
		return 1.0
	if game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME or not game.is_ancestor_of(target) or AdventureSession.character_skill_loadout_for(game.game_para) == null or not AdventureCombatAccess.is_active(game.game_para):
		return 1.0
	return runtime._friendly_damage_scale

## [param context] 的 [param minimum] 生命下限维持 [param duration] 游戏秒，跟随原阶段而非每株计时。
func grant_plant_floor(context: CharacterSkillContext, minimum: int, duration: float) -> bool:
	if context == null or context.game != _game or minimum <= 0 or duration <= 0.0:
		return false
	var source: RepeaterShotContext = context.state_source() # 无效施放不能延长上一轮状态。
	if source == null:
		return false
	_plant_floor_source = source
	_plant_floor = minimum
	_plant_floor_remaining = duration
	set_physics_process(true)
	_prepare_tiramisu_art(source)
	plant_floor_changed.emit(minimum, duration)
	return true

## 发布 [param context] 本次提交的 [param targets] 和真正净化的子集 [param cleansed]。
func publish_plant_purification(context: CharacterSkillContext, targets: PackedInt64Array, cleansed: PackedInt64Array) -> void:
	_prepare_tiramisu_art(context.state_source())
	plant_purified.emit(targets, cleansed)

## [param source] 决定同一批次能否继续收取正式技能回执；跨阶段使用新节点。
func _prepare_tiramisu_art(source: RepeaterShotContext) -> void:
	if source == null or not is_instance_valid(_game.bombs):
		return
	if is_instance_valid(_tiramisu_art) and _tiramisu_art.matches(source):
		return
	var script: Script = load("res://scripts/adventure/skills/tiramisu_garden_art.gd") # 按需加载，其他角色不载入。
	_tiramisu_art = script.new(source, self)
	_game.bombs.add_child(_tiramisu_art)

## [param plant] 的实际本体伤害刚被下限限制；这里只发送只读回执。
static func report_plant_floor_intercept(plant: Plant000Base) -> void:
	if plant_health_floor_for(plant) > 0:
		Global.main_game.character_skill_runtime.plant_floor_intercepted.emit(plant)

## [param plant] 是当前实际承伤植物；不改变其生命上限或在低血时赠送治疗。
static func plant_health_floor_for(plant: Plant000Base) -> int:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not is_instance_valid(game.character_skill_runtime):
		return 0
	var runtime: CharacterSkillRuntime = game.character_skill_runtime # 默认角色、未施放或已过期直接返回。
	if runtime._plant_floor <= 0 or runtime._plant_floor_remaining <= 0.0 or runtime._plant_floor_source == null:
		return 0
	if not is_instance_valid(plant) or plant.is_death or plant.is_show or plant.is_zombie_mode or not game.is_ancestor_of(plant) or not runtime._plant_floor_source.is_active():
		return 0
	return runtime._plant_floor

## [param delta] 仅推进已经存在的场内保护；换阶段立即归还保护。
func _tick_plant_floor(delta: float) -> void:
	if _plant_floor <= 0:
		return
	if _plant_floor_source != null and _plant_floor_source.is_active():
		_plant_floor_remaining = maxf(0.0, _plant_floor_remaining - delta)
		if _plant_floor_remaining > 0.000001:
			return
	_plant_floor = 0
	_plant_floor_remaining = 0.0
	_plant_floor_source = null
	plant_floor_changed.emit(0, 0.0)

## 绽放每秒复用一次角色周期时钟，按 [param fraction] 恢复最大生命并保留整数以下余量。
func regenerate_plants(context: CharacterSkillContext, fraction: float) -> bool:
	if context == null or not context.is_active() or fraction <= 0.0:
		return false
	if _regen_source == null or not _regen_source.is_same_battle():
		_regen_credit.clear()
		_regen_source = context.state_source()
	var next_credit: Dictionary[int, float] = {} # 只保留本轮仍受伤的活体身份，退场自动删除。
	var healed: bool = false
	for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(context):
		if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion() or plant.is_zombie_mode or not is_instance_valid(plant.hp_component):
			continue
		var hp: HpComponent = plant.hp_component # 只治疗本体，不补护甲或死亡实体。
		if hp.curr_hp >= hp.max_hp:
			continue
		var id: int = plant.get_instance_id()
		var amount: float = float(hp.max_hp) * fraction + _regen_credit.get(id, 0.0)
		var whole: int = floori(amount + 0.0000001)
		if whole > 0:
			healed = hp.heal(whole) > 0 or healed
		if is_instance_valid(plant) and not plant.is_death and hp.curr_hp < hp.max_hp:
			var remainder: float = maxf(0.0, amount - whole)
			if remainder > 0.0000001:
				next_credit[id] = remainder
	_regen_credit = next_credit
	return healed

## 返回 [param target] 作为本场实际敌方Boss的承伤增益。非Boss、展示对象及失效战局为零。
static func boss_vulnerability_for(target: Character000Base) -> float:
	if not is_instance_valid(target) or not target is ZB000Base or target.is_hypno or target.is_show or target.is_death:
		return 0.0
	var game: MainGameManager = Global.main_game # 非正式战场不施加角色被动。
	if not is_instance_valid(game):
		return 0.0
	var runtime: CharacterSkillRuntime = game.character_skill_runtime # 未装备被动时跳过后续身份查询。
	if not is_instance_valid(runtime) or runtime._boss_vulnerability <= 0.0:
		return 0.0
	if game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME or not game.is_ancestor_of(target) or game.get_tree().current_scene != game or AdventureSession.character_skill_loadout_for(game.game_para) == null:
		return 0.0
	return runtime._boss_vulnerability

## [param bullet] 是当前正式战场的友方寒冰弹，返回独立伤害乘数而非改变基础卡牌数值。
static func cold_projectile_scale_for(bullet: Bullet000NormBase) -> float:
	if not is_instance_valid(bullet) or bullet.bullet_camp != CharacterRegistry.CharacterType.Plant or not bullet.is_cold_projectile():
		return 1.0
	var game: MainGameManager = Global.main_game # 不读取可变背包数据。
	if not is_instance_valid(game):
		return 1.0
	var runtime: CharacterSkillRuntime = game.character_skill_runtime # 未装备被动时立即返回。
	if not is_instance_valid(runtime) or runtime._cold_projectile_bonus <= 0.0:
		return 1.0
	if game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME or not game.is_ancestor_of(bullet) or AdventureSession.character_skill_loadout_for(game.game_para) == null:
		return 1.0
	return 1.0 + runtime._cold_projectile_bonus

## [param owner_id] 独占一段 [param source] 战局内的恢复速度 [param bonus]，与常驻被动相加。
func set_card_recovery_boost(owner_id: int, source: RepeaterShotContext, bonus: float) -> bool:
	if source == null or not source.is_active() or source.game != _game or bonus <= 0.0:
		return false
	_card_recovery_owner = owner_id
	_card_recovery_source = source
	_card_recovery_boost = bonus
	return true

## [param owner_id] 只撤销自己的限时加速，不改被动或卡牌当前进度。
func clear_card_recovery_boost(owner_id: int) -> void:
	if owner_id != _card_recovery_owner:
		return
	_card_recovery_owner = 0
	_card_recovery_source = null
	_card_recovery_boost = 0.0

## 为实际出战 [param card] 读取恢复倍率，临时卡及目录卡仍按原生生命周期。
static func card_recovery_scale_for(card: Card) -> float:
	var game: MainGameManager = Global.main_game # 不从档案或卡面重算被动。
	if not is_instance_valid(game):
		return 1.0
	var runtime: CharacterSkillRuntime = game.character_skill_runtime # 无加速时立即返回。
	if not is_instance_valid(runtime) or (runtime._card_recovery_bonus == 0.0 and runtime._card_recovery_boost == 0.0):
		return 1.0
	if card.card_context != Card.CardContext.Battle or not is_instance_valid(game.card_slot_root) or not game.card_slot_root.curr_cards.has(card):
		return 1.0
	if game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME or AdventureSession.character_skill_loadout_for(game.game_para) == null:
		return 1.0
	var temporary: float = runtime._card_recovery_boost if runtime._card_recovery_source != null and runtime._card_recovery_source.is_active() else 0.0 # 跨阶段立即失效。
	return 1.0 + runtime._card_recovery_bonus + temporary

## 同步 [param skill_id] 装配前已在棋盘上的生产者，保留已有计时进度。
func _refresh_sun_producers(skill_id: StringName) -> void:
	var context := CharacterSkillContext.new(_game, skill_id, false) # 持续被动只依赖战局身份。
	for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(context): # 多格植物只更新一次。
		var producer: CreateSunComponent = CreateSunComponent.for_plant(plant) # 按真实产光能力查询。
		if producer != null and producer.is_node_ready():
			producer.refresh_skill_production_speed()

## 返回 [param plant] 的实际阳光生产间隔乘数。后来种下的植株在自身准备时也读取该值。
static func solar_interval_scale_for(plant: Plant000Base) -> float:
	var game: MainGameManager = Global.main_game # 仅从当前真实战场的常驻技能读取。
	if plant == null or not is_instance_valid(game):
		return 1.0
	var runtime: CharacterSkillRuntime = game.character_skill_runtime # 无对应被动时不读取档案或遍历棋盘。
	if not is_instance_valid(runtime) or runtime._solar_interval_scale >= 1.0:
		return 1.0
	if plant.is_hypno or plant.character_init_type != Character000Base.E_CharacterInitType.IsNorm \
			or not game.is_inside_tree() or game.get_tree().current_scene != game or not game.is_ancestor_of(plant) \
			or AdventureSession.character_skill_loadout_for(game.game_para) == null:
		return 1.0
	return runtime._solar_interval_scale

## 返回本场正式友方灰烬来源 [param plant] 的伤害乘数；仍在树内的原生亡语可以取值。
## 分类由植物自身的灰烬来源标记完成；其他玩法、未装配被动或无效来源返回 1。
static func ash_damage_scale_for(plant: Plant000Base) -> float:
	var game: MainGameManager = Global.main_game # 唯一正式战场的出战快照。
	if not is_instance_valid(game):
		return 1.0
	var runtime: CharacterSkillRuntime = game.character_skill_runtime # 通常没有灰烬被动，先避开后续身份检查。
	if not is_instance_valid(runtime) or runtime._ash_damage_scale <= 1.0:
		return 1.0
	if not is_instance_valid(plant) or plant.is_hypno or not plant.is_inside_tree() \
			or plant.character_init_type != Character000Base.E_CharacterInitType.IsNorm \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or not game.is_inside_tree() or game.get_tree().current_scene != game or not game.is_ancestor_of(plant) \
			or AdventureSession.character_skill_loadout_for(game.game_para) == null:
		return 1.0
	return runtime._ash_damage_scale

## [param game] 为掉落所属正式战场；其他模式返回中性倍率。
static func coin_drop_scale_for(game: MainGameManager) -> float:
	if not is_instance_valid(game) or game != Global.main_game or not game.is_inside_tree():
		return 1.0
	var runtime: CharacterSkillRuntime = game.character_skill_runtime # 只读本局装配结果。
	if not is_instance_valid(runtime) or runtime._coin_drop_scale <= 1.0:
		return 1.0
	return runtime._coin_drop_scale if AdventureSession.character_skill_loadout_for(game.game_para) != null else 1.0

## [param target] 为实际承伤者，原生装备护甲容量决定类型，而非当前剩余护甲。
static func armor_vulnerability_for(target: Character000Base) -> float:
	var runtime: CharacterSkillRuntime = _current_enemy_runtime(target) # 使用与寒冷相同的战场资格。
	if runtime == null or runtime._armor_vulnerability <= 0.0:
		return 0.0
	var hp: HpComponentZombie = target.hp_component as HpComponentZombie # 不将临时护盾当作原生装备。
	if hp == null or (hp.max_hp_armor1 <= 0 and hp.max_hp_armor2 <= 0):
		return 0.0
	return runtime._armor_vulnerability

## 读取实际承伤者 [param target] 的本场寒冷易伤比例，目标当前必须已受寒冷。
static func cold_vulnerability_for(target: Character000Base) -> float:
	var runtime: CharacterSkillRuntime = _current_enemy_runtime(target) # 未装配时不读取目标的状态。
	if runtime == null or runtime._cold_vulnerability <= 0.0 or not target.is_cold_slowed():
		return 0.0
	return runtime._cold_vulnerability

## 读取刚收到寒冷的 [param target] 的额外游戏秒。只在新施加时读取一次。
static func cold_duration_for(target: Character000Base) -> float:
	var runtime: CharacterSkillRuntime = _current_enemy_runtime(target) # 已有的倒计时不依赖角色档案。
	return runtime._cold_duration if runtime != null else 0.0

## 返回管理 [param target] 的正式战斗技能修正。展示角色、友军及普通玩法始终走原生数值。
static func _current_enemy_runtime(target: Character000Base) -> CharacterSkillRuntime:
	var game: MainGameManager = Global.main_game # 角色与本场唯一的技能运行时共用战斗宿主。
	if not is_instance_valid(game):
		return null
	var runtime: CharacterSkillRuntime = game.character_skill_runtime # 无此类被动的战场跳过后续检查。
	if not is_instance_valid(runtime) or (runtime._cold_vulnerability <= 0.0 and runtime._cold_duration <= 0.0 and runtime._armor_vulnerability <= 0.0):
		return null
	if not is_instance_valid(target) or not target is Zombie000Base or target.is_hypno \
			or target.is_death or target.is_queued_for_deletion() \
			or target.character_init_type != Character000Base.E_CharacterInitType.IsNorm \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or not game.is_inside_tree() or not game.is_ancestor_of(target) or game.get_tree().current_scene != game \
			or AdventureSession.character_skill_loadout_for(game.game_para) == null:
		return null
	return runtime

## 仅兑现 [param trigger] 的已学被动；每次仍遵守同一场景、阶段与真实战场范围。
func _apply_passives(trigger: CharacterSkillRoster.Trigger) -> void:
	for skill: Dictionary in _passives: # 固定配置顺序保证同时触发时结算顺序可预期。
		if skill.trigger == trigger:
			var context := CharacterSkillContext.new(_game, skill.id) # 被动有自己的合法技能身份。
			CharacterSkillTechnique.apply(context, skill.effect, skill.amount)

## [param slot] 的技能与当前战斗允许输入时返回 true。无参为原有头像、手势和教学使用的首槽。
## 冷却不影响手势的输入所有权，实际施放仍会复核冷却。
func is_input_enabled(slot: int = 0) -> bool:
	return _input_context(slot) != null

## 返回 [param slot] 通过通用战场和界面门禁时的操作上下文。
func _input_context(slot: int) -> CharacterSkillContext:
	var skill: CharacterSkillDefinition = definition(slot) # 未装配与跨阶段操作均不可使用。
	if skill == null:
		return null
	var context := CharacterSkillContext.new(_game, skill.id) # HUD 费用和输入共用本次资格验证。
	if not context.is_active():
		return null
	var transition: Node = _game.get_node_or_null(^"SceneTransition") # 切场遮幕期间禁止迟到输入。
	var pause_menu := _game.get_node_or_null(^"%BattlePauseMenu") as Control # 部分 Boss 菜单不会暂停场景树。
	var dialog := _game.get_node_or_null(^"%Dialog") as Control # 原版未暂停提示仍独占界面输入。
	if (transition != null and transition.busy) \
			or (pause_menu != null and pause_menu.is_visible_in_tree()) \
			or (dialog != null and dialog.is_visible_in_tree()):
		return null
	return context

## 返回主动及其提交后被动是否仍在一笔同步施放中，供战斗结算避开中途暂停。
func is_resolving_cast() -> bool:
	return _casting

## [param slot] 已装配、输入有效、冷却结束且没有在途施放时返回 true。
func is_available(slot: int = 0) -> bool:
	var state: ActiveState = _state_for(slot) # 旧阶段的起手无法占用新阶段的同一槽位。
	if _casting or state == null or state.remaining > 0.0 or (state.pending != null and state.pending.is_active()):
		return false
	var context: CharacterSkillContext = _input_context(slot) # 剩余冷却为零才读取可施放的阳光账户。
	if context == null:
		return false
	var cost: int = state.skill.effect.sun_cost(context.rank) # 无消耗的技能不访问阳光账户。
	if cost == 0:
		return true
	var slots: CardSlotBattle = context.sun_slots() # 以当前实际余额决定 HUD 的可用性。
	return slots != null and slots.can_pay_sun(cost)

## 尝试施放 [param slot]，成功进入起手或完成瞬发时返回 true。
## 无目标、结算失败或无效上下文不会扣除冷却。
func try_activate(slot: int = 0) -> bool:
	if not is_available(slot):
		return false
	var state: ActiveState = _actives[slot] # 施放只写入本次提交的槽位。
	var context := CharacterSkillContext.new(_game, state.skill.id) # 效果有效期止于本阶段。
	if not state.skill.effect.can_execute(context):
		return false
	state.pending = context
	_casting = true
	var accepted: bool = state.skill.effect.begin(context, _resolve_cast.bind(slot, context)) # 瞬发在 begin 内同步完成。
	if not accepted:
		state.pending = null
	if accepted:
		cast_accepted.emit(slot, state.skill)
	_casting = false
	state_changed.emit(slot)
	return accepted

## 仅兑现 [param slot] 当前同一 [param context] 的 [param operation]，取消或过期只释放槽位。
## 延时命中仍按同步事务结算冷却、成功被动和场景完成门禁。
func _resolve_cast(operation: Callable, slot: int, context: CharacterSkillContext) -> bool:
	var state: ActiveState = _state_for(slot) # 被取消的旧起手不能覆盖后来接纳的施放。
	if state == null or state.pending != context:
		return false
	state.pending = null
	var was_casting: bool = _casting # 瞬发已有外层输入锁，延时接触在此取得输入锁。
	_casting = true
	var committed: bool = operation.is_valid() and context.is_active() and bool(operation.call())
	if committed:
		state.remaining = state.skill.cooldown_seconds
		if state.remaining > 0.0:
			set_physics_process(true)
		_apply_passives(CharacterSkillRoster.Trigger.CAST)
		cast_committed.emit(slot, state.skill)
	elif operation.is_valid() and context.is_active() and state.skill.effect.retry_failed_contact():
		# 多候选效果保持同一预约，直到实际成功或明确取消。
		state.pending = context
	_casting = was_casting
	if not was_casting:
		state_changed.emit(slot)
	return committed

## 只在可操作的战斗阶段消耗 [param delta] 游戏秒，暂停与连续阶段沿用战场时钟。
func _physics_process(delta: float) -> void:
	if not is_instance_valid(_game) or _game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or AdventureSession.character_skill_loadout_for(_game.game_para) == null \
			or not AdventureCombatAccess.is_active(_game.game_para):
		return
	var has_cooldown: bool = false # 最后一槽完成后停表。
	for slot: int in _actives.size(): # 每个已学主动有独立剩余时间。
		var state: ActiveState = _actives[slot] # 未学习槽为 null。
		if state == null or state.remaining <= 0.0:
			continue
		var previous: float = state.remaining # HUD 以 0.1 秒为最小刷新单元。
		state.remaining = maxf(0.0, previous - delta)
		has_cooldown = has_cooldown or state.remaining > 0.0
		if state.remaining == 0.0 or floori(previous * 10.0) != floori(state.remaining * 10.0):
			state_changed.emit(slot)
	_tick_periodic(delta)
	_tick_plant_floor(delta)
	set_physics_process(has_cooldown or not _periodic.is_empty() or _plant_floor > 0)

## 推进已装配的周期被动 [param delta] 个有效战斗秒，不把暂停或备战补算为收益。
func _tick_periodic(delta: float) -> void:
	for periodic: PeriodicState in _periodic: # 通常只有一个周期被动，空表时无额外更新。
		periodic.remaining -= delta
		if periodic.remaining > 0.000001:
			continue
		var context := CharacterSkillContext.new(_game, periodic.id, false) # 周期兑现不经过主动输入门禁。
		while periodic.remaining <= 0.000001:
			periodic.remaining += periodic.interval
			CharacterSkillTechnique.apply(context, periodic.effect, periodic.amount)

## 返回 [param slot] 的只读技能定义。未学习或超出槽位时返回 null。
func definition(slot: int = 0) -> CharacterSkillDefinition:
	var state: ActiveState = _state_for(slot) # 界面不得持有可变的计时状态。
	return state.skill if state != null else null

## 返回 [param slot] 的冷却剩余时间（游戏秒），空槽为 0。
func remaining_seconds(slot: int = 0) -> float:
	var state: ActiveState = _state_for(slot) # 计时对象仅由运行时持有。
	return state.remaining if state != null else 0.0

## 跨场景接续已冻结的同一卡组技能，不重新赠送开场冷却。
func restore_transfer_cooldowns(seconds: Array[float]) -> void:
	for slot: int in mini(seconds.size(), _actives.size()):
		var state: ActiveState = _state_for(slot)
		if state != null:
			state.remaining = maxf(0.0, seconds[slot])
			state_changed.emit(slot)

## [param slot] 的冷却进度，0 完全就绪，1 为满冷却。
func cooldown_ratio(slot: int = 0) -> float:
	var state: ActiveState = _state_for(slot) # 从实际有效冷却换算遮罩。
	return clampf(state.remaining / state.skill.cooldown_seconds, 0.0, 1.0) \
		if state != null and state.skill.cooldown_seconds > 0.0 else 0.0

## 遗失袜子只对真实装备且同阶段的狸狸子生效；不取消已接纳的技能施放。
func recharge_lilizi_from_easter_egg(context: CharacterSkillContext) -> bool:
	var state: ActiveState = _state_for(0)
	if context == null or not context.is_active() or context.game != _game \
			or state == null or state.skill.id != &"lilizi_undefined" or state.pending != null \
			or context._loadout.character_id() != &"lilizi":
		return false
	state.remaining = 0.0
	state_changed.emit(0)
	return true

## 正式末轮胜利已结算后的可选短彩蛋，完全独立于奖励和奖杯。
func present_victory_easter_egg() -> void:
	var host: Node = get_node_or_null("LiliziEasterEggs")
	if is_instance_valid(host):
		host.show_victory()

## 返回 [param slot] 的场景内部状态，非法槽位为 null。
func _state_for(slot: int) -> ActiveState:
	return _actives[slot] if slot >= 0 and slot < _actives.size() else null

## 场景退出即释放整套技能和冷却。
func _exit_tree() -> void:
	set_physics_process(false)
	_actives.clear()
	_passives.clear()
	_periodic.clear()
	_cold_vulnerability = 0.0
	_cold_duration = 0.0
	_ash_damage_scale = 1.0
	_solar_interval_scale = 1.0
	_coin_drop_scale = 1.0
	_armor_vulnerability = 0.0
	_card_recovery_bonus = 0.0
	_boss_vulnerability = 0.0
	_cold_projectile_bonus = 0.0
	_plant_attack_bonus = 0.0
	_planting_recharge = 0.0
	_friendly_damage_scale = 1.0
	_eve_charm_chance = 0.0
	_don_heal_per_packet = 0
	_don_blood_credit = 0
	_don_pending_heal = 0
	_don_heal_queued = false
	_don_blood_source = null
	_eve_slice = null
	_plant_floor = 0
	_plant_floor_remaining = 0.0
	_plant_floor_source = null
	_regen_credit.clear()
	_regen_source = null
	_plant_history = null
	_time_contract = null
	_card_recovery_boost = 0.0
	_card_recovery_owner = 0
	_card_recovery_source = null
	_game = null
