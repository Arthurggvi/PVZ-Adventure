## 离线加速器是可选资源，不因旧包、预算或未知形态改变原生出生。
extends Node
const Catalog = preload("res://scripts/adventure/zombie_baked_catalog.gd")
const Baked = preload("res://scripts/adventure/zombie_baked_appearance.gd")
const Plan = preload("res://scripts/ui/transitions/baked_zombie_resource_plan.gd")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r4-boundary"))
	Global.save_service.stop_autosave()
	var manifest: Dictionary = Catalog.read_manifest()
	assert(manifest.entries.size()==45)
	var path: String = CharacterRegistry.ZombieInfo[1][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]
	var row: Dictionary = manifest.entries["1_elite"]
	assert(Catalog.verify_sources(row,manifest.sources,{}))
	var stale: Dictionary = manifest.sources.duplicate()
	stale[row.inputs[0]] = "invalid"
	assert(not Catalog.verify_sources(row,stale,{}))
	var malformed: Dictionary = row.duplicate()
	malformed["inputs"] = [null, 3]
	assert(not Catalog.verify_sources(malformed,manifest.sources,{}))
	var bad: Dictionary = row.duplicate()
	bad.sha256 = "invalid"
	assert(not Catalog.verify_sources(bad,manifest.sources,{}))
	assert(Catalog.entry(999,&"elite",path).is_empty())
	assert(Catalog.entry(1,&"invalid",path).is_empty())
	assert(Catalog.entry(1,&"elite","res://wrong.tscn").is_empty())
	var scene: PackedScene = load(path)
	var actor: Zombie000Base = scene.instantiate()
	actor.curr_zombie_row_type = CharacterRegistry.ZombieRowType.Land
	var scheduler := ZombieUpdateScheduler.new()
	scheduler.set_atlas_budget(0)
	assert(Baked.load_for(actor,&"elite",scheduler,true)==null and not ResourceLoader.has_cached(row.path))
	assert(scheduler.atlas_usage().charged_bytes==0)
	scheduler.set_atlas_budget(int(row.bytes))
	if DisplayServer.get_name()=="headless":
		assert(Baked.load_for(actor,&"elite",scheduler,true)==null)
		assert(Plan.paths(AdventureStageCatalog.find_phase(AdventureStageCatalog.load_stage(1),StagePhaseDefinition.Kind.NORMAL)).is_empty())
	else:
		# Cold common types intentionally retain original path without explicit preparation.
		assert(Baked.load_for(actor,&"elite",scheduler)==null)
		var bundle: Resource = load(row.path)
		assert(scheduler.accept_baked_atlas(bundle.get_meta("atlas"),int(row.bytes)))
		assert(not scheduler.can_accept_baked_atlas(1))
		var appearance: AdventureZombieTierArt.PreparedAppearance = Baked.load_for(actor,&"elite",scheduler)
		assert(appearance!=null and appearance.pending_atlas==null)
		appearance.apply_to(actor,true)
		assert(scheduler.atlas_usage().charged_bytes==int(row.bytes))
		bundle=null
		appearance=null
		assert(scheduler.atlas_usage().charged_bytes==int(row.bytes))
	actor.free()
	assert(scheduler.atlas_usage().charged_bytes==0)
	scheduler.free()
	print("R4_BAKED_BOUNDARY_PASS")
	get_tree().quit(0)
