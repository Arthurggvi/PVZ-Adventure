## 原生芦苇与已离手的放电快照共用同一套音效、图集及池。
extends RefCounted

const ReedEffects = preload("res://scripts/character/plant/lightning_reed_effect_pool.gd")
const BOLT_LENGTH: float = 104.0
const FIRE_SFX = preload("res://assets/adventure/plants/lightning_reed/sfx/fire.tres")
const FIRE_TIER_02_SFX = preload("res://assets/adventure/plants/lightning_reed/sfx/fire_tier_02.tres")
const FIRE_TIER_03_SFX = preload("res://assets/adventure/plants/lightning_reed/sfx/fire_tier_03.tres")

## [param source] 为活植株或本场已离手执行器，位置由实际发射快照提供。
static func fire_sound(source: Node, origin: Vector2, stars: int) -> void:
	SoundManager.play_world_sfx(FIRE_SFX, source, origin)
	if stars >= 6:
		SoundManager.play_world_sfx(FIRE_TIER_03_SFX, source, origin, 0.0, 1.0, &"reed_accent")
	elif stars >= 3:
		SoundManager.play_world_sfx(FIRE_TIER_02_SFX, source, origin, 0.0, 1.0, &"reed_accent")

## 保留原生电弧从真实发射点到实际受击中心的伸缩与命中特效。
static func strike(game: MainGameManager, origin: Vector2, impact: Vector2, first_hit: bool, rank: int) -> void:
	var effects := game.bullets.get_node_or_null(NodePath(ReedEffects.POOL_NAME)) as ReedEffects
	if effects == null:
		effects = ReedEffects.new()
		effects.name = ReedEffects.POOL_NAME
		game.bullets.add_child(effects)
	var bolt: Node2D = effects.play(&"bolt_default" if first_hit else &"bolt", origin, rank)
	var direction: Vector2 = impact - origin
	bolt.global_rotation = direction.angle()
	bolt.scale.x = maxf(direction.length(), 1.0) / BOLT_LENGTH
	var hit: Node2D = effects.play(&"hit", impact, rank)
	if is_instance_valid(game.battle_phase_policy):
		game.battle_phase_policy.register_execution_participant(bolt)
		game.battle_phase_policy.register_execution_participant(hit)
