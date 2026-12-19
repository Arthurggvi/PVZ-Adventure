## 在原生直线弹上扩展真实剩余伤害和沿程落雷；原版无载荷时不改变行为。
extends BulletLinear000Base

const Effects = preload("res://scripts/adventure/research/citron_battle_effects.gd")
var _primary: Effects.Primary
var _distance: float = 0.0
## 仅转职弹使用附加电晕；沿用原版球面动画。
const FlightVisual = preload("res://scripts/fx/citron_flight_visual.gd")
var _flight_visual: Node2D
var _visual_initial_damage: int = 1


func configure_citron(primary: Effects.Primary) -> void:
	_primary = primary
	if primary.source.rules.has("citron_stable_charge"):
		max_attack_num = -1
		unique_target_hits = true
		hit_scope = CombatHitScope.new()
		hit_scope.attacker_id = primary.source.battle.source_id
	combat_hit_resolved.connect(Effects.observe_primary.bind(primary))


## 只保留实际路由未消费的伤害容量；防具、免疫、格挡及伤害上限不能凭空制造穿透。
func _native_contact_open() -> bool:
	return super() and (_primary == null or not _primary.source.rules.has("citron_stable_charge") or not _inside_native_hit)


func _resolve_hit_continuation(target: Character000Base, receipt: Variant, base_damage: int, continues: bool) -> bool:
	if _primary == null or not _primary.source.rules.has("citron_stable_charge"):
		return continues
	if not receipt is Dictionary or int(receipt.get("actual_loss", 0)) <= 0 or not target is Zombie000Base or receipt.get("casualty") != target or receipt.get("recipient") != target:
		return false
	var resolved: int = int(receipt.get("resolved_damage", 0))
	var unspent: int = int(receipt.get("unspent_damage", 0))
	if base_damage <= 0 or resolved <= 0 or unspent <= 0:
		return false
	var remaining: int = floori(base_damage * clampf(float(unspent) / resolved, 0.0, 1.0))
	if remaining <= 0:
		return false
	scale_projectile_damage(float(remaining) / base_damage)
	_native_base_damage = attack_value
	return true


func _ready() -> void:
	super()
	if _primary!=null and DisplayServer.get_name()!="headless":
		_visual_initial_damage=maxi(1,attack_value)
		_flight_visual=FlightVisual.new()
		add_child(_flight_visual)
		_flight_visual.sync_flight(0.0,direction,1.0)


func _physics_process(delta: float) -> void:
	var previous: Vector2 = global_position
	super(delta)
	if is_instance_valid(_flight_visual) and not is_queued_for_deletion() and not phase_suspended and is_attack_active():
		_flight_visual.sync_flight(delta,direction,float(attack_value)/_visual_initial_damage)
	if _primary == null or not _primary.source.rules.has("citron_thunder_run") or is_queued_for_deletion():
		return
	var source: Effects.Source = _primary.source
	if not source.battle.is_active() or not is_instance_valid(source.runtime):
		return
	var segment: float = previous.distance_to(global_position)
	if segment <= 0.0:
		return
	var step: float = source.battle.pitch_at(previous, lane).x * float(source.rules["citron_thunder_run"]["step_cells"])
	var next: float = step - _distance
	while next <= segment:
		var point: Vector2 = previous.lerp(global_position, next / segment)
		var cell: PlantCell = source.battle.board.nearest_cell(point)
		source.runtime.thunder(source, point, cell.combat_lane if is_instance_valid(cell) else lane)
		next += step
	_distance = fposmod(_distance + segment, step)
