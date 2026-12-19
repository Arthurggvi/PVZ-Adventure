extends Node
## Runtime only for chosen dynamic books. Ordinary pumpkin creates no extra node.
const Negative = preload("res://scripts/adventure/adventure_plant_negative_effects.gd")
const DeathBuff = preload("res://scripts/adventure/research/pumpkin_death_buff.gd")
var _shell: Plant031Pumpkin
var _rules: Dictionary = {}
var _card_uid: String
var _elapsed: float = 0.0
var _host_id: int = 0
var _death_fired: bool = false
var repair_replacement: bool = false

func configure(shell: Plant031Pumpkin, uid: String, event: Dictionary) -> void:
	_shell = shell
	_card_uid = uid
	_rules[event.kind] = event.duplicate(true)

func can_repair(uid: String) -> bool:
	return _rules.has("pumpkin_repair") and not uid.is_empty() and uid == _card_uid

## The actual protected body is the normal slot, never the support or floor attachment.
func host() -> Plant000Base:
	if not is_instance_valid(_shell.plant_cell):
		return null
	var entry: Variant = _shell.plant_cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm)
	return entry as Plant000Base if is_instance_valid(entry) and not entry.is_death and not entry.is_queued_for_deletion() and not entry.is_floor_companion() else null

func _ready() -> void:
	set_physics_process(_rules.has("pumpkin_regen"))

## Only the regeneration route needs a clock; host identity is re-read on movement/planting.
func _physics_process(delta: float) -> void:
	if _shell.is_death or _shell.is_queued_for_deletion():
		set_physics_process(false)
		return
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(_shell) or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		return
	var body: Plant000Base = host()
	var identity: int = body.get_instance_id() if body != null else 0
	if identity != _host_id:
		_host_id = identity
		if body != null:
			Negative.purge(body, true)
	_elapsed += delta
	if _elapsed + 0.000001 < 1.0:
		return
	_elapsed -= 1.0
	var fraction: float = float(_rules["pumpkin_regen"].fraction)
	_shell.hp_component.heal(maxi(1, roundi(_shell.hp_component.max_hp * fraction)))
	if body != null:
		body.hp_component.heal(maxi(1, roundi(body.hp_component.max_hp * fraction)))

## Resolve before the shell releases its occupancy; repair, shovel and combat share this path.
func on_death() -> void:
	if _death_fired:
		return
	_death_fired = true
	var shot := RepeaterShotContext.from_plant(_shell)
	if shot == null or not shot.is_active():
		return
	var body: Plant000Base = host()
	if body != null:
		if _rules.has("pumpkin_armor"):
			var health := body.hp_component as HpComponentPlant
			health.grant_bonus_armor(roundi(_shell.hp_component.max_hp * float(_rules["pumpkin_armor"].fraction)))
		if _rules.has("pumpkin_rage"):
			var rule: Dictionary = _rules["pumpkin_rage"]
			DeathBuff.grant(body, float(rule.seconds), float(rule.rate))
	if _rules.has("pumpkin_freeze"):
		_freeze(shot, float(_rules["pumpkin_freeze"].seconds))
		var slots: CardSlotBattle = shot.game.card_manager.card_slot_battle
		var card: Card = slots.find_plant_card_by_uid(_card_uid) if is_instance_valid(slots) else null
		if is_instance_valid(card):
			var factor: float = float(_rules["pumpkin_freeze"].cooldown_factor)
			# Repair consumes a new card use in the same synchronous transaction.
			if repair_replacement:
				card.adventure_multiply_remaining_cooldown.call_deferred(factor)
			else:
				card.adventure_multiply_remaining_cooldown(factor)

## Read the actual 3x3 footprint rather than a pixel-radius approximation.
func _freeze(shot: RepeaterShotContext, seconds: float) -> void:
	var cells: Array[PlantCell] = CharacterSkillTargetQuery.grid_footprint(shot.board, _shell.plant_cell, 1)
	var lanes: Dictionary[int,bool] = {}
	for cell: PlantCell in cells:
		lanes[cell.combat_lane] = true
	var rows: Array = shot.game.zombie_manager.all_zombies_2d
	var seen: Dictionary[int,bool] = {}
	for lane: int in lanes:
		if lane < 0 or lane >= rows.size():
			continue
		for candidate: Variant in rows[lane].duplicate():
			if not shot.is_active():
				return
			var zombie := candidate as Zombie000Base if is_instance_valid(candidate) else null
			if zombie == null or zombie.is_death or zombie.is_hypno or zombie.retiring_from_battle or zombie.is_queued_for_deletion():
				continue
			var identity: int = zombie.get_instance_id()
			if seen.has(identity) or not cells.has(CharacterSkillTargetQuery.grid_target_cell(shot.board, zombie)):
				continue
			seen[identity] = true
			if zombie.can_receive_negative_effects() and zombie.can_receive_control_effects() and zombie.can_receive_cold():
				zombie.apply_ice_freeze_control(seconds, 0.0)
