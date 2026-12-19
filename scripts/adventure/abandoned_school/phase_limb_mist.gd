## 从真实肩臂姿态卷出小团雾，所有实例画在战场角色背后。
extends MultiMeshInstance2D

## 复用屏占面积很小的雾卷着色器。
const CURL_SHADER := preload("res://shaders/adventure/wonderland/phase_limb_mist.gdshader")
## 沿用角色特效读取原生帧矩形的几何入口。
const SpriteGeometry := preload("res://scripts/adventure/research/grave_buster_visual_anchors.gd")
## 上限按每个僵尸两团雾计算，避免密集波次放大绘制负载。
const MAX_CURLS: int = 512
## 二维变换8个浮点数、RGBA颜色4个浮点数、雾卷自定义数据4个浮点数。
const INSTANCE_STRIDE: int = 16
## 固定容量的连续提交缓冲；每次采样仅更新可见实例的变化通道。
var _instance_data := PackedFloat32Array()

## 以 [param noise] 初始化共享雾材质及固定容量的实例网格。
func configure(noise: Texture2D) -> void:
	top_level = true
	global_transform = Transform2D.IDENTITY
	z_as_relative = false
	# 学校底图在背景画布上，此处位于主体、装备和弹道下方。
	z_index = -1
	var shader_material := ShaderMaterial.new() # 雾卷只在本场共享相位时钟。
	shader_material.shader = CURL_SHADER
	shader_material.set_shader_parameter(&"phase_noise", noise)
	material = shader_material
	var quad := QuadMesh.new() # 每团雾将单位四边形缩放为挂点所需的像素范围。
	quad.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = MAX_CURLS
	multimesh.visible_instance_count = 0
	_instance_data.resize(MAX_CURLS * INSTANCE_STRIDE)
	for slot: int in range(MAX_CURLS): # 固定颜色和自定义数据的常量通道只初始化一次。
		var base: int = slot * INSTANCE_STRIDE # 当前实例的连续数据起点。
		_instance_data[base + 8] = 1.0
		_instance_data[base + 9] = 1.0
		_instance_data[base + 10] = 1.0
		_instance_data[base + 15] = 1.0

## 用 [param clock] 的相位强度采样 [param entries] 的挂点，离场实例随下次采样回收。
func update_curls(entries: Array, clock: float) -> void:
	var count := 0 # 本次提交的可见实例数。
	for entry: RefCounted in entries: # 角色表面登记和当前姿态挂点。
		var actor := entry.actor.get_ref() as Character000Base # 生命周期随原生战斗角色。
		if not is_instance_valid(actor) or actor.is_death or not is_instance_valid(actor.body):
			continue
		var strength: float = entry.amount(clock) * actor.modulate.a * actor.body.modulate.a # 跟随相位及原有淡出。
		if strength <= 0.01:
			continue
		var plant: bool = entry.group == 0 # 植物在上半身保留一团雾。
		var seed: float = float(actor.get_instance_id() % 997) / 997.0 # 每名角色固定的翻卷起点。
		var facing: float = -1.0 if actor.body.global_transform.x.x < 0.0 else 1.0 # 随原生姿态镜像雾卷。
		if _append(count, entry.curl_anchor(false), plant, false, facing, seed, strength, actor.body.global_position.y):
			count += 1
		if count == MAX_CURLS:
			break
		if not plant and _append(count, entry.curl_anchor(true), false, true, -facing,
				fposmod(seed + 0.43, 1.0), strength * 0.88, actor.body.global_position.y):
			count += 1
		if count == MAX_CURLS:
			break
	if count > 0:
		# 整个可见前缀共用一次缓冲提交，不再对每团雾分别写入三个原生属性。
		multimesh.buffer = _instance_data
		(material as ShaderMaterial).set_shader_parameter(&"phase_clock", clock)
	if multimesh.visible_instance_count != count:
		multimesh.visible_instance_count = count

## 写入 [param slot] 的单个雾卷，挂点 [param part] 不可用时返回 false。
## [param plant] 限定植物雾卷的高度，[param forearm] 选择手臂上的中心点，
## [param side] 决定翻向，[param seed] 错开周期，[param strength] 控制阶段淡入，
## [param body_y] 是身体根部的世界高度，用来跳过近地面的植物挂点。
func _append(slot: int, part: Node2D, plant: bool, forearm: bool, side: float,
		seed: float, strength: float, body_y: float) -> bool:
	if part == null:
		return false
	var box: Rect2 = SpriteGeometry.world_rect(part) # 姿态改变时，边缘随真实精灵移动。
	var mid: Vector2 = box.get_center() # 当前部件位置的世界像素中心。
	if not box.has_area() or (plant and mid.y > body_y - 15.0):
		return false
	var width: float = clampf(maxf(box.size.x, box.size.y) * 0.96 + 22.0, 47.0, 72.0) # 雾卷横向范围，单位世界像素。
	if plant:
		width = minf(width, 48.0)
	var origin: Vector2 = mid + Vector2(side * (box.size.x * 0.47 + 5.5),
		box.size.y * (0.03 if forearm else -0.17)) # 将起雾点推到精灵的侧缘，肩部靠上。
	var opacity: float = strength * part.modulate.a * part.self_modulate.a # 跟随护甲替换及独立部件淡出。
	var base: int = slot * INSTANCE_STRIDE # 保留原 Transform2D 的两行布局，非旋转通道恒为零。
	_instance_data[base] = width
	_instance_data[base + 3] = origin.x
	_instance_data[base + 5] = width * 0.91
	_instance_data[base + 7] = origin.y
	_instance_data[base + 11] = opacity
	_instance_data[base + 12] = seed
	_instance_data[base + 13] = 1.0 if side > 0.0 else 0.0
	return true
