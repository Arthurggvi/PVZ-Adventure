## Permanent, non-stacking infection. A host's ordinary death is observed before the native death notification.
extends Node2D

var _host: Zombie000Base
var _clock: float = 0.0

func configure(host: Zombie000Base) -> void:
	_host = host
	name = "FungalMutation"
	z_index = 8

func _ready() -> void:
	_host.hp_component.before_death.connect(_on_host_death,CONNECT_ONE_SHOT)
	_host.signal_character_death.connect(_on_host_removed,CONNECT_ONE_SHOT)
	_update_anchor()

func _process(delta: float) -> void:
	if not is_instance_valid(_host) or _host.is_death or _host.is_queued_for_deletion():
		queue_free()
		return
	_clock = fmod(_clock+delta,12.0)
	_update_anchor()
	queue_redraw()

func _update_anchor() -> void:
	if is_instance_valid(_host.head_node):
		position = _host.to_local(_host.head_node.global_position) + Vector2(3,-9)
	else:
		position = Vector2(0,-70)

## Green mycelial filaments and fruiting specks attached to the real moving head anchor.
func _draw() -> void:
	var pulse: float = 0.75+0.25*sin(_clock*3.0)
	for i: int in range(6):
		var a: float = float(i)*2.399
		var origin := Vector2(cos(a)*9.0,sin(a)*7.0)
		var tip: Vector2 = origin+Vector2(cos(a)*8.0,sin(a)*7.0-5.0)
		draw_polyline(PackedVector2Array([origin,origin.lerp(tip,0.5)+Vector2(1,-2),tip]),
			Color(0.58,0.83,0.32,0.72*pulse),1.35,true)
		draw_circle(tip,2.3,Color(0.13,0.22,0.09,0.95))
		draw_circle(tip+Vector2(-0.5,-0.5),1.65,Color(0.75,0.91,0.39,0.95*pulse))
	for i: int in range(4):
		var p: float = fmod(_clock*0.42+float(i)*0.25,1.0)
		var at := Vector2(sin(float(i)*2.7+p*2.0)*13.0,-9.0-p*18.0)
		draw_circle(at,1.2,Color(0.68,0.88,0.32,sin(PI*p)*0.8))

func _on_host_death(_cause: CombatHitScope.DeathCause) -> void:
	if not is_instance_valid(_host) or _host.is_death or _host.retiring_from_battle or _host.is_hypno or not _host.hp_component.death_effects_allowed():
		return
	var game: MainGameManager = Global.main_game
	if is_instance_valid(game) and game.is_ancestor_of(_host):
		game.zombie_manager.queue_fungal_body(_host,true)

func _on_host_removed() -> void:
	hide()
