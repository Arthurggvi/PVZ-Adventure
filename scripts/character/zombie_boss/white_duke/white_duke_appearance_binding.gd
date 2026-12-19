## 白爵士实例的外观绑定；共享离线纹理，不共享骨架节点或可变动画库。
extends RefCounted

const Appearance = preload("res://scripts/character/zombie_boss/white_duke/white_duke_appearance.gd")
const HAND_TRACK := "Zombie_Jackson_innerarm_hand:texture"

## 仅本实例的绑定与骨架节点引用。共享Appearance只读。
var _appearance: Appearance
var _parts: Node2D
var _records: Dictionary = {}
var _coat: Dictionary[String, Sprite2D] = {}
var _hand_tracks: Array[Dictionary] = []
var _hat: Sprite2D
var _glasses: Sprite2D

## [param parts] 是原生BodyCorrect骨架；[param appearance] 由本场景静态依赖准备。
func configure(parts: Node2D, appearance: Appearance) -> void:
	_parts = parts
	_appearance = appearance
	assert(_appearance != null)
	for entry: Dictionary in appearance.coat_slots:
		var key: String = String(entry["name"])
		if not _records.has(key):
			_records[key] = {}
		_records[key][int(entry["phase"])] = entry
	_install_coat()
	_install_accessories()

## 沿用原全局变换与锚点几何，绝不重算美术分件的设计位置。
func _install_coat() -> void:
	var torso: Sprite2D = _parts.get_node("Zombie_Jackson_body1")
	var basis := torso.global_transform * Transform2D(0.0, Vector2(-7, 8))
	for key: String in _records:
		var rec: Dictionary = _records[key][1]
		var anchor: Sprite2D = _parts.get_node(String(rec["anchor"]))
		var sprite := Sprite2D.new()
		sprite.name = "WhiteDuke_" + key
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sprite.texture = rec["texture"]
		sprite.z_index = int(rec["z"]) - anchor.z_index
		anchor.add_child(sprite)
		var point: Array = rec["origin"]
		var offset := Transform2D(0.0, Vector2(float(point[0]), float(point[1])))
		offset = offset.scaled_local(Vector2.ONE * float(rec["scale"]))
		sprite.transform = anchor.global_transform.affine_inverse() * basis * offset
		_coat[key] = sprite

## 原配件节点、局部变换及层次保持不变；所有纹理已随场景加载。
func _install_accessories() -> void:
	_glasses = Sprite2D.new()
	_glasses.name = "WhiteDuke_Glasses"
	_glasses.centered = false
	_glasses.position = Vector2(-4, 21)
	_glasses.scale = Vector2.ONE * 0.44
	_glasses.z_index = 2
	_parts.get_node("Anim_head1").add_child(_glasses)
	var tex: Texture2D = _appearance.hat
	_hat = Sprite2D.new()
	_hat.name = "WhiteDuke_Fedora"
	_hat.texture = tex
	_hat.centered = true
	_hat.position = Vector2(-8, -11) + Vector2(tex.get_size()) * 0.29
	_hat.scale = Vector2.ONE * 0.58
	_hat.rotation_degrees = -15.0
	_hat.z_index = 2
	_parts.get_node("Anim_hair").add_child(_hat)

## [param original] 提供权威纹理路径；[param clip] 为每个Boss私有动画，保留原关键帧与时长。
func register_animation(original: Animation, clip: Animation) -> void:
	for track: int in range(original.get_track_count()):
		if not String(original.track_get_path(track)).contains(HAND_TRACK):
			continue
		for key: int in range(original.track_get_key_count(track)):
			var source: Texture2D = original.track_get_key_value(track, key) as Texture2D
			if source == null:
				continue
			var one: Texture2D = _appearance.hand_texture(source.resource_path, false)
			var two: Texture2D = _appearance.hand_texture(source.resource_path, true)
			if one == null or two == null:
				push_error("White Duke appearance requires offline rebake: " + source.resource_path)
				continue # 保留原动画，避免未知素材被替换成空纹理。
			_hand_tracks.append({"clip":clip,"track":track,"key":key,"one":one,"two":two})

## 仅绑定本阶段纹理，不打开文件、不创建或读回GPU图像。
func apply_parts(phase_two: bool) -> void:
	var phase: int = 2 if phase_two else 1
	for key: String in _records:
		_coat[key].texture = _records[key][phase]["texture"]
	for part: Node in _parts.get_children():
		if not part is Sprite2D:
			continue
		var texture: Texture2D = _appearance.part_texture(part.name, phase_two)
		if texture != null:
			(part as Sprite2D).texture = texture
	_glasses.texture = _appearance.glasses_two if phase_two else _appearance.glasses_one
	_hat.visible = not phase_two

## 仍在原特效启停之后更新原动画关键帧，保持原阶段切换顺序。
func apply_hands(phase_two: bool) -> void:
	for binding: Dictionary in _hand_tracks:
		var clip: Animation = binding["clip"]
		clip.track_set_key_value(int(binding["track"]), int(binding["key"]), binding["two"] if phase_two else binding["one"])
