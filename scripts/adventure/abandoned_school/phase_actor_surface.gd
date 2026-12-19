## 追踪原生身体精灵及肩臂挂点，轮廓材质和雾卷共用同一份姿态结构。
extends RefCounted

var actor: WeakRef
var parts: Array[WeakRef] = []
var group: int = 0
var _pool: RefCounted
## 依绘制顺序缓存肩部精灵，植物使用体表边缘的主体精灵。
var _shoulders: Array[WeakRef] = []
## 依绘制顺序缓存前臂精灵，装备或姿势切换时跟随当前可见部件。
var _forearms: Array[WeakRef] = []
## 植物优先从茎的上段卷出薄雾，避免雾堆到根部。
var _stems: Array[WeakRef] = []

func configure(source: Character000Base, pool: RefCounted, channel: int) -> void:
	actor = weakref(source)
	_pool = pool
	group = channel
	refresh()

func amount(clock: float) -> float:
	return _pool.strength(group, clock)

## Topology changes and material changes (mask/imitater) use the same refresh entry.
func refresh() -> void:
	var source := actor.get_ref() as Character000Base
	if not is_instance_valid(source) or not is_instance_valid(source.body):
		return
	parts.clear()
	_shoulders.clear()
	_forearms.clear()
	_stems.clear()
	_collect(source.body)
	var rig: Node = source.body.get_node_or_null("BodyCorrect") # 原生姿态树，独立于掉落的部件。
	for reference: WeakRef in parts:
		var part := reference.get_ref() as CanvasItem
		if is_instance_valid(part):
			_pool.bind_surface(part, group)
			if rig != null and rig.is_ancestor_of(part):
				_cache_curl_anchor(String(part.name).to_lower(), reference)

## 按原生姿态节点名 [param label] 登记 [param reference]，在刷新结构时识别一次。
func _cache_curl_anchor(label: String, reference: WeakRef) -> void:
	if group == 0:
		if label.contains("stem") or label.contains("stalk_top"):
			_stems.append(reference)
		elif label == "anim_idle" or label == "anim_face" or label.ends_with("_body") or label.ends_with("_head"):
			_shoulders.append(reference)
	elif label.contains("shoulder") or label.contains("upperarm") or label.contains("arm_upper") or label.ends_with("arm1"):
		_shoulders.append(reference)
	elif label.contains("forearm") or label.contains("lowerarm") or label.contains("arm_lower") or label.ends_with("arm2"):
		_forearms.append(reference)
	elif label.ends_with("arm_screendoor"):
		# 持网门时使用合在一张精灵里的屈臂，两个雾卷取其不同位置。
		_shoulders.append(reference)
		_forearms.append(reference)

## 返回当前可见的雾卷挂点。[param forearm] 指定前臂，植物仅使用茎或主体轮廓。
func curl_anchor(forearm: bool) -> Node2D:
	if group == 0 and not forearm:
		var stem := _visible_anchor(_stems) # 以已有贴图为准，空变换节点可以留给动画继续使用。
		if stem != null:
			return stem
	return _visible_anchor(_forearms if forearm else _shoulders)

## 在 [param candidates] 中返回绘制顺序最靠前、当前有图的挂点，未找到时返回 null。
static func _visible_anchor(candidates: Array[WeakRef]) -> Node2D:
	for i: int in range(candidates.size() - 1, -1, -1): # 从最靠近画面的原生部件开始。
		var part := candidates[i].get_ref() as Node2D # 断肢、换装或动画可能令旧挂点失效。
		if not is_instance_valid(part) or not part.is_visible_in_tree():
			continue
		if part.modulate.a <= 0.0 or part.self_modulate.a <= 0.0:
			continue
		if part is Sprite2D and part.texture == null:
			continue
		if part is AnimatedSprite2D and part.sprite_frames == null:
			continue
		return part
	return null

func _collect(node: Node) -> void:
	if node is Sprite2D or node is AnimatedSprite2D:
		parts.append(weakref(node))
	for child: Node in node.get_children():
		_collect(child)
