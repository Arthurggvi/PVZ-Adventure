## Adversarial tests for static visual ownership, before-tree coordinates and GPU equivalence.
extends Node

const Catalog = preload("res://scripts/adventure/plant_art/promotion_art_catalog.gd")
const Snapshot = preload("res://scripts/adventure/plant_art/visual_snapshot.gd")
const Spatial = preload("res://scripts/adventure/plant_art/promotion_spatial_binding.gd")
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
var _failures: int = 0
var _gpu_checks: int = 0
var _view: SubViewport

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("VISUAL_CONTRACT_FAIL ", label)

func _make_plant(species: int) -> Plant000Base:
	var plant := Global.character_registry.get_plant_scene(species).instantiate() as Plant000Base
	plant.character_init_type = Character000Base.E_CharacterInitType.IsShow
	plant.plant_type = species as CharacterRegistry.PlantType
	plant.is_show = true
	plant.is_idle = true
	return plant

## A new spatial material must have a basis even before the scene is attached.
func _pre_tree() -> void:
	for species: int in [50, 52]:
		var plant: Plant000Base = _make_plant(species)
		plant.position = Vector2(34, 81)
		var body: Node2D = plant.get_node(^"Body/BodyCorrect")
		_check(Catalog.apply_body(body, species, 4), "pre-tree equip %d" % species)
		var copy: Node2D = Snapshot.capture(plant.get_node(^"Body"))
		var local_count: int = 0
		for node: Node in copy.find_children("*", "Sprite2D", true, false):
			var material := (node as Sprite2D).material as ShaderMaterial
			if material != null and material.shader.resource_path in Spatial.SHADERS:
				_check(material.get_shader_parameter(&"local_basis") == true, "pre-tree local basis %d" % species)
				local_count += 1
		_check(local_count > 0, "pre-tree painted pieces %d" % species)
		copy.free()
		plant.free()

## Verify instance uniforms are frozen rather than silently taking shader defaults.
func _instance_parameters() -> void:
	for species: int in [17, 20, 22, 16]:
		var plant: Plant000Base = _make_plant(species)
		var body: Node2D = plant.get_node(^"Body/BodyCorrect")
		_check(Catalog.apply_body(body, species, 4), "instance equip %d" % species)
		add_child(plant)
		var copy: Node2D = Snapshot.capture(plant.body)
		for node: Node in plant.body.find_children("*", "Sprite2D", true, false):
			var sprite := node as Sprite2D
			var replica := copy.get_node_or_null(plant.body.get_path_to(sprite)) as Sprite2D
			if replica == null:
				continue
			for info: Dictionary in sprite.get_property_list():
				var property: String = info.name
				if property.begins_with("instance_shader_parameters/"):
					var name_: StringName = StringName(property.get_slice("/", 1))
					_check(sprite.get_instance_shader_parameter(name_) == replica.get_instance_shader_parameter(name_), "instance uniform %d/%s" % [species, name_])
		copy.free()
		plant.free()

## State material replacement must survive later promotion rebind and removal.
func _spatial_ownership() -> void:
	var plant: Plant000Base = _make_plant(50)
	var body: Node2D = plant.get_node(^"Body/BodyCorrect")
	add_child(plant)
	_check(Catalog.apply_body(body, 50, 2), "spatial equip")
	var rig: Node2D = body.get_node(^"LightningReedVisual/Rig")
	var sprite: Sprite2D = rig.get_child(0)
	var outside := CanvasItemMaterial.new()
	sprite.material = outside
	_check(Catalog.apply_body(body, 50, 3), "spatial rebind")
	_check(Catalog.apply_body(body, 50, 0), "spatial removal")
	_check(sprite.material == outside, "external material survives rebind")
	plant.free()

## Persisted resource path is not proof of immutability. Mutable snapshots and explicit shared surfaces differ.
func _material_isolation() -> void:
	var stored := CanvasItemMaterial.new()
	var path: String = "user://visual_contract_material.tres" # 当前测试专用隔离档案。
	_check(ResourceSaver.save(stored, path) == OK, "save material fixture")
	var material := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as CanvasItemMaterial
	var source := Sprite2D.new()
	source.material = material
	var copy: Node2D = Snapshot.capture(source)
	var frozen := copy.material as CanvasItemMaterial
	_check(frozen != material, "saved resource must not alias mutable material")
	material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_check(frozen.blend_mode != material.blend_mode, "mutable material changes isolated")
	material.set_meta(&"shared_static_surface", true)
	var shared: Node2D = Snapshot.capture(source)
	_check(shared.material == material, "explicit read-only surface shared")
	source.free()
	copy.free()
	shared.free()

## Multiple live actors share art, never coordinate state. A detached copy must outlive both.
func _multi_instance() -> void:
	for species: int in [50, 52]:
		var first: Plant000Base = _make_plant(species)
		var second: Plant000Base = _make_plant(species)
		for actor: Plant000Base in [first, second]:
			Catalog.apply_body(actor.get_node(^"Body/BodyCorrect"), species, 4)
			add_child(actor)
		first.position = Vector2(60, 90)
		second.position = Vector2(240, 190)
		await get_tree().process_frame
		var first_material: ShaderMaterial = _spatial_material(first.body)
		var second_material: ShaderMaterial = _spatial_material(second.body)
		_check(first_material != null and second_material != null and first_material != second_material, "independent actor surfaces %d" % species)
		if first_material != null and second_material != null:
			var second_origin: Vector2 = second_material.get_shader_parameter(&"root_origin")
			var snapshot: Node2D = Snapshot.capture(first.body)
			var frozen: ShaderMaterial = _spatial_material(snapshot)
			var local: Vector3 = frozen.get_shader_parameter(&"local_height_axis")
			first.position += Vector2(73, -24)
			await get_tree().process_frame
			_check(second_material.get_shader_parameter(&"root_origin") == second_origin, "other actor unaffected %d" % species)
			_check(frozen.get_shader_parameter(&"local_height_axis") == local, "frozen basis unaffected %d" % species)
			first.free()
			second.free()
			snapshot.free()
		else:
			first.free()
			second.free()

func _spatial_material(root: Node2D) -> ShaderMaterial:
	for node: Node in root.find_children("*", "Sprite2D", true, false):
		var material := (node as Sprite2D).material as ShaderMaterial
		if material != null and material.shader != null and material.shader.resource_path in Spatial.SHADERS:
			return material
	return null

## Actual transformed sprite following, not merely presence of the driver node.
func _follower_contract() -> void:
	for species: int in [1, 8, 19, 29]:
		var plant: Plant000Base = _make_plant(species)
		var body: Node2D = plant.get_node(^"Body/BodyCorrect")
		_check(Catalog.apply_body(body, species, 4), "follower equip %d" % species)
		add_child(plant)
		var followers: int = 0
		for node: Node in body.find_children("*", "RemoteTransform2D", true, false):
			if not node.has_meta(Pose.DRIVER_META):
				continue
			followers += 1
			var mount := node as RemoteTransform2D
			var target := mount.get_node_or_null(mount.remote_path) as Sprite2D
			_check(target != null, "valid follower target %d" % species)
			if target == null:
				continue
			var face := mount.get_parent() as Sprite2D
			face.position += Vector2(13, 7)
			mount.force_update_transform()
			await get_tree().process_frame
			_check(target.global_transform.is_equal_approx(mount.global_transform), "live follower matches source %d" % species)
		_check(followers == (3 if species == 19 else (2 if species == 29 else 1)), "follower count %d" % species)
		plant.free()

## Read actual rendered pixels at one fixed pose; then detach, move and restore the same frozen image.
func _gpu() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(256, 256)
	_view.transparent_bg = true
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	for species: int in [50, 52, 22, 17, 20, 16]:
		var plant: Plant000Base = _make_plant(species)
		var body: Node2D = plant.get_node(^"Body/BodyCorrect")
		Catalog.apply_body(body, species, 4)
		_view.add_child(plant)
		plant.position = Vector2(128, 170)
		for child: Node in plant.get_children():
			if child is CanvasItem and child != plant.body:
				child.hide()
		await get_tree().process_frame
		plant.process_mode = Node.PROCESS_MODE_DISABLED
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var before: Image = _view.get_texture().get_image()
		var frozen: Node2D = Snapshot.capture(plant.body)
		var pose: Transform2D = plant.body.global_transform
		plant.free()
		_view.add_child(frozen)
		frozen.global_transform = pose
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var after: Image = _view.get_texture().get_image()
		_check(before != null and after != null, "GPU read %d" % species)
		var max_delta: float = 0.0
		var occupied: int = 0
		for y: int in range(before.get_height()):
			for x: int in range(before.get_width()):
				var a: Color = before.get_pixel(x, y)
				var b: Color = after.get_pixel(x, y)
				if maxf(a.a, b.a) > 0.01:
					occupied += 1
					max_delta = maxf(max_delta, maxf(absf(a.a-b.a), maxf(absf(a.r*a.a-b.r*b.a), maxf(absf(a.g*a.a-b.g*b.a), absf(a.b*a.a-b.b*b.a)))))
		print("VISUAL_GPU species=", species, " occupied=", occupied, " delta=", max_delta)
		_check(occupied > 0 and max_delta <= 0.025, "GPU frozen pixels %d" % species)
		_gpu_checks += 1
		frozen.free()
	_view.free()

func _run() -> void:
	if not OS.get_user_data_dir().contains("promotion-visual-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_pre_tree()
	_instance_parameters()
	_spatial_ownership()
	_material_isolation()
	await _multi_instance()
	await _follower_contract()
	if DisplayServer.get_name() != "headless":
		await _gpu()
	print("VISUAL_CONTRACT_RESULT failures=", _failures, " gpu=", _gpu_checks)
	get_tree().quit(int(_failures > 0))
