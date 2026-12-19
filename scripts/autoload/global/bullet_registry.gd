extends Node
class_name BulletRegistry


enum BulletType{
	Null = 0,

	Bullet001Pea = 1,			## 豌豆
	Bullet002PeaSnow,		## 寒冰豌豆
	Bullet003Puff,			## 小喷孢子
	Bullet004Fume,			## 大喷孢子
	Bullet005PuffLongTime,	## 胆小菇孢子（和小喷孢子一样，不过修改存在持续距离）
	Bullet006PeaFire,		## 火焰豌豆
	Bullet007Cactus,		## 仙人掌尖刺
	Bullet008Star,			## 星星子弹

	Bullet009Cabbage,		## 卷心菜
	Bullet010Corn,			## 玉米
	Bullet011Butter,		## 黄油
	Bullet012Melon,			## 西瓜

	Bullet013Basketball,	## 篮球

	Bullet014CattailBullet,	## 香蒲子弹
	Bullet015WinterMelon,	## 冰瓜子弹

	Bullet016CobCannon,		## 玉米加农炮子弹


	## 回旋镖射手的往返花瓣。
	Bullet017Boomerang = 17,
	## 魔术菇的单体直线扑克。
	Bullet018MagicCard = 18,
	## 机枪石榴独立散射种子。
	Bullet019PamegranateSeed = 19,
	## 辣椒投手的火焰抛射弹。
	Bullet020Pepper = 20,
	## 火鸡投手的原生抛射载荷。
	Bullet021Turkey = 21,
	## 树脂投手零伤害的落地松果。
	Bullet022Sap = 22,
	## 苹果迫击炮普通苹果核炮弹。
	Bullet023AppleCore = 23,
	## 尖刺秋葵的终结贯穿刺弹。
	Bullet024PokraSpike = 24,

	Bullet1001Bowling = 1001,		## 保龄球

}


## 伤害种类
## 普通，穿透，真实
enum AttackMode {
	Norm, 			## 正常 按顺序对二类防具、一类防具、本体造成伤害
	Penetration, 	## 穿透 对二类防具造成伤害同时对一类防具造成伤害
	Real,			## 真实 不对二类防具造成伤害，直接对一类防具造成伤害
	BowlingFront,		## 保龄球正面
	BowlingSide,		## 保龄球侧面
	Hammer,			## 锤子

	}

## Stable scene identities only: do not load bullet dependencies during bootstrap.
const BULLET_PATHS: Dictionary[BulletType, String] = {
	BulletType.Bullet001Pea : "res://scenes/bullet/bullet_001_pea.tscn",
	BulletType.Bullet002PeaSnow : "res://scenes/bullet/bullet_002_pea_snow.tscn",
	BulletType.Bullet003Puff : "res://scenes/bullet/bullet_003_puff.tscn",
	BulletType.Bullet004Fume : "res://scenes/bullet/bullet_004_fume.tscn",
	BulletType.Bullet005PuffLongTime : "res://scenes/bullet/bullet_005_puff_long_time.tscn",
	BulletType.Bullet006PeaFire : "res://scenes/bullet/bullet_006_pea_fire.tscn",
	BulletType.Bullet007Cactus : "res://scenes/bullet/bullet_007_cactus.tscn",
	BulletType.Bullet008Star : "res://scenes/bullet/bullet_008_star.tscn",

	BulletType.Bullet009Cabbage :"res://scenes/bullet/bullet_009_cabbage.tscn",
	BulletType.Bullet010Corn :"res://scenes/bullet/bullet_010_corn.tscn",
	BulletType.Bullet011Butter :"res://scenes/bullet/bullet_011_butter.tscn",
	BulletType.Bullet012Melon :"res://scenes/bullet/bullet_012_melon.tscn",

	BulletType.Bullet013Basketball :"res://scenes/bullet/bullet_013_basketball.tscn",

	BulletType.Bullet014CattailBullet :"res://scenes/bullet/bullet_014_cattail_bullet.tscn",
	BulletType.Bullet015WinterMelon :"res://scenes/bullet/bullet_015_winter_melon.tscn",

	BulletType.Bullet016CobCannon :"res://scenes/bullet/bullet_016_cob_cannon.tscn",
	BulletType.Bullet017Boomerang : "res://scenes/bullet/bullet_017_boomerang.tscn",
	BulletType.Bullet018MagicCard : "res://scenes/bullet/magicshroom_card_round.tscn",
	BulletType.Bullet019PamegranateSeed : "res://scenes/bullet/pamegranate_seed_round.tscn",
	BulletType.Bullet020Pepper : "res://scenes/bullet/pepperpult_round.tscn",
	BulletType.Bullet021Turkey : "res://scenes/bullet/turkeypult_round.tscn",
	BulletType.Bullet022Sap : "res://scenes/bullet/sapfling_round.tscn",
	BulletType.Bullet023AppleCore : "res://scenes/bullet/applemortar_round.tscn",
	BulletType.Bullet024PokraSpike : "res://scenes/bullet/pokra_spike_round.tscn",
}

## Keep projectile scenes alive only for their owning battle.
const BattleScope = preload("res://scripts/autoload/global/battle_resource_scope.gd")
var _battle_scope := BattleScope.new()

## 原生弹体碰撞几何：仅缓存不可变数值，不持有场景或节点。
var _linear_contact_radii: Dictionary[BulletType, float] = {}
var _obstacle_masks: Dictionary[BulletType, int] = {}
## 原生基础伤害只从正式资源解析一次；转职无需为每株实例化一颗样本弹。
var _base_attack_values: Dictionary[BulletType, int] = {}

## 返回 [param bullet_type] 原生投射物的基础伤害，缺失资源返回 -1。
func base_attack_value_for_type(bullet_type: BulletType) -> int:
	if _base_attack_values.has(bullet_type):
		return _base_attack_values[bullet_type]
	var scene: PackedScene = get_bullet_scenes(bullet_type) # 与正式发射共享资源注册。
	if scene == null:
		return -1
	var sample: Node = scene.instantiate() # 只读离树导出值，不启动战斗逻辑。
	var value: int = (sample as Bullet000NormBase).attack_value if sample is Bullet000NormBase else -1
	sample.free()
	if value >= 0:
		_base_attack_values[bullet_type] = value
	return value

## 索敌读取原生资源的物理语义，只缓存不可变数值。
func obstacle_mask_for_type(bullet_type: BulletType) -> int:
	if _obstacle_masks.has(bullet_type):
		return _obstacle_masks[bullet_type]
	var scene: PackedScene = get_bullet_scenes(bullet_type)
	if scene == null:
		return AttackInteraction.ALL
	var sample: Bullet000Base = scene.instantiate() as Bullet000Base
	if sample == null:
		return AttackInteraction.ALL
	var mask: int = sample.obstacle_mask()
	sample.free()
	_obstacle_masks[bullet_type] = mask
	return mask

## 实际圆形受击半径；每种弹只解析一次。
func linear_contact_radius(bullet_type: BulletType) -> float:
	if _linear_contact_radii.has(bullet_type):
		return _linear_contact_radii[bullet_type]
	var scene: PackedScene = get_bullet_scenes(bullet_type)
	if scene == null:
		return 0.0
	var sample: Node = scene.instantiate()
	var collider := sample.get_node_or_null(^"Area2DAttack/CollisionShape2D") as CollisionShape2D
	var radius := 0.0
	if is_instance_valid(collider) and collider.shape is CircleShape2D:
		radius = (collider.shape as CircleShape2D).radius
	sample.free()
	_linear_contact_radii[bullet_type] = radius
	return radius

## The original lookup contract and species IDs are unchanged.
func get_bullet_scenes(bullet_type: BulletType) -> PackedScene:
	var path: String = BULLET_PATHS.get(bullet_type, "")
	if path.is_empty():
		return null
	var game_global: Node = get_node_or_null("/root/Global")
	var owner: Node = game_global.get("main_game") if game_global != null else null
	return _battle_scope.resolve(owner, path) as PackedScene

## Adopt the completed transition batch without reloading at the first shot.
func retain_prepared_battle(owner: Node, resources: Array) -> void:
	var allowed: Array = BULLET_PATHS.values()
	for resource: Resource in resources:
		if resource is PackedScene and allowed.has(resource.resource_path):
			_battle_scope.retain(owner, resource)

## [param owner] 是已完成备战的真实战斗，[param retained] 为本局保守依赖闭包。
## 仅撤销注册表租约；仍被实例或演出使用的资源由其真实所有者继续持有。
func release_unused_battle_paths(owner: Node, retained: PackedStringArray) -> void:
	var unused := PackedStringArray() # 不在闭包的原生场景身份。
	for path: String in BULLET_PATHS.values():
		if not retained.has(path):
			unused.append(path)
	_battle_scope.release_paths(owner, unused)

## 全量预热回退合同；开放生成或未核准配置继续使用。
static func battle_paths() -> PackedStringArray:
	return PackedStringArray(BULLET_PATHS.values())
