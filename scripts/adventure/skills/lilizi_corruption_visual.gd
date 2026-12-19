## 素材故障：原生分件仍由原动画驱动，独立代理只替换渲染，不修改骨骼、图集、碰撞和共享资源。
extends Node

## 转职静态锚点的原始素材身份，不让绘制退役改变故障选材顺序。
const SpriteSource = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")

## 单阶段绘制预算；超额实体依然参与逻辑污染。
const PART_LIMIT: int = 420
const DONOR_LIMIT: int = 150
## 采用真实战场纹理；每个原始分件仅保留一次弱引用。
var _records: Dictionary[int, Dictionary] = {}
var _seen: Dictionary[int, WeakRef] = {}
var _donors: Array[Texture2D] = []
var _donor_ids: Dictionary[int, bool] = {}
var _context: CharacterSkillContext
var _rng: RandomNumberGenerator
var _missing: ImageTexture
var _active: bool = true
## 罕见全场同色/同缩放事件；0 表示独立错乱。
var _uniform_scale: float = 0.0
var _uniform_missing: bool = false

func _init(context: CharacterSkillContext, rng: RandomNumberGenerator) -> void:
	_context = context
	_rng = rng

## 从真实动画当前帧取原生纹理，使用 AtlasTexture 时保留子区域。
func _texture(part: CanvasItem) -> Texture2D:
	if part is AnimatedSprite2D:
		if part.sprite_frames != null and part.sprite_frames.has_animation(part.animation) and part.frame < part.sprite_frames.get_frame_count(part.animation):
			return part.sprite_frames.get_frame_texture(part.animation, part.frame)
	elif part is Sprite2D:
		var texture: Texture2D = SpriteSource.source_texture(part) # 保留故障技能既有原始素材候选。
		if texture == null: return null
		if part.region_enabled or part.hframes > 1 or part.vframes > 1:
			if texture is AtlasTexture:
				return null # 禁止嵌套代理图集。
			var rect: Rect2 = part.region_rect if part.region_enabled else Rect2(Vector2.ZERO, texture.get_size())
			var frame_size: Vector2 = rect.size / Vector2(part.hframes, part.vframes)
			var atlas := AtlasTexture.new()
			atlas.atlas = texture
			atlas.region = Rect2(rect.position + Vector2(part.frame_coords) * frame_size, frame_size)
			atlas.filter_clip = true
			return atlas
		return texture
	return null

func _parts(root: Node) -> Array[CanvasItem]:
	var result: Array[CanvasItem] = []
	if root is Sprite2D or root is AnimatedSprite2D:
		result.append(root)
	for part: Node in root.find_children("*", "Sprite2D", true, false):
		if not part.has_meta(&"lilizi_proxy"):
			result.append(part as CanvasItem)
	for part: Node in root.find_children("*", "AnimatedSprite2D", true, false):
		result.append(part as CanvasItem)
	return result

## [param roots] 是真实角色身体、卡面或拾取物；先收集全部源素材再污染，避免错误递归取样。
func collect(roots: Array) -> void:
	for root: Node in roots:
		if not is_instance_valid(root) or root.is_queued_for_deletion() or _seen.has(root.get_instance_id()):
			continue
		for part: CanvasItem in _parts(root):
			if _donors.size() >= DONOR_LIMIT:
				return
			if not part.is_visible_in_tree():
				continue
			var texture: Texture2D = _texture(part)
			if texture == null or _donor_ids.has(texture.get_instance_id()):
				continue
			var size: Vector2 = texture.get_size()
			if minf(size.x, size.y) < 5.0 or maxf(size.x, size.y) > 512.0:
				continue
			_donors.append(texture)
			_donor_ids[texture.get_instance_id()] = true

func _missing_texture() -> Texture2D:
	if _missing == null:
		var pixels: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8) # 仅一次16像素棋盘，不读取显存。
		pixels.fill(Color("#180b22"))
		pixels.fill_rect(Rect2i(0, 0, 8, 8), Color("#ff25cb"))
		pixels.fill_rect(Rect2i(8, 8, 8, 8), Color("#ff25cb"))
		_missing = ImageTexture.create_from_image(pixels)
	return _missing

## [param root] 一次性污染实际可见分件；新入场对象走同一入口。
func infect(root: Node, force: bool = false) -> bool:
	if not _active or not is_instance_valid(root) or root.is_queued_for_deletion() or _donors.is_empty():
		return false
	var identity: int = root.get_instance_id()
	if _seen.has(identity) and not force:
		return false
	var parts: Array[CanvasItem] = _parts(root)
	if parts.is_empty(): return false
	var group_angle: float = [0.0, 0.0, PI / 2.0, -PI / 2.0, PI][_rng.randi_range(0, 4)]
	var group_scale: float = _uniform_scale if _uniform_scale > 0.0 else _rng.randf_range(0.60, 1.65)
	var group_shift := Vector2(_rng.randf_range(-13.0, 13.0), _rng.randf_range(-17.0, 12.0))
	var whole: bool = _rng.randf() < 0.30
	var whole_donor: Texture2D = _donors[_rng.randi_range(0, _donors.size() - 1)]
	var used: int = 0 # 每实体保留独立分件预算，不让一个巨人吃完整个全场额度。
	for part: CanvasItem in parts:
		if used >= 12: break
		if _records.size() >= PART_LIMIT and not _records.has(part.get_instance_id()):
			break
		if not part.is_visible_in_tree() or _rng.randf() < 0.18:
			continue
		var source: Texture2D = _texture(part)
		if source == null:
			continue
		var size: Vector2 = source.get_size()
		if minf(size.x, size.y) < 4.0 or maxf(size.x, size.y) > 512.0:
			continue
		var donor: Texture2D = whole_donor if whole else _donors[_rng.randi_range(0, _donors.size() - 1)]
		if _uniform_missing or _rng.randf() < 0.055:
			donor = _missing_texture()
		_replace(part, donor, size, group_angle, group_scale, group_shift)
		used += 1
	if used > 0: _seen[identity] = weakref(root)
	return used>0

## 代理作为原分件子节点，随原有骨骼/动画运动，隐藏仅原分件绘制，不禁用其子节点。
func _replace(part: CanvasItem, donor: Texture2D, size: Vector2, angle: float, factor: float, shift: Vector2) -> void:
	var identity: int = part.get_instance_id()
	var record: Dictionary = _records.get(identity, {})
	var proxy: Sprite2D
	if record.is_empty():
		proxy = Sprite2D.new()
		proxy.set_meta(&"lilizi_proxy", true)
		var original: Color = part.self_modulate
		part.self_modulate = Color(original.r, original.g, original.b, 0.0)
		part.add_child(proxy)
		_records[identity] = {"part": weakref(part), "proxy": weakref(proxy), "color": original}
	else:
		proxy = record.proxy.get_ref() as Sprite2D
		if not is_instance_valid(proxy):
			return
	proxy.texture = donor
	var donor_size: Vector2 = donor.get_size()
	var fit: float = maxf(size.x, size.y) / maxf(1.0, maxf(donor_size.x, donor_size.y))
	proxy.scale = Vector2(fit * factor * _rng.randf_range(0.65, 1.75), fit * factor * _rng.randf_range(0.70, 1.55))
	proxy.rotation = angle + _rng.randf_range(-0.55, 0.55)
	proxy.position = shift + Vector2(_rng.randf_range(-9.0, 9.0), _rng.randf_range(-8.0, 8.0))
	if part is Sprite2D:
		proxy.position += SpriteSource.source_rect(part).get_center()
	elif part is AnimatedSprite2D:
		proxy.position += part.offset if part.centered else part.offset + size * 0.5
	proxy.flip_h = _rng.randf() < 0.22
	proxy.self_modulate = Color.from_hsv(_rng.randf(), _rng.randf_range(0.20, 0.90), _rng.randf_range(0.65, 1.0), 1.0)

## 罕见事件对仍在场的分件重新编译，不产生第二份代理。
func reroll(roots: Array[Node], mode: int = 0) -> Array[Node]:
	_uniform_missing = mode == 1
	_uniform_scale = 0.25 if mode == 2 else (2.7 if mode == 3 else 0.0)
	var changed: Array[Node]=[]
	for root: Node in roots:
		if infect(root,true) and changed.size()<24: changed.append(root)
	_uniform_missing = false
	_uniform_scale = 0.0
	return changed

## [param root] 对已感染的显示代理施加统一的跳跃偏移，不修改真实身体/碰撞。
func bounce(root: Node) -> void:
	for part: CanvasItem in _parts(root):
		var record: Dictionary = _records.get(part.get_instance_id(), {})
		if record.is_empty(): continue
		var proxy: Sprite2D = record.proxy.get_ref() as Sprite2D
		if not is_instance_valid(proxy): continue
		var base: Vector2 = proxy.position
		var hop: Tween = proxy.create_tween()
		hop.tween_property(proxy, "position", base + Vector2(0, -45), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop.tween_property(proxy, "position", base, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

## 低频清理死亡对象；不扫描全局场景树。
func prune() -> void:
	for id: int in _records.keys():
		var record: Dictionary = _records[id]
		if not is_instance_valid(record.part.get_ref()):
			_records.erase(id)
	for id: int in _seen.keys():
		if not is_instance_valid(_seen[id].get_ref()):
			_seen.erase(id)

func shutdown() -> void:
	if not _active:
		return
	_active = false
	for record: Dictionary in _records.values():
		var part: CanvasItem = record.part.get_ref() as CanvasItem
		var proxy: Sprite2D = record.proxy.get_ref() as Sprite2D
		if is_instance_valid(part) and is_zero_approx(part.self_modulate.a):
			part.self_modulate = record.color
		if is_instance_valid(proxy):
			proxy.hide()
			proxy.queue_free()
	_records.clear()
	_seen.clear()
	_donors.clear()
	_donor_ids.clear()

func _exit_tree() -> void:
	shutdown()
