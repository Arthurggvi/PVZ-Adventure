## 火箭僵尸独立使用悬停动作、头盔抽选和死亡轨迹，索敌沿用陆地行。
extends Zombie000Base
class_name Zombie042RocketZombie

## 出生时可装备的三种互斥形态，取值连续以便等概率抽选。
enum SpawnArmor {
	Bare, ## 裸头，没有额外防具血池。
	Cone, ## 塑料路障，使用一类防具血池。
	Bucket, ## 铁桶，使用一类防具血池并允许磁力菇吸取。
}

## 克隆在原生生成参数中传递的头盔种类键。
const SPAWN_ARMOR_OVERRIDE: StringName = &"rocket_zombie_spawn_armor"
## 此角色推进时的基准速度，沿用实机预览的一格每秒。
const FLIGHT_CELLS_PER_SECOND: float = 1.0
## 路障的一阶防具生命，与原生路障僵尸一致。
const CONE_ARMOR_HP: int = 370
## 铁桶的一阶防具生命，等阶绑定会在角色入树前缩放该上限。
const BUCKET_ARMOR_HP: int = 1100

## 满血路障，实例场景加载时与逐帧角色一起取得。
@export var cone_armor_texture: Texture2D
## 满血铁桶，实例场景加载时与逐帧角色一起取得。
@export var bucket_armor_texture: Texture2D
## 路障在两档损伤及破甲时的原生外观变化。
@export var cone_armor_changes: Array[ResourceBodyChange]
## 铁桶在两档损伤及破甲时的原生外观变化。
@export var bucket_armor_changes: Array[ResourceBodyChange]

## 初始头盔种类，破甲后仍由战斗克隆用于还原原形态。
var spawn_armor: SpawnArmor = SpawnArmor.Bare

## 按战斗状态切换逐帧动作，并检查咬合反馈和死亡交接。
@onready var _presentation: RocketZombiePresentation = %AnimComponent
## 第一次死亡入口即锁定，保护原生掉血、等阶和战场移除流程。
var _death_processed: bool = false


## 读取 [param zombie_init_para] 中的出生参数；实战新生实例等概率选一件防具。
## 在等阶绑定及生命组件就绪前装备；战斗克隆使用快照指定的原形态。
func init_zombie(zombie_init_para: Dictionary) -> void:
	super(zombie_init_para)
	if character_init_type != E_CharacterInitType.IsNorm:
		return

	var armor: SpawnArmor # 正常新生实例的随机结果，或复制实例的原始头盔。
	if zombie_init_para.has(SPAWN_ARMOR_OVERRIDE):
		armor = int(zombie_init_para[SPAWN_ARMOR_OVERRIDE]) as SpawnArmor
	else:
		armor = randi_range(SpawnArmor.Bare, SpawnArmor.Bucket) as SpawnArmor
	_equip_spawn_armor(armor)


## 装备 [param armor] 指定的一类防具，沿用原生受击、破甲及铁器判定。
func _equip_spawn_armor(armor: SpawnArmor) -> void:
	spawn_armor = armor
	if armor == SpawnArmor.Bare:
		return

	var metal: bool = armor == SpawnArmor.Bucket # 铁桶使用铁器音效和磁力菇入口。
	var health: HpComponentZombie = $HpComponent # 入树前只设置基础上限，当前血量由组件初始化。
	health.max_hp_armor1 = BUCKET_ARMOR_HP if metal else CONE_ARMOR_HP
	health.sfx_be_attack_armor1 = SoundManagerClass.TypeBeAttackSFX.Shield if metal else SoundManagerClass.TypeBeAttackSFX.Plastic
	var stages: HpStageChangeComponent = $HpStageChangeComponent # 额外防具按缩放后的满血生成破损阈值。
	stages.body_change_armor1 = bucket_armor_changes if metal else cone_armor_changes

	var helmet: Sprite2D = $Body/HeadAnchor/HeadArmor # 与身体一起翻转和染色的头部贴图。
	helmet.texture = bucket_armor_texture if metal else cone_armor_texture
	helmet.position = Vector2(3, -25) if metal else Vector2(4, -30)
	helmet.show()

	var anchor: Marker2D = $Body/HeadAnchor # 将头饰的局部位置换算到身体的掉落物容器。
	var debris: Sprite2D = $Body/NodeDrop/HeadArmorDrop/Sprite # 破损换图与头饰同步的脱落部件。
	debris.texture = helmet.texture
	debris.transform = helmet.transform
	debris.position += anchor.position

	if metal:
		iron_type = IronType.IronArmor1
		iron_node.transform = helmet.transform


## 逐帧素材以标记节点提供头部坐标，供原有状态特效定位。
func _ready() -> void:
	head1_path_candidate.assign([NodePath("Body/HeadAnchor")])
	super()


## 用出生行有效地块换算基准移速；空行使用场景的标准格宽。
func ready_norm() -> void:
	super()
	var board: BoardRuntime = Global.main_game.board # 当前战场可能使用与标准草地不同的格宽。
	if board == null:
		return
	var width: float = board.cell_width_at(global_position, lane) # 出生点附近一格的宽度，单位为项目像素。
	if width > 0.0:
		move_component.ori_speed = width * FLIGHT_CELLS_PER_SECOND
		move_component.owner_update_speed(speed_factor_product())


## 死亡交接开始后不再接收新的战斗控制来源。
func can_receive_control_effects() -> bool:
	return not _death_processed and super()


## 灰烬伤害也使用物种自身的坠落帧。
func _preserves_blast_death_animation() -> bool:
	return true


## 先快照受击时的姿态，再由基类结算死亡；直接清场时不生成坠落外观。
func character_death() -> void:
	if _death_processed:
		return
	_death_processed = true
	_presentation.stop_anim()
	if not is_death and hp_component.death_effects_allowed():
		_presentation.handoff_death()
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	super()
	queue_free()
