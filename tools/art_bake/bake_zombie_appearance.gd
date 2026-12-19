## 开发机图形进程离线编译；复用原生外观编译器、图集布局和关键帧，不重新绘制。
extends Node

const Catalog = preload("res://scripts/adventure/zombie_baked_catalog.gd")
const COMMON_INPUTS := [
	"res://assets/adventure/zombies/tier_art_map.json",
	"res://scripts/adventure/adventure_zombie_tier_art.gd",
	"res://scripts/adventure/adventure_zombie_tier_art_catalog.gd",
	"res://scripts/character/zombie/zombie_sprite_atlas.gd",
	"res://scripts/battle/texture_source_region.gd",
	"res://scripts/character/zombie/zombie_rig_specialization.gd",
	"res://scripts/resources/resource_body_change.gd",
	"res://scripts/autoload/global/character_registry.gd",
	"res://tools/art_bake/bake_zombie_appearance.gd",
]
var _sources: Dictionary = {}
var _entries: Dictionary = {}

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r4-bake"))
	assert(DisplayServer.get_name() != "headless")
	assert(OS.get_cmdline_user_args().has("--bake"))
	Global.save_service.stop_autosave()
	assert(DirAccess.make_dir_recursive_absolute(Catalog.ROOT) == OK)
	for species: int in Catalog.SPECIES:
		var path: String = CharacterRegistry.ZombieInfo[species][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]
		var scene: PackedScene = load(path)
		assert(scene != null)
		for tier: StringName in Catalog.TIERS:
			_bake(scene,species,tier)
			await get_tree().process_frame
	var file: FileAccess = FileAccess.open(Catalog.MANIFEST,FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify({"schema":Catalog.SCHEMA,"engine":str(Engine.get_version_info().string),"sources":_sources,"entries":_entries},"\t"))
	file.close()
	print("R4_OFFLINE_BAKE_PASS entries=",_entries.size()," inputs=",_sources.size())
	get_tree().quit(0)

func _bake(scene: PackedScene, species: int, tier: StringName) -> void:
	var actor: Zombie000Base = scene.instantiate()
	assert(actor != null and int(actor.zombie_type) == species)
	actor.curr_zombie_row_type = CharacterRegistry.ZombieRowType.Land
	var specialize: bool = AdventureZombieTierArt.can_specialize_land_rig(actor)
	var appearance: AdventureZombieTierArt.PreparedAppearance = AdventureZombieTierArt.prepare(actor,tier,true,specialize)
	var job: ZombieSpriteAtlas = appearance.pending_atlas
	var atlas: ImageTexture
	var cost: int = 0
	if job != null:
		while not job.advance(32*1024*1024):
			pass
		atlas = job.uploaded_texture()
		cost = job.bytes if atlas != null else 0
		job.release_work()
		appearance.pending_atlas = null
	# 原始纹理引用保留；实际原画和原动画资源仍是权威输入。
	var baked := Resource.new()
	baked.set_meta("properties",appearance.properties)
	baked.set_meta("libraries",appearance.libraries)
	baked.set_meta("land",appearance._land_rig_libraries)
	baked.set_meta("has_tier_art",appearance.has_tier_art)
	baked.set_meta("atlas",atlas)
	baked.set_meta("bytes",cost)
	baked.set_meta("scene",scene.resource_path)
	baked.set_meta("tier",str(tier))
	var identity: String = Catalog.key(species,tier)
	var path: String = Catalog.ROOT + identity + ".res"
	assert(ResourceSaver.save(baked,path,ResourceSaver.FLAG_COMPRESS) == OK)
	var inputs: Dictionary = {}
	for source: String in COMMON_INPUTS:
		_add_input(source,inputs)
	_collect_dependencies(scene.resource_path,inputs,{})
	for source: String in AdventureZombieTierArtCatalog.resource_paths(species,tier):
		_add_input(source,inputs)
	var list: Array = inputs.keys()
	list.sort()
	_entries[identity] = {"path":path,"scene":scene.resource_path,"tier":str(tier),"bytes":cost,"sha256":FileAccess.get_sha256(path),"inputs":list}
	print("BAKED ",identity," atlas_bytes=",cost," inputs=",list.size())
	actor.free()

## 引擎负责展开真实原生资源依赖；脚本不递归进入全局业务图，但直接场景脚本也参与摘要。
func _collect_dependencies(path: String, inputs: Dictionary, visited: Dictionary) -> void:
	if visited.has(path):
		return
	visited[path] = true
	_add_input(path,inputs)
	if path.get_extension() not in ["tscn","scn","tres","res"]:
		return
	for value: String in ResourceLoader.get_dependencies(path):
		var parts: PackedStringArray = value.split("::")
		var dependency: String = parts[-1]
		if dependency.begins_with("uid://"):
			var identity: int = ResourceUID.text_to_id(dependency)
			dependency = ResourceUID.get_id_path(identity)
		assert(dependency.begins_with("res://"),value)
		_collect_dependencies(dependency,inputs,visited)

func _add_input(path: String, inputs: Dictionary) -> void:
	assert(FileAccess.file_exists(path),path)
	inputs[path] = true
	if not _sources.has(path):
		_sources[path] = FileAccess.get_sha256(path)
	var sidecar: String = path + ".import"
	if FileAccess.file_exists(sidecar):
		inputs[sidecar] = true
		if not _sources.has(sidecar):
			_sources[sidecar] = FileAccess.get_sha256(sidecar)
