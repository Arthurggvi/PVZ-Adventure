## 潜水时留在清溪下的分件剪影。沿用潜水服、泳裤、脚蹼和手臂的原画，只补齐原生游泳轨道藏起的部分。
extends Node2D

## 水面着色器只做透光，战斗碰撞仍在真实潜水者身上。
var lens := ShaderMaterial.new()
## 胸口和腰部绕颈下的浮点转动。
var body: Sprite2D
## 大腿、膝下和脚蹼，左右腿各一组。
var legs: Array[Sprite2D] = []
## 伸向水面下方的两段手臂。
var arms: Array[Sprite2D] = []

## [param creek] 是本关已经画好的溪面，避免读取主画面和任何 HUD。
func install(creek: Texture2D) -> void:
	lens.shader = preload("res://shaders/adventure/sunlit_stream/diver.gdshader")
	lens.set_shader_parameter(&"creek",creek)
	material = lens
	visible = false
	for i: int in 2: # 远腿和近腿沿独立的相位踢水。
		legs.append(_piece(preload("res://assets/reanim/Zombie_snorkle_innerleg_upper.png"),Vector2(10.,4.),.74))
		legs.append(_piece(preload("res://assets/reanim/Zombie_snorkle_innerleg_lower.png"),Vector2(6.,2.),.73))
		var fin := _piece(preload("res://assets/reanim/Zombie_snorkle_outerleg_foot.png"),Vector2(43.,9.),.62) # 长脚蹼弯向身后。
		fin.flip_h = true
		fin.offset.x = -14.
		legs.append(fin)
	body = _piece(preload("res://assets/reanim/Zombie_snorkle_body1.png"),Vector2(23.,9.),.79)
	var trunks := _piece(preload("res://assets/reanim/Zombie_snorkle_body2.png"),Vector2(17.,11.),.81) # 泳裤紧跟躯干下缘。
	trunks.position = Vector2(34.,2.)
	trunks.rotation = -1.43
	arms.append(_piece(preload("res://assets/reanim/Zombie_snorkle_innerarm_upper.png"),Vector2(9.,3.),.69))
	arms.append(_piece(preload("res://assets/reanim/Zombie_snorkle_outerarm_lower.png"),Vector2(7.,3.),.75))
	arms.append(_piece(preload("res://assets/reanim/Zombie_snorkle_innerarm_hand.png"),Vector2(10.,4.),.71))

## 在 [param tex] 的 [param pivot] 处设转轴，以 [param shrink] 缩放单件。
func _piece(tex: Texture2D, pivot: Vector2, shrink: float) -> Sprite2D:
	var part := Sprite2D.new() # 一次安装，多帧更新骨骼。
	part.texture = tex
	part.centered = false
	part.offset = -pivot
	part.scale = Vector2.ONE*shrink
	part.use_parent_material = true
	add_child(part)
	return part

## [param t] 为游动秒数，[param shade] 为树影深度，[param night] 为暮色比例。
## [param beam] 只让轮廓短暂透出，[param reversed] 时保持与倒转的泳向一致。
func pose(t: float, shade: float, night: float, beam: float, reversed: bool) -> void:
	scale.x = -1. if reversed else 1.
	modulate.a = (.32-.13*night)*(1.-.65*shade)+.393*beam
	lens.set_shader_parameter(&"seconds",t)
	lens.set_shader_parameter(&"beam",beam)
	var kick := t*5.2 # 两腿反相，划臂每两次打水完成一轮。
	body.position = Vector2(9.,1.+sin(kick)*1.82)
	body.rotation = -1.5+.086*sin(kick)
	for i: int in 2: # 腿根随躯干浮动，小腿略滞后。
		var phase := kick+i*PI # 远侧腿先弯曲。
		var thigh := legs[i*3] # 每节起点取自前一节末端。
		thigh.position = Vector2(38.,-5.+float(i)*12.)
		thigh.rotation = -1.53+.32*sin(phase)
		var shin := legs[i*3+1] # 下踢时快速展开。
		shin.position = thigh.position+Vector2.DOWN.rotated(thigh.rotation)*14.
		shin.rotation = -1.46+.47*sin(phase-.65)
		var fin := legs[i*3+2] # 蹼尖持水，晚于踝骨。
		fin.position = shin.position+Vector2.DOWN.rotated(shin.rotation)*14.
		fin.rotation = .48*sin(phase-.96)
	arms[0].position = body.position+Vector2(.0,4.)
	arms[0].rotation = 1.17+.75*sin(kick*.5)
	arms[1].position = arms[0].position+Vector2.DOWN.rotated(arms[0].rotation)*12.
	arms[1].rotation = 1.77+.55*sin(kick*.5-.79)
	arms[2].position = arms[1].position+Vector2.DOWN.rotated(arms[1].rotation)*13.
	arms[2].rotation = arms[1].rotation
