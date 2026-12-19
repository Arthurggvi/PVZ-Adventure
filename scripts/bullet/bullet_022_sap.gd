## 原版松果只在自然撞地时留下树脂。无角色直击、无防具消耗、无伤害词条。
extends Bullet000ParabolaBase

const Field = preload("res://scripts/battle/sapfling_puddle_field.gd")
const SapShot = preload("res://scripts/bullet/sapfling_shot_context.gd")
const FlightArt = preload("res://scripts/fx/sapfling_flight_visual.gd")
## 只有升级后的松果具有黏液拖尾。
var _flight_art: Node2D
const FLIGHT_SECONDS: float = 1.2
const SPIN: float = 15.0
var _deposited: bool = false

func _ready() -> void:
	super()
	if flight_binding == null:
		movement_component.all_time = FLIGHT_SECONDS
	var sap: SapShot=attack_source as SapShot
	if sap!=null and sap.resin.has_promotion() and DisplayServer.get_name()!="headless":
		_flight_art=FlightArt.new()
		add_child(_flight_art)
		_flight_art.sync_flight(0.0,global_position)

## 禁止角色碰撞、反射和梯子消耗；地形障碍仍使用冒险版统一物理管线。
func _can_attack_character(_enemy: Character000Base, _check_lane: bool = true) -> bool:
	return false

func _on_area_2d_attack_area_entered(_area: Area2D) -> void:
	pass

func be_umbrella_bounce() -> void:
	pass

func _physics_process(delta: float) -> void:
	if not is_attack_active():
		queue_free()
		return
	body.rotation = fposmod(body.rotation + delta * SPIN,TAU)
	super(delta)
	if is_instance_valid(_flight_art) and not is_queued_for_deletion():
		_flight_art.sync_flight(delta,global_position)

## 原生投手自然到达终点才兑现一次；环境截断由原投射物退场协议单独处理。
func _attack_enemy(enemy: Character000Base) -> void:
	if enemy != null or _deposited or not is_attack_active():
		return
	_deposited = true
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or game.board == null:
		return
	var landing: Vector2 = movement_component.end_global_pos if flight_binding == null else global_position
	var cell: PlantCell = game.board.cell_at_ground_point(landing,lane)
	Field.deposit(game,cell,attack_source)
