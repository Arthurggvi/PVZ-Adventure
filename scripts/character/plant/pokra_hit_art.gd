## 原始紫色刺击火花只在真实承伤回执成立时创建，独立于母株或弹体。
extends RefCounted

const VISUAL: PackedScene = preload("res://scenes/bullet/pokra_hit_visual.tscn")
const SOUND: AudioStream = preload("res://assets/adventure/plants/pokra/audio/impact.tres")
const Anchor = preload("res://scripts/battle/imported_impact_anchor.gd")

static func play(game: MainGameManager, target: Character000Base, facing: float, heavy: bool = false, contact_point: Vector2 = Vector2.INF) -> void:
	if not is_instance_valid(game) or not is_instance_valid(target) or not is_instance_valid(game.bullets):
		return
	var point: Vector2 = Anchor.contact(target,contact_point)
	var art := VISUAL.instantiate() as Node2D
	art.name = &"PokraImpact"
	game.bullets.add_child(art)
	art.global_position = point
	art.scale.x = facing
	art.z_as_relative = false
	art.z_index = 4001 if target is ZB000Base else maxi(0,target.lane)*50+45
	var player: AnimationPlayer = art.get_node(^"AnimationPlayer")
	player.animation_finished.connect(art.queue_free.unbind(1),CONNECT_ONE_SHOT)
	player.play(&"hit_heavy" if heavy else &"hit")
	SoundManager.play_world_sfx(SOUND, art, point, -4.0, 0.65, &"pokra_impact")
