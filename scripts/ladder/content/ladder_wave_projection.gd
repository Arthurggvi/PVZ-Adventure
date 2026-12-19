## Materialize the frozen short encounter from calibrated content.
extends RefCounted
class_name LadderWaveProjection

const Catalog = preload("res://scripts/ladder/content/ladder_calibrated_catalog.gd")

static func build(source: WaveProfile, floor: LadderFloorDefinition, data: Dictionary) -> WaveProfile:
	if source == null or floor == null or floor.waves not in [5, 10]:
		return null
	var profile := WaveProfile.new()
	profile.profile_id = StringName("%s.ladder_%d" % [source.profile_id, floor.number])
	profile.wave_count = floor.waves
	if floor.waves == 10:
		profile.flag_waves.append(5)
	profile.use_classic_spawn_timing = true
	profile.classic_opening_protection = true
	profile.classic_opening_seconds = 5.0
	profile.wave_interval_multiplier = float(data.interval)
	profile.max_zombies_per_wave = int(data.capacity)
	for record: Dictionary in data.waves:
		var band := WaveBandDefinition.new()
		band.first_wave = int(record.wave)
		band.last_wave = band.first_wave
		band.band_id = StringName("%s.%d" % [profile.profile_id, band.first_wave])
		band.minimum_regular_power = int(record.minimum_regular_power)
		band.zombie_weights.assign(Catalog.integers(record.species))
		band.tier_weights.assign(Catalog.tiers(record.tiers))
		band.bonus_tier_weights.assign(Catalog.tiers(record.bonus_tiers))
		var armor: Array = record.rocket_armor_weights
		band.rocket_armor_weights = Vector3i(int(armor[0]), int(armor[1]), int(armor[2]))
		for species in record.species_tiers:
			band.species_tier_weights[int(species)] = Catalog.tiers(record.species_tiers[species])
		profile.bands.append(band)
		for group_data: Dictionary in record.groups:
			var group := WaveSpawnGroup.new()
			group.wave = band.first_wave
			group.row = int(group_data.row)
			group.count_range = Vector2i(int(group_data.min), int(group_data.max))
			group.zombie_weights.assign(Catalog.integers(group_data.species))
			group.tier_weights.assign(Catalog.tiers(group_data.tiers))
			profile.scheduled_spawns.append(group)
	profile.bonus_zombie_type = int(data.bonus_species) as CharacterRegistry.ZombieType
	profile.bonus_live_cap = int(data.bonus_live_cap)
	for count in data.bonus_counts:
		profile.bonus_wave_counts.append(int(count))
	if not profile.bonus_wave_counts.is_empty():
		profile.bonus_first_wave_count = profile.bonus_wave_counts[0]
		profile.bonus_final_wave_count = maxi(profile.bonus_first_wave_count, profile.bonus_wave_counts[-1])
	for number in data.bonus_fixed_rows:
		profile.bonus_fixed_row_waves.append(int(number))
	if not profile.validate(AdventureZombieTierCatalog.tier_ids()).is_empty():
		return null
	if not AdventureWavePlanner.validate_affordability(profile, 1, AdventureZombieTierCatalog.threat_costs()).is_empty():
		return null
	return profile

## [param source] 的阶段总波数映射到 [param wave] / [param count] 的关键节点，旗帜采样原生旗帜波。
static func sample_wave(source: WaveProfile, wave: int, count: int) -> int:
	if wave == count:
		return source.wave_count
	if wave % 5 == 0:
		var flags: Array[int] = source.flag_wave_numbers() # 原生最终旗也包含在列表中。
		return flags[clampi(floori(float(flags.size()) * wave / count) - 1, 0, flags.size() - 1)]
	return clampi(1 + roundi(float(wave - 1) * (source.wave_count - 1) / (count - 1)), 1, source.wave_count)

## [param original_wave] 的特色组映射到 [param wave]；显式行、物种和原生等阶上限保留，数量缩小。
static func _append_groups(source: WaveProfile, profile: WaveProfile, original_wave: int,
		wave: int, tiers: Dictionary[StringName, int]) -> void:
	var remaining: int = mini(8, profile.max_zombies_per_wave - 1) # 每波为随机池保留名额。
	var is_flag: bool = wave % 5 == 0 # 单双旗一致的边界。
	for original: WaveSpawnGroup in source.scheduled_spawns:
		if original == null or remaining < 1:
			continue
		var projected_wave: int = clampi(ceili(float(original.wave) * profile.wave_count / source.wave_count), 1, profile.wave_count) # 狭窄特色组不因采样丢失。
		var active: bool = original.wave <= original_wave and original_wave <= original.end_wave()
		if not active and projected_wave != wave:
			continue
		var group := WaveSpawnGroup.new() # 不复制主线组的长波范围。
		group.wave = wave
		group.row = original.row
		group.zombie_weights = original.zombie_weights.duplicate()
		if not is_flag:
			group.zombie_weights.erase(CharacterRegistry.ZombieType.Z002Flag)
		if group.zombie_weights.is_empty():
			continue
		group.tier_weights = LadderTierPolicy.capped(tiers, original.tier_weights)
		var count: int = mini(remaining, maxi(1, ceili(float(original.count_range.y) * 0.5))) # 批次缩减不消耗随机池预算。
		group.count_range = Vector2i(mini(count, original.count_range.x), count)
		profile.scheduled_spawns.append(group)
		remaining -= count
