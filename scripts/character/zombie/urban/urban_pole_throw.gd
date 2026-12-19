## Swept, faction-snapshotted thrown pole. The visual and first hit share one path.
extends Node2D

const Art = preload("res://scripts/character/zombie/urban/urban_visual_fx.gd")
var _sprite: Sprite2D
const SPEED := 680.0
const DAMAGE := 600
var _game: MainGameManager
var _shooter: WeakRef
var _row: int
var _friendly := false
var _distance := 0.0

func setup(shooter: Zombie000Base, game: MainGameManager) -> void:
	_game = game
	_shooter = weakref(shooter)
	_row = shooter.lane
	_friendly = shooter.is_hypno

func _ready() -> void:
	z_index = 240
	_sprite = Sprite2D.new()
	_sprite.texture = Art.POLE
	_sprite.position = Vector2(0.0, -45.0)
	_sprite.scale = Vector2(0.24, 0.42)
	_sprite.flip_h = _friendly
	add_child(_sprite)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_game) or not _game.zombie_manager.is_game_running():
		queue_free()
		return
	var from_x: float = global_position.x
	var to_x: float = from_x + SPEED * delta * (1.0 if _friendly else -1.0)
	_distance += absf(to_x - from_x)
	_sprite.rotation = sin(_distance * 0.021) * 0.12
	var closest: Character000Base
	var best := INF
	if _friendly:
		for actor: Zombie000Base in _game.zombie_manager.all_zombies_1d:
			if is_instance_valid(actor) and not actor.is_death and not actor.is_hypno and actor.lane == _row and actor.combat_target_active():
				var d: float = actor.global_position.x - from_x
				if d >= -12.0 and d <= to_x - from_x + 12.0 and absf(d) < best:
					best = absf(d)
					closest = actor
	else:
		for cell: PlantCell in _game.board.row_cells(_row):
			for plant: Plant000Base in cell.living_plants():
				if not is_instance_valid(plant) or not plant.combat_target_active():
					continue
				var d: float = from_x - plant.global_position.x
				if d >= -12.0 and d <= from_x - to_x + 12.0 and absf(d) < best:
					best = absf(d)
					closest = plant
	if is_instance_valid(closest):
		var shooter := _shooter.get_ref() as Zombie000Base
		if closest is Plant000Base:
			closest.be_hit_from(DAMAGE, shooter, BulletRegistry.AttackMode.Norm)
		elif closest is Zombie000Base:
			closest.be_attacked_bullet(DAMAGE, BulletRegistry.AttackMode.Norm, true, true, 0, -1, null, CombatHitScope.for_plant_attack(shooter))
		queue_free()
		return
	global_position.x = to_x
	if _distance >= 1300.0:
		queue_free()
