## 魔术菇原生直线弹的花色载荷、单次折返及有限轨道；全部伤害仍走原生碰撞事务。
extends BulletLinear000Base

const Rules = preload("res://scripts/adventure/research/magicshroom_rules.gd")
const Face = preload("res://scripts/fx/magicshroom_card_face.gd")
const Negative = preload("res://scripts/adventure/adventure_plant_negative_effects.gd")
const Factory = preload("res://scripts/adventure/research/magicshroom_card_factory.gd")
## 真受击框接触点用于表现；不读取目标之后改变的死亡姿态。
const ImpactAnchor = preload("res://scripts/battle/imported_impact_anchor.gd")
## 分裂牌在0.65秒扩散至一格，随后以固定低速转动，3秒结束。
const ORBIT_EXPAND: float = 0.65
const ORBIT_SECONDS: float = 3.0
const ORBIT_ANGULAR_SPEED: float = 1.35
## 折返射程仍受独立寿命约束，镜头不断移动也不会保留旧弹。
const MAX_FLIGHT_SECONDS: float = 12.0

## 出手前冻结的牌面；无载荷表示原版扑克。
var _card: Rules.SuitPayload
## 单枚弹体的寿命及真实折返凭据。
var _age: float = 0.0
var _returned: bool = false
## 单次飞行程的分裂额度；只有真实有效命中消费，折返开始新程。
var _split_spent: bool = false
## 派生圆心独立于只读牌面，供动态甲板位移更新。
var _orbit_center: Vector2
## 进入本击伤害前冻结的接触世界坐标。
var _visual_contact: Vector2 = Vector2.INF

## [param card] 必须在 init_bullet 和入树之前安装。
func configure_magic_card(card: Rules.SuitPayload) -> void:
	_card = card
	if card == null:
		return
	max_attack_num = card.hit_limit()
	unique_target_hits = true
	if card.suit == Rules.Suit.SPADE and not card.child:
		range_viewport_inset = 10.0
		max_distance = 100000.0
	if card.suit == Rules.Suit.KNIFE:
		speed = 650.0
	_orbit_center = card.orbit_center

func init_bullet(params: Dictionary) -> void:
	super(params)
	if _card == null or _card.suit == Rules.Suit.PLAIN:
		return
	hit_scope = CombatHitScope.new()
	hit_scope.attacker_id = attack_source.source_id if attack_source != null else 0
	if _card.child:
		exclude_contact(_card.excluded_contact)
		hit_scope.exclude_identity(_card.excluded_recipient)

func _ready() -> void:
	super()
	var face := Face.new()
	face.configure(_card.suit if _card != null else Rules.Suit.PLAIN,_card != null and _card.child)
	body.add_child(face)
	if _card != null and _card.child:
		face.scale *= 0.8

## 真实牌面与派生标记供命中特效读取，不为视觉另抽随机数。
func magic_visual_style() -> Vector2i:
	return Vector2i(_card.suit,int(_card.child)) if _card != null else Vector2i.ZERO

## 命中发生前冻结的受击位置；撞地和无目标路径保留原生接触点。
func magic_visual_contact() -> Vector2:
	return _visual_contact if _visual_contact.is_finite() else global_position

## [param damage] 为本击原生倍率结算前的基础值。红心只提高主伤，不重复应用星级。
func _modify_impact_damage(damage: int, _enemy: Character000Base) -> int:
	return roundi(float(damage) * (1.0 + _card.strength(Rules.Suit.HEART))) if _card != null else damage

## [param enemy] 的真实回执确认实际承伤者，代伤、免疫和零伤害不会错误施加状态。
## 同弹同步重入时冻结外层纯视觉接触坐标，保持原生回执生命周期。
func _suspend_native_hit() -> Dictionary:
	var outer: Dictionary = super()
	outer["magic_visual_contact"] = _visual_contact
	return outer

func _restore_native_hit(outer: Dictionary) -> void:
	super(outer)
	_visual_contact = outer["magic_visual_contact"]

func _attack_enemy(enemy: Character000Base) -> void:
	_visual_contact = ImpactAnchor.contact(enemy,global_position)
	super(enemy)
	if _card == null or _card.suit == Rules.Suit.PLAIN or attack_source == null:
		return
	var receipt: Variant = _impact_receipt()
	if not receipt is Dictionary or bool(receipt.get("duplicate_hit", false)) or int(receipt.get("actual_loss", 0)) <= 0:
		return
	var recipient := HpComponent.hit_recipient(receipt) # 花色效果随实际承伤者结算。
	if not is_instance_valid(recipient):
		return
	var source: RepeaterShotContext = attack_source
	# 在状态回调之前原子消费本程分裂资格，防止同步重入再次派生。
	var split_now: bool = not _split_spent and _card.split_count() > 0 and source.is_active()
	if split_now:
		_split_spent = true
	if not recipient.is_death and not recipient.is_queued_for_deletion():
		_apply_status(recipient, source)
	if split_now:
		# 物理命中信号中不直接入树，派生只持有冻结数据。
		var contact_id: int = enemy.get_instance_id() if is_instance_valid(enemy) else 0
		var recipient_id: int = recipient.get_instance_id()
		var target_lane: int = recipient.lane if recipient.lane >= 0 else source.lane
		Factory.split.call_deferred(
			source,_card,global_position,target_lane,contact_id,recipient_id)

## [param target] 为实际承伤者，[param shot] 原始离手快照。
func _apply_status(target: Character000Base, shot: RepeaterShotContext) -> void:
	if _card.suit == Rules.Suit.KNIFE:
		Negative.apply(target, Negative.Kind.BLEED, shot.source_id, 3.0, 0.0,
			{"on_kill":shot.on_kill,"source_active":shot.is_active})
		if target is Zombie000Base:
			_apply_wound(target, shot)
		return
	var heart: float = _card.strength(Rules.Suit.HEART)
	var diamond: float = _card.strength(Rules.Suit.DIAMOND)
	var spade: float = _card.strength(Rules.Suit.SPADE)
	if heart > 0.0:
		# 弱红心规定为0.1秒；分裂牌再减半。
		var seconds: float = (0.3 if _card.suit == Rules.Suit.HEART else 0.1) * (0.5 if _card.child else 1.0)
		Negative.apply(target, Negative.Kind.STUN, shot.source_id, seconds)
	if diamond > 0.0:
		# 弱灼烧缩放每跳伤害而非缩短至不足半秒的无效节拍。
		Negative.apply(target, Negative.Kind.BURN, shot.source_id, 1.0, 0.0,
			{"final_multiplier":diamond,"on_kill":shot.on_kill,"source_active":shot.is_active})
	if spade > 0.0:
		Negative.apply(target, Negative.Kind.DEGRADATION, shot.source_id, 0.3 * spade)
		var points: float = (2.0 if _card.suit == Rules.Suit.SPADE else 1.0) * (0.5 if _card.child else 1.0)
		Negative.apply(target, Negative.Kind.DETONATION_CHARGE, shot.source_id, points, 0.0,
			{"on_detonate":RepeaterAreaEffects.detonate.bind(shot)})

## 飞刀创伤复用现有战局唯一创伤服务，不单设伤害叠层。
func _apply_wound(target: Zombie000Base, shot: RepeaterShotContext) -> void:
	var layer: Node2D = shot.game.bullets
	var runtime: Node = layer.get_node_or_null(^"CactusBattleEffects")
	if runtime == null:
		runtime = load("res://scripts/adventure/research/cactus_battle_effects.gd").new(shot.game)
		layer.add_child(runtime)
	Negative.apply(target, Negative.Kind.CACTUS_WOUND, shot.source_id, float(Rules.KNIFE_WOUND_STACKS), 0.0,
		{"cactus_runtime":runtime,"shot":shot})

## 轨道牌和线性牌使用不同路径，仍共享原生碰撞、实际格距和阶段权限。
func _physics_process(delta: float) -> void:
	if _card == null or _card.suit == Rules.Suit.PLAIN:
		super(delta)
		return
	if is_queued_for_deletion() or not is_attack_active():
		queue_free()
		return
	_age += delta
	if _card.child:
		if _age >= ORBIT_SECONDS:
			_finish_projectile(ExitCause.RANGE)
			return
		var radius: float = lerpf(0.24,1.0,minf(1.0,_age/ORBIT_EXPAND))
		var angle: float = _card.orbit_angle + _age*ORBIT_ANGULAR_SPEED
		var destination: Vector2 = _orbit_center + Vector2.from_angle(angle)*_card.orbit_pitch*radius
		begin_native_motion()
		var contact: Vector2 = first_board_projectile_obstacle(global_position,destination)
		if contact.is_finite():
			finish_at_board_projectile_obstacle(contact)
			return
		var heading: Vector2 = destination - global_position
		if not heading.is_zero_approx():
			direction = heading.normalized()
			body.rotation = angle + PI/2.0
		global_position = destination
		return
	if _age >= MAX_FLIGHT_SECONDS:
		_finish_projectile(ExitCause.RANGE)
		return
	super(delta)

## 真实视口侧缘折返；开启第二程的接触账本，不创建新弹、不重放出手事件。
func finish_at_viewport_edge(start: Vector2, finish: Vector2) -> bool:
	if _card == null or _card.suit != Rules.Suit.SPADE or _card.child or _returned:
		return super(start,finish)
	var view: Rect2 = get_viewport_rect()
	var canvas: Transform2D = get_canvas_transform()
	var first: Vector2 = canvas*start
	var last: Vector2 = canvas*finish
	if not view.has_point(first) or view.grow(-range_viewport_inset).has_point(last):
		return false
	var x_fraction: float = _viewport_edge_fraction(first.x,last.x,view.position.x,view.end.x,range_viewport_inset)
	var y_fraction: float = _viewport_edge_fraction(first.y,last.y,view.position.y,view.end.y,range_viewport_inset)
	var fraction: float = minf(x_fraction,y_fraction)
	if fraction > 1.0:
		return false
	global_position = start.lerp(finish,clampf(fraction,0.0,1.0))
	_returned = true
	_split_spent = false # 真实黑桃折返才重新取得一圈分裂额度。
	var screen_heading: Vector2 = canvas.basis_xform(direction)
	if x_fraction <= y_fraction:
		screen_heading.x = -screen_heading.x
	if y_fraction <= x_fraction:
		screen_heading.y = -screen_heading.y
	direction = canvas.affine_inverse().basis_xform(screen_heading).normalized()
	body.rotation = direction.angle()
	begin_contact_leg()
	curr_attack_num = 0
	start_world_position = global_position
	return true

## 随移动甲板同步真实轨道圆心，离手卡面不被改写。
func translate_with_board(displacement: Vector2) -> void:
	super(displacement)
	if _card != null and _card.child:
		_orbit_center += displacement
