## 验证红焰和狱焰贯穿时的染色复制、原生命中动画、僵王显示层级和独立退场。
extends Node

## 命中表现沿用正式火豆的延迟装配资源。
const EFFECT: PackedScene = preload("res://scenes/fx/fire_pea_impact_effect.tscn")
## 判定每帧位置、纹理、可见和颜色的美术原场景。
const REFERENCE: PackedScene = preload("res://scenes/fx/fire_pea_impact.tscn")
## [method _check] 记录失败后仍检查其余独立行为。
var _failures: PackedStringArray = []

## 等待场景入树后再模拟独立战场容器。
func _ready() -> void:
	_run.call_deferred()

## [param valid] 表示行为是否符合预期；[param label] 标识失败的验收项。
func _check(valid: bool, label: String) -> void:
	if not valid and not _failures.has(label):
		_failures.append(label)

## [param candidate] 和 [param source] 指向同一美术帧的两个播放器，不要求它们位于相同父节点。
func _same_art(candidate: AnimationPlayer, source: AnimationPlayer) -> bool:
	var actual := candidate.get_parent().get_node(^"Body") as Node2D # 效果内的原生三片动画。
	var expected := source.get_parent().get_node(^"Body") as Node2D # 直接实例化的美术来源。
	for item: Sprite2D in expected.get_children():
		var other := actual.get_node_or_null(NodePath(item.name)) as Sprite2D # 按裁片名寻找对应物。
		if other == null or other.texture != item.texture or other.transform != item.transform \
				or other.visible != item.visible or other.self_modulate != item.self_modulate:
			return false
	return true

## [param kind] 为选用红焰或狱焰材质的转职弹。58个独立显示步覆盖完整0.75秒动画和随后的退场。
func _test_kind(kind: StringName) -> void:
	var world := Node2D.new() # 移动容器，避免在原点掩盖重挂坐标错误。
	world.position = Vector2(8.0, 4.0)
	add_child(world)
	var projectile := Node2D.new() # 原弹的局部位置及按行排序。
	projectile.position = Vector2(45.0, 77.0)
	projectile.z_index = 195
	world.add_child(projectile)
	var effect := EFFECT.instantiate() as BulletEffect006PeaFire # 与正式火豆延迟装配相同的 owner。
	projectile.add_child(effect)
	effect.owner = projectile
	_check(not effect.visible and effect.is_bullet_effect, "dormant")
	effect.ensure_visual()
	var clip := effect.animation_player # 原件先染色，再按贯穿命中路径复制。
	var ink := RepeaterVisualPalette.make_material(kind, 0, 0.0) # 正式转职调色板。
	var part := clip.get_parent().get_node(^"Body/Anim_done") as Sprite2D # 被复制的原画裁片。
	part.material = ink
	var copy := effect.duplicate() as BulletEffect006PeaFire # 与原生命中门面的贯穿复制一致。
	projectile.add_child(copy)
	copy.owner = projectile
	copy.ensure_visual()
	var copied_part := copy.animation_player.get_parent().get_node(^"Body/Anim_done") as Sprite2D # 副本保留已施加的材质。
	_check(copy.animation_player != clip and copied_part.material == ink, "%s painted copy" % kind)
	var reference := REFERENCE.instantiate() as Node2D # 独立的原始动画用于逐帧对照。
	world.add_child(reference)
	var source := reference.get_node(^"AnimationPlayer") as AnimationPlayer # 三个播放器均手动推进，隔离机器帧率。
	for player: AnimationPlayer in [clip, copy.animation_player, source]:
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	effect.activate_bullet_effect()
	copy.activate_bullet_effect(true)
	source.play(&"fire_done")
	_check(effect.get_parent() == world and copy.get_parent() == world, "detached")
	_check(effect.global_position == projectile.global_position and copy.global_position == projectile.global_position, "world position")
	_check(effect.z_index == 195 and effect.z_as_relative and copy.z_index == 4001 and not copy.z_as_relative, "depth")
	_check(effect.visible and copy.visible and clip.current_animation == &"fire_done", "active fire_done")
	projectile.free()
	for frame: int in 58:
		if is_instance_valid(effect) and is_instance_valid(copy):
			clip.advance(1.0 / 60.0)
			copy.animation_player.advance(1.0 / 60.0)
			source.advance(1.0 / 60.0)
			_check(_same_art(clip, source) and _same_art(copy.animation_player, source), "%s authored pieces" % kind)
		elif frame < 45:
			_check(false, "%s vanished early" % kind)
		await get_tree().process_frame
	_check(not is_instance_valid(effect) and not is_instance_valid(copy), "%s lifetime" % kind)
	world.free()

## 两种转职独立运行，以非零退出码将分件漂移或贯穿复制错误交给验收脚本。
func _run() -> void:
	for kind: StringName in [&"ember", &"hell"]:
		await _test_kind(kind)
	print("FIRE_PEA_IMPACT_LIFECYCLE_RESULT ", JSON.stringify({"frames_per_kind":58, "failures":_failures}))
	get_tree().quit(0 if _failures.is_empty() else 1)
