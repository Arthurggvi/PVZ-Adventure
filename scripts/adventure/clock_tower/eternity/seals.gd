## 首领沿七条接驳轨垂下的七印。直接观察原生子弹的接触回执，既不产生额外受击者，也不改变弹道。
extends MultiMeshInstance3D

## 原生弹体确实接触受击者后才传出眼印行号与接触坐标，声音跟随合眼同一帧。
signal tapped(row: int,point: Vector2)

## 战斗与承座共享的像素、焦距和右列地面尺寸。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 接驳轨与托盘共用一个脚点。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 共享宝石和时针库。
const Relics := preload("res://scripts/adventure/clock_tower/eternity/rig.gd")
## 原生受击框的后半部伸到柱后的来敌轨。
const BODY_X := 1186.
## 标尺取自七条弹道的中线。金锥尖落在受击框左沿附近。
const CENTER := Vector2(1157.,454.)
## 柱体正中的观察距离，各眼座再沿对应接驳轨的射线落在机台上。
const RANGE := 48.053
## 井壁上的受击者与本节点一起释放，竖梁本身不接收碰撞。
var recipient: ZB000Base
## 七个转动的轴套。
var faces: Array[MeshInstance3D] = []
## 各自带瞬时回火的金属材质。
var metals: Array[ShaderMaterial] = []
## 对应行在镜头中的出射中心。
var line := PackedFloat32Array()
## 七条独立命中包络，不共用首领的受击冷却。
var struck := PackedFloat64Array()
## 记录一次性相遇时的横向范围，供眼球和外圈同步动作。
var radius := PackedFloat32Array()
## 眼座的静止横坐标。受击时回火不能把七路眼座挤入同一观察平面。
var seat := PackedFloat32Array()
## 与飞行谱的灯光同步。
var elapsed := .0

## [param rail] 提供垂直基座，[param eye] 为原生目标，[param field] 为活跃弹体容器。
## [param glaze] 复用翼上的角膜材质。转职弹的接触事件仍由原生弹体持有。
func mount(rail: Relics,eye: ZB000Base,field: Node2D,glaze: ShaderMaterial) -> void:
	recipient = eye
	rail.root.add_child(self)
	material_override = glaze
	layers = preload("res://scripts/adventure/clock_tower/eternity/daybreak.gd").SEALS
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = Relics.BANK.get_item_mesh(Relics.BANK.find_item_by_name("witness"))
	multimesh.instance_count = Deck.SIDE
	multimesh.custom_aabb = AABB(Vector3(-2.,-5.,-5.),Vector3(4.,10.,10.))
	var camera := Deck.camera() # 透视相机的基向量，远轨在上、近轨在下。
	var previous := Vector3.ZERO # 上一印中心，用于截取中间的双擒纵杆。
	for i: int in range(Deck.SIDE): # 碰撞框按七条实际行高分段，出射方向仍为水平方向。
		var base := Deck.rest(Vector2i(3,i-3))+Motion.BERTH # 机台接驳线与走廊的交点。
		var mark := Deck.project(base).y-43. # 保持弹道的屏幕高度。
		var depth := (camera.origin-base).dot(camera.basis.z)+.186 # 每只印站在对应僵尸身后，八足主体和足部照常穿过前景。
		var bearing := Vector3(CENTER.x-711.,400.-mark,-Deck.FOCAL) # 七道印保持同一列，轴套随透视距离倾斜排列。
		var at := (bearing*depth-Vector3(CENTER.x-711.,400.-CENTER.y,-Deck.FOCAL)*RANGE)/Deck.FOCAL # 在中央承座下的局部偏移。
		var gain := (.01862+.000691*float(i))*depth # 单位观察距离上的眼印半宽，离镜头近时随透视调节。
		line.append(mark)
		radius.append(gain)
		seat.append(at.x)
		struck.append(-6.)
		var link := rail.put(self,"ordinal",at+Vector3.FORWARD*.213,Basis.IDENTITY,gain) # 眼座后方的扶壁。
		if i>0:
			var bridge := rail.put(self,"reliquary",at+Vector3.FORWARD*.283) # 正好接住相邻两架。
			var axis := previous-at # 两副支座之间需要实际的倾斜连杆。
			bridge.basis = Basis(Quaternion(Vector3.UP,axis.normalized()))*Basis.from_scale(Vector3(1.,axis.length(),1.))
		var face := rail.put(self,"tabernacle",at+Vector3.FORWARD*.092) # 来弹压入铜瓣后，眼皮闭上。
		var metal := rail.surface.duplicate() as ShaderMaterial # 相邻两印的受光独立。
		metal.set_shader_parameter("night",.227)
		link.material_override = metal
		face.material_override = metal
		metals.append(metal)
		faces.append(face)
		previous = at
	field.child_entered_tree.connect(_watch)
	for child: Node in field.get_children(): # 开场前已有抛物线飞行的投射物。
		_watch(child)

## [param child] 复用已有弹体时只接一次。节点析构会同时断开所有订阅。
func _watch(child: Node) -> void:
	var shot := child as Bullet000Base # 同一容器也存放未启用命中回执的特效。
	if is_instance_valid(shot) and not shot.impact_resolved.is_connected(_impact):
		shot.impact_resolved.connect(_impact)

## [param target] 和 [param position_at] 由弹体结算，斜射、跨行和贯穿均取真实交点。
func _impact(target: Character000Base,position_at: Vector2) -> void:
	if target!=recipient or not is_instance_valid(recipient) or recipient.is_death:
		return
	var nearest := 0 # 以相邻两轨的中点分界，近端的行距大于远端。
	for i: int in range(1,Deck.SIDE): # 仅在击中首领的一次接触做六次比较。
		if absf(position_at.y-line[i])<absf(position_at.y-line[nearest]):
			nearest = i
	struck[nearest] = elapsed
	tapped.emit(nearest,position_at)

## [param time] 为谱面战斗秒，[param eclipse] 控制二阶段光色，[param recoil] 为回拨造成的反向闭眼。
## [param recess] 为退场时长。失去碰撞后立即闭眼，受击柱沿原方向收回甲板下。
func show_time(time: float,eclipse: float,recoil: float,recess: float) -> void:
	elapsed = time
	for i: int in range(Deck.SIDE): # 同排密集来弹只会维持压缩，不会累计穿透深度。
		var t := maxf(.0,time-struck[i]) # 最后一次接触后经过的秒。
		var hit := exp(-9.8*t) # 眼眶里点亮的热度。
		var s := radius[i] # 圆弧装配比例。
		var close := smoothstep(.0,.063,t)*(1.-smoothstep(.124,.289,t)) # 先回火，再睁开。
		close = maxf(close,smoothstep(.0,.087,recess))
		var angle := .117-.264*hit+.043*recoil+1.41*smoothstep(.0,.266,recess) # 绕受压横轴后仰。
		var face := faces[i] # 正对本行子弹。
		face.position.x = seat[i]+hit*.092
		face.basis = (Basis(Vector3.UP,-.227)*Basis(Vector3.RIGHT,angle)).scaled(Vector3.ONE*s)
		var eye := Transform3D(Basis.from_scale(Vector3(.372,.262,.281)),Vector3(.0,.0,.034)) # 白瓷嵌件中的活动眼。
		multimesh.set_instance_transform(i,face.transform*eye)
		multimesh.set_instance_custom_data(i,Color(-.201,.014,maxf(close,recoil),float(i)*.137))
		metals[i].set_shader_parameter("seconds",time)
		metals[i].set_shader_parameter("strike",(.186+hit*1.427)*(1.-smoothstep(.0,.071,recess)))
		metals[i].set_shader_parameter("plunge",eclipse)
		metals[i].set_shader_parameter("pressure",hit)
