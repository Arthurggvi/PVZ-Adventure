## 对照真实植物场景的原生攻击组件、开放生成回退及阶段租约路径差集。
extends Node

const Plan = preload("res://scripts/ui/transitions/battle_projectile_plan.gd")
const BattlePlan = preload("res://scripts/ui/transitions/battle_resource_plan.gd")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var count := 0
	for species: int in Plan.BASE_PAYLOADS:
		var packed: PackedScene = Global.character_registry.get_plant_info(species, CharacterRegistry.PlantInfoAttribute.PlantScenes)
		assert(packed != null, str(species))
		var plant: Node = packed.instantiate()
		var paths: PackedStringArray = Plan.paths([{"plant_type": species}])
		for child: Node in plant.find_children("*", "", true, false):
			if child is AttackComponentBulletBase:
				assert(paths.has(BulletRegistry.BULLET_PATHS.get(child.attack_bullet_type, "")), "missing payload for %d: %d" % [species, child.attack_bullet_type])
		plant.free()
		count += 1
	var pea: String = BulletRegistry.BULLET_PATHS[1]
	var fire: String = BulletRegistry.BULLET_PATHS[6]
	var ball: String = BulletRegistry.BULLET_PATHS[13]
	var closed: PackedStringArray = Plan.paths([{"plant_type":1}, {"plant_type":2}])
	assert(closed.size() == 2 and closed.has(pea) and closed.has(ball))
	assert(Plan.paths([{"plant_type":6}, {"plant_type":23}]).has(fire))
	assert(Plan.paths([{"plant_type":35}]).has(BulletRegistry.BULLET_PATHS[11]))
	for card: Dictionary in [{"plant_type":23,"promotion_4":"promotion_torchwood_loki"}, {"plant_type":12,"promotion_4":"promotion_grave_living"}, {"plant_type":10,"promotion_3":"promotion_sunshroom_moonlight"}, {"plant_type":55}]:
		assert(Plan.paths([card]) == BulletRegistry.battle_paths())
	assert(Plan.paths([{"plant_type":1}], [8, 15]).has(BulletRegistry.BULLET_PATHS[15]))
	var old: StagePhaseDefinition = _phase(StagePhaseDefinition.Kind.NORMAL, [1,2,3])
	var next: StagePhaseDefinition = _phase(StagePhaseDefinition.Kind.NIGHTMARE, [1,5])
	var cone: String = CharacterRegistry.ZombieInfo[3][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]
	var norm: String = CharacterRegistry.ZombieInfo[1][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]
	var phases: Array[StagePhaseDefinition] = [old,next]
	assert(BattlePlan.retired_enemy_paths(old, phases, next.kind, PackedStringArray()) == PackedStringArray([cone]))
	assert(BattlePlan.retired_enemy_paths(old, phases, next.kind, PackedStringArray([cone])).is_empty())
	next.boss_encounters.append(BossEncounterDefinition.new())
	assert(BattlePlan.retired_enemy_paths(old, phases, next.kind, PackedStringArray()).is_empty())
	next.boss_encounters.clear()
	var special: StagePhaseDefinition = _phase(StagePhaseDefinition.Kind.NIGHTMARE, [1,24])
	phases = [old,special]
	assert(BattlePlan.retired_enemy_paths(old, phases, special.kind, PackedStringArray()).is_empty())
	# 真正租约的释放不干涉本地强引用和复用；旧战场不得释放新战场。
	var owner := Node.new()
	add_child(owner)
	var resource: PackedScene = load(cone)
	Global.character_registry.retain_prepared_battle(owner, [resource, load(norm)])
	Global.character_registry.release_completed_enemy_roots(owner, PackedStringArray([cone, "res://scenes/main/00Bootstrap.tscn"]))
	assert(not Global.character_registry._battle_scope._resources.has(cone))
	assert(Global.character_registry._battle_scope._resources.has(norm))
	assert(resource.can_instantiate())
	owner.free()
	assert(Global.character_registry._battle_scope._resources.is_empty())
	print("RESOURCE_DEPENDENCY_PASS: ",count," native plants; open branches; phase closure; scoped release")
	get_tree().quit(0)

## 构建仅供路径计算的明确波段，不修改正式资源。
func _phase(kind: StagePhaseDefinition.Kind, species: Array) -> StagePhaseDefinition:
	var phase := StagePhaseDefinition.new()
	phase.kind = kind
	var band := WaveBandDefinition.new()
	band.first_wave = 1
	band.last_wave = 2
	for id: int in species:
		band.zombie_weights[id] = 1
	band.tier_weights[&"base"] = 1
	var profile := WaveProfile.new()
	profile.wave_count = 2
	profile.bands.append(band)
	phase.wave_profile = profile
	return phase
