## 原生弹体共用的攻击类型、飞行属性、伤害来源与命中回执。
extends Node2D
class_name Bullet000Base

## 子弹影子
@onready var bullet_shadow: Sprite2D = $BulletShadow
## 子弹本体节点
@onready var body: Node2D = $Body
## 子弹类型
@export var bullet_type:BulletRegistry.BulletType
## 子弹阵营
@export var bullet_camp:CharacterRegistry.CharacterType = CharacterRegistry.CharacterType.Plant

## 物理语义独立于弹种和节点继承。
@export var attack_kind: AttackInteraction.Kind = AttackInteraction.Kind.PROJECTILE
## 原生弹道是否平射。改装弹道在发射时按实际运动覆盖，不能用某一帧的水平速度判断。
@export var linear_flight: bool = true

## 基础点火、转职及溅射的火炬数值共用同一目录。
const TorchRules = preload("res://scripts/adventure/research/research_torchwood_promotion_books.gd")
## 普通点火与转职印记随离手的合格实体持有；投掷载荷不新增过火资格。
var torchwood_infusion: RefCounted
var torchwood_base_boosted: bool = false
## 乱流的独立收益只共享表现，不污染冒险基础点火资格。
var torchwood_external_boosted: bool = false
const HeatSurface = preload("res://scripts/fx/bullet_effect/torchwood_heat_surface.gd")
## 每个实体只在首次实际获得收益时装配一次；延迟至完整 ready 后，避免覆盖子类原生材质。
var _torchwood_heat_pending: bool = false
var _torchwood_heat_applied: bool = false

## 由真实强化提交、派生弹入树或原生换形调用；未过火弹没有额外渲染更新。
func request_torchwood_heat() -> void:
	if not (torchwood_base_boosted or torchwood_infusion != null or torchwood_external_boosted):
		return
	if _torchwood_heat_pending or _torchwood_heat_applied or not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_torchwood_heat_pending = true
	_commit_torchwood_heat.call_deferred()

## 已换下的旧弹无需装配；新实体在自己的 ready 中继承标记。
func _commit_torchwood_heat() -> void:
	_torchwood_heat_pending = false
	if is_queued_for_deletion() or not is_inside_tree() or _torchwood_heat_applied:
		return
	_torchwood_heat_applied = true
	if material is ShaderMaterial:
		HeatSurface.apply_item(self) # 动能等直接在弹体根画布绘制。
	HeatSurface.apply_tree(body)
## 累计离手倍率，不含发射植物的原始星级。
var payload_damage_multiplier: float = 1.0

## 最近一次真实命中的主伤害，含来源与成长修正，不含独立附伤，避免比例效果再次放大附伤。
var last_impact_damage: int = 0
## 本次攻击的来源快照，可在弹体变换后继续使用；空值保持原生伤害。
var attack_context: PlantAttackContext
## 已离手的类型化来源，直接持有冻结记录，不依赖母株或逐弹闭包。
var attack_source: RepeaterShotContext
## 可选的冻结战场门禁；即使没有共享伤害词条也能阻止跨轮、跨阶段旧弹继续攻击。
var attack_validity: Callable
## 当前命中实际杀死的角色；保护者代伤时可以与直接命中目标不同。
var last_impact_casualty: Character000Base
## One post-impact hook for projectile perks, after normal hit/umbrella routing.
signal impact_resolved(target: Character000Base, impact_position: Vector2)
## 可选的真实命中回执；有订阅者或去重群组时才分配，接触目标与真实承伤者可不同。
signal combat_hit_resolved(receipt: Dictionary, impact_position: Vector2, contact_id: int)
## 可选单弹实际承伤去重及死因归因；未配置保持原版行为。
var hit_scope: CombatHitScope
## 真实反弹后的弹体状态；同一弹体不再重复消费反弹。
var umbrella_reflected: bool = false
## 弹体真正结束时的原因，穿透途中与跨阶段回收不发出退场表现。
enum ExitCause { IMPACT, TERRAIN, RANGE }
## 原生真实弹道结束事件；普通清场 queue_free 不触发。仅附魔等订阅者消费。
signal projectile_exited(cause: ExitCause, point: Vector2)
## 换形后仍向当前真实弹体结算转职命中，不绑定即将释放的旧弹。
var payload_impact_effect: Callable
## 引爆贡献账本仅在首次有效引爆命中时分配；换形迁移、独立派生弹重新建账。
const TorchCharge = preload("res://scripts/adventure/research/torchwood_charge_ledger.gd")
## 单次碰撞各承伤者的引爆权重与已结算的伤害类型。
var _torchwood_contacts: Dictionary[int, TorchCharge.Contact] = {}
## 本弹已兑现的引爆贡献，允许同一逻辑弹体换形时传递。
var torchwood_charge_ledger: RefCounted

## [param receipt] 为真实扣血回执；[param splash] 标记范围伤害。同一次结算取最高权重。
func note_torchwood_receipt(receipt: Variant, splash: bool = false) -> void:
	if torchwood_infusion != null:
		TorchCharge.collect(receipt, _torchwood_contacts, TorchCharge.weight(splash, umbrella_reflected))

## 获取同一逻辑弹的引爆账本；延迟范围攻击持有该对象，不依赖实体继续存活。
func ensure_torchwood_charge_ledger() -> RefCounted:
	if torchwood_infusion == null or not torchwood_infusion.rules.has("torchwood_detonation"):
		return null
	if torchwood_charge_ledger == null:
		torchwood_charge_ledger = TorchCharge.new()
	return torchwood_charge_ledger

## 在一次碰撞完成后兑现状态；真正跨帧的范围效果也使用同一账本。
func flush_torchwood_receipts() -> void:
	if torchwood_infusion == null or _torchwood_contacts.is_empty():
		return
	var contacts := _torchwood_contacts # 先交换集合，避免同步状态回调重入。
	_torchwood_contacts = {}
	TorchCharge.settle(torchwood_infusion, ensure_torchwood_charge_ledger(), contacts)

## 直接攻击结算后携带目标、是否首次命中、伤害前有无二类防具；不依赖母株存活。
var _impact_effect: Callable

## 可选弹药防具专用倍率；仅原生防具分流消费，不放大本体伤害。
var armor_damage_multiplier: float = 1.0
## 当前实际攻击行，独立炮弹与普通弹共用。
var lane: int = -1

## 离手时独立冻结的换形倍率。已直接初始化绝对攻值的派生弹也必须声明真实发射倍率。
var morph_source_multiplier: float = 1.0

## 新弹使用自身原生基础攻值；只迁移明确的发射和离手倍率，不从整数伤害倒推。
func morph_damage_multiplier() -> float:
	return morph_source_multiplier * payload_damage_multiplier

## 普通实体覆写复杂的原生攻击许可；独立炮弹使用同一冻结来源与过火快照。
func is_attack_active() -> bool:
	return (attack_context == null or attack_context.is_active()) \
		and (attack_source == null or attack_source.is_active()) \
		and (not attack_validity.is_valid() or bool(attack_validity.call())) \
		and (torchwood_infusion == null or torchwood_infusion.shot.is_active())

## [param boosted] 是否已兑现基础点火；[param infusion] 为冻结转职印记。
static func combined_torchwood_factor(boosted: bool, infusion: RefCounted) -> float:
	return 1.0 + (TorchRules.BASE_DAMAGE_BONUS if boosted else 0.0) + (infusion.factor - 1.0 if infusion != null else 0.0)

func torchwood_factor() -> float:
	return combined_torchwood_factor(torchwood_base_boosted, torchwood_infusion)

## [param factor] 为本次增量倍率；子类同步自己的主伤入口，其他载荷读取累计倍率。
func scale_projectile_damage(factor: float) -> void:
	payload_damage_multiplier *= factor
	var bomb: BombComponentBase = get_node_or_null(^"BombComponent") as BombComponentBase # 弹体实际爆炸载荷与主攻值同步。
	if bomb != null:
		bomb.projectile_damage_multiplier *= factor

## [param raw] 尚未应用离手修正的载荷伤害。
func scale_payload_damage(raw: int) -> int:
	return maxi(0, roundi(raw * payload_damage_multiplier))

## 同一个逻辑投射物基础点火只消费一次。
func apply_torchwood_base() -> void:
	if torchwood_base_boosted or not can_receive_native_torchwood():
		return
	var previous: float = torchwood_factor()
	torchwood_base_boosted = true
	scale_projectile_damage(torchwood_factor() / previous)
	if is_instance_valid(body) and torchwood_infusion == null:
		body.modulate *= Color(1.2, 0.85, 0.58)
	request_torchwood_heat()

## 已获取转职快照时沿用原有实体素材。
func show_torchwood_infusion() -> void:
	if is_instance_valid(body) and torchwood_infusion != null:
		body.modulate *= Color.WHITE.lerp(torchwood_infusion.tint(), 0.35) * Color(1.12, 1.12, 1.12, 1.0)
	request_torchwood_heat()

## 当前弹道能否新获原生火炬强化；独立模式的附魔不调用此原生资格。
func can_receive_native_torchwood() -> bool:
	return is_physical_projectile()

func is_physical_projectile() -> bool:
	return attack_kind == AttackInteraction.Kind.PROJECTILE

func penetrates_targets() -> bool:
	return false

## 返回索敌和飞行共用的阻挡条件，换形后按新弹体的运动判定。
func obstacle_mask() -> int:
	return AttackInteraction.blocking_mask(attack_kind, penetrates_targets(), linear_flight)
