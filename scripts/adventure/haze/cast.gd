## 战斗单位共享的一台正交相机。每一格渲染当前骨架，投影供原生行遮挡、长影与积水倒像同时使用。
extends SubViewport

## 同步更新整车和乘员，车辆只占一个格位。
const Carrier := preload("res://scripts/adventure/haze/carrier.gd")

## 每个角色一套独立骨架。
const Rig := preload("res://scripts/adventure/haze/rig.gd")
## 并排投影的演员数。
const ACROSS := 6
## 初始槽数。只在幸存者超过整页的情况下继续向下增加投影行。
const SLOTS := 30
## 每米在棋盘上的实际像素数。
const PPM := 50.
## 三维槽尺寸，包含飞出的枪和钢盔的活动余量。
const BOX := Vector2(6.,4.5)
## 脚点至槽中心的垂直距离，单位米。
const HEIGHT := .84
## 相机向下扩展时，原有投影的左上角始终不动。
var cam := Camera3D.new()
## 已分配的投影格，存活部队与遗体共用。
var capacity := SLOTS
## 内部像素密度。
var tile := Vector2i(384,288)
## 归还槽位后才可供后续士兵使用。
var free_slots := PackedInt32Array()
## 各材质复用战场颗粒。
var grain: Texture2D
## 本战场共用的少量网格引用。
var geometry := {}

## [param field] 提供战场湿度纹理和实际渲染档位。投影相机只在姿势更新时工作。
func setup(field: Node) -> void:
	if field.compact:
		tile = Vector2i(240,180)
	grain = field.air.get_shader_parameter(&"grain")
	size = tile*Vector2i(ACROSS,SLOTS/ACROSS)
	transparent_bg = true
	own_world_3d = true
	handle_input_locally = false
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = BOX.y*(SLOTS/ACROSS)
	cam.position.z = 8.
	add_child(cam)
	for i: int in SLOTS: # 由左上至右下。
		free_slots.append(SLOTS-1-i)

## 给 [param role] 分派一个 [param style] 固定的演员，返回与每次战斗同寿命的实例。
func hire(role: int,style: float) -> Rig:
	var actor: Rig = Carrier.new() if role==6 else Rig.new() # 拥有同一投影接口的车组或单兵。
	add_child(actor)
	actor.equip(role,style,grain,geometry)
	place(actor)
	return actor

## 接纳 [param actor] 的骨架。翻车后从座位抛出的射手直接换格，保留当前关节。
func place(actor: Rig) -> void:
	if actor.get_parent()!=self:
		actor.reparent(self,false)
	if free_slots.is_empty():
		capacity += ACROSS
		size = tile*Vector2i(ACROSS,capacity/ACROSS)
		cam.size = BOX.y*(capacity/ACROSS)
		cam.position.y = -.5*BOX.y*((capacity-SLOTS)/ACROSS)
		for i: int in ACROSS: # 仅在已有席位全是活体时分配。
			free_slots.append(capacity-1-i)
	var id := free_slots[free_slots.size()-1] # 正交格编号。
	free_slots.resize(free_slots.size()-1)
	actor.rotation = Vector3.ZERO # 模型跟随武器和关节，不作为新敌人参与碰撞。
	actor.slot = id
	actor.position = Vector3((id%ACROSS+.5-ACROSS*.5)*BOX.x,(SLOTS/ACROSS*.5-id/ACROSS-.5)*BOX.y-HEIGHT,.0)
	actor.rotation.x = .094
	render_target_update_mode = SubViewport.UPDATE_ONCE

## [param actor] 已退出战场，空出的投影格可复用。
func release(actor: Rig) -> void:
	if is_instance_valid(actor) and not actor.is_queued_for_deletion():
		free_slots.append(actor.slot)
		actor.hide()
		actor.queue_free()

## 返回 [param actor] 的当前渲染裁区，边缘预留空白避免邻格串色。
func region(actor: Rig) -> Rect2:
	return Rect2(Vector2(tile*Vector2i(actor.slot%ACROSS,actor.slot/ACROSS)),Vector2(tile))

## 将 [param p] 的三维位移投影到 [param actor] 个人的脚点坐标，供枪口、阴影和信号灯使用。
func project(actor: Rig,p: Vector3) -> Vector2:
	var delta := actor.basis*p # 保留前后脚的高差。
	return Vector2(delta.x,-delta.y)*PPM

## 将 [param actor] 按 [param tint] 画到 [param surface] 的当前坐标系，离地残骸的投影仍从原脚点起算。
func paint(actor: Rig,surface: Node2D,tint:=Color.WHITE) -> void:
	if not is_instance_valid(actor):
		return
	var pos := project(actor,actor.offset)-Vector2(BOX.x*.5,BOX.y*.5+HEIGHT)*PPM # 追随骨架的离屏偏移。
	surface.draw_texture_rect_region(get_texture(),Rect2(pos,BOX*PPM),region(actor),tint,false,true)
