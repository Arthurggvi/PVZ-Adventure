## 陶盆锚点下的独立作物外观。在调用方提交阶段和动作时更新网格与短补间。
extends Node3D
class_name HomeCropVisual

## 本盆浇水道具已经离场，可以开始后续操作。
signal watering_finished()

## 与 PotInterior 定位点对齐的米制网格包。空盆不会读取。
const FORMS_PATH := "res://assets/home/models/starter/planter_crops.glb"
## 已裁切的既有卡面按存档物种编号独立导入，在成熟时读取。
const CARD_PATH := "res://assets/home/crops/%d.png"
## 相机朝向的实深度裁切材质，与房间的抖动覆盖率共用协议。
const CUTOUT := preload("res://assets/home/crops/crop_cutout.gdshader")
## 每盆同时拥有一段浇水或采收的世界动效，实际道具按动作装配。
const CropAction = preload("res://scripts/home/planting/home_crop_action.gd")
## 金盏花使用真实三维花冠。
const MARIGOLD := CharacterRegistry.PlantType.P039MariGold
## 地面高 .071 米的定位点到土层中心之间的米制距离。
const Space = preload("res://scripts/home/planting/home_crop_space.gd")
const SOIL_LEVEL := Space.SOIL_LEVEL
## 共用早期阶段对应 GLB 内的模型名。
const EARLY_FORMS: Array[StringName] = [&"Seed", &"Sprout", &"Leaves"]
## 来自生成源的独立外圈及内圈花冠材质槽。
const PETAL_SURFACES: Array[int] = [2, 3]
## 同一网格上的五种园艺花色，分别染外圈与内圈。
const PETAL_COLORS := [
	[Color("#fff1c7"), Color("#fff8e7")],
	[Color("#ffe55a"), Color("#fff278")],
	[Color("#fdb047"), Color("#ffc479")],
	[Color("#e77348"), Color("#fd9b6a")],
	[Color("#ed7838"), Color("#ffd752")],
]
## 米制长宽上限保留低矮品种的比例，并留在花盆占地内。
const CARD_BOUNDS := Space.CARD_BOUNDS

## 首次有作物时取得的共用静态网格。加载后只保留网格和材质。
static var _models: Dictionary[StringName, Mesh] = {}
## 用物种编号共享正在展示的裁切材质；已离开所有花盆的贴图可被回收。
static var _cards: Dictionary[int, WeakRef] = {}
## 花冠的调色材质最多两圈各五份，全部花盆共用。
static var _petals: Dictionary[Vector2i, StandardMaterial3D] = {}
## 真实尺寸由节点缩放确定，所有静态卡面共享一张单位平面。
static var _quad: QuadMesh

## 当前已呈现的物种、品质、阶段。相同调用不改渲染状态。
var _current := Vector3i.ZERO
## 只跟随陶盆变换，短补间不移动土层。
var _soil: MeshInstance3D
## 以土面为中心播放生长反馈。
var _growth: Node3D
## 各阶段复用同一网格节点，世界遮挡和房间切换仍作用于这个实例。
var _form: MeshInstance3D
## 仅有阶段变化时播放，在换盆或快速更新时终止。
var _reveal: Tween
## 挂在同一定位点的独立动作子树，完成后由 Tween 释放。
var _action: CropAction
## 已采收的一次作物等待退场，迟到的快照不会覆盖提株过程。
var _departing := false

## 退出家园时释放共享绘制资源，场景内存活的实例仍持有各自使用的网格与材质。
static func release_shared_art() -> void:
	_models.clear()
	_cards.clear()
	_petals.clear()
	_quad = null
	CropAction.Props.release_shared_art()

## 为 [param pot] 建立依附盆内锚点的外观，清理同一锚点上上一株摘取的尾部动作。
## 找不到固定锚点时返回 null。
static func attach_to(pot: HomeInteractable) -> HomeCropVisual:
	var anchor := pot.find_child("PotInterior", true, false) as Node3D # 正式花盆模型提供的盆内坐标。
	if anchor == null:
		return null
	var harvested := anchor.get_node_or_null(^"HarvestedCrop") as HomeCropVisual # 连续播种时上一株可能仍在退场。
	if harvested != null:
		harvested.hide()
		harvested.queue_free()
	var crop := HomeCropVisual.new() # 作物跟随花盆而不是场景原点。
	crop.name = &"Crop"
	anchor.add_child(crop)
	return crop

## 以 [param plant_type]、[param quality] 和 [param stage] 刷新外观，[param animate] 控制阶段揭幕。
## 阶段 0 清空，1 至 3 共用种粒、初芽与长叶，4 显示成熟植物。
func present(plant_type: int, quality: int, stage: int, animate := true) -> void:
	var next := Vector3i(plant_type, clampi(quality, 1, PETAL_COLORS.size()), clampi(stage, 0, 4)) # 只接收外观参数，保护资源索引。
	if next == _current or _departing:
		return
	if next.z == 0:
		_current = next
		_clear_action()
		_stop_reveal()
		hide()
		if _form != null:
			_form.material_override = null
			_form.mesh = null
		return
	if _models.is_empty() and not _load_forms():
		hide()
		return
	_ensure_nodes()
	var grew := next.z > _current.z and (_current.z > 0 or next.z == 1) # 进屋恢复成熟植株时直接显示完整的姿态。
	_current = next
	_stop_reveal()
	show()
	_form.material_override = null
	_form.scale = Vector3.ONE
	_form.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_form.position.y = -SOIL_LEVEL
	if next.z < 4:
		_form.mesh = _models[EARLY_FORMS[next.z - 1]]
	elif plant_type == MARIGOLD:
		_form.mesh = _models[&"Marigold"]
		for slot: int in PETAL_SURFACES.size(): # 单独为内外花圈选取本档色调。
			_form.set_surface_override_material(PETAL_SURFACES[slot], _petal_material(next.y, slot))
	elif not _present_card(plant_type):
		_form.mesh = _models[&"Leaves"]
	if animate and grew and is_inside_tree():
		_growth.scale = Vector3(.91, .79, .91)
		_reveal = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_reveal.tween_property(_growth, "scale", Vector3.ONE, .28)


## 在当前实际植株旁播放浇水。有限的 [param resident_landing] 为园丁水束的世界落点，只需反馈土面与叶片。
## 呼叫方已提交浇水；动作不会阻止随即成熟的快照更换网格。
func play_watering(resident_landing := Vector3.INF) -> void:
	if not is_inside_tree() or not is_instance_valid(_growth) or _current.z == 0 or _departing:
		return
	var feedback := _start_action(&"WateringFX") # 同一个土面定位点跟随真实花盆。
	feedback.tree_exited.connect(watering_finished.emit, CONNECT_ONE_SHOT)
	if resident_landing.is_finite():
		feedback.receive_water(feedback.to_local(resident_landing), _growth)
	else:
		feedback.water(_growth)

## 包括浇水即成熟的情况，短效完整播放后才能采收。
func is_watering() -> bool:
	return is_instance_valid(_action) and _action.name == &"WateringFX" and not _action.is_queued_for_deletion()

## 沿 [param from] 到 [param to] 试探实际花冠，只在尝试短点气泡时查询。
func obscures_water_cue(from: Vector3, to: Vector3) -> bool:
	if not is_instance_valid(_form) or not _form.is_visible_in_tree() or _form.mesh == null:
		return false
	var pose := _form.global_transform # 保留搬动、抛起及浇水中的实时植株姿态。
	var material := _form.material_override as ShaderMaterial # 成熟手绘作物在 GPU 上转向同一眼点。
	if material != null and material.shader == CUTOUT:
		return _card_occludes(material, pose, from, to)
	var local := pose.affine_inverse() # 先用宽相包围盒过滤，三角网格由同一资源缓存。
	var start := local * from # 与当前显示的网格局部坐标一致。
	var end := local * to # 同一局部空间里的气泡深度终点。
	return _form.mesh.get_aabb().intersects_segment(start, end) != null \
		and not _form.mesh.generate_triangle_mesh().intersect_segment(start, end).is_empty()

## 用 [param material] 的不透明像素测试 [param pose] 处的卡面。
## [param from] 为镜头位置，[param to] 为气泡所在深度，叶片之间的透明像素透过选取。
func _card_occludes(material: ShaderMaterial, pose: Transform3D, from: Vector3, to: Vector3) -> bool:
	var up := pose.basis.y.normalized() # 朝向取当前盆的本地竖轴。
	var right := up.cross(from - pose.origin) # 与着色器共用竖轴约束，卡面仅沿该轴朝向镜头。
	right = right.normalized() if right.length_squared() > .0001 else pose.basis.x.normalized()
	var hit = Plane(right.cross(up), pose.origin).intersects_segment(from, to) # 平面缺交或在叶冠背后时不遮挡。
	if hit == null:
		return false
	var offset: Vector3 = hit - pose.origin # 烘焙原画相对于平面中心的位置。
	var uv := Vector2(.5 + offset.dot(right) / pose.basis.x.length(), .5 - offset.dot(up) / pose.basis.y.length()) # 除以当前米制卡宽和高度。
	if not Rect2(0.0, 0.0, 1.0, 1.0).has_point(uv):
		return false
	var art := material.get_shader_parameter(&"art_texture") as Texture2D # 交点已落在原画上，此时才读取透明像素。
	var image := art.get_image() if art != null else null # 现有 PNG 以无损格式导入，只在射线命中画幅后取样。
	return image != null and image.get_pixelv(Vector2i(uv * Vector2(image.get_size()))).a >= .47

## 为已入账的采收播放实际植株的反馈。
## [param perennial] 为 true 时留盆弹币，为 false 时拔起作物、显示卡片并自行释放。
func play_harvest(perennial: bool) -> void:
	if _departing:
		return
	if not is_inside_tree() or not is_instance_valid(_growth) or _current.z == 0:
		if not perennial:
			queue_free()
		return
	_departing = not perennial
	_stop_reveal()
	var feedback := _start_action(&"HarvestFX") # 收获优先于尚未结束的浇水短效。
	var painted := _form.material_override as ShaderMaterial # 复用原有手绘植物的实际贴图。
	var portrait: Texture2D # 三维花冠不走卡片路径；异常缺图时卡片使用浮雕叶。
	if not perennial and painted != null and painted.shader == CUTOUT:
		portrait = painted.get_shader_parameter(&"art_texture") as Texture2D
	feedback.harvest(_growth, _soil, perennial, portrait)


## 建立 [param label] 指定的新动作，统一以土层顶面为世界效果基准。
func _start_action(label: StringName) -> CropAction:
	_clear_action()
	var feedback := CropAction.new() # 临时子树归入真实花盆，移动时不丢失跟随。
	feedback.name = label
	feedback.position.y = SOIL_LEVEL
	add_child(feedback)
	_action = feedback
	return feedback


## 立即回收被取代的有限动作并复位实际植株的空间姿态。
func _clear_action() -> void:
	if is_instance_valid(_action):
		_action.cancel()
		remove_child(_action)
	_action = null
	if is_instance_valid(_growth):
		_growth.position = Vector3(0., SOIL_LEVEL, 0.)
		_growth.rotation = Vector3.ZERO



## 收集导入模型里的米制网格，立即释放临时节点。
static func _load_forms() -> bool:
	var packed := load(FORMS_PATH) as PackedScene # 此材质包没有脚本、动画与战斗依赖。
	if packed == null:
		return false
	var bundle := packed.instantiate() # 定位只读取本地网格名，不保留导入场景的层级。
	for child: Node in bundle.get_children(): # 泥土与四种植物姿态都是独立 GLB 根节点。
		var form := child as MeshInstance3D # 米制变换已写在顶点坐标中。
		if form != null:
			_models[form.name] = form.mesh
	bundle.free()
	for key: StringName in [&"Soil", &"Seed", &"Sprout", &"Leaves", &"Marigold"]: # 避免资产不完整导致半装配。
		if not _models.has(key) or _models[key] == null:
			_models.clear()
			return false
	return true


## 为单个花盆第一次装配两个绘制节点。
func _ensure_nodes() -> void:
	if _form != null:
		for surface: int in _form.get_surface_override_material_count(): # 清除旧品质表面材质后再交换共享网格。
			_form.set_surface_override_material(surface, null)
		return
	_soil = MeshInstance3D.new()
	_soil.name = &"Soil"
	_soil.mesh = _models[&"Soil"]
	add_child(_soil)
	_growth = Node3D.new()
	_growth.name = &"Growth"
	_growth.position.y = SOIL_LEVEL
	add_child(_growth)
	_form = MeshInstance3D.new()
	_form.name = &"Form"
	# 朝相机旋转在 GPU 完成，放宽一小圈的剔除包络给近景边缘的盆。
	_form.extra_cull_margin = .31
	_growth.add_child(_form)


## 用 [param plant_type] 的原画装配深度切片。资源缺失时返回 false，调用方维持共用植株形状。
func _present_card(plant_type: int) -> bool:
	var material := _card_material(plant_type) # 当前实例保留正在使用的资源。
	if material == null:
		return false
	var texture := material.get_shader_parameter(&"art_texture") as Texture2D # 贴图已裁去大边距。
	var source_size := Vector2(texture.get_size()) # 以完整的宽高比例放入米制包络。
	var size := Space.card_size(source_size) # 与完整生长占位使用同一尺寸。 # 长宽随物种变化，并沿图像底缘入土。
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	_form.mesh = _quad
	_form.material_override = material
	_form.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_form.scale = Vector3(size.x, size.y, 1.0)
	_form.position.y = size.y * .5 - Space.CARD_SINK
	return true


## 获取 [param plant_type] 的共享原画材质。未知身份和缺失的贴图不触发其他卡场景加载。
static func _card_material(plant_type: int) -> ShaderMaterial:
	var reference := _cards.get(plant_type) as WeakRef # 不强行延长已无实例使用的纹理寿命。
	var live := reference.get_ref() as ShaderMaterial if reference != null else null # 多个花盆显示同一物种时直接复用。
	if live != null:
		return live
	var path := CARD_PATH % plant_type # 已由正式卡牌目录离线生成的一张 PNG。
	if not ResourceLoader.exists(path, "Texture2D"):
		return null
	var texture := load(path) as Texture2D # 每个盆只请求其当前成熟物种。
	if texture == null:
		return null
	var material := ShaderMaterial.new() # 覆盖率交给房间过渡的临时材质副本。
	material.shader = CUTOUT
	material.set_shader_parameter(&"art_texture", texture)
	_cards[plant_type] = weakref(material)
	return material


## 获取 [param quality] 档的 [param slot] 花圈材料，原始 GLB 材质保持只读。
static func _petal_material(quality: int, slot: int) -> StandardMaterial3D:
	var key := Vector2i(quality, slot) # 相同品级和花圈共用一个永久色样。
	if not _petals.has(key):
		var source := _models[&"Marigold"].surface_get_material(PETAL_SURFACES[slot]) as StandardMaterial3D # 保留顶点色纹路和粗糙度。
		var tinted := source.duplicate() as StandardMaterial3D # 只改共享的只读取色副本。
		tinted.albedo_color = PETAL_COLORS[quality - 1][slot]
		_petals[key] = tinted
	return _petals[key]


## 恢复目标尺度；物件收纳、跳阶段和配色同步时不会残留旧补间。
func _stop_reveal() -> void:
	if _reveal != null:
		_reveal.kill()
		_reveal = null
	if _growth != null:
		_growth.scale = Vector3.ONE
