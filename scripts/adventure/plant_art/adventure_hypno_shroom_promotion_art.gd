## 魅惑菇的逐转配饰与四转虹彩，继续使用原生待机与休眠分件。
extends RefCounted
class_name AdventureHypnoShroomPromotionArt

## 魅惑菇的物种编号，供卡面和图鉴派发。
const PLANT_TYPE: int = 13
## 双倍分辨率的棒棒糖、圆眼镜与向日葵纸条。
const ATLAS_PATH: String = "res://assets/adventure/plants/hypno_shroom/promotion_accessories.png"
## 仅在四转显示时加载的菌盖虹彩着色器。
const SHADER_PATH: String = "res://shaders/adventure/hypno_shroom_iridescence.gdshader"
## 固定配饰沿用原生挂点的共享绑定。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 共用姿态驱动的实例所有权。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
## 糖头压进原生嘴点，糖柄斜向外伸的棒棒糖裁片。
const CANDY_REGION: Rect2 = Rect2(2, 2, 76, 44)
## 近大远小的圆框，透明镜片露出原生眼睛。
const GLASSES_REGION: Rect2 = Rect2(82, 2, 70, 40)
## 胶带和接触阴影留在菌盖，长纸条下垂到眉眼及面部前方。
const NOTE_REGION: Rect2 = Rect2(156, 2, 101, 132)
## 镜框图层独立于动画绑定，静态卡面与身体快照只复制图层。
const GLASSES_LAYER: StringName = &"HypnoRoundGlasses"
## 动态镜框的姿态驱动属于实际动画树，不属于身体绘制子树。
const GLASSES_POSE: StringName = &"HypnoRoundGlassesPose"

## 四转菌盖共用的只读虹彩材质，保留贴图的明暗。
static var _iridescence: ShaderMaterial


## 动态镜框只响应原生动画写入；静态预览不创建姿态驱动。
class RoundGlassesPose:
	extends Node

	## 两个镜片中心的中点，单位为图集裁片内像素。
	const OPTICAL_MIDPOINT: Vector2 = Vector2(38.1, 20.55)
	## 两个镜片中心的横向距离，单位为图集裁片内像素。
	const LENS_SPACING: float = 29.38
	## 当前动画实例拥有的镜框绘制层。
	var glasses: Sprite2D
	## 原生菌柄，提供镜框的局部坐标系。
	var stem: Sprite2D
	## 原生近眼分件。
	var near_eye: Sprite2D
	## 原生远眼分件。
	var far_eye: Sprite2D

	## 原生动画写完本帧姿态后同步同一实例的镜框。
	func sync_pose() -> void:
		fit_pose(glasses, stem, near_eye, far_eye)

	## [param layer] 镜框、[param anchor] 菌柄及 [param near]、[param far] 双眼均来自同一视觉实例。
	## 卡面仅计算一次；实战和动态展示在原生动画更新时复用同一配准公式。
	static func fit_pose(layer: Sprite2D, anchor: Sprite2D, near: Sprite2D, far: Sprite2D) -> void:
		var to_stem: Transform2D = anchor.transform.affine_inverse() # 双眼与菌柄为同级分件。
		var left: Vector2 = to_stem * (near.transform * near.get_rect().get_center()) # 近眼中心。
		var right: Vector2 = to_stem * (far.transform * far.get_rect().get_center()) # 远眼中心。
		var span: Vector2 = right - left # 镜桥方向。
		var ratio: float = clampf(span.length() / LENS_SPACING, 0.41, 0.55) # 限制混合帧的极端缩放。
		layer.position = left.lerp(right, 0.5)
		layer.rotation = span.angle()
		layer.scale = Vector2(ratio, maxf(0.46, ratio))


## 给静态卡面 [param preview] 显示 [param rank] 转外观，返回是否找到并装配分件。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant013HypnoShroom/Body/BodyCorrect") as Node2D # 复用实战分件名与嘴的定位。
	return apply_to_body(body, rank, false)


## 在 [param body] 中应用 [param rank] 转服饰和颜色；[param animate] 控制是否跟随播放中的眼睛动画。
## 0 收起服饰并恢复原色，资源或原生挂点缺失时返回 false。
static func apply_to_body(body: Node2D, rank: int, animate: bool = true) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var stem := body.get_node_or_null(^"Layer 1") as Sprite2D # 嘴点在原生菌柄贴图上。
	var cap := body.get_node_or_null(^"Layer 2") as Sprite2D # 纸条胶带贴在菌盖曲面上。
	var near := body.get_node_or_null(^"Layer 3") as Sprite2D # 近眼的瞳纹围绕自己的中心转动。
	var far := body.get_node_or_null(^"Layer 4") as Sprite2D # 远眼的独立姿态。
	if stem == null or cap == null or near == null or far == null:
		return false
	var atlas: Texture2D = null # 零转仅复位现有的分件，无需加载图集。
	if rank > 0:
		atlas = load(ATLAS_PATH) as Texture2D
		if atlas == null:
			return false
	if rank == 4 and _iridescence == null:
		var shader := load(SHADER_PATH) as Shader # 首次实际显示四转时才编入该材质。
		if shader == null:
			return false
		_iridescence = ShaderMaterial.new()
		_iridescence.shader = shader
		_iridescence.set_meta(&"shared_static_surface", true)
	_set_fixed(stem, &"HypnoLollipop", atlas, CANDY_REGION, Vector2(28, 27), 1)
	# 纸条挂在菌盖上并盖过面部与镜框，随摆动仍能遮住双眼。
	_set_fixed(cap, &"HypnoSunflowerNote", atlas if rank >= 3 else null, NOTE_REGION, Vector2(18, 32), 2)
	var animation := body.get_node_or_null(^"../../AnimationTree") as AnimationTree # 动态角色独享的动画源。
	_set_glasses(stem, near, far, atlas if rank >= 2 else null, animation, animate)
	if rank == 4:
		cap.material = _iridescence
	elif cap.material == _iridescence:
		cap.material = null
	return true


## 在 [param anchor] 下复用 [param layer_name]，按 [param origin]、[param depth] 安装 [param atlas] 的 [param region]。
## 空图集移除对应配饰；纸条保留自己的画面和颜色。
static func _set_fixed(anchor: Sprite2D, layer_name: StringName, atlas: Texture2D,
		region: Rect2, origin: Vector2, depth: int) -> void:
	if atlas == null:
		Binding.remove_layer(anchor, layer_name)
		return
	var part: Sprite2D = Binding.ensure_layer(anchor, layer_name) # 父精灵提供原生空间变换与可见性。
	part.texture = atlas
	part.region_enabled = true
	part.region_filter_clip_enabled = true
	part.region_rect = region
	part.centered = false
	part.offset = Vector2.ZERO
	part.position = origin
	part.scale = Vector2(0.5, 0.5)
	part.z_index = depth


## 在 [param stem] 装配 [param atlas] 镜框，按 [param near]、[param far] 双眼对齐。
## [param animation] 为原生动画树，[param animate] 决定是否安装刷新驱动。
static func _set_glasses(stem: Sprite2D, near: Sprite2D, far: Sprite2D, atlas: Texture2D,
		animation: AnimationTree, animate: bool) -> void:
	var pose: RoundGlassesPose = null # 仅从真实动画源取得该实例的驱动。
	if animation != null:
		pose = Pose.find(animation, GLASSES_POSE) as RoundGlassesPose
	if atlas == null:
		Pose.remove(animation, GLASSES_POSE)
		Binding.remove_layer(stem, GLASSES_LAYER)
		return
	var glasses: Sprite2D = Binding.ensure_layer(stem, GLASSES_LAYER) # 可独立复制的纯绘制层。
	glasses.texture = atlas
	glasses.region_enabled = true
	glasses.region_filter_clip_enabled = true
	glasses.region_rect = GLASSES_REGION
	glasses.centered = false
	glasses.offset = -RoundGlassesPose.OPTICAL_MIDPOINT
	glasses.z_index = 1 # 边框盖在瞳纹上。
	RoundGlassesPose.fit_pose(glasses, stem, near, far)
	if not animate or animation == null:
		Pose.remove(animation, GLASSES_POSE)
		return
	if pose == null:
		pose = RoundGlassesPose.new()
		pose.name = GLASSES_POSE
		Pose.attach(animation, GLASSES_POSE, pose)
	pose.glasses = glasses
	pose.stem = stem
	pose.near_eye = near
	pose.far_eye = far
	Pose.connect_once(animation.mixer_applied, pose.sync_pose)
