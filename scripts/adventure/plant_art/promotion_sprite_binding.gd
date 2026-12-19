## 静态纹理所有权：原生动画锚点与替换绘制层分离。只接受不再由动画写纹理的锚点。
extends RefCounted

## 由锚点自身持有的还原资料；不会创建全局纹理或节点缓存。
const SOURCE_META: StringName = &"promotion_sprite_source"

## [param anchor] 原生姿态节点，[param name_] 唯一实际替换层名称。
## 返回原子节点；同一锚点重复换阶复用，不复制骨骼。
static func ensure_layer(anchor: Node2D, name_: StringName) -> Sprite2D:
	var layer := anchor.get_node_or_null(NodePath(name_)) as Sprite2D # 仅操作约定的本体或装饰层。
	if layer == null:
		layer = Sprite2D.new()
		layer.name = name_
		if anchor is Sprite2D:
			layer.centered = anchor.centered
			layer.offset = anchor.offset
		layer.texture_filter = anchor.texture_filter
		anchor.add_child(layer)
	return layer

## [param anchor] 仅负责姿态，[param replacement] 为实际替换图。
## 保存原纹理/矩形与自身色，清除实际绘制，不改变可见性、变换、子层材质或层级。
static func replace(anchor: Sprite2D, name_: StringName, replacement: Texture2D) -> void:
	assert(replacement != null)
	if not anchor.has_meta(SOURCE_META):
		assert(anchor.texture != null, "Static source texture required")
		anchor.set_meta(SOURCE_META, {"texture":anchor.texture,"rect":anchor.get_rect(),"color":anchor.self_modulate})
	var layer: Sprite2D = ensure_layer(anchor,name_) # 原子层的独立材质和颜色合同仍然有效。
	layer.texture = replacement
	anchor.self_modulate.a = 0.0 # 保留依赖原锚点透明语义的现有特效合同。
	anchor.texture = null # 不产生透明绘制；没有每帧拦截或补丁式纠正。

## 只删除本绑定拥有的 [param name_] 图层。附加装饰不影响源纹理所有权。
static func remove_layer(anchor: Node2D, name_: StringName) -> void:
	var layer: Node = anchor.get_node_or_null(NodePath(name_)) # 不删除其它系统的子层。
	if layer != null:
		anchor.remove_child(layer)
		layer.free()

## [param anchor] 恢复源纹理与本次接管前的自身颜色；允许重复还原。
static func restore(anchor: Sprite2D, name_: StringName) -> void:
	remove_layer(anchor,name_)
	if not anchor.has_meta(SOURCE_META): return
	var source: Dictionary = anchor.get_meta(SOURCE_META) # 原锚点独享、随实例释放。
	anchor.texture = source.texture
	anchor.self_modulate = source.color
	anchor.remove_meta(SOURCE_META)

## 供明确使用原始锚点纹理身份的机制调用，不用于渲染登记。
static func source_texture(anchor: Sprite2D) -> Texture2D:
	if anchor.has_meta(SOURCE_META):
		var source: Dictionary = anchor.get_meta(SOURCE_META) # 已退役的原画仍是特定效果的逻辑来源。
		return source.texture
	return anchor.texture

## 保持明确依赖原始锚点几何的机制不改变位置；渲染查询继续直接读取当前texture。
static func source_rect(anchor: Sprite2D) -> Rect2:
	if anchor.has_meta(SOURCE_META):
		var source: Dictionary = anchor.get_meta(SOURCE_META) # 此类绑定的原静态图矩形不随帧改变。
		return source.rect
	return anchor.get_rect()
