## 浮光手臂。按行走动画留下的肩锚、肘弯向和握点解平面两段骨骼，袖口与手可以单独失去。
extends RefCounted

## 袖片、皮肤和握姿的独立切片。
const Parts := preload("res://scripts/character/zombie/sunlit_stream/art.gd")
## 上臂、袖口、前臂和手掌共同的局部空间。
var limb := Node2D.new()
## 肩至肘。
var upper: Sprite2D
## 袖口只跟随肩骨。
var cloth: Sprite2D
## 肘至腕。
var lower: Sprite2D
## 保持握点、掌面角度独立于小臂。
var fist: Sprite2D
## 脱手后使用原角色的自然张手。
var palm := Sprite2D.new()
## 外侧肘朝后，内侧肘偏向水面。
var side := 1.

## 放到 [param parent] 的身体空间，[param sleeve] 为空表示赤膊，[param near] 控制前后臂的明暗和弯向。
func install(parent: Node2D, sleeve: StringName, near: bool) -> void:
	side = 1. if near else -1.
	limb.name = "NearArm" if near else "FarArm"
	parent.add_child(limb)
	if not near:
		limb.modulate = Color(.72,.79,.77)
	upper = Parts.piece(limb,&"arm")
	lower = Parts.piece(limb,&"wrist")
	if not sleeve.is_empty():
		cloth = Parts.piece(limb,sleeve)
	fist = Parts.piece(limb,&"grip")
	palm.texture = preload("res://assets/reanim/Zombie_outerarm_hand.png")
	palm.centered = false
	palm.offset = Vector2(-11.,-4.)
	palm.scale = Vector2(.65,.64)
	limb.add_child(palm)

## 从 [param start] 到 [param hand]，掌心以 [param angle] 握住道具。[param lost] 表示该手刚被击落，[param open] 表示改用划水手势。
func bend(start: Vector2, hand: Vector2, angle: float, lost: bool, open := false) -> void:
	var axis := hand-start # 指向腕部。
	var d := maxf(.1,axis.length()) # 肩、手极近时仍保留确定的肘面。
	var reach := maxf(18.7,d*.511) # 超出标称臂展时略微伸展袖下的骨段。
	var along := axis/d # 沿着握点轴求两圆交点。
	var perp := Vector2(along.y,-along.x) # 肘部的稳定外侧方向。
	var elbow := start+axis*.5+perp*side*sqrt(maxf(.0,reach*reach-d*d*.25)) # 当前帧肘点。
	_joint(upper,start,elbow,21.)
	if cloth!=null:
		_joint(cloth,start,elbow,22.)
	lower.visible = not lost
	if not lost:
		_joint(lower,elbow,hand,20.)
	fist.visible = not open and not lost
	palm.visible = open and not lost
	var fingers := palm if open else fist # 只更新当前可见手形。
	fingers.position = hand
	fingers.rotation = angle
	if not open:
		fingers.scale = Vector2.ONE*.261

## [param sprite] 在 [param a] 与 [param b] 的距离上只改变纵向长度，[param span] 为原画的净骨长。
func _joint(sprite: Sprite2D, a: Vector2, b: Vector2, span: float) -> void:
	var axis := b-a # 绘制原稿朝向局部正 Y。
	sprite.position = a
	sprite.rotation = axis.angle()-PI*.5
	sprite.scale = Vector2(.271,axis.length()/(3.*span))

## 道具脱手后让 [param arm] 和 [param wrist] 的原生死亡轨道继续带动现有衣袖，不恢复被打掉的前臂。
func release(arm: Sprite2D, wrist: Sprite2D) -> void:
	arm.self_modulate.a = .0
	wrist.self_modulate.a = .0
	for part: Sprite2D in [upper,cloth,lower]: # 赤膊的小鬼没有衣袖。
		if part==null:
			continue
		var joint := wrist if part==lower else arm # 上臂与衬衫袖口共用一处肩点。
		part.reparent(joint,false)
		part.position = Vector2(joint.texture.get_width()*.51,4.)
		part.rotation = .0
		part.scale = Vector2.ONE/3.
		part.modulate = limb.modulate
