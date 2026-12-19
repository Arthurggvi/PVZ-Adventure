## One synchronous 3x3 pulse. Native plant damage/healing handle shields, reactions and health caps.
extends RefCounted

const Art = preload("res://scripts/character/zombie/mushroom/mushroom_art.gd")
const Mutation = preload("res://scripts/character/zombie/mushroom/mushroom_mutation.gd")
## 只有本次确实新增感染标记时，才交给主线战斗提示解释。
const JourneyEvents = preload("res://scripts/adventure/tutorial/battle_journey_events.gd")
const DAMAGE: int = 100
const HEAL_FRACTION: float = 0.05

## Logical column is derived from the real cell/row geometry; off-board corpses never snap across the map.
static func apply(source: Zombie000Base) -> void:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(source) or source.is_death or source.is_hypno:
		return
	var manager: ZombieManager = game.zombie_manager
	var board: BoardRuntime = game.board
	if board == null or not manager.is_game_running():
		return
	var anchor: PlantCell = board.cell_at_ground_point(source.global_position,source.lane)
	if anchor == null:
		anchor = BoardQueries.nearest(board,source.global_position,source.lane)
	if anchor == null:
		return
	var pitch: Vector2 = board.local_pitch(anchor)
	if pitch.x <= 0.0 or pitch.y <= 0.0:
		return
	var anchor_x: float = anchor.get_global_rect().get_center().x
	var column: int = anchor.row_col.y+roundi((source.global_position.x-anchor_x)/pitch.x)
	var center_x: float = anchor_x+float(column-anchor.row_col.y)*pitch.x
	Art.spores(source,pitch)
	var seen: Dictionary = {}
	# Only existing board cells participate, even on sparse or moving decks.
	for lane: int in range(maxi(0,source.lane-1),mini(manager.all_zombie_rows.size(),source.lane+2)):
		for cell: PlantCell in board.row_cells(lane):
			if not is_instance_valid(cell) or absi(cell.row_col.y-column)>1:
				continue
			for plant: Plant000Base in cell.living_plants():
				if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion():
					continue
				var id: int = plant.get_instance_id()
				if seen.has(id):
					continue
				seen[id] = true
				var scope: CombatHitScope = CombatHitScope.for_plant_attack(source)
				scope.hit_tags |= CombatHitScope.HitTag.AREA
				plant.be_attacked_bullet(DAMAGE,BulletRegistry.AttackMode.Penetration,true,false,0,-1,null,scope)
	# Snapshot the enemy list; healing or marking can synchronously dispatch other combat callbacks.
	var infected := false # 一次孢子脉冲只通知一次，不按目标重复弹出。
	for target: Zombie000Base in manager.all_zombies_1d.duplicate():
		if not is_instance_valid(target) or target.is_death or target.is_queued_for_deletion() or target.is_hypno:
			continue
		if target==source or target.zombie_type==CharacterRegistry.ZombieType.Z044FungalBody:
			continue
		if absi(target.lane-source.lane)>1 or absf(target.global_position.x-center_x)>=pitch.x*1.5:
			continue
		target.hp_component.heal(roundi(float(target.hp_component.max_hp)*HEAL_FRACTION))
		# Native mushroom already has its own stronger death conversion; never replace it with a weaker mark.
		if target.zombie_type==CharacterRegistry.ZombieType.Z043Mushroom or target.has_node("FungalMutation"):
			continue
		var mark: Mutation = Mutation.new()
		mark.configure(target)
		target.add_child(mark)
		infected = true
	if infected:
		JourneyEvents.report(game, "guide_mushroom_infection")
