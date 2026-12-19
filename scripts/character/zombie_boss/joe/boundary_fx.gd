## 绝对边界：原生体积壁与逐片破碎；防御和截弹由战斗节点负责，此处只共享可见轮廓和真实命中。
extends Node2D

## 无纹理几何批处理。
const Batch := preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
## 场地投影、接地点与真实命中；纯预览保留确定性演示事件。
const Surface := preload("res://scripts/character/zombie_boss/joe/boundary_surface.gd")
## 手掌至能量壁的宽压力体。
const Pressure := preload("res://scripts/character/zombie_boss/joe/boundary_pressure.gd")
## 真正运动与旋转的有限三角碎片。
const Shards := preload("res://scripts/character/zombie_boss/joe/boundary_shards.gd")
## 体积褶皱与命中波纹材质。
const FIELD := preload("res://shaders/character/joe/boundary_field.gdshader")
## 同一共享字典，身体锚点由控制器每帧更新。
var _context: Dictionary = {}
## 本次动作的实际秒数。
var _time: float = 0.0
## 290高度对应的世界比例。
var _unit: float = 1.0
## 本招唯一能量平面；没有视口或图片。
var _wall: Polygon2D
## 当前动作独占材质。
var _wall_material: ShaderMaterial
## 真实桥面投影及命中记录。
var _surface: Surface = Surface.new()
## 与本体同相的宽压力体绘制器。
var _pressure: Pressure = Pressure.new()
## 一次配置的真实三角碎片。
var _shards: Shards = Shards.new()
## 每帧复用的有限绘制批次。
var _batch: Batch = Batch.new()
## 防止释放后继续访问共享锚点。
var _active: bool = false

## [param ctx] 包含真实后三列左界、四行桥面和动态手部锚点。
func configure(ctx: Dictionary) -> void:
	stop()
	_context = ctx
	_unit = maxf(0.25, float(ctx.get("fx_height", 290.0)) / 290.0)
	_surface.configure(ctx, _unit)
	_shards.configure(_surface.corners, _unit)
	_pressure.configure(_unit)
	var blend: CanvasItemMaterial = CanvasItemMaterial.new() # 局部发光几何不遮挡角色纹理。
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = blend
	_wall = Polygon2D.new()
	_wall.polygon = _surface.corners
	_wall.uv = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	_wall.antialiased = true
	_wall.z_index = -1
	_wall_material = ShaderMaterial.new()
	_wall_material.shader = FIELD
	_wall_material.set_shader_parameter("face_size", _surface.face_size)
	_wall_material.set_shader_parameter("world_unit", _unit) # shader所有流纹与接触宽度保持真实世界尺度。
	_wall_material.set_shader_parameter("edge_top", Vector4(_surface.corners[0].x, _surface.corners[0].y, _surface.corners[1].x, _surface.corners[1].y))
	_wall_material.set_shader_parameter("edge_bottom", Vector4(_surface.corners[3].x, _surface.corners[3].y, _surface.corners[2].x, _surface.corners[2].y))
	var bridges: Vector4 = Vector4(-10000.0, -10000.0, -10000.0, -10000.0) # 未使用槽远离视域，避免生成假接地亮带。
	for index: int in range(mini(4, _surface.rows.size())): # 把同一真实四行脚点直接交给能量面。
		bridges[index] = _surface.rows[index]
	_wall_material.set_shader_parameter("bridge_y", bridges)
	_wall.material = _wall_material
	add_child(_wall)
	_active = true
	sample(0.0)

## [param t] 为完整动作秒数；1.5建立，16.5到期，17.46碎片全部离开。
func sample(t: float) -> void:
	if not _active:
		return
	_time = maxf(t, 0.0)
	var force: float = float(_context.get("strain", Surface.pressure_at(_time))) # 直接读取身体本帧受压，防止各自拍动。
	_context["boundary_pressure"] = force
	_wall.visible = _time >= 0.95 and _time < 16.5
	_wall_material.set_shader_parameter("clock", _time)
	_wall_material.set_shader_parameter("strength", force)
	_wall_material.set_shader_parameter("birth", smoothstep(0.95, 1.5, _time))
	var hits: Array[Vector4] = _surface.impacts(_time) # 固定四个最近命中槽位。
	for index: int in range(4): # 及时清空旧槽，不残留过期波纹。
		_wall_material.set_shader_parameter("hit_" + str(index), hits[index])
	queue_redraw()

## 返回四行对应的银蓝光源，数量始终不超过4。
func lights() -> Array[Vector4]:
	var result: Array[Vector4] = [] # 场景仅接收本帧解析光场，不持有节点。
	if not _active or _time < 0.8 or _time >= 17.46:
		return result
	var force: float = float(_context.get("strain", Surface.pressure_at(_time))) # 身体与墙面共享控制器压力。
	var gain: float = smoothstep(0.8, 1.5, _time) * (0.76 + 0.28 * force) # 同一压力决定场景受光，主要扩散范围而非推高峰值。
	if _time >= 16.5:
		gain = 1.8 * exp(-(_time - 16.5) * 4.0)
	for index: int in range(mini(4, _surface.rows.size())): # 每行接地点独立受光。
		var point: Vector2 = _surface.at_y(_surface.rows[index] - 20.0 * _unit) # 对齐真实桥面而非预览像素。
		result.append(Vector4(point.x, point.y, 264.0 * _unit, gain)) # 反光覆盖后三列主体，远端仍平滑归零而非整屏染色。
	return result

## 平面在到期瞬间由全部原位三角碎片接替，没有移动遮罩擦除。
func _draw() -> void:
	if not _active:
		return
	_batch.clear()
	_surface.draw(_batch, _time, float(_context.get("strain", Surface.pressure_at(_time))))
	_pressure.draw(_batch, _time, _context, _surface)
	if _time >= 16.5 and _time < 17.46:
		_shards.draw(_batch, _time - 16.5)
	_batch.flush(self)

## 结束或打断时仅清理本招局部对象与共享压力值。
func stop() -> void:
	_active = false
	if not _context.is_empty():
		_context["boundary_pressure"] = 0.0
		_context.erase("barrier_outline") # 到期与取消同时归还本面拦截轮廓，不残留上一招几何。
	if is_instance_valid(_wall):
		_wall.hide()
		_wall.material = null
		_wall.queue_free()
	_wall = null
	_wall_material = null
	_shards.stop()
	_surface.stop()
	_batch.clear()
	_context = {}
	material = null
	queue_redraw()

## 直接删角色也释放材质和有限碎片。
func _exit_tree() -> void:
	stop()
