## 将一次炮弹命中绘成附着在植物当前动画上的紫色短闪。
extends Node2D

## 复用已有的精灵帧区、镜像和局部矩形采样。
const Part = preload("res://scripts/battle/environment/battle_silhouette_part.gd")
## 保留源图明暗和透明轮廓的紫色灼光。
const BURN_SHADER = preload("res://shaders/character/john/barrage_plant_burn.gdshader")
## 同一身体内唯一的烧闪节点路径，也用于限制重叠命中。
const BURN_PATH: NodePath = ^"JohnBarrageBurn"
## 从命中到灼光熄灭的战斗秒数。
const FLASH_SECONDS: float = 0.12
## 同一植物两次亮起之间的最短战斗秒数，连射中留出暗间隔。
const RETRIGGER_SECONDS: float = 0.24
## 初始覆盖比例，原纹理的明暗仍由紫色材质保留。
const PEAK_OPACITY: float = 0.82

## 所有烧闪共用同一无状态材质，强度由各节点透明度控制。
static var _shared_material: ShaderMaterial
## 身体下的原生精灵裁片，重绘时读取它们的当前帧。
var _parts: Array[Part] = []
## 自本次命中经过的战斗秒数。
var _age: float = 0.0

## 为真实受击的 [param plant] 创建一次短闪；连射的重复命中不会延长当前亮度。
static func flash(plant: Plant000Base) -> void:
	var body: BodyCharacter = plant.body # 跟随真实身体的骨骼动画、移动与透明度。
	if not is_instance_valid(body) or not body.is_visible_in_tree() or body.has_node(BURN_PATH):
		return
	var overlay := new() # 一个合并绘制节点，不复制任何植物或贴图。
	overlay.name = BURN_PATH.get_name(0)
	body.add_child(overlay)

## 入树后绑定本株动画裁片，准备第一次短闪。
func _ready() -> void:
	if _shared_material == null:
		_shared_material = ShaderMaterial.new()
		_shared_material.shader = BURN_SHADER
	material = _shared_material
	self_modulate.a = PEAK_OPACITY
	var body: Node = get_parent() # 只扫本体绘制树，排除场景中的其它植物。
	for node: Node2D in body.find_children("*", "Node2D", true, false): # 保留原生树序，包括动画中暂不可见的裁片。
		if node is Sprite2D or node is AnimatedSprite2D:
			_parts.append(Part.new(node))
	queue_redraw()

## [param delta] 为战斗帧耗时；亮度消退后保留短暂暗间隔，再开放下一次烧闪。
func _process(delta: float) -> void:
	_age += delta
	if _age >= RETRIGGER_SECONDS:
		queue_free()
	elif _age >= FLASH_SECONDS:
		hide()
	else:
		self_modulate.a = PEAK_OPACITY * (1.0 - smoothstep(0.015, FLASH_SECONDS, _age))
		queue_redraw()

## 用当前可见裁片的纹理和变换贴合植物姿态，不改原精灵材质。
func _draw() -> void:
	var body: Node = get_parent() # 本节点已经继承身体和它上方的透明度。
	var to_overlay: Transform2D = global_transform.affine_inverse() # 将当前原画姿态变换到本画布。
	for part: Part in _parts: # 逐个绘制仍有效的原生裁片，不复制纹理或动作。
		var sprite: Node2D = part.sprite # 读当前动画帧和位置，随植株姿态变化。
		if not is_instance_valid(sprite) or not sprite.is_visible_in_tree() or not body.is_ancestor_of(sprite):
			continue
		var alpha: float = sprite.self_modulate.a # 保留每个裁片独有的淡入淡出。
		var layer: Node = sprite # 只合成本体以下的透明度，中间部件可以单独淡出。
		while layer != body:
			if layer is CanvasItem:
				alpha *= layer.modulate.a
			layer = layer.get_parent()
		if alpha <= 0.025 or not part.read_frame():
			continue
		draw_set_transform_matrix(to_overlay * sprite.global_transform)
		draw_texture_rect_region(part.texture, part.rect, part.source, Color(1.0, 1.0, 1.0, alpha))
