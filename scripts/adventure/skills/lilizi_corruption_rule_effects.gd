## 故障事件的原生结算网关。配方本身与永久卡牌无关；所有生成、治疗与攻击沿用战场实际协议。
extends RefCounted
const Entities = preload("res://scripts/adventure/skills/lilizi_corruption_entities.gd")
const Payload = preload("res://scripts/adventure/skills/lilizi_corruption_payload.gd")
const SUN_LIMIT: int = 1800
const SPAWN_LIMIT: int = 14
const SHOT_LIMIT: int = 180
var _context: CharacterSkillContext
var _rng: RandomNumberGenerator
var _infect: Callable
var _sun_total: int = 0
var _spawn_total: int = 0
var _shot_total: int = 0

func _init(context: CharacterSkillContext, rng: RandomNumberGenerator, infect: Callable) -> void:
	_context = context
	_rng = rng
	_infect = infect

## 规则索引来自同一解释器定义；目标类型按实际组件校验。
func dispatch(event: Dictionary, friends: Array[Plant000Base], enemies: Array[Character000Base]) -> void:
	var rule: Dictionary = event.rule
	var effect: int = int(rule.effect)
	var value: int = int(rule.value)
	if effect == 3: # SUN
		var slot: CardSlotBattle = _context.sun_slots()
		var amount: int = mini(SUN_LIMIT - _sun_total, value * 25)
		if slot != null and amount > 0:
			slot.sun_value += amount * (-1 if _rng.randf() < 0.28 and slot.sun_value >= amount else 1)
			_sun_total += amount
		return
	if effect == 5: # SPAWN
		_spawn()
		return
	var candidates: Array[Character000Base] = []
	match int(rule.target):
		4: # SELF
			var actor: Character000Base = rule.actor.get_ref() as Character000Base
			if is_instance_valid(actor): candidates.append(actor)
		0: candidates.assign(friends)
		1: candidates.assign(enemies)
		_:
			candidates.assign(friends)
			candidates.append_array(enemies)
	var eligible: Array[Character000Base] = []
	for actor: Character000Base in candidates:
		if not CharacterSkillTargetQuery.is_valid_unit(_context, actor, false):
			continue
		if int(rule.target) == 2 and actor.lane != int(event.lane):
			continue
		if int(rule.target) == 3 and actor.global_position.distance_to(event.point) > 220.0:
			continue
		if effect in [2, 8] and not actor is Zombie000Base:
			continue
		if effect in [4, 6, 7] and not actor is Plant000Base:
			continue
		eligible.append(actor)
	if eligible.is_empty():
		return
	var target: Character000Base = eligible[_rng.randi_range(0, eligible.size() - 1)]
	if _infect.is_valid() and _rng.randf() < 0.5:
		_infect.call(target, false)
	match effect:
		0: target.be_attacked_bullet(value * 140, BulletRegistry.AttackMode.Norm, true, false)
		1: target.hp_component.heal(maxi(1, roundi(target.hp_component.max_hp * value * 0.065)))
		2: CharacterSkillControlGateway.apply_deep_cold(_context, target as Zombie000Base, float(value), 1.0)
		4:
			if _shot_total < SHOT_LIMIT and Payload.bonus_shot(_context, target as Plant000Base, _rng):
				_shot_total += 1
		6:
			var health := target.hp_component as HpComponentPlant
			if health != null: health.grant_bonus_armor(value * 110, 1200)
		7: _relocate(target as Plant000Base)
		8:
			var zombie := target as Zombie000Base
			if Entities.ZOMBIES.has(int(zombie.zombie_type)) and not zombie.is_hypno and zombie.can_receive_negative_effects():
				zombie.be_hypno()

func _spawn() -> void:
	if _spawn_total >= SPAWN_LIMIT:
		return
	var cells: Array[PlantCell] = []
	for cell: PlantCell in _context.board.cells():
		if CharacterSkillTargetQuery.is_live_grid_cell(_context.board, cell) and cell.living_plants().is_empty():
			cells.append(cell)
	if cells.is_empty():
		return
	var cell: PlantCell = cells[_rng.randi_range(0, cells.size() - 1)]
	var species: int = Entities.PLANTS[_rng.randi_range(0, Entities.PLANTS.size() - 1)]
	var profile: PlantSpawnProfile = Entities.profile_for(species, null, _rng)
	var plant: Plant000Base = cell.create_plant(species as CharacterRegistry.PlantType, false, true, false, false, profile, PlantCell.PlacementOrigin.Spawned) if profile != null else null
	if plant != null:
		_spawn_total += 1
		_infect.call(plant, false)

func _relocate(plant: Plant000Base) -> void:
	if not is_instance_valid(plant) or not is_instance_valid(plant.plant_cell):
		return
	var cells: Array[PlantCell] = _context.board.cells()
	if cells.is_empty():
		return
	var offset: int = _rng.randi_range(0, cells.size() - 1)
	for i: int in range(mini(cells.size(), 12)):
		if plant.plant_cell.relocate_plant(plant, cells[(i + offset) % cells.size()]):
			return
