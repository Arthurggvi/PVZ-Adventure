## 单发、双发与裂荚射手共用的四档转职配饰。裂荚的两个头分别跟随各自的原生脸部轨道。
extends RefCounted
class_name AdventurePeashooterPromotionArt

## 普通豌豆射手的物种编号，卡面和图鉴用此编号匹配外观。
const PLANT_TYPE: int = 1
## 原生兄弟精灵跟随和绘制层归公共所有权模块。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 每个脸部只有一个原生变换驱动。
const GEAR_MOUNT: StringName = &"PeaPromotionGearMount"

## 双发射手使用相同的脸部与茎部贴图，沿用同一套配饰挂点。
const REPEATER_TYPE: int = 8
## 裂荚射手的前头沿用普通豌豆脸部，后头佩戴独立装配的墨镜和领带。
const SPLIT_PEA_TYPE: int = 29
## 首次显示转职外观时才加载图集，所有配饰共用同一纹理资源。
const GEAR_ATLAS_PATH: String = "res://assets/adventure/plants/peashooter/promotion_accessories.png"
## 图集单格尺寸，单位为贴图像素。左上格存放独立墨镜，右下格存放领带。
const HEAD_FRAME_SIZE: Vector2 = Vector2(96, 64)
## 每格左上角在脸部贴图坐标中的位置，以额头和双眼为基准对齐帽檐与镜架。
const HEAD_FRAME_ORIGIN: Vector2 = Vector2(-12, -27)
## 单发、双发及裂荚前头的一至四转裁片，二、三转共用黑色礼帽和墨镜。
const HEAD_REGIONS: Array[Rect2] = [
	Rect2(36, 34, 40, 28),
	Rect2(104, 4, 68, 58),
	Rect2(104, 4, 68, 58),
	Rect2(8, 68, 68, 58),
]
## 三、四转分别使用黑色和白色领带裁片。
const TIE_REGIONS: Array[Rect2] = [Rect2(108, 76, 18, 27), Rect2(134, 76, 18, 27)]
## 上段茎贴图中接近朝向头部的一端，取不透明轮廓内的领结扣点。
const KNOT_ON_STALK: Vector2 = Vector2(11.5, 7.5)
## 领带裁片中领结的挂点，黑白两张使用相同的像素坐标。
const KNOT_IN_TIE: Vector2 = Vector2(9, 3)
## 纵向补偿上段茎拉伸的比例，让领带尖落在叶片上缘附近。
const TIE_SCALE: Vector2 = Vector2(1.0, 0.72)


## 四转后头使用独立的白色镜架裁片，与黑色镜架共用眼位。
const REAR_WHITE_GLASSES: Rect2 = Rect2(36, 4, 40, 28)
## 后头镜架翻转并收窄，以双眼为中心略向外倾，贴合后头的脸型。
const REAR_HEAD_MOUNT := Transform2D(Vector2(-0.760, 0.126), Vector2(0.135, 0.809), Vector2(49.2, -3.7))
## 后头没有独立茎分件，领结压在下颌边缘，带尖沿下颌向共用的茎垂下。
const REAR_KNOT_ON_FACE: Vector2 = Vector2(33.0, 47.5)
## 后头的领带短于前头，避免卷到身下的叶片。
const REAR_TIE_SCALE: Vector2 = Vector2(0.77, 0.76)
## 后领带朝共用茎略微倾斜，单位为弧度。
const REAR_TIE_ROTATION: float = -0.18


## 在静态卡面 [param preview] 应用 [param rank] 次转职外观，0 恢复原图。
## 返回是否找到并应用到预期的部件。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant001PeaShooterSingle/Body/BodyCorrect") as Node2D # 各卡面保留原物种的枢轴。
	if body == null:
		body = preview.get_node_or_null(^"Plant008PeaShooterDouble/Body/BodyCorrect") as Node2D
	if body != null:
		return apply_to_body(body, rank, false, false)
	return apply_to_body(preview.get_node_or_null(^"Plant029SplitPea/Body/BodyCorrect") as Node2D, rank, true, false)


## 给 [param body] 套用 [param rank] 次转职配饰，0 撤销配饰。[param split_pea] 为真时分别装配前后头。
## 重复切换时复用原精灵。缺少原分件或纹理时返回 false。
static func apply_to_body(body: Node2D, rank: int, split_pea: bool = false, animate: bool = true) -> bool:
	if body == null or rank < 0 or rank > HEAD_REGIONS.size():
		return false
	var layers_path: NodePath = ^"Anim_idle/stem_correct" if split_pea else ^"Anim_stem/stem_correct" # 裂荚的双头共用一层。
	var layers := body.get_node_or_null(layers_path) as Node2D # 卡面和实战都保留这个动画层。
	if layers == null:
		return false
	var front := layers.get_node_or_null(^"Anim_face") as Sprite2D # 由各自的前头轨道驱动。
	var stalk := body.get_node_or_null(^"Stalk_top") as Sprite2D # 上段茎压在前头下颌后方。
	var rear := layers.get_node_or_null(^"SplitPea_head") as Sprite2D if split_pea else null # 后头独立待机和开火。
	if front == null or stalk == null or (split_pea and rear == null):
		return false

	var atlas := load(GEAR_ATLAS_PATH) as Texture2D if rank > 0 else null # 只有转职过的实例需要图集。
	if rank > 0 and atlas == null:
		return false
	_apply_head_gear(front, &"PeaPromotionGear", rank, atlas, false, animate)
	_apply_tie(stalk, rank, atlas)
	if rear != null:
		_apply_head_gear(rear, &"SplitPeaRearPromotionGear", rank, atlas, true, animate)
		_apply_tie(rear, rank, atlas, true)
	return true


## 将 [param rank] 对应的领带从 [param atlas] 裁出并扣在 [param anchor] 上。
## [param tuck_under_chin] 为真时让后头下颌遮住领结上缘，低于三转时撤销领带。
static func _apply_tie(anchor: Sprite2D, rank: int, atlas: Texture2D, tuck_under_chin: bool = false) -> void:
	var tie := anchor.get_node_or_null(^"PeaPromotionTie") as Sprite2D # 前领跟随上段茎，后领跟随下颌。
	if rank < 3:
		Binding.remove_layer(anchor, &"PeaPromotionTie")
		return
	if tie == null:
		tie = _make_cutout(&"PeaPromotionTie", atlas, anchor.use_parent_material)
		tie.offset = -KNOT_IN_TIE
		if tuck_under_chin:
			tie.position = REAR_KNOT_ON_FACE
			tie.scale = REAR_TIE_SCALE
			tie.rotation = REAR_TIE_ROTATION
			tie.show_behind_parent = true
		else:
			tie.position = KNOT_ON_STALK
			tie.scale = TIE_SCALE
		anchor.add_child(tie)
	tie.region_rect = TIE_REGIONS[rank - 3]
	tie.show()


## 在 [param face] 的眨眼层之后放置 [param sprite_name]，按 [param rank] 从 [param atlas] 取图。
## [param rear_head] 为真时仅佩戴独立墨镜，挂点随后头脸部变换。
static func _apply_head_gear(face: Sprite2D, sprite_name: StringName, rank: int, atlas: Texture2D,
		rear_head: bool, animate: bool) -> void:
	var layers := face.get_parent() as Node2D # 配饰作为兄弟节点绘制，镜片能盖住眨眼层。
	var gear := layers.get_node_or_null(NodePath(sprite_name)) as Sprite2D # 同一个头反复切换转数时复用。
	if rank == 0:
		Pose.remove(face, GEAR_MOUNT)
		Binding.remove_layer(layers, sprite_name)
		return
	var fit: Transform2D = REAR_HEAD_MOUNT if rear_head else Transform2D.IDENTITY # 后头采用独立的眼位变换。
	if gear == null:
		gear = _make_cutout(sprite_name, atlas, face.use_parent_material)
		gear.transform = face.transform * fit
		layers.add_child(gear)
	Pose.follow_transform(face, gear, GEAR_MOUNT, fit, animate)
	var seat: Rect2 = HEAD_REGIONS[0] if rear_head else HEAD_REGIONS[rank - 1] # 后头换色继续对准独立墨镜的眼位。
	gear.region_rect = REAR_WHITE_GLASSES if rear_head and rank == 4 else seat
	gear.offset = HEAD_FRAME_ORIGIN + seat.position.posmodv(HEAD_FRAME_SIZE)
	gear.show()


## 用 [param atlas] 创建名为 [param sprite_name] 的裁片精灵并返回。
## [param inherit_material] 沿用原分件对父材质的设置；裁片坐标使用贴图左上角。
static func _make_cutout(sprite_name: StringName, atlas: Texture2D, inherit_material: bool) -> Sprite2D:
	var sprite := Sprite2D.new() # 按原贴图坐标绘制，避免图集相邻裁片串色。
	sprite.name = sprite_name
	sprite.centered = false
	sprite.texture = atlas
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.use_parent_material = inherit_material
	return sprite
