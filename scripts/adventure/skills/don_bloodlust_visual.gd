## 血欲泛滥的单张流动地表与承伤回执硬血光屑。血潮脊线从真正扣血者的位置推出。
extends Node2D

## 同一张棋盘范围面片承载血流与冲击波前，不采样屏幕。
const ShaderAsset: Shader = preload("res://shaders/adventure/don_bloodlust.gdshader")
## 与正义的硬血裂槽共用颜色与面片。
const Blood = preload("res://scripts/adventure/skills/don_hardblood_art.gd")

## 实际棋盘世界矩形，用于地表血潮归一化。
var _bounds: Rect2
## 只由真实扣血施放推进的战斗秒。
var _age: float = 0.0
## 最近的实际掉血时刻；超出区间后不产生波纹与纹理光。
var _last_tick: float = -100.0
## 实际本体损失的受击锚点；一直由原生回执替换。
var _points := PackedVector2Array()
## 铺在地砖上的单张流动薄层。
var _field: ColorRect
## 每次施放独立的波龄与源点，其他施放不会复用参数。
var _material: ShaderMaterial

## [param bounds] 是场内实际棋盘世界矩形。
func _init(bounds: Rect2) -> void:
	_bounds = bounds

## 材质位于承伤点光之后，并遵从正常战斗暂停。
func _ready() -> void:
	_field = ColorRect.new()
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.show_behind_parent = true
	_field.position = _bounds.position
	_field.size = _bounds.size
	_material = ShaderMaterial.new()
	_material.shader = ShaderAsset
	_material.set_shader_parameter(&"aspect", _bounds.size.x / maxf(1.0, _bounds.size.y))
	_field.material = _material
	add_child(_field)
	_field.hide()

## [param age] 跟随真实五秒血潮，最后一个实际扣血后留半拍回落。
func paint(age: float) -> void:
	_age = age
	_field.show()
	_material.set_shader_parameter(&"age", _age)
	queue_redraw()

## [param age] 为真实扣血回执秒数，[param points] 为实际位置，[param actual_loss] 只影响波峰亮度。
func impact(age: float, points: PackedVector2Array, actual_loss: int) -> void:
	if actual_loss <= 0 or points.is_empty():
		return
	_last_tick = age
	_points = points
	var center := Vector2.ZERO # 用本次受击位置的质心作为地表波源。
	for point: Vector2 in points: # 回执已经限制点数。
		center += point
	center /= float(points.size())
	var extent := Vector2(maxf(1.0, _bounds.size.x), maxf(1.0, _bounds.size.y)) # 防止空界范围除零。
	var source: Vector2 = ((center - _bounds.position) / extent).clamp(Vector2.ZERO, Vector2.ONE) # 波源始终落在真实战场画幅里。
	_material.set_shader_parameter(&"source_uv", source)
	_material.set_shader_parameter(&"contact", age)
	_material.set_shader_parameter(&"strength", 0.70 + 0.30 * clampf(sqrt(float(actual_loss)) / 40.0, 0.0, 1.0))

## 承伤处的纹理和喷涌一次提交；不根据棋盘上敌人的几何重做扣血判定。
func _draw() -> void:
	var age: float = _age - _last_tick # 每个接触斩痕只读最近的实际回执。
	if age < 0.0 or age >= 0.50:
		return
	var art := Blood.Batch.new() # 所有承伤点共同使用一份有限三角面片。
	var fade: float = 1.0 - smoothstep(0.06, 0.46, age) # 暖金溅尖比暗潮明度更快衰减。
	var plume: float = smoothstep(0.0, 0.21, age) # 薄硬血浪回弹后沿同一条抛物线沉下。
	for index: int in _points.size(): # 只读原生承伤回执提供的最多四十八个坐标。
		var point: Vector2 = _points[index] # 切面沿实际受击框，而不是按棋格中心猜测。
		var base: Vector2 = point + Vector2(0.0, 26.0) # 喷溅从地面接触纸薄地抬升。
		for jet: int in 3: # 一张深红浪与左右两片暖金浪面。
			var offset: float = float(jet - 1) # 三根湍流在受击坐标两侧分开。
			var up: float = 0.71 + 0.29 * absf(sin(float(index + jet) * 4.27)) # 浪尖升力随锚点和角度略变。
			var root: Vector2 = base + Vector2(offset * 8.5, 0.0) # 回卷仍聚拢在承伤者脚边。
			var tip: Vector2 = root + Vector2(offset * (13.0 + plume * 14.0), -(14.0 + plume * 48.0 - age * age * 131.0) * up) # 首拍离地后弧形落下。
			art.thorn(root, tip, (13.0 + up * 8.0) * fade, Color(Blood.INK, fade * 0.82), Color(Blood.VERMILION, fade * 0.96))
			art.fissure(root.lerp(tip, 0.35), tip, 6.1, Color(Blood.GOLD, fade * 0.85))
		Blood.receipt(art, point, age, 1.06, index * 7)
	art.submit(self)
