## 把火鸡服装挂到原动画的头部和躯干图层。防具使用原生一类防具血池与分阶段破损。
extends RefCounted

## 出生时等概率的三种装备，顺序也是耐久与外观选择协议。
enum Gear { NONE, CONE, BUCKET }
## 中分和背带裤按四倍图集精度绘制，坐标使用原图像素。
const HAIR := preload("res://assets/adventure/plants/turkeypult/curtains.svg")
## 背带裤仅跟随身体，原前翅仍在衣服之前。
const BIB := preload("res://assets/adventure/plants/turkeypult/overalls.svg")
## 两类防具分别使用完整、轻损和重损三幅原生图。
const HATS := {
	Gear.CONE: [preload("res://assets/reanim/Zombie_cone1.png"), preload("res://assets/reanim/Zombie_cone2.png"), preload("res://assets/reanim/Zombie_cone3.png")],
	Gear.BUCKET: [preload("res://assets/reanim/Zombie_bucket1.png"), preload("res://assets/reanim/Zombie_bucket2.png"), preload("res://assets/reanim/Zombie_bucket3.png")],
}

## 为 [param actor] 挂接已选 [param gear] 的三段破损图。[param star] 决定是否同时穿上演出服。
## 待机头部在第 11 层，啄食和解体时切到第 17 层，换动作不重置防具。
static func fit(actor: Zombie000Base, gear: Gear, star: bool) -> void:
	if gear == Gear.NONE and not star:
		return
	var rig := actor.get_node(^"Body/BodyCorrect/TofuTurkeyVisual/Rig") as Node2D # 所有挂件随原画镜像、旋转和缩放。
	var stages := actor.get_node(^"HpStageChangeComponent") as HpStageChangeComponent # 采用引擎原有的三段耐久阈值。
	if gear != Gear.NONE:
		stages.body_change_armor1.assign([ResourceBodyChange.new(), ResourceBodyChange.new(), ResourceBodyChange.new()])
	var torso := rig.get_node(^"Layer04") as Sprite2D # 原躯干在死亡第 4 帧被碎块替换。
	var head := rig.get_node(^"Layer11") as Sprite2D # 入树前这里仍为待机头部原图。
	if star:
		var overalls := Sprite2D.new() # 与原身体共用图集左上角原点。
		overalls.texture = BIB
		overalls.centered = false
		overalls.scale = Vector2.ONE * 0.25
		_attach(torso, overalls, torso.texture)
	for layer: Sprite2D in [head, rig.get_node(^"Layer17")]: # 非头部帧的脚趾和死亡碎块不会戴帽。
		var socket := Node2D.new() # 两套挂点由动画实际换图事件切换，没有额外逐帧时钟。
		socket.name = &"TurkeyStyle"
		_attach(layer, socket, head.texture)
		if star:
			var hair := Sprite2D.new() # 露出眼睛和喙，帽子戴在分缝上方。
			hair.texture = HAIR
			hair.position = Vector2(12.0, 1.0)
			hair.scale = Vector2.ONE * 0.25
			socket.add_child(hair)
		if gear != Gear.NONE:
			var hat := Sprite2D.new() # 保留金属提手和路障的宽底沿。
			hat.name = &"Hat"
			hat.texture = HATS[gear][0]
			hat.scale = Vector2.ONE * 0.61
			hat.position = Vector2(11.0, (-7.6 if gear == Gear.BUCKET else -10.2) - (8.0 if star else 0.0))
			socket.add_child(hat)
			var path := stages.get_path_to(hat) # 伤势组件按相对路径同步真实图层。
			for i: int in 2: # 剩余三分之二和三分之一时更换材质。
				stages.body_change_armor1[i].sprite_change.append(path)
				stages.body_change_armor1[i].sprite_change_texture.append(HATS[gear][i + 1])
			stages.body_change_armor1[2].sprite_disappear.append(path)

## [param layer] 恢复 [param original] 时显示 [param item]，离开原动作的复用槽时自动隐藏。
static func _attach(layer: Sprite2D, item: Node2D, original: Texture2D) -> void:
	layer.add_child(item)
	item.visible = layer.texture == original
	layer.texture_changed.connect(func() -> void: item.visible = layer.texture == original)
