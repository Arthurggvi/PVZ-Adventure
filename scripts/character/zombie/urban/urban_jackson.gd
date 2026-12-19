extends Zombie009Jackson

const Dance = preload("res://scripts/character/zombie/urban/urban_dance_status.gd")
const Art = preload("res://scripts/character/zombie/urban/urban_visual_fx.gd")
var _entourage: Array[WeakRef] = []

func ready_norm() -> void:
	dance_manager_replaced.connect(_configure_city_summon)
	super.ready_norm()

func _configure_city_summon(manager: JacksonManager) -> void:
	manager.configure_summon_callbacks(_needs_entourage, _summon_entourage)

func _needs_entourage() -> bool:
	_prune_entourage()
	return _entourage.size() < 4

func _prune_entourage() -> void:
	for i in range(_entourage.size() - 1, -1, -1):
		var member := _entourage[i].get_ref() as Zombie000Base
		if not is_instance_valid(member) or member.is_death or member.is_queued_for_deletion() or member.is_hypno != is_hypno:
			_entourage.remove_at(i)

func _summon_entourage() -> bool:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(self) or is_death:
		return false
	var manager: ZombieManager = game.zombie_manager
	_prune_entourage()
	var rows: Array[int] = [lane]
	for candidate: int in [lane - 1, lane + 1]:
		if manager.is_lane_open(candidate) and manager.all_zombie_rows[candidate].zombie_row_type == curr_zombie_row_type:
			rows.append(candidate)
	var width: float = game.board.cell_width_at(global_position, lane)
	var forward: float = 1.0 if is_hypno else -1.0
	var made := false
	for index in range(_entourage.size(), 4):
		var row: int = rows[index % rows.size()]
		var at := Vector2(global_position.x + forward * width * (0.55 + 0.65 * floorf(float(index) / rows.size())), manager.all_zombie_rows[row].zombie_create_position.global_position.y)
		var attrs := {
			E_ZInitAttr.CharacterInitType: E_CharacterInitType.IsNorm,
			E_ZInitAttr.Lane: row,
			E_ZInitAttr.CurrWave: curr_wave,
			E_ZInitAttr.ParticipatesNaturalRefresh: participates_natural_refresh,
			E_ZInitAttr.AllowsLootDrops: allows_loot_drops,
			E_ZInitAttr.StartsHypnotized: is_hypno,
		}
		var dancer: Zombie000Base = manager.create_norm_zombie(CharacterRegistry.ZombieType.Z047UrbanDancer, manager.all_zombie_rows[row], attrs, at, _independent_dancer, inherited_child_modifier())
		if is_instance_valid(dancer):
			_entourage.append(weakref(dancer))
			made = true
	if made:
		Art.flash(self, Vector2(-21.0 if not is_hypno else 21.0, -86.0), Color(0.82, 0.95, 1.0), 0.68)
		for actor: Zombie000Base in manager.all_zombies_1d.duplicate():
			if is_instance_valid(actor):
				Dance.apply(actor)
	return made

func _independent_dancer(dancer: Zombie010Dancer) -> void:
	dancer.init_independent_reinforcement()
