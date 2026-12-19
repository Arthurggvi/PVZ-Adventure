## Encounter-local enemy budget. Tracks registered enemies, not attempted spawns.
## Mandatory transition formations reserve space before optional aid can spend it.
extends RefCounted

const TOKEN := &"ladder_formation_token"
const GIANT := CharacterRegistry.ZombieType.Z024Gargantuar
const IMP := CharacterRegistry.ZombieType.Z025Imp
var _manager: ZombieManager
var _total_limit: int
var _live_limit: int
var _spent: int = 0
var _mandatory: int = 0
var _tier: StringName = &"elite"
var _pending: Dictionary = {}
var _children: Dictionary = {}
var _next_token: int = 1

func _init(manager: ZombieManager, config: Dictionary, natural: LadderContinuousSpawnDefinition, lanes: int) -> void:
	_manager = manager
	# Keep the observed low-floor support envelope, including the White Duke's native revival.
	_total_limit = maxi(40, ceili(float(config.total) * 1.2))
	_live_limit = maxi(1, int(config.live))
	_tier = StringName(config.giant_tier)
	if int(config.formation_count) > 0:
		var batch: int = maxi(1, lanes) * (cost(GIANT, _tier) + cost(IMP, _tier))
		_mandatory = batch
		# One optional skill batch and the mandatory takeover each have real capacity.
		# The audited nominal budget was smaller than the skill's indivisible cost.
		_total_limit = maxi(_total_limit, 2 * batch + maxi(12, natural.batch_power))
		_live_limit = maxi(_live_limit, 2 * batch)
	manager.signal_zombie_created.connect(_registered)

static func cost(species: int, tier: StringName) -> int:
	var entry: Dictionary = AdventureZombieTierCatalog.DEFINITIONS.get(tier, AdventureZombieTierCatalog.DEFINITIONS[&"base"])
	return maxi(1, ceili(float(CharacterRegistry.ZombieSpawnPower.get(species, 1)) * float(entry.threat)))

func _held() -> int:
	var total: int = _mandatory
	for record: Dictionary in _pending.values():
		total += int(record.left) * (int(record.root) + int(record.child))
	for amount: int in _children.values():
		total += amount
	return total

func _live() -> int:
	var total: int = 0
	if not is_instance_valid(_manager):
		return total
	for enemy: Zombie000Base in _manager.all_zombies_1d:
		if is_instance_valid(enemy) and not enemy.is_death and not enemy.is_hypno and not enemy.is_queued_for_deletion():
			total += cost(enemy.zombie_type, enemy.adventure_tier_id)
	return total

func _fits(amount: int) -> bool:
	return _spent + _held() + amount <= _total_limit and _live() + _held() + amount <= _live_limit

## Preflight for native skill call sites; factory admission remains authoritative.
func permits(_owner: ZombieManager, species: int, tier: StringName) -> bool:
	return _fits(cost(species, tier))

## Reserve an entire prepared formation before its first actor enters the tree.
func reserve(species: int, tier: StringName, count: int, mandatory: bool) -> int:
	if count <= 0 or species != GIANT or tier != _tier:
		return -1
	var root: int = cost(species, tier)
	var child: int = cost(IMP, tier)
	var amount: int = count * (root + child)
	var previous: int = _mandatory
	if mandatory:
		if _mandatory < amount:
			return -1
		_mandatory = 0
	if not _fits(amount):
		_mandatory = previous
		return -1
	var token: int = _next_token
	_next_token += 1
	_pending[token] = {"species": species, "tier": tier, "left": count, "root": root, "child": child}
	return token

## Refund only unregistered roots and their child reserve. Registered births stay spent.
func release(token: int) -> void:
	_pending.erase(token)

func admit(zombie: Zombie000Base) -> bool:
	var token: int = int(zombie.get_meta(TOKEN, 0))
	if token > 0:
		var row: Dictionary = _pending.get(token, {})
		return not row.is_empty() and int(row.left) > 0 and int(row.species) == int(zombie.zombie_type) and row.tier == zombie.adventure_tier_id
	var amount: int = cost(zombie.zombie_type, zombie.adventure_tier_id)
	if zombie.zombie_type == IMP and int(_children.get(zombie.adventure_tier_id, 0)) >= amount:
		return true
	return _fits(amount)

func _registered(zombie: Zombie000Base) -> void:
	if zombie.is_hypno:
		return
	var amount: int = cost(zombie.zombie_type, zombie.adventure_tier_id)
	_spent += amount
	var token: int = int(zombie.get_meta(TOKEN, 0))
	if token > 0 and _pending.has(token):
		var record: Dictionary = _pending[token]
		record.left = int(record.left) - 1
		_children[record.tier] = int(_children.get(record.tier, 0)) + int(record.child)
		zombie.remove_meta(TOKEN)
	elif zombie.zombie_type == IMP:
		var tier: StringName = zombie.adventure_tier_id
		_children[tier] = maxi(0, int(_children.get(tier, 0)) - amount)

## Small diagnostic snapshot, never stored in the player archive.
func snapshot() -> Dictionary:
	return {"spent": _spent, "live": _live(), "held": _held(), "total_limit": _total_limit, "live_limit": _live_limit}
