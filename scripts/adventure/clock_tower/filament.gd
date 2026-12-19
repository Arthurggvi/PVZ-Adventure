## 随动的两枚发光铆钉。锁止时留在格上的光标会选择整轮跟随的托盘。
extends MeshInstance3D

## 同一组实体托盘的姿态。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 战斗视线与起始座号。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 只留不到半拍。时间长度固定，帧率低时不扩大拖尾长度。
const AFTERGLOW := .43
## 按运行秒记录已经走过的两条金属边。
var dates: Array[float] = []
## 只读取实际显示过的姿态，避免为采样历史再次驱动整台机器。
var trail: Array[Transform3D] = []
## 两侧路径装在同一网格里。
var wire := ImmediateMesh.new()
## 镶边序号与多实例材质使用同一排列，负数清空。
var selected := -1

## 此绘图只在真实战斗时有指向，观景不绘制。
func _ready() -> void:
	var glaze := ShaderMaterial.new() # 独立的余辉材质。
	glaze.shader = preload("res://shaders/adventure/clock_tower/filament.gdshader")
	material_override = glaze
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()

## 按 [param motion] 的锁止选择点亮 [param surface] 上的单格。用 [param time] 记录两枚铆钉的真实位移。
func follow(motion: Motion, surface: ShaderMaterial, time: float) -> void:
	var id := motion.tracked # 锁止前的稳定托盘号。
	var slot := Deck.index(motion.source[id]) if id>=0 else -1 # 釉面上的灯位跟随本轮出发点。
	if selected!=slot:
		selected = slot
		surface.set_shader_parameter("following",float(slot))
	if id<0 or motion.beat<Deck.OPEN or motion.beat>=Deck.CLOSE+AFTERGLOW:
		if not dates.is_empty():
			dates.clear()
			trail.clear()
			hide()
		return
	while not dates.is_empty() and time-dates[0]>AFTERGLOW: # 旧位置只占用不到半拍的空间。
		dates.pop_front()
		trail.pop_front()
	if dates.size()>1 and time-dates[-2]<1./64.:
		dates.pop_back()
		trail.pop_back()
	dates.append(time)
	trail.append(motion.frames[id])
	if dates.size()<2:
		hide()
		return
	var delta := trail[-1].origin-trail[0].origin # 已停稳时不在同一像素反复叠色。
	if delta.length_squared()<.0003 and trail[-1].basis.is_equal_approx(trail[0].basis):
		hide()
		return
	wire.clear_surfaces()
	for side: int in [-1,1]: # 左右铆钉沿不同的弧线滚动。
		_rivet(Vector3(.762*side,.103,.762),time)
	if mesh==null:
		mesh = wire
	show()

## 用 [param local] 处的铆钉扫出一条朝向战斗镜头的细带。[param now] 决定每一点剩余的亮度。
func _rivet(local: Vector3, now: float) -> void:
	var face := get_viewport().get_camera_3d().global_basis # 演出镜头转动时用当前光轴。
	var normal := face.x # 托盘正朝镜头移动时沿用上一段侧向量。
	wire.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in range(trail.size()): # 从已消散端到最近一帧。
		var here := trail[i]*local # 当前表沿的真实三维坐标。
		var before := trail[maxi(i-1,0)]*local # 用两端差值抚平接缝。
		var after := trail[mini(i+1,trail.size()-1)]*local # 最新一点与有光的倒角相接。
		var across := (after-before).cross(face.z) # 深度始终参与判定。
		if across.length_squared()>.000001:
			normal = across.normalized()
		var life := clampf(1.-(now-dates[i])/AFTERGLOW,0.,1.) # 越旧越淡。
		for edge: int in [-1,1]: # 按相同绕序连接两侧。
			wire.surface_set_uv(Vector2(edge,life))
			wire.surface_add_vertex(here+normal*(.023+.144*life)*edge)
	wire.surface_end()
