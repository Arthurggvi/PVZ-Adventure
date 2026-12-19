## 从磁盘重新载入45个离线资源，与运行时原生编译的真实结果逐字段比较。
extends Node

const Catalog = preload("res://scripts/adventure/zombie_baked_catalog.gd")
const Baked = preload("res://scripts/adventure/zombie_baked_appearance.gd")
const Compare = preload("res://tests/adventure/r4_baked_appearance_compare.gd")
var _results: Array[Dictionary] = []

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r4-baked-test"))
	assert(DisplayServer.get_name() != "headless")
	Global.save_service.stop_autosave()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	assert(args.size() >= 1)
	var limit: int = int(args[1]) if args.size() > 1 else 0
	for species: int in Catalog.SPECIES:
		if limit > 0 and species != limit:
			continue
		var path: String = CharacterRegistry.ZombieInfo[species][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]
		var scene: PackedScene = load(path)
		for tier: StringName in Catalog.TIERS:
			if not _compare(scene,species,tier):
				get_tree().quit(1)
				return
			await get_tree().process_frame
	var file: FileAccess = FileAccess.open(args[0],FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(_results)); file.close()
	print("R4_BAKED_EQUIVALENCE_PASS cases=",_results.size())
	get_tree().quit(0)

func _compare(scene: PackedScene,species: int,tier: StringName) -> bool:
	var left: Zombie000Base = scene.instantiate()
	var right: Zombie000Base = scene.instantiate()
	left.curr_zombie_row_type = CharacterRegistry.ZombieRowType.Land
	right.curr_zombie_row_type = CharacterRegistry.ZombieRowType.Land
	var specialize: bool = AdventureZombieTierArt.can_specialize_land_rig(left)
	var started: int = Time.get_ticks_usec()
	var original: AdventureZombieTierArt.PreparedAppearance = AdventureZombieTierArt.prepare(left,tier,true,specialize)
	var original_us: int = Time.get_ticks_usec()-started
	var job: ZombieSpriteAtlas = original.pending_atlas
	assert(job != null)
	while not job.advance(32*1024*1024):
		pass
	assert(job.uploaded_texture() != null)
	var bytes: int = job.bytes
	job.release_work()
	original.pending_atlas = null
	var scheduler := ZombieUpdateScheduler.new()
	started = Time.get_ticks_usec()
	var candidate: AdventureZombieTierArt.PreparedAppearance = Baked.load_for(right,tier,scheduler,true)
	assert(candidate != null,"baked load "+str(species)+" "+str(tier))
	candidate.apply_to(right,specialize)
	var candidate_us: int = Time.get_ticks_usec()-started
	assert(candidate.pending_atlas == null)
	assert(scheduler.atlas_usage().resident_bytes == bytes)
	var result: Dictionary = Compare.new().compare(original,candidate,left,right)
	result["species"] = species
	result["tier"] = str(tier)
	result["original_prepare_us"] = original_us
	result["baked_load_apply_us"] = candidate_us
	result["atlas_bytes"] = bytes
	_results.append(result)
	print("R4_CASE ",species," ",tier," ",result.passed," fields=",result.fields," original_us=",original_us," baked_us=",candidate_us," mismatches=",result.mismatch_count)
	if not result.passed:
		print(JSON.stringify(result.errors))
		push_error("baked semantic mismatch")
	# 退役场景资源不会被元数据目录永久持有。
	right.free()
	candidate = null
	assert(scheduler.atlas_usage().resident_bytes == 0,"last atlas reference released")
	scheduler.free()
	left.free()
	return result.passed
