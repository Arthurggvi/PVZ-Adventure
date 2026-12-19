## 单格部署事务。水格的真实承托与核心同步提交；离树预检不改变棋盘。
extends RefCounted
class_name RiftCombatPlacement

## 配方、地块及独立原生放置计划。
var _program: RiftAffixProgram
var _uid: String
var _cell: PlantCell
var _core: PlantPlacement
var _support: PlantPlacement
## 仅本次创建的系统睡莲，整批回滚使用。
var committed_support: Plant000Base

## [param program] 权威配方，[param uid] 卡牌，[param cell] 真实地块。
static func prepare(program: RiftAffixProgram,uid: String,cell: PlantCell) -> RiftCombatPlacement:
	return _plan(program,uid,cell,false)

## 备战只使用原生几何契约，不构造血池、攻击组件或任何离树战斗实体。
static func quote(program: RiftAffixProgram,uid: String,cell: PlantCell) -> RiftCombatPlacement:
	return _plan(program,uid,cell,true)

## 同一地形计划分别供静态预览和真正开战使用。
static func _plan(program: RiftAffixProgram,uid: String,cell: PlantCell,geometry_only: bool) -> RiftCombatPlacement:
	if not is_instance_valid(cell) or cell.row_col.y>=5 or program.base_snapshot(uid).is_empty():
		return null
	var result:=RiftCombatPlacement.new() # 本次离树计划。
	result._program=program
	result._uid=uid
	result._cell=cell
	if needs_support(program,uid,cell):
		var lily: CharacterRegistry.PlantType=CharacterRegistry.PlantType.P017LilyPad
		result._support=PlantPlacement.quote(cell,lily,false,false,null,PlantCell.PlacementOrigin.Spawned) if geometry_only else PlantPlacement.prepare(cell,lily,false,false,false,false,null,PlantCell.PlacementOrigin.Spawned)
		if result._support==null:
			return null
	result._core=result._prepare_core(result._support!=null,geometry_only)
	return result if result._core!=null and result._core.footprint.size()==1 else null

## [param program] 本场，[param uid] 基座，[param cell] 地块。原生香蒲不重复承托。
static func needs_support(program: RiftAffixProgram,uid: String,cell: PlantCell) -> bool:
	return program.auto_lily and int(program.base_snapshot(uid).get("species",0))!=44 and cell.get_spawn_terrain_type()==CharacterRegistry.ZombieRowType.Pool and not is_instance_valid(cell.get_support_plant())

## [param preview] 静态预览，[param program] 本场，[param uid] 基座，[param cell] 地块。
static func decorate_preview(preview: Node2D,program: RiftAffixProgram,uid: String,cell: PlantCell) -> void:
	if not needs_support(program,uid,cell):
		return
	var lily: Node2D=AllCards.create_static_preview(ResourceCardReference.create(ResourceCardReference.CardType.Plant,17)) # 纯美术。
	if lily!=null:
		preview.add_child(lily)
		lily.show_behind_parent=true
		lily.position=Vector2(0,8)

## [param anticipated] 仅离树预检模拟即将存在的承托；提交时正常校验。
func _prepare_core(anticipated: bool,geometry_only: bool=false) -> PlantPlacement:
	var snapshot: Dictionary=_program.base_snapshot(_uid)
	var profile: PlantSpawnProfile=PlantSpawnProfile.create(snapshot,RiftPlantSpawnModifier.new(_program,_uid,anticipated))
	var species: CharacterRegistry.PlantType=int(snapshot.plant_type) as CharacterRegistry.PlantType
	return PlantPlacement.quote(_cell,species,false,false,profile,PlantCell.PlacementOrigin.Spawned) if geometry_only else PlantPlacement.prepare(_cell,species,false,false,false,false,profile,PlantCell.PlacementOrigin.Spawned)

## 读取注册场景已有的承托偏移；静态预览无需生成睡莲实例。
func support_offset() -> Vector2:
	if _support==null:
		return Vector2.ZERO
	var scene: PackedScene=Global.character_registry.get_plant_scene(_support.species)
	while scene!=null:
		var state: SceneState=scene.get_state()
		if state.get_node_count()==0:
			break
		for i: int in state.get_node_property_count(0):
			if state.get_node_property_name(0,i)==&"plant_up_position":
				return state.get_node_property_value(0,i) as Vector2
		scene=state.get_node_instance(0)
	return Vector2.ZERO

## 同步提交真实睡莲及核心。失败只撤销本计划创建的承托。
func commit() -> Plant000Base:
	# 静态报价没有实体所有权，禁止越过正式出生入口。
	if _core==null or not is_instance_valid(_core.plant):
		return null
	if _support!=null:
		if _program.trials!=null:
			RiftTrialSpawnAdapter.apply_plant(_program.trials,_support.plant,_support.plant.get_node("HpComponent") as HpComponent)
		committed_support=_support.commit()
		if committed_support==null:
			return null
		committed_support.is_can_death_language=false
		committed_support.death_recording_enabled=false
		_core=_prepare_core(false)
		if _core==null:
			rollback_support()
			return null
	var plant: Plant000Base=_core.commit()
	if plant==null:
		rollback_support()
	return plant

## 整批失败不留下本次睡莲。
func rollback_support() -> void:
	if is_instance_valid(committed_support) and not committed_support.is_death:
		committed_support.character_death_disappear()
	committed_support=null
