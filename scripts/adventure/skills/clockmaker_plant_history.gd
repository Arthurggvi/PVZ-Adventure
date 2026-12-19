## 钟表匠与逆时草共用的植物历史。每 0.25 战斗秒采样，只保留五秒窗口。
extends Node

## 历史窗口与采样间隔。
const WINDOW: float = 5.0
const SAMPLE: float = 0.25
## 最多21个常规采样和一个跨边界样本，不保留实体或画面。
const MAX_FRAMES: int = 22
## 仅在实际事务成功时挂载正式演出。
const Art = preload("res://scripts/adventure/skills/clockmaker_rewind_art.gd")
## 只有逆转时间会读取额外的限时状态。普通角色回溯仍沿用原先的状态集合和时长门槛。
var _status_history: Script
## 角色也需要基础历史时，换掉逆时草只停止额外的状态采样。
var required_by_skills := false
## 当前卡栏订阅者的实例标识，避免换卡时旧回调清掉新订阅。
var _deck_id := 0
## 本局游戏及当前阶段身份。
var _game: MainGameManager
var _source: RepeaterShotContext
## 有限快照时间轴；每帧为纯数据。
var _frames: Array[Dictionary] = []
## 每个存活实例仅扫描一次原生计时器路径。
var _timer_paths: Dictionary[int,Array] = {}
## 复生实例的时间身份映射；按窗口保留，避免连续回溯重复构造同一历史植物。
var _aliases: Dictionary[int,int] = {}
## 累计战斗时间及下一采样时间。
var _clock: float = 0.0
var _next_sample: float = 0.0

## 绑定 [param game] 的正式角色技能运行时。
func _init(game: MainGameManager) -> void:
	_game = game
	process_mode = PROCESS_MODE_PAUSABLE

## [param deck] 确认出战即留存初始棋盘。同一栏多张卡共用一份状态历史。
func enable_status_history(deck: Node) -> void:
	if _deck_id == deck.get_instance_id():
		return
	_deck_id = deck.get_instance_id()
	deck.tree_exiting.connect(_release_deck.bind(_deck_id), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	if _status_history == null:
		_status_history = load("res://scripts/adventure/skills/plant_rewind_effects.gd")
		_next_sample = _clock
	_physics_process(0.0)

## [param id] 对应的卡栏已卸载。延后一轮收尾，换卡后仍有相同分支时保持历史连续。
func _release_deck(id: int) -> void:
	if id != _deck_id:
		return
	_deck_id = 0
	_status_history = null
	if not required_by_skills:
		queue_free()

## [param delta] 为有效战斗秒。跨阶段重置历史，暂停不计时。
func _physics_process(delta: float) -> void:
	if not is_instance_valid(_game) or _game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME or not AdventureCombatAccess.is_active(_game.game_para):
		return
	if _source == null or not _source.is_same_battle():
		_source = RepeaterShotContext.new()
		_source.game = _game
		_source.board = _game.board
		_source.round_index = _game.curr_game_round
		_source.phase = AdventureSession.get_active_phase(_game.game_para)
		_frames.clear()
		_timer_paths.clear()
		_aliases.clear()
		_clock = 0.0
		_next_sample = 0.0
	if not _source.is_active():
		return
	_clock += delta
	if _clock + 0.00001 < _next_sample:
		return
	_next_sample = _clock + SAMPLE
	_capture()

## 单次遍历实际原点植物，多格只计一次，空白棋盘仅保存空快照。
func _capture() -> void:
	var plants: Dictionary[int,ClockmakerPlantState] = {}
	var live: Dictionary[int,bool] = {}
	for cell: PlantCell in _source.board.cells():
		for plant: Plant000Base in cell.living_plants(true):
			if plant.plant_cell != cell or plant.is_zombie_mode:
				continue
			var id: int = plant.get_instance_id()
			live[id] = true
			if not _timer_paths.has(id):
				_timer_paths[id] = ClockmakerPlantState.timer_paths(plant)
			var paths: Array[NodePath] = _timer_paths[id]
			var record: ClockmakerPlantState = ClockmakerPlantState.capture(plant, paths)
			if _status_history != null:
				record.special["effects"] = _status_history.capture(plant)
			record.identity = _aliases.get(id,id)
			plants[record.identity] = record
	for id: int in _timer_paths.keys():
		if not live.has(id):
			_timer_paths.erase(id)
			_aliases.erase(id)
	_frames.append({"time":_clock,"plants":plants,"effects":_status_history != null})
	while _frames.size() > MAX_FRAMES or (_frames.size() > 1 and float(_frames[1].time) <= _clock-WINDOW):
		_frames.pop_front()

## 已累积足够历史才能真正回溯，不使用未来或上一阶段的数据。
func can_rewind() -> bool:
	return _source != null and _source.is_active() and _clock >= WINDOW and not _frames.is_empty() and float(_frames[0].time) <= _clock-WINDOW+0.00001

## [param context] 必须同一有效战局。角色技能在回溯后额外提供 [param immunity] 秒无敌。
func rewind(context: CharacterSkillContext, immunity: float) -> bool:
	if not can_rewind() or not context.is_active() or context.game != _game:
		return false
	return _restore_frame(immunity, false, context.outfit_id())

## 只接受 [param battle] 所属的本轮实例。开局五秒内取首帧，绝不向上一阶段借数据。
func rewind_from_plant(battle: RepeaterShotContext) -> bool:
	if _status_history == null or _source == null or not _source.is_active() or _frames.is_empty() \
			or battle == null or not battle.is_active() or battle.game != _game:
		return false
	return _restore_frame(0.0, true)

## [param restore_effects] 启用植物状态回溯，不赠送角色的 [param immunity] 秒无敌或触发角色专属音画。
## [param outfit] 只用于提交后的美术。所有需复生的地块和占位通过预检后才修改棋盘，返回是否真正提交。
func _restore_frame(immunity: float, restore_effects: bool, outfit: StringName = &"") -> bool:
	var frame: Dictionary = {} # 靶场中途换入逆时草时，不能使用只有基础状态的旧样本。
	for candidate: Dictionary in _frames: # 优先取最新不晚于五秒前的样本，不足窗口时取首个完整记录。
		if restore_effects and not candidate.effects:
			continue
		if not frame.is_empty() and float(candidate.time) > _clock-WINDOW+0.00001:
			break
		frame = candidate
	if frame.is_empty():
		return false
	var historical: Dictionary = frame.plants
	var current: Dictionary[int,Plant000Base] = {}
	for cell: PlantCell in _source.board.cells():
		for plant: Plant000Base in cell.living_plants(true):
			if plant.plant_cell == cell and not plant.is_zombie_mode:
				current[_aliases.get(plant.get_instance_id(),plant.get_instance_id())] = plant
	var keep: Dictionary[int,Plant000Base] = {}
	var plans: Array[Dictionary] = []
	for id: int in historical:
		var record: ClockmakerPlantState = historical[id]
		# 产光和整场传送不会随植物倒带。只保留原位活体，防止重复启动一次性效果。
		if record.species in [CharacterRegistry.PlantType.P060GoldBloom, CharacterRegistry.PlantType.P065ThymeWarp]:
			if current.has(id) and current[id].spawn_species_id() == record.species \
					and current[id].plant_cell.cell_id == record.cell_id:
				keep[id] = current[id]
			continue
		if current.has(id) and record.keeps(current[id]):
			keep[id] = current[id]
		else:
			var plan: PlantPlacement = record.prepare(_source.board)
			if plan == null:
				return false # 原地块/结构失效时完整拒绝，不清空半个战场。
			plans.append({"record":record,"plan":plan})
	# 基座随宿主死亡；即使其本体状态相同，也不能在宿主重建时继续保留旧实例。
	for id:int in keep.keys():
		var attachment:Plant000Base=keep[id] # 已通过历史状态检查的活体。
		if not attachment.is_floor_companion():
			continue
		var host:Plant000Base=attachment.attached_host() # 当前实际宿主。
		if is_instance_valid(host) and keep.values().has(host):
			continue
		var record:ClockmakerPlantState=historical[id] # 复用原冻结配方及伴生占用。
		var plan:PlantPlacement=record.prepare(_source.board)
		if plan==null:
			return false
		keep.erase(id)
		plans.append({"record":record,"plan":plan})
	if current.is_empty() and historical.is_empty():
		return false
	# 原子提交只处理差异；复用已存在的植物及原生占位事务。
	var transaction := RefCounted.new()
	if not _source.board.begin_restore(transaction):
		return false
	var remove: Array[Plant000Base] = []
	var erased := PackedVector2Array() # 只留移除植株的世界位置供余光使用。
	for id: int in current:
		if not keep.has(id):
			var plant: Plant000Base = current[id]
			plant.death_recording_enabled = false
			plant.is_can_death_language = false
			remove.append(plant)
	# 先清除上层，后移除承托层，避免连带杀死未标记的伴生。
	remove.sort_custom(func(a: Plant000Base,b: Plant000Base): return not a is Plant000DownBase and b is Plant000DownBase)
	for plant: Plant000Base in remove:
		if is_instance_valid(plant) and not plant.is_death:
			for cell: PlantCell in plant.battle_placement_cells:
				PlantRevivalArchive.clear(cell)
			erased.append(plant.global_position)
			plant.character_death_disappear()
	# 真实宿主先恢复，附着最后绑定；独立伴生也无需抢占宿主的普通槽。
	plans.sort_custom(func(a: Dictionary,b: Dictionary):
		var rank_a:int=2 if a.plan.restored_companion else (0 if a.plan.slot==CharacterRegistry.PlacePlantInCell.Down else 1)
		var rank_b:int=2 if b.plan.restored_companion else (0 if b.plan.slot==CharacterRegistry.PlacePlantInCell.Down else 1)
		return rank_a<rank_b)
	for entry: Dictionary in plans:
		var plan: PlantPlacement = entry.plan
		var record: ClockmakerPlantState = entry.record
		for cell: PlantCell in plan.footprint:
			PlantRevivalArchive.clear(cell)
		var restored: Plant000Base = plan.cell.commit_prepared_plant(plan,false)
		_aliases[restored.get_instance_id()] = record.identity
		keep[record.identity] = restored
	_game.plant_cell_manager.rebuild_plant_counts()
	for entry: Dictionary in plans:
		var plan: PlantPlacement = entry.plan
		plan.cell.signal_plant_create.emit(plan.cell,plan.plant.plant_type)
	_source.board.end_restore(transaction)
	# 所有目标完成占位后统一恢复时钟和无敌，原生免疫来源独立叠加。
	var protected: Array[Plant000Base] = []
	var restored_points := PackedVector2Array() # 与实际恢复植株一一对应。
	for id: int in keep:
		var plant: Plant000Base = keep[id]
		if not is_instance_valid(plant) or plant.is_death:
			continue
		var snapshot: ClockmakerPlantState = historical[id] # 先恢复原生生命和动作，再写回历史状态的剩余时间。
		snapshot.apply(plant)
		if restore_effects and snapshot.special.has("effects"):
			_status_history.restore(plant, _source, snapshot.special.effects)
		protected.append(plant)
		restored_points.append(plant.global_position)
	EventBus.push_event("update_card_purple_sun_cost")
	if restore_effects:
		return true
	var guard_script: Script = load("res://scripts/adventure/skills/clockmaker_rewind_immunity.gd")
	var guard: Node = guard_script.new(_source,protected,immunity)
	_game.add_child(guard)
	if is_instance_valid(_game.bombs) and _source.is_active():
		var artwork: Script = Art # 植物自身的回溯不会进入角色演出。
		if outfit == EquipmentCatalog.KORO_PROGRAMMER:
			artwork = load("res://scripts/adventure/skills/city_life/koro_rewind.gd")
		_game.bombs.add_child(artwork.new(_source, guard, restored_points, erased))
	# 保留此前历史用于后续合法施放；只追加正常采样，不保存新世界或复制节点。
	return true
