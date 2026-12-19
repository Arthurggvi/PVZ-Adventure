## Reuse the native factory, target layers and enemy registration at the original death footpoint.
extends RefCounted

static func spawn(manager: ZombieManager, lane: int, at: Vector2, weak: bool, allows_loot_drops: bool) -> Zombie000Base:
	if not manager.is_lane_open(lane) or not at.is_finite():
		return null
	var row: ZombieRow = manager.all_zombie_rows[lane]
	var parameters: Dictionary = {
		Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
		Zombie000Base.E_ZInitAttr.Lane: lane,
		Zombie000Base.E_ZInitAttr.CurrWave: -1,
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
		Zombie000Base.E_ZInitAttr.AllowsLootDrops: allows_loot_drops,
		Zombie000Base.E_ZInitAttr.IsMiniZombie: false,
		&"fungal_weak": weak,
		&"fungal_conversion": true,
	}
	# The corpse deliberately does not inherit the host's tier, equipment, or infection.
	return manager.create_norm_zombie(CharacterRegistry.ZombieType.Z044FungalBody,row,parameters,at)
