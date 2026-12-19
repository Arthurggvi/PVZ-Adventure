## 家具编辑的独立预览。无实体、选取代理或局部照明。
extends Node3D
class_name HomeDecorPreview

## GPU 合成地面占位和半透明模型。
const ART = preload("res://shaders/home/editor_preview.gdshader")
## 落位动效分享实体的材质和节奏。
const Palette = preload("res://scripts/home/world/home_furniture_motion_palette.gd")
## 与抽屉状态匹配的可用、被挡及选中色。
const MINT := Color("#82d8ab")
const CORAL := Color("#ed9d80")
const GOLD := Color("#efd09c")

## 地面标记共享一个只实例化一次的平面资源。
var _patch: MeshInstance3D
var _plane: PlaneMesh
var _paint: ShaderMaterial
var _ghost_paint: ShaderMaterial
## 同一物体的预览模型在拖动期间复用。
var _ghost: Node3D
var _ghost_asset: HomeAssetDefinition
## 承托物预览实例索引，随组的真实格点投影刷新。
var _dependents: Dictionary = {}
## 只在相邻合法格点间衔接预览，实际碰撞仍按当前落点即时计算。
var _ghost_slide: Tween
## 在成功落地的已验证坐标上播放短反馈。
var _confirm: Tween
## 确认收纳后的短暂余像，只持有当前一件原模型。
var _recalled: Node3D
var _recall_motion: Tween

## 创建场景私有的两个轻量材质。
func _ready() -> void:
	_paint = ShaderMaterial.new()
	_paint.shader = ART
	_paint.render_priority = 1
	_ghost_paint = ShaderMaterial.new()
	_ghost_paint.shader = ART
	_ghost_paint.set_shader_parameter("footprint", false)
	_ghost_paint.set_shader_parameter("ink", MINT)
	_patch = MeshInstance3D.new()
	_patch.name = &"Footprint"
	_plane = PlaneMesh.new()
	_plane.size = Vector2.ONE
	_patch.mesh = _plane
	_patch.position.y = .013
	_patch.material_override = _paint
	_patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_patch)
	hide()

## 构造 [param asset] 的真实轮廓预览。[param plot] 随已种植的花盆一起预览。
func carry(asset: HomeAssetDefinition, plot: Dictionary = {}) -> void:
	_clear_recall()
	if is_instance_valid(_ghost) and _ghost_asset == asset:
		return
	release_ghost()
	_ghost_asset = asset
	_ghost = Node3D.new() # 承托组的根保持单位缩放，模型各自使用定义比例。
	add_child(_ghost)
	_add_ghost_model(asset, Transform3D.IDENTITY, plot)

## 将 [param asset] 的承托子物件按 [param relative] 装配到当前预览组，[param plot] 保留作物阶段。
func carry_dependent(id: String, asset: HomeAssetDefinition, relative: Transform3D, plot: Dictionary = {}) -> void:
	if is_instance_valid(_ghost):
		var visual := _add_ghost_model(asset, relative, plot) # 每个子物件保持独立模型比例。
		if is_instance_valid(visual):
			_dependents[id] = {"visual": visual, "scale": asset.model_scale}

## [param group] 是统一投影后的承托组；[param base_id] 是根家具的稳定身份。
func pose_dependents(group: Dictionary, base_id: String) -> void:
	if not group.has(base_id):
		return
	var base: Dictionary = group[base_id] # 当前承托者的实际房间根。
	var root_pose := Transform3D(Basis(Vector3.UP, float(base.turns) * PI * .5),
			Vector3(base.center.x, base.height, base.center.y))
	for id: String in _dependents:
		if not group.has(id):
			continue
		var piece: Dictionary = group[id] # 和持久化摆放一致的子物件。
		var child_pose := Transform3D(Basis(Vector3.UP, float(piece.turns) * PI * .5),
				Vector3(piece.center.x, piece.height, piece.center.y))
		var relative := root_pose.affine_inverse() * child_pose # 组预览根使用单位缩放。
		_dependents[id].visual.transform = relative.scaled_local(_dependents[id].scale)

## 在当前组中生成 [param asset] 的纯视觉模型，应用 [param relative] 与 [param plot]。
func _add_ghost_model(asset: HomeAssetDefinition, relative: Transform3D, plot: Dictionary) -> Node3D:
	var visual := asset.model.instantiate() as Node3D # 无互动、无物理节点的预览模型。
	if visual == null:
		return null
	_ghost.add_child(visual)
	visual.transform = relative.scaled_local(asset.model_scale)
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		_ghost_mesh(mesh)
	if visual is MeshInstance3D:
		_ghost_mesh(visual as MeshInstance3D)
	for light: Light3D in visual.find_children("*", "Light3D", true, false):
		light.hide()
	if not plot.is_empty():
		var anchor := visual.find_child("PotInterior", true, false) as Node3D # 与正式花盆相同锚点。
		if anchor != null:
			var crop := HomeCropVisual.new() # 随组预览释放。
			anchor.add_child(crop)
			crop.present(plot.plant, plot.quality, HomePlantingRules.stage(plot, GameTimeService.now_unix_seconds()))
			for mesh: MeshInstance3D in crop.find_children("*", "MeshInstance3D", true, false):
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return visual

## [param mesh] 是本次预览实例中的网格，资产共享材质从不改动。
func _ghost_mesh(mesh: MeshInstance3D) -> void:
	if mesh.name == &"Contact":
		mesh.hide()
		return
	mesh.material_override = _ghost_paint
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## 在 [param point] 绘制 [param size] 与 [param yaw] 的真实占位。
## [param allowed] 决定闭合边线和预览模型颜色。[param selected] 只显示已选物件轮廓。
## [param mount] 和 [param height] 控制垂直墙面或吊装顶缘的放置边线。
func indicate(point: Vector3, size: Vector2, yaw: float, allowed: bool, selected := false,
		mount: StringName = &"", height := 0.0, pose_basis: Variant = null) -> void:
	_stop_confirm()
	_clear_recall()
	var target_basis: Basis = pose_basis if pose_basis is Basis else Basis(Vector3.UP, yaw)
	var follow := _can_slide_ghost(point, target_basis, allowed and not selected)
	var previous := _ghost.global_position if follow else point # 保留当前成像，跟随目标可以连续重定向。
	global_position = point
	basis = target_basis
	# 只更新实例变换，拖拽或转向时不重新生成 PlaneMesh 的 GPU 缓冲。
	var footprint := size + Vector2.ONE * .09
	_patch.scale = Vector3(footprint.x, 1.0, footprint.y)
	_patch.rotation.x = 0.0
	_patch.position = Vector3(0.0, .013, 0.0)
	if mount in [&"wall", &"window"]:
		_patch.rotation.x = PI * .5
		_patch.position = Vector3(0, height * .5, -size.y * .5 + .012)
		_patch.scale.z = height + .09
	elif mount == &"ceiling":
		_patch.position.y = height
	_paint.set_shader_parameter("ink", GOLD if selected else (MINT if allowed else CORAL))
	_paint.set_shader_parameter("strength", 1.0)
	_paint.set_shader_parameter("confirmed", false)
	if is_instance_valid(_ghost):
		_stop_slide()
		_ghost.visible = not selected
		_ghost_paint.set_shader_parameter("ink", MINT if allowed else CORAL)
		if follow:
			_ghost.global_position = previous
			_ghost_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_ghost_slide.tween_property(_ghost, "position", Vector3.ZERO, .085)
		else:
			_ghost.position = Vector3.ZERO
	show()

## 以 [param point]、[param size]、[param yaw] 短暂确认一次落地，实体保持在已校验坐标。
## [param mount] 及 [param height] 将反馈对齐到安装面，[param asset] 决定响应的材质和时序。
func landed(point: Vector3, size: Vector2, yaw: float, mount: StringName = &"", height := 0.0, asset: StringName = &"", pose_basis: Variant = null) -> void:
	indicate(point, size, yaw, true, true, mount, height, pose_basis)
	var cue: Array = Palette.CUES.get(asset, Palette.DEFAULT)
	var duration := float(cue[1]) # 与落位实物使用同一手感参数。
	_paint.set_shader_parameter("ink", MINT.lerp(Palette.tint(asset), .39))
	_paint.set_shader_parameter("confirmed", true)
	_paint.set_shader_parameter("travel", 0.0)
	_confirm = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_confirm.set_parallel(true)
	_confirm.tween_property(_paint, "shader_parameter/travel", 1.0, duration)
	_confirm.tween_property(_paint, "shader_parameter/strength", 0.0, duration).set_delay(duration * .08)
	_confirm.chain().tween_callback(hide)

## 将已收起的 [param asset] 在 [param pose] 上逐渐带出场景。碰撞已随正式家具离开。
func recalled(asset: HomeAssetDefinition, pose: Transform3D) -> void:
	_clear_recall()
	_patch.hide()
	_recalled = asset.model.instantiate() as Node3D
	if _recalled == null:
		return
	_recalled.top_level = true
	add_child(_recalled)
	_recalled.global_transform = pose.scaled_local(asset.model_scale)
	for light: Light3D in _recalled.find_children("*", "Light3D", true, false):
		light.hide()
	var contact := _recalled.find_child("Contact", true, false) as Node3D
	if contact != null:
		contact.hide()
	show()
	var fade := HomeSurfaceFade.new(_recalled, true)
	_recall_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_recall_motion.tween_method(fade.set_stage_alpha, 1.0, 0.0, .24)
	_recall_motion.tween_callback(_finish_recall)

## 结束一次真实放置/取消后释放模型。仅暂隐时继续使用 clear。
func release_ghost() -> void:
	_stop_slide()
	if is_instance_valid(_ghost):
		_ghost.free()
	_ghost = null
	_ghost_asset = null
	_dependents.clear()

## 清除放置提示和旧的落地补间。
func clear() -> void:
	_stop_confirm()
	_stop_slide()
	_clear_recall()
	hide()

## 预览更换或中断时停止旧反馈。
func _stop_confirm() -> void:
	if is_instance_valid(_confirm):
		_confirm.kill()
		_confirm = null

## 只有 [param active] 的连续小步可插值。[param point] 与 [param yaw] 用于排除换面、旋转和跨房间。
func _can_slide_ghost(point: Vector3, target_basis: Basis, active: bool) -> bool:
	return active and visible and is_instance_valid(_ghost) and _ghost.visible and basis.is_equal_approx(target_basis) \
			and is_equal_approx(global_position.y, point.y) \
			and global_position.distance_squared_to(point) <= .064 \
			and _ghost.global_position.distance_squared_to(point) <= .13

## 清除上一格预览补间，不留下会驱动被回收模型的回调。
func _stop_slide() -> void:
	if is_instance_valid(_ghost_slide):
		_ghost_slide.kill()
		_ghost_slide = null

## 余像完成后恢复占位显示许可。
func _finish_recall() -> void:
	_recall_motion = null
	_clear_recall()
	hide()

## 打断收纳余像或在完成时回收实例。位置仍留在正式家具原来的落点。
func _clear_recall() -> void:
	if is_instance_valid(_recall_motion):
		_recall_motion.kill()
		_recall_motion = null
	if is_instance_valid(_recalled):
		_recalled.queue_free()
		_recalled.hide()
	_recalled = null
	_patch.show()
