## 全物种转职外观生命周期；使用正式卡目录、角色场景、适配器和视觉复制入口。
extends Node

const Catalog = preload("res://scripts/adventure/plant_art/promotion_art_catalog.gd")
const Snapshot = preload("res://scripts/adventure/plant_art/visual_snapshot.gd")
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
const Spatial = preload("res://scripts/adventure/plant_art/promotion_spatial_binding.gd")
const SEQUENCE: Array[int] = [0, 1, 2, 3, 4, 4, 2, 0, 3, 0]
var _failures: int = 0
var _static_count: int = 0
var _dynamic_count: int = 0
var _copies: int = 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	if not ok:
		_failures += 1
		printerr("PROMOTION_VISUAL_FAIL ", message)
	return ok

## 签名只比较当前可见画片的资源、相对姿态和材质类型，不比较独立资源实例身份。
func _signature(root: Node2D, item: Node, result: Dictionary) -> void:
	if item is CanvasItem and not item.visible:
		return
	if item is Sprite2D and item.texture != null and item.self_modulate.a > 0.0:
		var sprite := item as Sprite2D
		var texture_key: Variant = sprite.texture.resource_path
		if sprite.texture is AtlasTexture:
			texture_key = [sprite.texture.atlas.resource_path, sprite.texture.region]
		var surface: String = sprite.material.shader.resource_path if sprite.material is ShaderMaterial and sprite.material.shader != null else ""
		result[str(root.get_path_to(sprite))] = [texture_key, sprite.transform, sprite.get_rect(), sprite.self_modulate, sprite.modulate, surface]
	for child: Node in item.get_children():
		_signature(root, child, result)

## Node2D 的分解/重组存在浮点舍入；位置差小于十万分之一像素且其它绘制属性必须完全相同。
func _same_visual(first: Dictionary, second: Dictionary) -> bool:
	if first.size() != second.size():
		return false
	for key: String in first:
		if not second.has(key):
			return false
		var a: Array = first[key]
		var b: Array = second[key]
		var pose_a: Transform2D = a[1]
		var pose_b: Transform2D = b[1]
		if (pose_a.origin - pose_b.origin).length() > 0.00001 \
				or (pose_a.x - pose_b.x).length() > 0.00001 or (pose_a.y - pose_b.y).length() > 0.00001:
			return false
		for index: int in [0, 2, 3, 4, 5]:
			if a[index] != b[index]:
				return false
	return true

## 任意静态外观及残像中都不允许出现脚本、动画播放器或配饰驱动。
func _pure(node: Node) -> bool:
	if node.get_script() != null or node.has_meta(Pose.DRIVER_META) or node is AnimationMixer or node is Timer or node is RemoteTransform2D:
		return false
	for child: Node in node.get_children():
		if not _pure(child):
			return false
	return true

func _count(node: Node) -> int:
	var total: int = 1
	for child: Node in node.get_children():
		total += _count(child)
	return total

func _static_matrix(species: int) -> void:
	var reference: ResourceCardReference = ResourceCardReference.create(ResourceCardReference.CardType.Plant, species)
	var preview: Node2D = AllCards.create_static_preview(reference, 0)
	if not _check(preview != null, "static template %d" % species):
		return
	add_child(preview)
	var counts: Dictionary = {}
	for rank: int in SEQUENCE:
		var label: String = "%d/%d" % [species, rank]
		if not _check(Catalog.apply_preview(preview, species, rank), "static apply " + label):
			continue
		var fresh: Node2D = AllCards.create_static_preview(reference, rank)
		if not _check(fresh != null, "fresh " + label):
			continue
		add_child(fresh)
		var old_sig: Dictionary = {}
		var new_sig: Dictionary = {}
		_signature(preview, preview, old_sig)
		_signature(fresh, fresh, new_sig)
		_check(old_sig == new_sig, "static fresh/rebind equivalence " + label)
		_check(_pure(preview) and _pure(fresh), "static driver isolation " + label)
		if counts.has(rank):
			_check(_count(preview) == counts[rank], "static stable count " + label)
		counts[rank] = _count(preview)
		var frozen: Node2D = Snapshot.capture(preview)
		add_child(frozen)
		var frozen_sig: Dictionary = {}
		_signature(frozen, frozen, frozen_sig)
		_check(_pure(frozen) and _same_visual(frozen_sig, old_sig), "snapshot visual equivalence " + label)
		frozen.free()
		fresh.free()
		_static_count += 1
	preview.free()
	await get_tree().process_frame

func _dynamic_matrix(species: int) -> void:
	var scene: PackedScene = Global.character_registry.get_plant_scene(species)
	if not _check(scene != null, "registered scene %d" % species):
		return
	var plant: Plant000Base = scene.instantiate() as Plant000Base
	if not _check(plant != null, "native plant %d" % species):
		return
	plant.character_init_type = Character000Base.E_CharacterInitType.IsShow
	plant.plant_type = species as CharacterRegistry.PlantType
	plant.is_idle = true
	plant.is_show = true
	var body := plant.get_node_or_null(^"Body/BodyCorrect") as Node2D
	if not _check(body != null, "native body %d" % species):
		plant.free()
		return
	_check(Catalog.apply_body(body, species, 4), "before-tree assembly %d" % species)
	add_child(plant)
	await get_tree().process_frame
	var counts: Dictionary = {}
	var frozen: Node2D
	var survivor: Node2D
	for rank: int in SEQUENCE:
		var label: String = "%d/%d" % [species, rank]
		if not _check(Catalog.apply_body(body, species, rank), "dynamic apply " + label):
			continue
		await get_tree().process_frame
		var size: int = _count(plant) # 计入身体外的动画宿主及其姿态驱动。
		if counts.has(rank):
			_check(size == counts[rank], "dynamic stable count " + label)
		counts[rank] = size
		if frozen != null:
			frozen.free()
		frozen = Snapshot.capture(plant.body)
		var source_sig: Dictionary = {}
		var copy_sig: Dictionary = {}
		_signature(plant.body, plant.body, source_sig)
		_signature(frozen, frozen, copy_sig)
		_check(_pure(frozen) and _same_visual(source_sig, copy_sig), "dynamic snapshot pure and equivalent " + label)
		if rank == 4 and survivor == null:
			survivor = Snapshot.capture(plant.body)
			add_child(survivor)
		_copies += 1
		_dynamic_count += 1
	plant.free()
	if survivor != null:
		var before: Dictionary = {}
		_signature(survivor, survivor, before)
		survivor.position += Vector2(73.0, -21.0)
		await get_tree().process_frame
		var after: Dictionary = {}
		_signature(survivor, survivor, after)
		# 移动只改变快照根；画片相对姿态必须仍然冻结。
		_check(_pure(survivor) and _same_visual(before, after), "promoted snapshot survives source %d" % species)
		survivor.free()
	if frozen != null:
		add_child(frozen)
		frozen.position += Vector2(100.0, 40.0)
		await get_tree().process_frame
		_check(is_instance_valid(frozen) and _pure(frozen), "survives original deletion %d" % species)
		frozen.free()

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("promotion-visual-audit"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var species_list: Array = Catalog.ADAPTERS.keys()
	species_list.sort()
	for species: int in species_list:
		await _static_matrix(species)
		await _dynamic_matrix(species)
		print("PROMOTION_VISUAL_SPECIES ", species, " failures=", _failures)
	print("PROMOTION_VISUAL_RESULT species=", species_list.size(), " static=", _static_count,
		" dynamic=", _dynamic_count, " copies=", _copies, " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
