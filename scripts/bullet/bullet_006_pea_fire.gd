extends BulletLinear000Base
class_name Bullet006PeaFire

## 原始分件保留独立材质与可寻址精灵，供需要操作分件的技能和变种使用。
@export var native_flight_parts: PackedScene
## 篮中只显示原始火核贴图，允许持弹界面在树外读取而不启动飞行动画。
@export var held_core_texture: Texture2D
## 变种可要求逐分件修改原图着色器。
@export var requires_individual_parts: bool = false
## 原生火豆在已存在的弹身画布上输出原始五裁片。
const NativePose = preload("res://scripts/fx/bullet_effect/fire_pea_flight_pose.gd")
## 原生分件后端的动画时钟，网格后端由单个相位驱动。
var anim_lib: AnimationPlayer
## 同层共享网格保留每弹朝向、速度、透明顺序与强化色。
var _flight_pose: NativePose
## 命中或撞地后结算周围目标的溅射组件。
@onready var spatter_component: SpatterComponent = $SpatterComponent
## 冒险转职火豆禁用原版固定溅射；原版火豆保持默认效果。
var enable_base_splash: bool = true
## 仅火炬换形或洛基实际产生的原生火豆使用火炬专属溅射预算；天然火豆不受削弱。
var torchwood_generated_splash: bool = false
## 当前同步命中的防火资格，独立于弹体永久音效和表现配置。
var _resistant_contact: bool = false
## 原生溅射几何所有火豆共用一份不可变资源，密集射击不反复分配形状。
static var _native_splash_shape: RectangleShape2D

## 原版同行火焰溅射的只读矩形。弹体与引用该范围的状态各自决定中心。
static func native_splash_shape() -> RectangleShape2D:
	if _native_splash_shape == null:
		_native_splash_shape = RectangleShape2D.new()
		_native_splash_shape.size = Vector2(100.0, 40.0)
	return _native_splash_shape

## 入树信号通知观察者之前装配表现；脱树后挂回同一颗弹时保留原相位。
func _enter_tree() -> void:
	if is_instance_valid(_flight_pose) or is_instance_valid(anim_lib):
		return
	var flight_body := get_node(^"Body") as Node2D # 子节点还未入树，先让技能的入树监听看到完整分件。
	if flight_body is NativePose and flight_body.get_child_count() == 1 and _uses_shared_flight_pose(flight_body):
		_flight_pose = flight_body
		_flight_pose.draws_pose = true
		var heated: bool = torchwood_base_boosted or torchwood_infusion != null or torchwood_external_boosted # 已获收益的换形/派生弹直接进入热态共享组。
		var tint: Color = torchwood_infusion.tint() if torchwood_infusion != null else Color.TRANSPARENT
		_flight_pose.configure_initial_surface(tint, heated)
		_torchwood_heat_applied = heated # 整个实际五裁片由原生相位组着色，无需再递归绑定空占位精灵。
	else:
		var parts: Node = native_flight_parts.instantiate() # 特殊效果沿用可单独替换材质的原始精灵。
		flight_body.add_child(parts)
		anim_lib = parts.get_node(^"AnimLib") as AnimationPlayer


## 正式攻击和阶段登记沿用父类入口，原生分件启动既有播放倍率。
func _ready() -> void:
	super()
	if anim_lib != null:
		anim_lib.play(&"ALL_ANIMS")
	if use_native_payload_status:
		# 原版火焰向前延伸100逻辑像素；本工程标准草坪列间距也是80。
		var collider: CollisionShape2D = spatter_component.get_node("Area2DSpatter/CollisionShape2D") as CollisionShape2D
		collider.shape = native_splash_shape()
		collider.position.x = 40.0 if direction.x >= 0.0 else -40.0
		spatter_component.spatter_lane_up_down = 0
		spatter_component.can_attack_zombie_status = can_attack_zombie_status

## 原版车辆、仍持铁门或梯子的僵尸防火；破盾后恢复正常火焰资格。
static func is_fire_resistant(enemy: Character000Base) -> bool:
	if not is_instance_valid(enemy) or not enemy is Zombie000Base:
		return false
	if enemy is Zombie013Zamboni or enemy is Zombie023Catapult:
		return true
	return enemy.zombie_type in [CharacterRegistry.ZombieType.Z007ScreenDoor, CharacterRegistry.ZombieType.Z022Ladder] \
		and enemy.hp_component is HpComponentZombie and enemy.hp_component.curr_hp_armor2 > 0

## 原版防火命中没有引燃特效或引燃音效；贯穿弹随后命中普通僵尸仍播放火焰。
func attack_once(enemy: Character000Base) -> void:
	if not _reserve_native_contact(enemy):
		return
	var previous: bool = _resistant_contact # 命中回调允许同步进入下一次攻击，返回时恢复外层资格。
	_resistant_contact = use_native_payload_status and is_fire_resistant(enemy)
	HitTransaction.resolve_native(self, enemy)
	_resistant_contact = previous

## 防火接触只改变本击音效，原生火焰及其他配置不被改写。
func _native_contact_sfx() -> SoundManagerClass.TypeBulletSFX:
	return SoundManagerClass.TypeBulletSFX.Pea if _resistant_contact else super()

## 防火对象允许原受击音效；普通接触仍沿用出膛配置。
func _native_target_sfx() -> bool:
	return _resistant_contact or super()

## 本击没有引燃时不播放火焰；永久禁用表现的变种依然服从原配置。
func has_bullet_effect() -> bool:
	return not _resistant_contact and super()

## [param enemy] 基类确认的命中目标；为空时仍允许撞地溅射，但不会尝试解冻。[br]
## 解冻先于扣血，防止解冻回调覆盖致死伤害启动的死亡动画速度。
func _attack_enemy(enemy:Character000Base):
	# 命中前冻结防火资格：本次打破铁门也不能顺带引爆火焰。
	var resistant: bool = _resistant_contact # 与本击防火声画及伤害路由共享同一冻结资格。
	if use_native_payload_status and not resistant and _can_attack_character(enemy):
		enemy.cancel_ice()
	super(enemy)
	if enable_base_splash and not resistant:
		var receipt: Variant = _impact_receipt() if hit_scope != null else null # 贯穿弹代伤重复不再次产生溅射。
		if not receipt is Dictionary or not bool(receipt.get("duplicate_hit", false)):
			spatter_component.spatter_all_area_zombie(enemy, lane if use_native_payload_status else -1)


## [param zombie] 直击的僵尸；探险家只有实际受到火焰伤害时才会重燃。
func _attack_zombie(zombie: Zombie000Base) -> void:
	if not use_native_payload_status or not zombie is Zombie027Explorer:
		super(zombie) # 只有探险家需要比较扣血前后；独立模式按回执处理。
		return
	# 减伤或免疫可能使一次火豌豆命中没有造成伤害。
	var hp_before: int = zombie.hp_component.get_all_hp()
	super(zombie)
	if is_instance_valid(zombie) and zombie is Zombie027Explorer \
		and zombie.hp_component.get_all_hp() < hp_before:
		zombie.relight_from_fire()

## [param zombie]、[param mode]、[param armor] 与 [param bonus] 沿用原生直击参数。
## 火豆只为本次实际伤害携带火焰死因；红焰、狱焰继承此入口，代伤保持同一来源。
func _apply_zombie_impact(zombie: Zombie000Base, mode: BulletRegistry.AttackMode,
		armor: float, bonus: Vector2i) -> Zombie000Base:
	if _resistant_contact:
		return super(zombie, mode, armor, bonus)
	if use_native_payload_status and enable_base_splash:
		mode = BulletRegistry.AttackMode.Penetration
	return HitTransaction.apply_zombie_damage(zombie, attack_value, mode,
		trigger_be_attack_sfx, armor, bonus, _impact_receipt(),
		hit_scope if hit_scope != null else CombatHitScope.for_cause(CombatHitScope.DeathCause.FIRE))

## 检查 [param flight_body] 及本局视觉能力，只有可完整表示所有分件操作时才共用网格。
func _uses_shared_flight_pose(flight_body: Node2D) -> bool:
	if not use_native_payload_status or not enable_base_splash or flight_binding != null or requires_individual_parts:
		return false
	var game: MainGameManager = Global.main_game # 断开战场的预览仍使用可编辑分件。
	if not is_instance_valid(game) or not game.is_ancestor_of(self) or game.game_para == null:
		return false
	if game.game_para.battle_policy != null or is_instance_valid(game.battle_phase_policy) or flight_body.material != null or flight_body.use_parent_material:
		return false
	var loadout: CharacterSkillLoadout = AdventureSession.character_skill_loadout_for(game.game_para) # 该角色可在飞行途中替换任意分件纹理。
	return loadout == null or loadout.character_id() != &"lilizi"

## 保留弹身叠色，并将火舌局部的同一色阶交给网格材质。
func show_torchwood_infusion() -> void:
	super()
	if is_instance_valid(_flight_pose):
		_flight_pose.set_flame_tint(torchwood_infusion.tint())
