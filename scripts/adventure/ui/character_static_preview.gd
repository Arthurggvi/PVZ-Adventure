## 静态角色缩略图及可见几何工具。地图、图鉴、天梯等共享；不引用待机或植物转职实现。
extends RefCounted

## 仅解析展示身份与当前所需场景。
const Source = preload("res://scripts/adventure/ui/character_preview_source.gd")
## 菌类场景的帧库按物种准备。
const MushroomAnimator = preload("res://scripts/character/zombie/mushroom/mushroom_animator.gd")

## 在 [param parent] 的 [param bounds] 中绘制 [param kind]、[param type_id] 在 [param tier] 的缩略图，默认一阶。
## 返回是否绘制成功；只在目录中缩短超出本体的旗杆和撑杆。
static func draw_thumbnail(parent: Control, kind: String, type_id: int, bounds: Rect2, tier: int = 1) -> bool:
	return draw_static(parent, kind, type_id, tier, bounds, true)

## 为 [param kind]、[param type_id]、[param tier] 创建独立形象，放入 [param parent] 的 [param bounds]。
## [param thumbnail] 为 true 时使用目录道具比例。返回是否具有可见精灵；缺少卡牌模板时从注册场景截取静态姿态。
static func draw_static(parent: Control, kind: String, type_id: int, tier: int, bounds: Rect2, thumbnail: bool = false) -> bool:
	var card_reference: ResourceCardReference = Source.card_reference(kind, type_id) # 共享静态预览入口能够自动接收未来植物转职美术。
	var has_template: bool = not AllCards.get_template_path(card_reference).is_empty() # 仅判断身份，不重复装配卡面。
	var preview: Node2D # 独立副本，切换阶级后随父容器销毁。
	if has_template:
		preview = AllCards.create_static_preview(card_reference, tier - 1 if kind == "plant" else 0)
	else:
		preview = _from_scene(kind, type_id)
	if preview == null:
		return false
	preview.transform = Transform2D.IDENTITY
	if kind == "zombie":
		AdventureZombieTierArt.apply_to_preview(preview, type_id, Source.tier_id(tier))
		if AdventureZombieTierArtCatalog.uses_clock_costume(type_id):
			preview.modulate = AdventureZombieTierCatalog.get_tier(Source.tier_id(tier)).get("tint", Color.WHITE)
		if thumbnail and has_template:
			match type_id:
				CharacterRegistry.ZombieType.Z002Flag:
					_compact_prop(preview, ["Zombie_flagpole", "Zombie_flag"], Vector2(0, 54), Vector2(0.7, 0.4))
				CharacterRegistry.ZombieType.Z004PoleVaulter:
					_compact_prop(preview, ["Zombie_polevaulter_pole", "Zombie_polevaulter_pole2"], Vector2(19, 13), Vector2(0.6, 1.0))
	if not fit_visual(preview, bounds):
		preview.free()
		return false
	parent.add_child(preview)
	return true

## 在 [param preview] 中把同一件道具的 [param part_names] 围绕握点 [param grip] 按 [param compression] 缩短。
## 握点使用卡牌模板 BodyCorrect 的局部坐标，部件共用一次变换以保持接缝和握姿。
static func _compact_prop(preview: Node2D, part_names: Array[String], grip: Vector2, compression: Vector2) -> void:
	var pose: Transform2D = Transform2D.IDENTITY.scaled(compression) # 以握点为中心缩放，不改变持握手的位置。
	pose.origin = grip - pose * grip
	for part_name: String in part_names: # 旗面与旗杆、撑杆的两段需要一起变换。
		var part := preview.find_child(part_name, true, false) as Sprite2D # 修改独立卡面副本中的道具精灵。
		if part != null:
			part.transform = pose * part.transform

## 将 [param preview] 的可见部件及逐帧动画等比居中到 [param bounds]；无可用边界时返回 false。
## [param skip_branch] 可从构图边界排除道具子树，其可见性仍由展示和动画决定。
static func fit_visual(preview: Node2D, bounds: Rect2, skip_branch: Callable = Callable()) -> bool:
	var rectangles: Array[Rect2] = [] # 实际可见精灵的外接矩形，适配巨人、车辆等不同大小。
	collect_bounds(preview, Transform2D.IDENTITY, rectangles, skip_branch)
	if rectangles.is_empty():
		return false
	var extent: Rect2 = rectangles[0] # 所有可见部件在预览根坐标中的并集。
	for index: int in range(1, rectangles.size()): # 合并身体、头部、防具等部分。
		extent = extent.merge(rectangles[index])
	if extent.size.x <= 0.0 or extent.size.y <= 0.0:
		return false
	var factor: float = minf(bounds.size.x / extent.size.x, bounds.size.y / extent.size.y) # 保持长宽比且不裁掉大型角色。
	preview.scale = Vector2.ONE * factor
	preview.position = bounds.get_center() - extent.get_center() * factor
	return true

## 将 [param node] 的可见图像范围变换到 [param transform] 所在坐标，收集到 [param result]。
## [param skip_branch] 可排除与本体比例无关的道具节点及其子树。
static func collect_bounds(node: Node, transform: Transform2D, result: Array[Rect2], skip_branch: Callable = Callable()) -> void:
	if skip_branch.is_valid() and skip_branch.call(node):
		return
	if node is CanvasItem and not node.visible:
		return
	if node is Sprite2D and node.texture != null and node.self_modulate.a > 0.0:
		result.append(transform * node.get_rect())
	elif node is AnimatedSprite2D and node.self_modulate.a > 0.0:
		_collect_animated_bounds(node, transform, result)
	elif node is Node2D and node.has_method(&"illustration_bounds"):
		var attachment: Rect2 = node.call(&"illustration_bounds") # 原生关节上用画布绘制的计时部件没有精灵矩形。
		result.append(transform * attachment)
	for child: Node in node.get_children(): # 不依赖角色名称或固定源图片尺寸。
		var child_transform: Transform2D = transform * child.transform if child is Node2D else transform # 从父坐标累积变换。
		collect_bounds(child, child_transform, result, skip_branch)

## 返回 [param sprite] 当前动作的帧资源；资源缺失或动作未配置时返回 null。
static func _active_frames(sprite: AnimatedSprite2D) -> SpriteFrames:
	var frames: SpriteFrames = sprite.sprite_frames # 帧库可能在场景就绪前尚未装配。
	return frames if frames != null and frames.has_animation(sprite.animation) else null

## 将 [param sprite] 当前动作的全部帧按 [param transform] 加入 [param result]，使待机循环共用取景。
static func _collect_animated_bounds(sprite: AnimatedSprite2D, transform: Transform2D, result: Array[Rect2]) -> void:
	var frames: SpriteFrames = _active_frames(sprite) # 只使用正在展示的动作，忽略进场、攻击和死亡帧。
	if frames == null:
		return
	for index: int in range(frames.get_frame_count(sprite.animation)): # 帧画幅允许不同，构图按整个循环预留空间。
		var texture: Texture2D = frames.get_frame_texture(sprite.animation, index) # 引用帧纹理，无需解码图集像素。
		if texture == null:
			continue
		var frame_size: Vector2 = texture.get_size() # 图集纹理尺寸含用于对齐锚点的原始边距。
		var origin: Vector2 = sprite.offset - frame_size * 0.5 if sprite.centered else sprite.offset # 与精灵的居中绘制规则一致。
		var rect := Rect2(origin, frame_size) # 动画帧在精灵局部坐标内的画幅。
		if rect.has_area():
			result.append(transform * rect)

## 从 [param kind]、[param type_id] 的注册场景提取精灵，缺少源场景时返回 null。
static func _from_scene(kind: String, type_id: int) -> Node2D:
	var packed: PackedScene = Source.scene_for(kind, type_id) # 仅实例化未入树的源，不运行 _ready。
	if packed == null:
		return null
	var source: Node = packed.instantiate() # 临时源始终在本函数结束前释放。
	var animator := source.get_node_or_null(^"AnimComponent") as MushroomAnimator # 菌类场景的帧库需按物种准备。
	if animator != null:
		animator.prepare_frames()
	var visual := Node2D.new() # 无脚本的可见部件容器。
	var mechanism := source.get_node_or_null(^"Timepiece") # 机芯在离树姿态上装配独立附件，缩略图不启动计时。
	if mechanism != null and mechanism.has_method(&"illustrate"):
		mechanism.call(&"illustrate", visual, _copy_sprites)
	else:
		_copy_sprites(source, visual, Transform2D.IDENTITY)
	source.free()
	return visual

## 复制 [param source] 的可见精灵或动画当前帧到 [param target]；[param transform] 累积原始部件位置。
## 动画帧转换为静态精灵，缩略图不持有播放器或角色脚本。
static func _copy_sprites(source: Node, target: Node2D, transform: Transform2D) -> void:
	if source is CanvasItem and not source.visible:
		return
	var texture: Texture2D # 静态贴图或待机动作的当前帧。
	if source is Sprite2D:
		texture = source.texture
	elif source is AnimatedSprite2D:
		var frames: SpriteFrames = _active_frames(source) # 保留场景声明的动作，如运输舰的悬停。
		if frames != null and source.frame < frames.get_frame_count(source.animation):
			texture = frames.get_frame_texture(source.animation, source.frame)
	if texture != null:
		var sprite := Sprite2D.new() # 只复制视觉属性，共享纹理只读。
		sprite.texture = texture
		sprite.centered = source.centered
		sprite.offset = source.offset
		sprite.flip_h = source.flip_h
		sprite.flip_v = source.flip_v
		if source is Sprite2D:
			sprite.hframes = source.hframes
			sprite.vframes = source.vframes
			sprite.frame = source.frame
			sprite.region_enabled = source.region_enabled
			sprite.region_rect = source.region_rect
		sprite.transform = transform
		sprite.modulate = source.modulate * source.self_modulate
		target.add_child(sprite)
	for child: Node in source.get_children(): # 不把任何 Character 或组件对象加入展示树。
		var child_transform: Transform2D = transform * child.transform if child is Node2D else transform # 将原始层级展平到纯视觉树。
		_copy_sprites(child, target, child_transform)
