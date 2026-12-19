## 高坚果的逐转服饰共用一个贴壳图层，原生壳体继续负责动画和破损换图。
extends RefCounted
class_name AdventureTallnutPromotionArt

## 高坚果的物种编号。
const PLANT_TYPE: int = 24
## 四档透明位图，只在使用转职外观时加载。
const ATLAS_PATH: String = "res://assets/adventure/plants/tallnut/promotion_wardrobe.png"
## 保留壳体绘制所有权的公用精灵挂接方法。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 壳体持有的服饰层，切换转数时复用。
const OUTFIT_LAYER: StringName = &"TallnutPromotionOutfit"
## 双倍分辨率图集内依次为墨镜、领带、礼帽和大衣的累积裁片。
const REGIONS: Array[Rect2] = [
	Rect2(2, 2, 131, 63),
	Rect2(2, 86, 180, 179),
	Rect2(188, 2, 192, 289),
	Rect2(386, 2, 206, 336),
]
## 各裁片相对参考壳图原点的偏移，单位为双倍分辨率像素。
const OFFSETS: Array[Vector2] = [
	Vector2(54, 52), Vector2(9, 52), Vector2(9, -58), Vector2(-1, -58),
]
## 保留卡面原尺寸，给三、四转的帽顶留出卡框边距。
const CARD_SCALE_META: StringName = &"tallnut_outfit_card_scale"
## 帽子装上后围绕原卡面脚点缩小，保留其与费用区的间距。
const CARD_HAT_SCALE: float = 0.92
## 戴墨镜前的原生眨眼层透明度，恢复零转时取回。
const BLINK_ALPHA_META: StringName = &"tallnut_uncovered_blink_alpha"


## 给 [param preview] 内的小像装配 [param rank] 转服饰，返回是否找到原生挂点。
## 三、四转将卡面小像略微缩进，零至二转恢复原构图。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var model := preview.get_node_or_null(^"Plant024TallNut") as Node2D # 卡面角色小像的脚点。
	if model == null or not apply_to_body(model.get_node_or_null(^"Body/BodyCorrect") as Node2D, rank):
		return false
	if rank >= 3 and not model.has_meta(CARD_SCALE_META):
		model.set_meta(CARD_SCALE_META, model.scale)
	if model.has_meta(CARD_SCALE_META):
		var original_scale: Vector2 = model.get_meta(CARD_SCALE_META) # 换阶始终从同一比例计算。
		model.scale = original_scale * CARD_HAT_SCALE if rank >= 3 else original_scale
	return true


## 给 [param body] 的原生壳体应用 [param rank] 转服饰，0 移除服饰并恢复可见眨眼。
## 配饰随壳体缩放、倾斜和移动，原壳体的掉血换图继续生效。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > REGIONS.size():
		return false
	var shell := body.get_node_or_null(^"Anim_idle") as Sprite2D # 三种壳图共同使用同一动画原点。
	if shell == null:
		return false
	if rank == 0:
		Binding.remove_layer(shell, OUTFIT_LAYER)
		_cover_blink(body, false)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 单次加载的裁片图集由实际着装实例持有。
	if atlas == null:
		return false
	var part: Sprite2D = Binding.ensure_layer(shell, OUTFIT_LAYER) # 衣襟、接触阴影和镜框保持固定绘制顺序。
	part.texture = atlas
	part.region_enabled = true
	part.region_filter_clip_enabled = true
	part.region_rect = REGIONS[rank - 1]
	part.centered = false
	part.offset = Vector2.ZERO
	part.position = OFFSETS[rank - 1] * 0.5
	part.scale = Vector2(0.5, 0.5)
	part.z_index = 1
	part.use_parent_material = true
	_cover_blink(body, true)
	return true


## 在 [param body] 的半透明眨眼补片上切换 [param covered]，保持墨镜遮眼和眨眼时钟。
static func _cover_blink(body: Node2D, covered: bool) -> void:
	var blink := body.get_node_or_null(^"blink") as Sprite2D # 只有播放动作的场景才有这张运行时补片。
	if blink == null:
		return
	if covered:
		if not blink.has_meta(BLINK_ALPHA_META):
			blink.set_meta(BLINK_ALPHA_META, blink.self_modulate.a)
		blink.self_modulate.a = 0.0
	elif blink.has_meta(BLINK_ALPHA_META):
		blink.self_modulate.a = float(blink.get_meta(BLINK_ALPHA_META))
		blink.remove_meta(BLINK_ALPHA_META)
