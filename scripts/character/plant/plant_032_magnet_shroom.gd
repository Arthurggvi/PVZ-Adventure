extends Plant000Base
class_name Plant032MagnetShroom

## 转职颜色由磁铁原生动画分件承接。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_magnet_shroom_promotion_art.gd")

@onready var magnet_component: MagnetComponent = $MagnetComponent

@export_group("动画状态")
@export var is_attack:=false

## 出生配方决定基座身份。
var _attachment:bool=false
## 宿主身份只在真实共占时绑定，普通磁力菇的属性与表现完全保留。
var _host:WeakRef
var _base_active:bool=false


## 入场时读取冻结卡片的转数，使待机、吸取和冷却沿用同一份磁铁配色。
func _ready() -> void:
	if plant_spawn_profile != null:
		PromotionArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()

func configure_promotion(event:Dictionary)->void:
	if event.kind=="magnet_eternity":
		is_sleep_in_day=false
	if event.kind=="magnet_attachment":
		_attachment=true
	($MagnetComponent as MagnetComponent).configure_promotion(event)

func is_floor_companion()->bool:
	return _base_active

func attached_host()->Plant000Base:
	return _host.get_ref() as Plant000Base if _host!=null else null

## 冻结真实宿主；若准备后宿主被换掉，不把这次付费误用于新植物。
func prepare_placement_action(_origin:PlantCell.PlacementOrigin=PlantCell.PlacementOrigin.Player)->bool:
	if not _attachment:
		return true
	if _origin==PlantCell.PlacementOrigin.Revival:
		return true
	var candidate:Plant000Base=preload("res://scripts/adventure/research/magnet_attachment_condition.gd").host_at(plant_cell)
	if _host!=null and _host.get_ref()!=candidate:
		return false
	if candidate!=null:
		_host=weakref(candidate)
	return true

## 放置事务确认伴生身份后、入树前绑定宿主，恢复也使用同一个入口。
func bind_companion_placement(host:Plant000Base)->void:
	if _attachment and is_instance_valid(host):
		_host=weakref(host)
		_base_active=true
		battle_hidden_from_zombies=true
		battle_negative_effect_immune=true
		death_recording_enabled=false

func ready_norm()->void:
	super()
	if not _base_active:
		return
	var host:Plant000Base=attached_host()
	if not is_instance_valid(host):
		_retire_base.call_deferred()
		return
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	body.show_damage_immunity_tint = false # 低矮基座已标识附着形态，直接显示漆面与磁极。
	hp_component.damage_immune=true
	hp_component.get_node("HpControl").hide()
	magnet_component.cycle.install_base(self,magnet_component)
	host.signal_character_death.connect(_retire_base,CONNECT_ONE_SHOT)
	host.tree_exited.connect(_check_host_departure,CONNECT_DEFERRED)

## 换格产生的短暂离树不是死亡；真正离场才关闭本基座。
func _check_host_departure()->void:
	var host:Plant000Base=attached_host()
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_death or host.is_queued_for_deletion():
		_retire_base()

## 不触发独立尸体、亡语、护甲或献祭；基座随宿主同步消失。
func _retire_base()->void:
	if is_death or is_queued_for_deletion():
		return
	is_can_death_language=false
	death_recording_enabled=false
	magnet_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	magnet_component.attack_cd_timer.stop()
	# 强制依附退出不是战斗伤害，不允许其他无敌/护甲/献祭令基座幸存。
	is_death_free=true
	character_death()

## 范围伤害/脚本必杀不能单独把基座当成第二株战斗植物。
func be_hit_instantly(scope:CombatHitScope,suppress_language:bool=false)->void:
	if not _base_active:
		super(scope,suppress_language)

## 清场与回溯移除必须同步释放占位，不经过独立血池或附加无敌。
func character_death_disappear()->void:
	if _base_active:
		_retire_base()
	else:
		super.character_death_disappear()

## 原生大保龄球等强制攻击入口也不额外消耗基座。
func be_attack_to_death(trigger_be_attack_SFX:=true):
	if not _base_active:
		super(trigger_be_attack_SFX)

## 初始化正常出战角色信号连接
func ready_norm_signal_connect():
	super()
	magnet_component.install_phase_action(self)
	magnet_component.signal_attack_start.connect(func():is_attack=true)
	magnet_component.signal_attack_cd_end.connect(func():is_attack=false)

	signal_update_speed.connect(magnet_component.owner_update_speed)

