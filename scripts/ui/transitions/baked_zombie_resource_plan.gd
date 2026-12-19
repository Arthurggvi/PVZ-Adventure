## 仅首个实际波段的高概率组合进入已有入战预热；不用全物种/全等阶填充显存。
extends RefCounted

const Catalog = preload("res://scripts/adventure/zombie_baked_catalog.gd")
const MAX_BUNDLES := 4
const MAX_TEXTURE_BYTES := 4 * 1024 * 1024

static func paths(phase: StagePhaseDefinition) -> PackedStringArray:
	var result := PackedStringArray()
	if DisplayServer.get_name() == "headless" or phase == null or phase.wave_profile == null:
		return result
	var first: WaveBandDefinition
	for band: WaveBandDefinition in phase.wave_profile.bands:
		if band != null and (first == null or band.first_wave < first.first_wave):
			first = band
	if first == null:
		return result
	var choices: Array[Dictionary] = []
	for species: int in first.zombie_weights:
		if int(first.zombie_weights[species]) <= 0 or not Catalog.SPECIES.has(species):
			continue
		var tiers: Dictionary = first.species_tier_weights.get(species,first.tier_weights)
		var total: float = 0.0
		for weight: Variant in tiers.values():
			total += maxf(0.0,float(weight))
		if total <= 0.0:
			continue
		for tier: Variant in tiers:
			var score: float = float(first.zombie_weights[species]) * float(tiers[tier]) / total
			if score > 0.0:
				choices.append({"species":species,"tier":StringName(tier),"score":score})
	choices.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.score > b.score)
	var reserved: int = 0
	for choice: Dictionary in choices:
		if result.size() >= MAX_BUNDLES:
			break
		var path: String = CharacterRegistry.ZombieInfo[choice.species][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]
		var row: Dictionary = Catalog.entry(choice.species,choice.tier,path)
		if row.is_empty() or int(row.bytes) <= 0 or reserved + int(row.bytes) > MAX_TEXTURE_BYTES:
			continue
		result.append(row.path)
		reserved += int(row.bytes)
	return result
