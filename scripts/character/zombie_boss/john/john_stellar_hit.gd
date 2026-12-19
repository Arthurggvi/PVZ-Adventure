## Identical native instant fire kill and burn presentation, for one or three stars.
extends RefCounted
const Context=preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
const PLANT_BURN:PackedScene=preload("res://scenes/character/zombie/explorer_plant_burn.tscn")
static func scope(boss:ZB000Base)->CombatHitScope:
	var s:CombatHitScope=CombatHitScope.for_plant_attack(boss)
	s.death_cause=CombatHitScope.DeathCause.FIRE;s.hit_tags=CombatHitScope.HitTag.AREA
	return s
static func kill(context:Context,plant:Plant000Base,s:CombatHitScope)->void:
	if not context.is_active() or not context.valid_target(plant):return
	var position:Vector2=plant.global_position+Vector2(0,-25)
	var depth:int=plant.z_index+1
	plant.be_hit_instantly(s,true)
	if is_instance_valid(plant) and plant.is_death and is_instance_valid(context.game):
		var burn:Node2D=PLANT_BURN.instantiate() as Node2D
		context.game.bullets.add_child(burn);burn.global_position=position;burn.z_index=depth

