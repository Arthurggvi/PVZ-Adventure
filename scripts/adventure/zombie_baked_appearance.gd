## 离线资源接纳器；使用现有 PreparedAppearance 和弱图集账本，不拥有第二份缓存。
extends RefCounted

const Catalog = preload("res://scripts/adventure/zombie_baked_catalog.gd")

## [param zombie] 必须是尚未进入战斗树的原生演员；失败不修改演员/缓存/额度。
static func load_for(zombie: Zombie000Base, tier: StringName,
		scheduler: ZombieUpdateScheduler, allow_cold: bool = false) -> AdventureZombieTierArt.PreparedAppearance:
	if zombie == null or zombie.is_inside_tree() or zombie.is_show or zombie.is_mini_zombie or zombie.is_death \
			or zombie.character_init_type != Character000Base.E_CharacterInitType.IsNorm or not is_instance_valid(scheduler):
		return null
	if DisplayServer.get_name() == "headless":
		return null
	var species: int = int(zombie.zombie_type)
	if not Catalog.SPECIES.has(species) or (tier != &"" and not Catalog.TIERS.has(tier)):
		return null
	var bundle_path: String = Catalog.ROOT + Catalog.key(species,tier) + ".res"
	var bundle: Resource = ResourceLoader.get_cached_ref(bundle_path)
	# 实战路径只接纳已预热的包，禁止为离线编译同步冷读。
	if bundle == null and (not allow_cold or not scheduler.can_pack_sprites()):
		return null
	var row: Dictionary = Catalog.entry(species,tier,zombie.scene_file_path)
	if row.is_empty():
		return null
	if bundle == null:
		if not scheduler.can_accept_baked_atlas(int(row.bytes)):
			return null
		bundle = load(row.path) # 只读取已离线编译的完整资源，不扫描动画或合图。

	if bundle == null or bundle.get_meta("scene","") != zombie.scene_file_path or bundle.get_meta("tier","") != str(row.tier):
		return null
	var properties: Variant = bundle.get_meta("properties",null)
	var libraries: Variant = bundle.get_meta("libraries",null)
	var land: Variant = bundle.get_meta("land",null)
	var atlas: ImageTexture = bundle.get_meta("atlas",null) as ImageTexture
	var cost: int = int(bundle.get_meta("bytes",0))
	if not properties is Dictionary or not libraries is Dictionary or not land is Dictionary or cost != int(row.bytes) \
			or not _compatible(zombie,properties,libraries) or not _compatible(zombie,{},land):
		return null
	if not scheduler.accept_baked_atlas(atlas,cost):
		return null
	var result := AdventureZombieTierArt.PreparedAppearance.new()
	# Resource metadata may deserialize a nested typed Array/Dictionary as untyped.
	# Reconstruct only the existing actor's typed containers; never share a mutable container with the recipe.
	for path: NodePath in properties:
		var fields: Dictionary = {}
		var node: Node = zombie.get_node(path)
		for field: StringName in properties[path]:
			fields[field] = _typed_value(node.get(field),properties[path][field])
		result.properties[path] = fields
	result.libraries.assign(libraries)
	result._land_rig_libraries.assign(land)
	result.has_tier_art = bool(bundle.get_meta("has_tier_art",false))
	# pending_atlas 保持空；切片及共享动画已由开发机完成。
	return result

## 来源哈希之外，仍逐节点核对实际根与播放器的绑定合同；不改变任何实例状态。
static func _compatible(zombie: Zombie000Base, properties: Dictionary, libraries: Dictionary) -> bool:
	for path: Variant in properties:
		if not path is NodePath or path.is_absolute() or not properties[path] is Dictionary:
			return false
		var node: Node = zombie.get_node_or_null(path)
		if node == null:
			return false
		for field: Variant in properties[path]:
			if not field is StringName or not field in node:
				return false
	for path: Variant in libraries:
		if not path is NodePath or path.is_absolute() or not libraries[path] is Dictionary:
			return false
		var player: AnimationPlayer = zombie.get_node_or_null(path) as AnimationPlayer
		if player == null:
			return false
		for name: Variant in libraries[path]:
			if not name is StringName or not player.has_animation_library(name) or not libraries[path][name] is AnimationLibrary:
				return false
	return true

## 保留原字段的类型约束及层次结构；Resource 本身保持只读共享。
static func _typed_value(original: Variant, value: Variant) -> Variant:
	if original is Array and value is Array:
		var result: Array = original.duplicate()
		result.clear()
		for index: int in value.size():
			result.append(_typed_value(original[index],value[index]) if index < original.size() else value[index])
		return result
	if original is Dictionary and value is Dictionary:
		var result: Dictionary = original.duplicate()
		result.clear()
		for key: Variant in value:
			result[key] = _typed_value(original.get(key),value[key])
		return result
	return value
