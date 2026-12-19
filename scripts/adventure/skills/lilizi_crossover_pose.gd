## 原生植物/僵尸的只读姿势快照。复用现有纹理帧读取器，不复制角色、脚本、碰撞器或生成新纹理。
extends RefCounted
const Part = preload("res://scripts/battle/environment/battle_silhouette_part.gd")
const LIMIT: int = 26
var parts: Array[Part] = []
var bounds := Rect2()
var origin: Vector2
var born: float = 0.0
var label: String = ""

func _init(actor: Character000Base, age: float) -> void:
	origin = actor.global_position
	born = age
	var root: Node2D = actor.body
	if not is_instance_valid(root): return
	var sprites: Array[Node] = root.find_children("*", "Sprite2D", true, false)
	sprites.append_array(root.find_children("*", "AnimatedSprite2D", true, false))
	for sprite: Node2D in sprites:
		if parts.size() >= LIMIT: break
		if not sprite.is_visible_in_tree() or sprite.self_modulate.a < 0.03: continue
		var item := Part.new(sprite)
		if not item.read_frame(): continue
		item.pose = sprite.global_transform
		item.pose.origin -= origin
		item.opacity = sprite.self_modulate.a
		item.sprite = null
		var box: Rect2 = item.pose * item.rect.abs()
		bounds = box if parts.is_empty() else bounds.merge(box)
		parts.append(item)
	if actor is Plant000Base:
		label = str(Global.character_registry.get_plant_info(actor.spawn_species_id(), CharacterRegistry.PlantInfoAttribute.PlantName))

## [param canvas] 只负责绘制冻结姿势；通过同一合成矩阵整体旋转而不改部件。
func paint(canvas: CanvasItem, at: Vector2, scale_factor: float, angle: float, tint: Color, center: bool = false) -> void:
	var matrix := Transform2D(angle, Vector2.ONE * scale_factor, 0.0, at)
	if center: matrix = matrix.translated_local(-bounds.get_center())
	for part: Part in parts:
		canvas.draw_set_transform_matrix(matrix * part.pose)
		canvas.draw_texture_rect_region(part.texture, part.rect, part.source, Color(tint.r,tint.g,tint.b,tint.a*part.opacity))
	canvas.draw_set_transform(Vector2.ZERO)
