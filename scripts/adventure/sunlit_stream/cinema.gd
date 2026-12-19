## 从一滴露珠跟到整片水面。开场和收场始终拍摄同一个世界，覆盖层只在需要让演员退场时接管镜头。
extends RefCounted

## 微距相机。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 实景扰动。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 花、叶和露珠的模型工具。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 主叶的尺寸留足画外部位，单位米。
const BLADE_LENGTH := 2.85
## 露珠脱离叶尖的时刻，秒。
const LET_GO := 1.24
## 自由落体时间，与落点高度对应。
const FALL := .335
## 等露珠的第二圈回波弹起，沿水面后撤至全景。
const OPEN_TIME := 5.8
## 结束时进入另一道树隙所需的时间。
const CLOSE_TIME := 5.14
## 片尾调回观景和异常恢复时需要的秒数。
const REOPEN_TIME := .97
## 最后一次可交互时的取景中心，离场从这里开始。
var start_focus: Vector3
## 最后一次可交互时相机的贴水程度。
var start_frame: float
## 镜头系统。
var rig: Optics
## 当场水波。
var water: Surface
## 入场时的微距杨树叶。
var tip: MeshInstance3D
## 主叶上仍留在叶面的微小露珠。
var pearls: MeshInstance3D
## 叶面的透光与水珠阴影。
var wax := ShaderMaterial.new()
## 沿叶尖滑落的露珠。
var bead: MeshInstance3D
## 演出需要的全景遮挡层与场景共享实时画面。
var front: CanvasLayer
## 战场退场或开场时重用同一个镜头，不复制三维世界。
var cover: TextureRect
## 落水已触发；避免低帧率跨过触水帧。
var wet := false

## 为 [param optics] 建立仅此场景拥有的演出物件，落水传给 [param surface]。
func install(optics: Optics, surface: Surface) -> void:
	rig = optics
	water = surface
	var leaf := Loom.new() # 叶基在画外，尖端留在焦线上。
	for i: int in 108: # 细小的叶缘锯齿和叶面折痕。
		for j: int in 17: # 中央窄脊与两侧各自弯曲。
			var uv := Vector2(i/107.,j/8.-1.) # 归一坐标。
			leaf.add(_blade(uv.x,uv.y),uv,Color.WHITE,0.)
	leaf.stitch(107,16)
	wax.shader = preload("res://shaders/adventure/sunlit_stream/tip.gdshader")
	wax.set_shader_parameter(&"wood",Optics.WOOD)
	tip = _item("LastLeaf",leaf.mesh(),wax)
	var pearl := Loom.new() # 单独的高精度近摄水滴。
	pearl.oval(Transform3D.IDENTITY,Vector3.ONE*.061,Color.WHITE,0.,19,32)
	var glass := rig.material(preload("res://shaders/adventure/sunlit_stream/dew.gdshader")) # 可映出接近的树冠。
	glass.set_shader_parameter(&"grove",rig.reflection.get_texture())
	glass.set_shader_parameter(&"macro",1.)
	bead = _item("Dew",pearl.mesh(),glass)
	var dew := Loom.new() # 在偏离主脉的位置再留几颗细露。
	for data: Vector3 in [Vector3(.519,.425,.022),Vector3(.531,.57,.0075),Vector3(.665,-.59,.015),Vector3(.616,.44,.009),Vector3(.834,.666,.012),Vector3(.786,-.26,.006),Vector3(.619,.55,.006)]: # 叶长比例、脉侧位置和半径。
		var p := _blade(data.x,data.y)+Vector3.UP*data.z*.52 # 略压到实际叶面里。
		dew.oval(Transform3D(Basis.IDENTITY,p),Vector3(1.,.85,1.)*data.z,Color.WHITE,0.,7,12)
	var scatter := rig.material(preload("res://shaders/adventure/sunlit_stream/dew.gdshader")) # 小露珠无拉伸。
	scatter.set_shader_parameter(&"grove",rig.reflection.get_texture())
	pearls = _item("FineDew",dew.mesh(),scatter)
	front = CanvasLayer.new()
	front.name = "Passage"
	front.layer = 68
	rig.scene.add_child(front)
	cover = (rig.scene.get_node("Lens") as TextureRect).duplicate() as TextureRect
	cover.name = "Follow"
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	front.add_child(cover)

## [param label] 为取景物名称，[param mesh] 是实际网格，[param material] 为表面。返回独立演出节点。
func _item(label: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new() # 只承担镜头中这一件物体。
	item.name = label
	item.mesh = mesh
	item.layers = Optics.FLOATERS
	item.material_override = material
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.view.add_child(item)
	return item

## 近景叶面参数。[param u] 是柄到尖端的比例，[param v] 为有符号的脉侧距离，返回局部米制位置。
func _blade(u: float, v: float) -> Vector3:
	var bell := pow(maxf(.00001,sin(PI*u)),.78) # 叶尖收束。
	var rib := absf(v) # 侧缘微卷，临近尖端逐渐压平。
	var lobe := .532*bell*(1.17-.49*u)*(1.+.046*sin(9.2*u+v)) # 不对称叶缘。
	var fold := bell*(.036*sqrt(rib)+.078*v*v+.103*v*sin(PI*u*1.97)) # 主脉折痕、沿轴的扭转。
	var tooth := .004*pow(rib,6.)*sin(189.*u+v) # 叶尖附近细碎的叶齿。
	return Vector3(BLADE_LENGTH*u,sin(PI*u)*.173+fold,(lobe+tooth)*v)

## 从 [param time] 取绝对相位，落下的露珠与波包只交接一次。返回向 [param framing] 过渡中的近摄权重。
func opening(time: float, framing: float) -> float:
	var slide := smoothstep(.04,LET_GO,time) # 露珠在叶面向前移动。
	var air := clampf((time-LET_GO)/FALL,0.,1.) # 自由落体时间比例。
	var release := maxf(.0,time-LET_GO) # 离叶后的回弹。
	var pull := smoothstep(LET_GO,3.03,time) # 枝叶离开画面。
	var end := Vector3(-.093-.56*pull,.599+3.57*pull+.054*exp(-release*4.)*sin(release*18.),.18) # 叶尖。
	var tilt := Basis(Vector3.UP,-.21)*Basis(Vector3.BACK,-.264-.036*slide)*Basis(Vector3.RIGHT,.24) # 压弯的叶片朝向。
	tip.transform = Transform3D(tilt,end-tilt.x*BLADE_LENGTH)
	pearls.transform = tip.transform
	pearls.visible = time<3.04
	tip.visible = time<3.04
	var u := .747+.253*slide # 滚动到末端。
	var local := _blade(u,0.)+Vector3(0.,.05-.103*pow(slide,8.),0.) # 露珠重心先超过叶尖再落下。
	var bead_point := tip.transform*local # 入场主露珠轨迹。
	wax.set_shader_parameter(&"droplet",local)
	wax.set_shader_parameter(&"slide",slide)
	wax.set_shader_parameter(&"attached",1.-smoothstep(.91,1.,slide))
	if time>=LET_GO:
		bead_point = Vector3(-.093+.047*air,.549*(1.-air*air),.18+.016*air)
	bead.position = bead_point
	var extension := 1.+.56*smoothstep(.74,1.,slide)-.55*smoothstep(.0,.28,air) # 拉丝后按体积守恒收回。
	bead.scale = Vector3(1./sqrt(extension),extension,1./sqrt(extension))
	(bead.material_override as ShaderMaterial).set_shader_parameter(&"neck",smoothstep(.943,1.,slide)*(1.-smoothstep(.0,.22,air)))
	bead.visible = air<1.
	if air>=1. and not wet:
		wet = true
		water.splash(Vector2(-.046,.196),1.13,1.48,23,.038)
	var wide := smoothstep(2.17,OPEN_TIME,time) # 先让露珠和水面的碰撞独自占据画面，再退向树隙。
	var hero := Vector3(-.241,.686,.178).lerp(Vector3(-.061,.0,.127),smoothstep(.845,1.83,time)) # 焦点先跟随水珠。
	var arc := sin(PI*wide) # 侧移让相邻的浮叶、散焦的枝条与水下溪石产生视差。
	hero += Vector3(.406*arc,-.034*arc,-.258*arc)
	hero.x += (1.-wide)*.053*smoothstep(1.61,2.65,time)
	var lens := lerpf(1.,framing,wide) # 观景时留一点微距，进入战斗时抬高到能看清整片水域。
	rig.expose(time,lens,hero*(1.-wide),0.,0.)
	cover.visible = rig.scene.get_parent() is MainGameManager
	cover.modulate.a = 1.-smoothstep(4.82,OPEN_TIME,time)
	return lens

## 释放覆盖，战场不需要重建相机。
func clear() -> void:
	tip.visible = false
	pearls.visible = false
	bead.visible = false
	front.visible = false

## 记录当前 [param framing] 与焦点，让近摄、全景和中途移动机位都可平滑接入出场。
func leave(framing: float) -> void:
	start_frame = framing
	start_focus = rig.target
	clear()
	front.visible = true
	cover.visible = rig.scene.get_parent() is MainGameManager
	cover.modulate.a = 0.

## [param time] 是环境时钟，[param age] 从离场起算，[param point] 为接水点或最后一朵莲花，[param sunny] 区分逆光或沉水。
## 返回近摄权重；演出不提交任何战斗结果。
func closing(time: float, age: float, point: Vector2, sunny: bool) -> float:
	cover.modulate.a = smoothstep(.0,.65,age)
	var push := smoothstep(.29,2.98,age) # 水圈张开后开始贴水。
	var detail := lerpf(start_frame,1.,push) # 从当前相机出发。
	if sunny:
		var focus := Vector3(point.x-.14,.166,point.y-.22) # 花梗位于叶心斜后方。
		focus.x -= .116*cos(age*.84)
		var sky := smoothstep(3.68,CLOSE_TIME,age) # 开花后，亮雾从逆光方向涌入。
		focus.y += .154*sky
		rig.expose(time,detail,start_focus.lerp(focus,push),sky,0.)
	else:
		var focus := Vector3(point.x,0.,point.y) # 顺着最后一圈浪下潜。
		var dive := smoothstep(1.34,3.63,age) # 主相机跨越空气与水之间的交界面。
		var dark := smoothstep(3.64,CLOSE_TIME,age) # 在深水中停留片刻。
		rig.expose(time,detail,start_focus.lerp(focus,push),0.,dark)
		rig.dive(focus,dive)
	return detail

## 结束后用 [param age] 秒数退去雾气。保持同一个 [param time] 时钟和 [param sunny] 的最后一帧主色。
func restore(time: float, age: float, sunny: bool) -> void:
	var curtain := 1.-smoothstep(.0,REOPEN_TIME,age) # 从亮雾或深水中恢复。
	cover.modulate.a = curtain
	rig.expose(time,start_frame,start_focus,curtain if sunny else 0.,curtain if not sunny else 0.)
