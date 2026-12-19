## 贴合真实肩肘和胸核的有限体积辉光；不使用纹理、屏幕采样或额外视口。
extends Node2D

## 复用约翰的单批无纹理几何提交器。
const Batch = preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
## 能量外焰的银蓝色。
const BLUE := Color(.12, .52, 1.)
## 小面积高温光芯，保留原画金属轮廓。
const HOT := Color(.66, .9, 1.)
## 固定绘制器，每帧复用顶点容器。
var _batch: Batch = Batch.new()
## 身体当帧世界锚点，直接使用同一个关节系统。
var _anchors: Dictionary = {}
## 当前充能强度，待机为零。
var _gain: float = 0.
## 与身体共用的连续时钟。
var _clock: float = 0.
## 290世界高度对应一倍体积。
var _unit: float = 1.

## 光晕位于身体原画后方，固定一个批次，不给每个肢段建立精灵。
func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	var blend := CanvasItemMaterial.new() # 本节点唯一的无纹理加法材质。
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = blend

## [param anchors] 来自实际关节，[param state] 为同帧能量，动作收势时自然归零。
func sample(anchors: Dictionary, state: Dictionary, clock: float, height: float, active: bool) -> void:
	_anchors = anchors
	_clock = clock
	_unit = height / 290.
	_gain = minf(2.6, float(state.get("energy", 0.))) * float(state.get("mix", 0.)) if active else 0.
	visible = _gain > .015
	queue_redraw()

## 宽体蓝焰沿肩肘包覆，不画笔直线缆，也不改变原画肢段。
func _draw() -> void:
	_batch.clear()
	if _gain <= .015 or not _anchors.has("chest"):
		return
	var chest: Vector2 = _anchors.chest # 身体压低和反冲时一起移动的胸核。
	var breath: float = .86 + .14 * sin(_clock * 5.3) # 保留连续供能，不作反复明灭。
	_batch.glow(chest, Vector2(91., 101.) * _unit, BLUE, _gain * .34 * breath)
	_batch.glow(chest, Vector2(38., 42.) * _unit, BLUE, _gain * .32)
	_batch.glow(chest, Vector2(12., 16.) * _unit, HOT, _gain * .35)
	for side: String in ["left", "right"]: # 两侧使用当前合法肩肘，不另造运动路径。
		if not bool(_anchors.get(side + "_active", false)):
			continue
		var shoulder: Vector2 = _anchors.get(side + "_shoulder", chest) # 上臂真实枢轴。
		var elbow: Vector2 = _anchors.get(side + "_elbow", shoulder) # 前臂真实枢轴。
		var hand: Vector2 = _anchors.get(side + "_hand", elbow) # 原图手型的真实末端。
		var joints: Array[Vector2] = [chest, shoulder, elbow, hand] # 连续三段能量体。
		for segment: int in range(3): # 每段五个柔光气团，固定容量。
			var axis: Vector2 = (joints[segment + 1] - joints[segment]).normalized() # 局部流向。
			var normal := Vector2(-axis.y, axis.x) # 火舌沿肢段两侧翻卷。
			for index: int in range(5): # 固定数量，避免持续动作粒子累积。
				var u: float = float(index) / 5. # 段内推进相位。
				var phase: float = float(segment * 5 + index) * 1.71 # 非等间隔强弱纹理。
				var center: Vector2 = joints[segment].lerp(joints[segment + 1], u) # 完全跟随关节。
				center += normal * sin(_clock * 6.3 + phase) * 3.2 * _unit
				var radius: float = (27. + 9. * pow(sin(_clock * 4.2 - phase), 2.)) * _unit # 呼吸体积，无尖锐折线。
				_batch.glow(center, Vector2(radius, radius * 1.18), BLUE, _gain * .13)
		_batch.glow(hand, Vector2(55., 47.) * _unit, BLUE, _gain * .31)
		_batch.glow(hand, Vector2(15., 13.) * _unit, HOT, _gain * .22)
	_batch.flush(self)

## 离场解除共享字典引用，不保留角色锚点或绘制数据。
func _exit_tree() -> void:
	_anchors = {}
	_batch.clear()
	material = null
