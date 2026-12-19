## 黑白阶段已承诺的放电；独立保存原生折射状态，不持有母株或真实敌人。
extends PhaseCombatTask

const Attack = preload("res://scripts/character/plant/lightning_reed_attack.gd")
const Presentation = preload("res://scripts/character/plant/lightning_reed_presentation.gd")

class Flight extends Node:
	var attack: Attack
	var game: MainGameManager
	var origin: Vector2
	var stars: int
	var rank: int
	var action_speed: float

	## 已离手后才启动真实索敌与首击；二连发及折射继续走原执行器。
	func begin() -> void:
		attack.discharged.connect(_sound)
		attack.struck.connect(_strike)
		attack.release(game)
		if not attack.has_active_discharges():
			queue_free()

	func _sound() -> void:
		Presentation.fire_sound(self, origin, stars)

	func _strike(battle: MainGameManager, from: Vector2, to: Vector2, first: bool) -> void:
		Presentation.strike(battle, from, to, first, rank)

	func _physics_process(delta: float) -> void:
		if not attack.can_fight(game):
			queue_free()
			return
		if not BattlePhasePolicy.execution_open(game):
			return
		attack.advance(game, delta, action_speed)
		if not attack.has_active_discharges():
			queue_free()

var _attack: Attack
var _game: MainGameManager
var _origin: Vector2
var _stars: int
var _rank: int
var _action_speed: float

## [param source] 仅在承诺时读取，后续任务不持有它。
static func capture(source: Attack, game: MainGameManager, origin: Vector2, stars: int, rank: int, speed: float) -> PhaseCombatTask:
	var copy: Attack = source.detached_snapshot()
	if copy == null:
		return null
	var task = new()
	task._attack = copy
	task._game = game
	task._origin = origin
	task._stars = stars
	task._rank = rank
	task._action_speed = speed
	return task

func execute() -> void:
	if not _attack.can_fight(_game):
		return
	var flight := Flight.new()
	flight.name = &"ReedReleasedDischarge"
	flight.attack = _attack
	flight.game = _game
	flight.origin = _origin
	flight.stars = _stars
	flight.rank = _rank
	flight.action_speed = _action_speed
	ProjectileRuntime.attach(_game.bullets, flight)
	flight.begin()
