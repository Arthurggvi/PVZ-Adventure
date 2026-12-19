## 每个战局只创建一个路灯花词条控制器；真实覆盖与教堂共用衰减。
extends Node
const Lamp=preload("res://scripts/adventure/research/plantern_light_entry.gd")
const Sources=preload("res://scripts/adventure/zombie_church_light_sources.gd")
const Protection=preload("res://scripts/adventure/research/plantern_protection.gd")
const Visual=preload("res://scripts/adventure/research/plantern_visual.gd")
const MIN_COVERAGE: float=1.0/255.0
const SAMPLE_SECONDS: float=0.1

var _game: MainGameManager
var _lamps: Dictionary[int,Lamp]={}
var _sample_elapsed: float=0.0
var _refreshing: bool=false
var _visual: Visual

## [param plant] 已完成种植；[param rules] 为冻结词条。
func register_lamp(plant: Plant000Base,rules: Dictionary) -> void:
	if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion():
		return
	_game=get_parent() as MainGameManager
	if _game!=null and _game.board!=null and not _game.board.plant_activity_changed.is_connected(_on_activity_changed):
		_game.board.plant_activity_changed.connect(_on_activity_changed)
	var identity: int=plant.get_instance_id()
	if _lamps.has(identity) or _game==null or _game.board==null:
		return
	if _lamps.is_empty():
		_sample_elapsed=0.0
	var entry:=Lamp.new()
	entry.plant=plant
	entry.identity=identity
	entry.rules=rules.duplicate(true)
	# 已有采样周期的余量不计入新灯第一次完整的一秒。
	entry.until_tick=1.0+_sample_elapsed
	entry.light=Sources.make_plantern_light(plant.get_node("Body/BodyCorrect/Anim_face") as Node2D,
		Sources._cell_span(_game.board.cells())*Sources.LAMP_RADIUS_CELLS)
	_lamps[identity]=entry
	plant.signal_character_death.connect(_unregister.bind(identity),CONNECT_ONE_SHOT)
	if _visual==null and DisplayServer.get_name()!="headless":
		_visual=Visual.new()
		add_child(_visual)
	set_physics_process(true)
	_refresh(0.0)

func _physics_process(delta: float) -> void:
	_sample_elapsed+=delta
	if _sample_elapsed+0.00001<SAMPLE_SECONDS:
		return
	var elapsed: float=_sample_elapsed
	_sample_elapsed=0.0
	_refresh(elapsed)

func _live(entry: Lamp) -> bool:
	return not entry.retired and is_instance_valid(entry.plant) and entry.plant.is_inside_tree() \
		and not entry.plant.is_death and not entry.plant.is_queued_for_deletion() \
		and is_instance_valid(entry.plant.plant_cell) and entry.plant.plant_cell.board==_game.board

## 仅临时活动封锁不注销登记；恢复后继续原周期与冻结配方。
func _can_emit(entry: Lamp) -> bool:
	return _live(entry) and not entry.plant.is_activity_blocked()

## [param plant] 的状态实际变化；即使本轮刷新中也立即撤销其持续来源。
func _on_activity_changed(plant: Plant000Base) -> void:
	if not is_instance_valid(plant):
		return
	var entry: Lamp = _lamps.get(plant.get_instance_id()) # 只有实际登记的灯会影响光环。
	if entry == null:
		return
	if plant.is_activity_blocked():
		entry.clear_members()
	else:
		_refresh(0.0)

func active() -> bool:
	return is_instance_valid(_game) and _game==Global.main_game and _game.board!=null \
		and _game.get_tree().current_scene==_game \
		and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME \
		and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver,false) \
		and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.AdventureContinue,false)

func sources_for(kind: String) -> Array[Plant000Base]:
	var result: Array[Plant000Base]=[]
	if active():
		for entry: Lamp in _lamps.values():
			if entry.rules.has(kind) and _can_emit(entry):
				result.append(entry.plant)
	return result

func covers_plant(lamp: Plant000Base,plant: Plant000Base) -> bool:
	var entry: Lamp=_lamps.get(lamp.get_instance_id())
	return entry!=null and _can_emit(entry) and entry.light.refresh_center() \
		and is_instance_valid(plant.plant_cell) \
		and entry.light.coverage_at(plant.plant_cell.get_global_rect().get_center())>=MIN_COVERAGE

func rule_for(lamp: Plant000Base,kind: String) -> Dictionary:
	var entry: Lamp=_lamps.get(lamp.get_instance_id())
	return entry.rules.get(kind,{}) if entry!=null else {}

func intercept_explosion(victim: Plant000Base,scope: CombatHitScope) -> bool:
	return Protection.absorb(self,victim,scope)

func sacrifice(victim: Plant000Base,perform: bool,notify: bool) -> bool:
	return Protection.sacrifice(self,victim,perform,notify)

## 防护确认后记录唯一真实接触；没有图形设备时不分配特效。
func record_visual(kind: StringName,lamp: Plant000Base,target: Character000Base) -> void:
	if is_instance_valid(_visual):
		_visual.record(kind,lamp,target)

func _refresh(elapsed: float) -> void:
	if _refreshing:
		return
	_refreshing=true
	if not active():
		for entry: Lamp in _lamps.values():
			entry.clear_members()
		if _visual!=null:
			_visual.sync_sources([])
		_refreshing=false
		return
	var plants: Array[Plant000Base]=[]
	for cell: PlantCell in _game.board.cells():
		for plant: Plant000Base in cell.living_plants():
			if plant.plant_cell==cell:
				plants.append(plant)
	var zombies: Array=_game.zombie_manager.all_zombies_1d.duplicate()
	for identity: int in _lamps.keys():
		var entry: Lamp=_lamps.get(identity)
		if entry==null:
			continue
		if not _live(entry):
			_unregister(identity)
			continue
		if not _can_emit(entry) or not entry.light.refresh_center():
			entry.clear_members()
			continue
		entry.until_tick-=elapsed
		var tick: bool=entry.until_tick<=0.00001
		if tick:
			entry.until_tick+=1.0
		entry.update_members(plants,zombies,tick,_visual)
	if is_instance_valid(_visual):
		_visual.sync_sources(_lamps.values())
	_refreshing=false

## 先撤销注册，再解除独立状态，确保同步伤害回调不会重复使用离场灯。
func _unregister(identity: int) -> void:
	var entry: Lamp=_lamps.get(identity)
	if entry!=null:
		_lamps.erase(identity)
		entry.retired=true
		entry.clear_members()
	if _lamps.is_empty():
		set_physics_process(false)
	if is_instance_valid(_visual):
		_visual.sync_sources(_lamps.values())

func _exit_tree() -> void:
	for entry: Lamp in _lamps.values():
		entry.retired=true
		entry.clear_members()
