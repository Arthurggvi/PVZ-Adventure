## Cold-start and native resource ownership contracts. No player save mutations.
extends Node

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	for path: String in ConstLevelData.GameBgPathMap.values():
		assert(not ResourceLoader.has_cached(path), path)
	for paths: Array in ConstLevelData.PoolAssetPaths.values():
		for path: String in paths:
			assert(not ResourceLoader.has_cached(path), path)
	assert(not ResourceLoader.has_cached(ConstLevelData.FOG_SCENE_PATH))
	for path: String in BulletRegistry.battle_paths():
		assert(not ResourceLoader.has_cached(path), path)
	assert(ConstLevelData.environment_paths(ConstLevelData.GameBg.FrontDay, false, false).is_empty())
	assert(ConstLevelData.environment_paths(ConstLevelData.GameBg.FrontDay, true, false).size() == 1)
	assert(ConstLevelData.environment_paths(ConstLevelData.GameBg.Pool, true, false).size() == 4)
	assert(ConstLevelData.environment_paths(ConstLevelData.GameBg.Fog, true, true).size() == 5)
	for bg: ConstLevelData.GameBg in ConstLevelData.GameBg.values():
		var paths := ConstLevelData.environment_paths(bg, true, bg == ConstLevelData.GameBg.Fog)
		for path: String in paths:
			assert(ResourceLoader.exists(path), path)
	for type_: BulletRegistry.BulletType in BulletRegistry.BULLET_PATHS:
		var packed := Global.bullet_registry.get_bullet_scenes(type_)
		assert(packed != null and packed.resource_path == BulletRegistry.BULLET_PATHS[type_])
		var bullet := packed.instantiate()
		assert(bullet is Bullet000Base)
		bullet.free()
	assert(Global.bullet_registry._battle_scope._resources.is_empty())
	assert(Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Null) == null)
	print("NATIVE_RESIDENCY_PASS: cold cache, six environments, 17 projectile instances, no nonbattle lease")
	get_tree().quit(0)
