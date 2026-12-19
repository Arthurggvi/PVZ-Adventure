## 胆小菇的逐转服饰，沿用原生眼位和菌柄的伸缩动画。
extends RefCounted
class_name AdventureScaredyPromotionArt

## 供卡面、图鉴和战斗匹配的胆小菇物种编号。
const PLANT_TYPE: int = 14
## 常规款和四转印花款共用的透明配饰图集。
const ATLAS_PATH: String = "res://assets/adventure/plants/scaredy_shroom/promotion_wardrobe.png"
## 菌柄上的两件服饰复用原生挂点的子层绑定。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 共用姿态驱动的实例所有权。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
## 图集内的墨镜裁片，常规款与印花款的镜片中心一致。
const SHADES_REGION: Rect2 = Rect2(2, 2, 72, 30)
## 双倍分辨率的圆领风衣，靠喷管的一边收低。
const COAT_REGION: Rect2 = Rect2(80, 2, 48, 66)
## 双倍分辨率的斜挂金链，含贴在衣身上的阴影。
const CHAIN_REGION: Rect2 = Rect2(148, 2, 38, 25)
## 四转裁片相对同款常规裁片的图集像素偏移。
const PRINT_ROW: Vector2 = Vector2(0, 82)
## 挂在两只眼睛之间、绘制在菌盖下方的镜框节点。
const SHADES_LAYER: StringName = &"ScaredyPromotionShades"
## 动态服饰驱动归动画树所有，独立于可复制的身体绘制层。
const OUTFIT_POSE: StringName = &"ScaredyPromotionPose"
## 菌柄上的风衣子层名称。
const COAT_LAYER: StringName = &"ScaredyPromotionCoat"
## 覆在风衣领口的金链子层名称。
const CHAIN_LAYER: StringName = &"ScaredyPromotionChain"
## 圆领贴着菌柄后侧，喷管根部和菇脚露在衣料外的绘制原点。
const COAT_ORIGIN: Vector2 = Vector2(-1.5, 16.0)
## 链身沿领口往前下垂，落在喷管与衣带之间的绘制原点。
const CHAIN_ORIGIN: Vector2 = Vector2(0.0, 23.4)


## 墨镜跟随眼位，风衣和金链则随喷管下沉向菌柄后方收拢。
class OutfitPose:
	extends Node

	## 图集裁片内两片镜片的中心中点，单位为像素。
	const OPTICAL_MIDPOINT: Vector2 = Vector2(43.4, 13.4)
	## 从近片中心到远片中心的连线，单位为图集像素。
	const OPTICAL_AXIS: Vector2 = Vector2(34.3, -6.2)
	## 以双眼距离为基准放大镜框，让镜片从菌盖下方露出来。
	const FRAME_FIT: Vector2 = Vector2(1.50, 1.55)
	## 受惊时眼距本就更宽，缩身姿态使用较小的放大比。
	const SCARED_FRAME_FIT: Vector2 = Vector2(1.25, 1.48)
	## 风衣收拢时固定在菇脚旁的衣摆支点，单位为菌柄局部像素。
	const HEM_PIVOT: Vector2 = Vector2(9, 49)

	## 站立、射击和睡眠共用的近眼。
	var near_eye: Sprite2D
	## 站立、射击和睡眠共用的远眼。
	var far_eye: Sprite2D
	## 原生缩身动画显示的近侧大眼。
	var near_scared_eye: Sprite2D
	## 原生缩身动画显示的远侧大眼。
	var far_scared_eye: Sprite2D
	## 风衣与金链共用的原生菌柄。
	var stem: Sprite2D
	## 喷管根部的分件，确定缩身时衣襟需要让开的位置。
	var mouth: Sprite2D
	## 二转起装配的风衣。
	var coat: Sprite2D
	## 三转起装配的金链。
	var chain: Sprite2D
	## 纯绘制墨镜，与其他服饰一样只保存当前姿态。
	var shades: Sprite2D

	## 同步服饰，再采样菌柄同级的两只眼睛配准镜框。
	func sync_pose() -> void:
		if coat != null:
			_sync_coat()
		var scared: bool = near_scared_eye.visible and far_scared_eye.visible \
			and near_scared_eye.texture != null and far_scared_eye.texture != null # 两只大眼同时出现后切换锚点。
		var near: Sprite2D = near_scared_eye if scared else near_eye # 当前近眼分件。
		var far: Sprite2D = far_scared_eye if scared else far_eye # 当前远眼分件。
		shades.visible = near.texture != null and far.texture != null
		if not shades.visible:
			return
		var left: Vector2 = near.transform * near.get_rect().get_center() # 近眼在 BodyCorrect 内的实际中心。
		var right: Vector2 = far.transform * far.get_rect().get_center() # 远眼中心与镜桥共用同一个基准。
		var axis: Vector2 = right - left # 原画两只眼睛的倾角随伸缩变化。
		var fit: Vector2 = SCARED_FRAME_FIT if scared else FRAME_FIT # 镜框绕镜片中点向两侧放宽。
		var ratio: float = clampf(axis.length() / OPTICAL_AXIS.length(), 0.145, 0.30) # 保留原生眼距变化，限制混合帧的极端缩放。
		shades.position = left.lerp(right, 0.5) + Vector2(0, 0.40)
		shades.rotation = axis.angle() - (OPTICAL_AXIS * fit).angle()
		shades.scale = fit * ratio

	## 以衣摆为支点让前襟随缩身内收，金链和衣料一起移动。
	func _sync_coat() -> void:
		var fold: float = 1.0 if absf(stem.scale.y) < 0.62 else 0.0 # 喷管藏起后，根据菌柄是否缩身保留收拢姿态。
		if mouth.visible and mouth.texture != null:
			var to_stem: Transform2D = stem.transform.affine_inverse() * mouth.transform # 用喷管根的实际位置驱动，而非按动画名称跳变。
			var bottom: float = (to_stem * mouth.get_rect()).end.y # 喷管根部下沿，单位为菌柄局部像素。
			fold = smoothstep(23.0, 34.7, bottom)
		var compression := Vector2(1.0 - 0.22 * fold, 1.0 - 0.80 * fold) # 前襟主要向下折叠，衣摆仍包着菌柄底部。
		coat.scale = compression * 0.5
		coat.position = HEM_PIVOT + (COAT_ORIGIN - HEM_PIVOT) * compression
		if chain != null:
			chain.scale = coat.scale
			chain.position = HEM_PIVOT + (CHAIN_ORIGIN - HEM_PIVOT) * compression

## 给静态卡面 [param preview] 应用 [param rank] 转服饰，返回挂点是否可用。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant014ScaredyShroom/Body/BodyCorrect") as Node2D # 与实战使用相同分件结构。
	return apply_to_body(body, rank, false)


## 在 [param body] 下装配 [param rank] 转服饰。[param animate] 只在播放动画时启用眼位更新。
## 0 移除配饰，4 使用印花款。挂点或图集缺失时返回 false。
static func apply_to_body(body: Node2D, rank: int, animate: bool = true) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var stem := body.get_node_or_null(^"Anim_face") as Sprite2D # 衣领和金链随菌柄伸缩。
	var animation := body.get_node_or_null(^"../../AnimationTree") as AnimationTree # 动态角色独享动画源。
	var pose: OutfitPose = null # 静态姿态计算结束即释放，不附加任何行为脚本。
	if animation != null:
		pose = Pose.find(animation, OUTFIT_POSE) as OutfitPose
	if stem == null:
		return false
	if rank == 0:
		Pose.remove(animation, OUTFIT_POSE)
		Binding.remove_layer(body, SHADES_LAYER)
		Binding.remove_layer(stem, COAT_LAYER)
		Binding.remove_layer(stem, CHAIN_LAYER)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 只有带配饰的实例需要图集。
	var mouth := body.get_node_or_null(^"ScaredyShroom_mouth") as Sprite2D # 喷管根部用于衣襟定位。
	var cap := body.get_node_or_null(^"ScaredyShroom_head") as Sprite2D # 菌盖遮挡镜框。
	var near := body.get_node_or_null(^"Anim_eye1") as Sprite2D # 原生近眼。
	var far := body.get_node_or_null(^"Anim_eye2") as Sprite2D # 原生远眼。
	var near_scared := body.get_node_or_null(^"ScaredyShroom_eye_big1") as Sprite2D # 缩身近眼。
	var far_scared := body.get_node_or_null(^"ScaredyShroom_eye_big2") as Sprite2D # 缩身远眼。
	if atlas == null or mouth == null or cap == null or near == null or far == null or near_scared == null or far_scared == null:
		return false
	var shades := body.get_node_or_null(NodePath(SHADES_LAYER)) as Sprite2D # 只持有画片及其当前变换。
	if shades == null:
		shades = Sprite2D.new()
		shades.name = SHADES_LAYER
		shades.centered = false
		shades.offset = -OutfitPose.OPTICAL_MIDPOINT
		shades.region_enabled = true
		shades.region_filter_clip_enabled = true
		shades.use_parent_material = true
		body.add_child(shades)
		body.move_child(shades, cap.get_index())
	var row: Vector2 = PRINT_ROW if rank == 4 else Vector2.ZERO # 印花款与常规款共用挂点。
	shades.texture = atlas
	shades.region_rect = Rect2(SHADES_REGION.position + row, SHADES_REGION.size)
	if pose == null:
		pose = OutfitPose.new()
		pose.name = OUTFIT_POSE
		if animate and animation != null:
			Pose.attach(animation, OUTFIT_POSE, pose)
	pose.shades = shades
	pose.near_eye = near
	pose.far_eye = far
	pose.near_scared_eye = near_scared
	pose.far_scared_eye = far_scared
	pose.stem = stem
	pose.mouth = mouth
	pose.coat = _set_stem_piece(stem, COAT_LAYER, atlas if rank >= 2 else null,
		Rect2(COAT_REGION.position + row, COAT_REGION.size), COAT_ORIGIN)
	pose.chain = _set_stem_piece(stem, CHAIN_LAYER, atlas if rank >= 3 else null,
		Rect2(CHAIN_REGION.position + row, CHAIN_REGION.size), CHAIN_ORIGIN)
	pose.sync_pose()
	if not animate or animation == null:
		if pose.get_parent() == null:
			pose.free()
		else:
			Pose.remove(animation, OUTFIT_POSE)
	else:
		Pose.connect_once(animation.mixer_applied, pose.sync_pose)
	return true


## 将 [param atlas] 的 [param region] 装在 [param stem] 内的 [param origin]。
## [param layer_name] 是本配饰独有的层名。返回绘制层，空图集移除该层并返回 null。
static func _set_stem_piece(stem: Sprite2D, layer_name: StringName, atlas: Texture2D,
		region: Rect2, origin: Vector2) -> Sprite2D:
	if atlas == null:
		Binding.remove_layer(stem, layer_name)
		return null
	var layer: Sprite2D = Binding.ensure_layer(stem, layer_name) # 在脸、嘴和菌盖之前绘制服饰。
	layer.texture = atlas
	layer.region_enabled = true
	layer.region_filter_clip_enabled = true
	layer.region_rect = region
	layer.centered = false
	layer.offset = Vector2.ZERO
	layer.position = origin
	layer.scale = Vector2(0.5, 0.5)
	layer.use_parent_material = true
	return layer
