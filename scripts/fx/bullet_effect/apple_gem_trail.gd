## 用原生带状网格承载单片晶体尾迹。只记录弹体实际经过的位置，点序从果心到尾尖。
extends Line2D

## 果体、尾迹和碎晶共享色板。
const Art = preload("res://scripts/fx/bullet_effect/apple_gem_art.gd")
## 在连续弧长坐标中计算分色与切面。
const PRISM := preload("res://shaders/adventure/apple_gem_trail.gdshader")
## 低速弹最多留下最近这些战斗秒的轨迹。
const HISTORY := 0.28
## 高速下落时限制尾长，单位为棋盘世界像素。
const REACH := 146.0
## 碎裂后由尾尖向接触点收束的战斗秒数。
const RETRACT := 0.14
## 每种矿物只创建一份尾迹材质。运动数据复用带状网格已有的顶点色通道。
static var _materials: Dictionary[StringName, ShaderMaterial] = {}
## 点序从果心到尾尖，所有坐标都在棋盘世界空间。
var _samples := PackedVector2Array()
## 与路径一一对应的采样秒数和累计弧长，只需检查尾部的过期线段。
var _marks := PackedVector2Array()
## 从最近一次离膛或瞬移开始走过的总像素数。
var _distance := 0.0
## 飞行期间为累积战斗秒，交给碎晶后从零计时。
var _age := 0.0
## 存储归一化的果体自转角，命中后保持末帧朝向。
var _turn := 0.0

## [param kind] 仅用于挑选矿物，网格宽度与果体腰棱直径一致，实际截面在着色器中收尖。
func _init(kind: StringName) -> void:
	if not _materials.has(kind):
		_materials[kind] = Art.mineral_material(PRISM, Art.STONES[kind])
	material = _materials[kind]
	width = 35.0
	texture_mode = Line2D.LINE_TEXTURE_STRETCH
	show_behind_parent = true

## 飞行时由弹体在移动完成后驱动，只有离开弹体才独立计时。
func _ready() -> void:
	set_physics_process(false)

## 整体迁移棋盘时，历史点和弹体一同平移 [param displacement]，避免把镜头切换画成一段飞行。
func shift(displacement: Vector2) -> void:
	_samples = Transform2D(0.0, displacement) * _samples

## [param delta] 为战斗秒，[param spin] 为果体当前转角。瞬移丢弃旧路径，原地停留时尾尖自然追上果心。
func follow(delta: float, spin: float) -> void:
	_age += delta
	_turn = fposmod(spin, TAU) / TAU
	_trace()

## 记录当前世界位置。在弧长和时间中先到的一处裁切末段，避免旧点出队时尾尖跳动。
func _trace() -> void:
	var head := global_position # 真实抛物线位置，不受果体自转影响。
	var gap := 0.0 if _samples.is_empty() else head.distance_to(_samples[0]) # 忽略亚像素抖动和重复顶点。
	if gap > REACH * 0.6 or (not _marks.is_empty() and _age - _marks[0].x >= HISTORY):
		_samples.clear()
		_marks.clear()
		_distance = 0.0
	if _samples.is_empty() or gap >= 0.5:
		if not _samples.is_empty():
			_distance += gap
		_samples.insert(0, head)
		_marks.insert(0, Vector2(_age, _distance))
	var count := _marks.size() # 末段允许局部超出，留给裁切时插值。
	while count > 2 and (_age - _marks[count - 2].x >= HISTORY or _distance - _marks[count - 2].y >= REACH):
		count -= 1
	if count < _marks.size():
		_samples.resize(count)
		_marks.resize(count)
	var path := global_transform.affine_inverse() * _samples # 引擎一次转换所有历史点，原始世界位置不受裁切影响。
	var span := 0.0 # 实际绘制的弧长，单位像素。
	if count > 1:
		var start := _marks[-2] # 最后一个仍在时间和长度上限内的点。
		var step := start - _marks[-1] # 末段的秒数和弧长，同一物理帧命中时秒数可以是零。
		var time_left := (HISTORY + start.x - _age) / maxf(step.x, 0.0001) # 时间窗容纳的比例。
		var ratio := clampf(minf((REACH + start.y - _distance) / step.y, time_left), 0.0, 1.0) # 取最先达到的边界。
		path[-1] = path[-2].lerp(path[-1], ratio)
		span = _distance - start.y + step.y * ratio
	path[0] = Vector2.ZERO
	points = path
	default_color = Color(_turn, minf(span / 72.0, 1.0), 0.0) # 72 像素时截面已完全展开。

## [param impact] 已脱离弹体并对准接触点。末段承接该位置，之后整条弧线留在命中现场。
func finish(impact: Node2D) -> void:
	reparent(impact, false)
	position = Vector2.ZERO
	_trace()
	_samples.clear()
	_marks.clear()
	_age = 0.0
	set_physics_process(true)

## 按 [param delta] 战斗秒从远端收回。收束完毕即移除，碎晶独立落地。
func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= RETRACT:
		queue_free()
		return
	default_color.b = _age / RETRACT
