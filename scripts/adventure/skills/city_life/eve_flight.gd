## 北极星的巡逻小队。飞行头、追踪偏移和弧长继续使用原生曲线，落点投影随被追踪者移动。
extends "res://scripts/adventure/skills/eve_aurora_flight.gd"

## 交警制服的专用画材。
const Patrol := preload("res://scripts/adventure/skills/city_life/eve_patrol.gd")
## 叠光和分件绘制。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")
## 以本发飞行时长归一的振翅相位。
var _phase := 0.0

## 用 [param from]、[param to]、[param unit]、[param duration] 和 [param visual_seed] 生成原版轨迹，再给折返面上色。
func configure(from: Vector2, to: Vector2, unit: float, duration: float, visual_seed: int) -> void:
	super(from, to, unit, duration, visual_seed)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_material.set_shader_parameter(&"jade_tint", Patrol.BLUE)
	_material.set_shader_parameter(&"return_violet_tint", Patrol.AMBER)

## 按本发 [param seconds] 推进，目标位移 [param landing_offset] 交还星弹本体。
func set_age(seconds: float, landing_offset: Vector2) -> void:
	_phase = clampf(seconds / _duration, 0.0, 1.0)
	super(seconds, landing_offset)

## 小鸭急降，帽檐向落点压低。冰面接替时本发立即收去，不产生额外追击。
func _draw() -> void:
	if not _airborne:
		return
	var landing := _points[-1] + _landing_offset # 对准本帧实格表面。
	var radius := _unit * lerpf(0.56, 0.33, _phase) # 提示圈只占落点一格。
	Patrol.aim(self, landing, radius, 1.54 * _phase, Patrol.AMBER, 0.85 * Fx.gate(_phase, 0.04, 0.38, 0.85, 1.0))
	var bob := sin(_phase * 17.0) # 俯冲时向前探头。
	var span := _unit * (0.79 + 0.23 * _phase) # 透视缩放从远到近。
	var turn := clampf(_direction.angle() - 0.51, 0.06, 0.69) + 0.091 * bob # 转弯时保持脸部可读。
	var center := _head - _direction * span * 0.16 # 鸭嘴抵达原星针的锋面。
	var a := smoothstep(0.0, 0.13, _phase) # 起飞时淡入。
	Fx.glow(self, center, Vector2.ONE * span * 1.6, Color(Patrol.AMBER, 0.8 * a))
	Fx.stamp(self, Patrol.SHEET, 0, center, span, turn, Color(Color.WHITE, a), Vector2(1.0 - bob * 0.031, 1.0 + bob * 0.041))
	var badge := center + Vector2(0.21, -0.33).rotated(turn) * span # 迎光帽徽。
	Fx.glint(self, badge, span * 0.13, Color(Patrol.SNOW, a), turn)
