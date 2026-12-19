## 乱流统一出生适配。原生生命、伤害阶段、攻击动画；所有临时单位和复生均由相同配方驱动。
extends PlantSpawnModifier
class_name RiftPlantSpawnModifier

## 同场配方权威及独立战斗身份。
var _program: RiftAffixProgram
var _uid: String
## 当前准备事务的生命基值与独立取弹器；提交后交给实体状态。
var _nominal: int=1
var _selector: RiftAmmoSelector
## 仅预检使用的承托地形投影。
var _anticipated_support: bool=false

## [param program] 本场门面，[param uid] 永久或临时战斗身份。
func _init(program: RiftAffixProgram,uid: String,anticipated_support: bool=false) -> void:
	_anticipated_support=anticipated_support
	_program=program
	_uid=uid

## [param plant] 离树实体，[param snapshot] 原生配方物种契约；有效词条由本场唯一配方读取。
func apply(plant: Plant000Base,snapshot: Dictionary) -> bool:
	var health: HpComponent=plant.get_node_or_null("HpComponent") as HpComponent
	var data: Dictionary=_program.base_snapshot(_uid) # 复生读取最新战中继承，而不是死亡前旧书目。
	if health==null or data.is_empty() or int(data.species)!=int(snapshot.plant_type):
		return false
	if not RiftBaseAdapter.configure(plant,data,_program,_uid):
		return false
	var nominal: int=RiftPlantProjection.nominal_health(health.max_hp,data)
	var previous: RiftClassicActor=_program.classic.actors.get(_uid)
	var legacy: int=previous.legacy_health if previous!=null else 0
	plant.set_battle_card_damage_multiplier(RiftPlantProjection.damage(data))
	RiftPlantProjection.project_health(plant,health,RiftPlantProjection.maximum(nominal,data.affixes,legacy),true)
	if _program.trials!=null:
		RiftTrialSpawnAdapter.apply_plant(_program.trials,plant,health)
	if health is HpComponentPlant:
		health.combat_fragile=RiftAffixCatalog.sum_effect(data.affixes,"glass")>0.0
	_nominal=nominal
	_selector=null
	if int(data.slots)==0:
		return true
	var attack: AttackComponentBulletBase=plant.get_node_or_null("AttackComponent") as AttackComponentBulletBase
	if not RiftVolley.is_compatible(attack,data):
		return false
	if data.has("range_bonus_cells") and not _extend_detection(attack,plant.plant_cell,float(data.range_bonus_cells)):
		return false
	attack.attack_cd=float(data.get("attack_interval",attack.attack_cd))
	var scheduler:=RiftFireScheduler.new(attack.attack_cd,attack,RiftAffixCatalog.Magazine.fixed_interval(RiftAffixCatalog.effect_map(data.affixes)))
	var selector:=RiftAmmoSelector.new(str(data.fire_strategy),hash([_program.build.combat_seed,_uid,"ammo"]),RiftAffixCatalog.sum_effect(data.affixes,"ping_pong")>0.0)
	_selector=selector
	attack.cadence=scheduler
	attack.shoot_override=_program.fire.release.bind(attack,_uid,scheduler,selector,_program.receive_hit)
	if data.get("trajectory")=="lob":
		return RiftLobPresentation.install(attack as AttackComponentBulletPultBase,_program.loadouts,_uid,selector)
	return true

## 按 [param cell] 的实际列距扩展 [param attack] 的前向检测 [param bonus_cells] 格。
## 在入树前复制原生前向矩形，保持近端和检测高度。缺少所需的原生几何时拒绝配方。
func _extend_detection(attack: AttackComponentBulletBase,cell: PlantCell,bonus_cells: float) -> bool:
	var detector: Node = attack.get_node(attack.detection_path) # 已由发射兼容性检查确认存在。
	var collision := detector.get_node_or_null(^"Area2D/CollisionShape2D") as CollisionShape2D # 原生前向索敌区域。
	if collision == null or not collision.shape is RectangleShape2D or cell == null or cell.board == null:
		return false
	var world_per_unit: float = (cell.get_global_transform() * collision.get_global_transform()).x.length() # 将棋盘世界格距换成矩形局部长度。
	var extra: float = cell.board.local_pitch(cell).x * bonus_cells / world_per_unit if world_per_unit > 0.0 else 0.0 # 只向前增加的长度。
	if not is_finite(extra) or extra <= 0.0:
		return false
	var shape := collision.shape.duplicate() as RectangleShape2D # 只修改本次生成的植株。
	shape.size.x += extra
	collision.shape = shape
	collision.position += collision.transform.x * (extra * 0.5)
	return true

## [param plant] 已完成占格和状态恢复的真实实体；[param _snapshot] 原生配方。
func placement_committed(plant: Plant000Base,_snapshot: Dictionary) -> void:
	_program.register(plant,_uid,_nominal,_selector)

## [param snapshot] 冻结物种；[param condition] 原生种植条件。
func placement_condition(snapshot: Dictionary,condition: ResourcePlantCondition) -> ResourcePlantCondition:
	var result: ResourcePlantCondition=RiftBaseAdapter.placement(snapshot,condition)
	if result!=null and _anticipated_support and not result.is_special_plants and (result.plant_condition&16)!=0:
		result.plant_condition|=8
	return result
