## 柚子的派生攻击统一在战场服务中调度，离手快照不依赖母株存活。
extends Node2D

const Visuals = preload("res://scripts/fx/citron_battle_visuals.gd")
const Hit = preload("res://scripts/battle/projectiles/combat/projectile_hit_transaction.gd")
const NAME: StringName = &"CitronBattleEffects"
enum Kind { PRIMARY, BALL, THUNDER, VORTEX, RESONANCE }

## 一次发射冻结的规则与伤害倍率。
class Source extends RefCounted:
	var battle: RepeaterShotContext
	var rules: Dictionary
	var runtime: Node

## 每枚主弹各自拥有首次命中凭证。
class Primary extends RefCounted:
	var source: Source
	var forward: Vector2
	var hole_spent: bool = false

class Vortex extends RefCounted:
	var source: Source
	var point: Vector2
	var lane: int
	var forward: Vector2
	var age: float = 0.0
	var next_pulse: float = 1.0

var _battle: RepeaterShotContext
var _fields: Array[Vortex] = []
var _marks: Dictionary = {}
var _pending: Array[Dictionary] = []
## 纯视觉画布，逻辑无显示模式不建立渲染节点。
var _visual: Node2D
var _clock: float = 0.0
var _pull_clock: float = 0.0
var _clean_clock: float = 0.0


## 同一弹层只持有一份调度器；跨相位不继承旧攻击。
static func obtain(battle: RepeaterShotContext) -> Node:
	var layer: Node2D = battle.game.bullets
	var service: Node = layer.get_node_or_null(NodePath(NAME))
	if service == null:
		service = load("res://scripts/adventure/research/citron_battle_effects.gd").new()
		service.name = NAME
		layer.add_child(service)
	if service._battle == null or not service._battle.is_same_battle():
		service._reset(battle)
	service.set_physics_process(true)
	return service


func _reset(battle: RepeaterShotContext) -> void:
	_battle = battle
	_fields.clear()
	_marks.clear()
	_pending.clear()
	if is_instance_valid(_visual):
		_visual.reset(battle)
	_clock = 0.0
	_pull_clock = 0.0
	_clean_clock = 0.0


func _ready() -> void:
	set_physics_process(false)
	if DisplayServer.get_name() != "headless":
		_visual = Visuals.new()
		_visual.name = &"Presentation"
		add_child(_visual)


## 原生弹体换形时可保留此静态观察者，不持有已销毁弹节点。
static func observe_primary(receipt: Dictionary, point: Vector2, _contact_id: int, primary: Primary) -> void:
	var source: Source = primary.source
	if not source.battle.is_active() or not is_instance_valid(source.runtime) or int(receipt.get("actual_loss", 0)) <= 0:
		return
	source.runtime.primary_hit(source, primary, receipt, point)


func primary_hit(source: Source, primary: Primary, receipt: Dictionary, point: Vector2) -> void:
	var target: Character000Base = receipt.get("recipient") as Character000Base
	var lane: int = target.lane if is_instance_valid(target) else source.battle.lane
	_record(source, Kind.PRIMARY, receipt, point, lane)
	_present(Visuals.Kind.PRIMARY,point,source.battle.pitch_at(point,lane),primary.forward.angle())
	if source.rules.has("citron_pressure_burst"):
		_pending.append({"kind": "balls", "source": source, "point": point, "lane": lane})
	if source.rules.has("citron_negative_pressure") and not primary.hole_spent:
		primary.hole_spent = true
		_pending.append({"kind": "vortex", "source": source, "point": point, "lane": lane, "forward": primary.forward})
	if source.rules.has("citron_thunder_run") and target is Zombie000Base and not target.is_death:
		# 位移在物理步内统一处理，不在伤害路由内部修改行登记。
		_pending.append({"kind": "push", "source": source, "target": weakref(target), "forward": primary.forward})
	set_physics_process(true)


func observe_ball(receipt: Dictionary, source: Source) -> void:
	var target: Character000Base = receipt.get("recipient") as Character000Base
	if not is_instance_valid(target):
		return
	_record(source, Kind.BALL, receipt, target.global_position, target.lane)
	set_physics_process(true)


func thunder(source: Source, point: Vector2, lane: int) -> void:
	if source.battle.is_active():
		_pending.append({"kind": "thunder", "source": source, "point": point, "lane": lane})
		set_physics_process(true)


## 只从原生有效伤害回执获得击杀和谐振资格。不同攻击来源跨发射共享本株账本。
func _record(source: Source, kind: int, receipt: Dictionary, point: Vector2, lane: int) -> void:
	if not source.battle.is_active() or int(receipt.get("actual_loss", 0)) <= 0:
		return
	var casualty: Character000Base = receipt.get("casualty") as Character000Base
	if source.rules.has("citron_superconducting") and casualty is Zombie000Base:
		var plant: Plant000Base = source.battle.source_plant()
		if is_instance_valid(plant):
			var weapon: Node = plant.get_node_or_null("ChargedPlasmaWeapon")
			if is_instance_valid(weapon):
				var rule: Dictionary = source.rules["citron_superconducting"]
				var previous: float = weapon._charge_credit
				weapon.grant_charge_fraction(float(rule["refund"]), float(rule["cap"]))
				if weapon._charge_credit>previous:
					_present(Visuals.Kind.REFUND,weapon.muzzle.global_position,source.battle.cell_pitch)
	if kind == Kind.RESONANCE or not source.rules.has("citron_resonance"):
		return
	var target: Character000Base = receipt.get("recipient") as Character000Base
	if not is_instance_valid(target) or target.is_death:
		return
	var id: int = target.get_instance_id()
	var key: String = "%d:%d" % [source.battle.source_id, id]
	var mark: Dictionary = _marks.get(key, {"mask": 0, "ready": 0.0, "target": weakref(target)})
	var bit: int = 1 << kind
	var mask: int = int(mark["mask"])
	if mask != 0 and (mask & ~bit) != 0 and _clock >= float(mark["ready"]):
		var rule: Dictionary = source.rules["citron_resonance"]
		mark["mask"] = 0
		mark["ready"] = _clock + float(rule["cooldown"])
		_pending.append({"kind": "resonance", "source": source, "point": point, "lane": lane})
	else:
		mark["mask"] = mask | bit
	_marks[key] = mark


## 坐标使用实际棋盘格距，范围限制为中心及相邻行的三格宽度。
func _contains(source: Source, point: Vector2, lane: int, target: Character000Base) -> bool:
	if not is_instance_valid(target) or target.is_death or abs(target.lane - lane) > 1:
		return false
	var pitch: Vector2 = source.battle.pitch_at(point, lane)
	var delta: Vector2 = ElectricPeaFlightQuery.target_position(target) - point
	return absf(delta.x) <= pitch.x * 1.5 and absf(delta.y) <= pitch.y * 1.5


func _area(source: Source, point: Vector2, lane: int, kind: int, base: int, stun: float) -> void:
	if not source.battle.is_active():
		return
	var scope := CombatHitScope.new()
	scope.attacker_id = source.battle.source_id
	scope.plant_impact = CombatHitScope.PlantImpact.EXPLOSION
	for target: Character000Base in ElectricPeaFlightQuery.all_targets(source.battle.game):
		if not source.battle.is_active() or not _contains(source, point, lane, target) or not ElectricPeaFlightQuery.can_hit(target):
			continue
		var damage: int = source.battle.scaled_damage(base)
		var context: PlantAttackContext = source.battle.attack_context
		var frame: int = -1
		if context != null:
			damage = context.damage_for_hit(damage, target)
			frame = context.reward_frame_for_hit(damage)
		var receipt: Dictionary = {}
		if target is Zombie000Base:
			Hit.apply_zombie_damage(target, damage, BulletRegistry.AttackMode.Real, false, context.armor_multiplier if context != null else 1.0, Vector2i(0, -1), receipt, scope)
		else:
			target.be_attacked_bullet(damage, BulletRegistry.AttackMode.Real, true, false, 0, -1, receipt, scope)
		if context != null:
			context.resolve_hit_kill(receipt.get("casualty"), frame)
		_record(source, kind, receipt, point, lane)
		var recipient: Character000Base = receipt.get("recipient") as Character000Base
		if stun > 0.0 and int(receipt.get("actual_loss", 0)) > 0 and is_instance_valid(recipient) and not recipient.is_death:
			AdventurePlantNegativeEffects.apply(recipient, AdventurePlantNegativeEffects.Kind.STUN, source.battle.source_id, stun)
	_present(kind,point,source.battle.pitch_at(point,lane))


## 六枚电球直接使用电能豌豆的完整弹体与扫掠放电逻辑。
func _balls(source: Source, point: Vector2, lane: int) -> void:
	var rule: Dictionary = source.rules["citron_pressure_burst"]
	var battle: RepeaterShotContext = source.battle
	_present(Visuals.Kind.BALL,point,battle.pitch_at(point,lane))
	var shot := ElectricPeaShotContext.new()
	shot.game = battle.game
	shot.board = battle.board
	shot.round_index = battle.round_index
	shot.phase = battle.phase
	shot.source_id = battle.source_id
	shot.attack_context = battle.attack_context
	shot.lane = lane
	shot.cell_pitch = battle.pitch_at(point, lane)
	shot.contact_damage = battle.scaled_damage(5)
	shot.bolt_damage = battle.scaled_damage(20)
	shot.morph_source_multiplier = battle.damage_multiplier
	var events: Array[Dictionary] = []
	shot.promotions = ElectricPeaPromotions.new(events)
	shot.promotions.speed_multiplier = float(rule["speed_factor"])
	shot.hit_observer = observe_ball.bind(source)
	var layer: Node2D = battle.game.bullets
	for index: int in range(int(rule["count"])):
		var ball := ElectricPeaProjectile.new()
		ball.shot = shot
		ball.flight_direction = Vector2.from_angle(TAU * index / float(rule["count"]))
		ball.lifetime_limit = float(rule["seconds"])
		ball.position = layer.to_local(point)
		ball.frozen_launch_height_offset = shot.cell_pitch.y * 0.5
		ProjectileRuntime.attach(layer, ball)


func _execute(event: Dictionary) -> void:
	var source: Source = event["source"]
	if not source.battle.is_active():
		return
	match str(event["kind"]):
		"balls":
			_balls(source, event["point"], int(event["lane"]))
		"vortex":
			var field := Vortex.new()
			field.source = source
			field.point = event["point"]
			field.lane = int(event["lane"])
			field.forward = event["forward"]
			_fields.append(field)
		"push":
			var zombie: Zombie000Base = event["target"].get_ref() as Zombie000Base
			if is_instance_valid(zombie) and not zombie.is_death and ElectricPeaFlightQuery.can_hit(zombie):
				var pitch: Vector2 = source.battle.pitch_at(zombie.global_position, zombie.lane)
				var direction: Vector2 = event["forward"]
				zombie.move_component.apply_forced_displacement(Vector2(signf(direction.x) * pitch.x * float(source.rules["citron_thunder_run"]["push_cells"]), 0.0))
		"thunder":
			var rule: Dictionary = source.rules["citron_thunder_run"]
			_area(source, event["point"], int(event["lane"]), Kind.THUNDER, int(rule["damage"]), float(rule["stun"]))
		"resonance":
			var rule: Dictionary = source.rules["citron_resonance"]
			_area(source, event["point"], int(event["lane"]), Kind.RESONANCE, int(rule["damage"]), 0.0)


## 多个黑洞重叠时选择最近中心，避免一帧内重复强制位移。
func _pull() -> void:
	if _fields.is_empty():
		return
	for actor: Character000Base in ElectricPeaFlightQuery.all_targets(_battle.game):
		if not actor is Zombie000Base or not ElectricPeaFlightQuery.can_hit(actor):
			continue
		var target: Zombie000Base = actor
		var best: Vortex
		var nearest: float = INF
		for field: Vortex in _fields:
			if not _contains(field.source, field.point, field.lane, target):
				continue
			var distance: float = target.global_position.distance_squared_to(field.point)
			if distance < nearest:
				nearest = distance
				best = field
		if best == null or not target.move_component.can_receive_forced_displacement() or target.move_component.is_forced_airborne():
			continue
		if target.lane != best.lane:
			target.try_shift_to_lane(best.lane, 0.75)
		if not target.move_component.is_forced_moving():
			var pitch: Vector2 = best.source.battle.pitch_at(best.point, best.lane)
			var step: float = pitch.x * float(best.source.rules["citron_negative_pressure"]["pull_cells"]) * 0.1
			target.move_component.apply_forced_displacement(Vector2(clampf(best.point.x - target.global_position.x, -step, step), 0.0))
	for projectile: Node in ProjectileRuntime.layer_members(_battle.game.bullets):
		if not (projectile is BulletLinear000Base or projectile is ElectricPeaProjectile) or projectile.is_queued_for_deletion():
			continue
		var node: Node2D = projectile
		var best: Vortex
		var nearest: float = INF
		for field: Vortex in _fields:
			var pitch: Vector2 = field.source.battle.pitch_at(field.point, field.lane)
			var offset: Vector2 = node.global_position - field.point
			if absf(offset.x) > pitch.x * 1.5 or absf(offset.y) > pitch.y * 1.5:
				continue
			var distance: float = offset.length_squared()
			if distance < nearest:
				nearest = distance
				best = field
		if best != null:
			projectile.apply_field_attraction(best.point, 0.7)


func _physics_process(delta: float) -> void:
	if _battle == null or not _battle.is_same_battle():
		_reset(null)
		set_physics_process(false)
		return
	if not _battle.is_active() or get_tree().paused or not BattlePhasePolicy.execution_open(_battle.game):
		return
	_clock += delta
	var batch: Array[Dictionary] = _pending
	_pending = []
	for event: Dictionary in batch:
		_execute(event)
	for index: int in range(_fields.size() - 1, -1, -1):
		var field: Vortex = _fields[index]
		if not field.source.battle.is_active():
			_fields.remove_at(index)
			continue
		var rule: Dictionary = field.source.rules["citron_negative_pressure"]
		var duration: float = float(rule["seconds"])
		var elapsed: float = minf(delta, duration - field.age)
		field.age += elapsed
		var pitch: Vector2 = field.source.battle.pitch_at(field.point, field.lane)
		field.point.x -= signf(field.forward.x) * pitch.x * float(rule["drift_cells"]) * elapsed
		while field.age + 0.00001 >= field.next_pulse and field.next_pulse <= duration:
			field.next_pulse += float(rule["interval"])
			_area(field.source, field.point, field.lane, Kind.VORTEX, int(rule["damage"]), float(rule["stun"]))
		if field.age >= duration:
			_fields.remove_at(index)
	_pull_clock += delta
	if _pull_clock >= 0.1:
		_pull_clock = fmod(_pull_clock, 0.1)
		_pull()
	_clean_clock += delta
	if _clean_clock >= 1.0:
		_clean_clock = 0.0
		for key: String in _marks.keys():
			var target: Character000Base = _marks[key]["target"].get_ref() as Character000Base
			if not is_instance_valid(target) or target.is_death:
				_marks.erase(key)
	if is_instance_valid(_visual):
		_visual.sync_fields(_fields)
	if _pending.is_empty() and _fields.is_empty() and _marks.is_empty():
		set_physics_process(false)


## 主弹离手只演出一次，三相发射共享释放闪光。
func present_release(source: Source, origin: Vector2, forward: Vector2, count: int) -> void:
	_present(Visuals.Kind.RELEASE,origin,source.battle.cell_pitch,forward.angle(),1.0 if count==1 else 1.35)


## 视觉事件没有战斗副作用，全部使用真实坐标与棋盘格距。
func _present(kind: int, point: Vector2, pitch: Vector2, heading: float=0.0, weight: float=1.0) -> void:
	if is_instance_valid(_visual):
		_visual.emit_event(kind,point,pitch,heading,weight)
