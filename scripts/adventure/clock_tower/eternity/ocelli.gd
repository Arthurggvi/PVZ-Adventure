## 六只测距镜。尖端启闭、光斑和台面的照明共用同一条空间射线。
extends RefCounted

## 工件与光学基准。
const Rig := preload("res://scripts/adventure/clock_tower/eternity/rig.gd")
## 主眼与两只辅眼，依次沿眉脊退入耳侧。
const ROW := [Vector4(.142,.023,.461,.115),Vector4(.345,.064,.398,.075),Vector4(.484,.115,.307,.052)]
## 每一枚镜片的安装朝向。
var sockets: Array[Transform3D] = []
## 镜头前实际可看见的红色玻璃。
var lenses: Array[MeshInstance3D] = []
## 两片联动眼睑，收光时合拢。
var leaves: Array[MeshInstance3D] = []
## 六只透镜的光体共享同一张锥形外壳。
var rays: Array[MeshInstance3D] = []
## 面向台面的两枚主要光源，前三个通道为发射点，末尾为强度。
var origins: Array[Vector4] = []
## 实际光心轴向与圆锥斜率。
var axes: Array[Vector4] = []
## 主灯达到实际托盘的射程。
var range_limit := Vector2.ZERO
## 同步台面的暗侧反光。
var strength := .0
## 两只主眼与四只副眼各共用一份材质。
var lenses_fx: Array[ShaderMaterial] = []
## 主眼和辅眼的玻璃散射。各自由实体深度决定可见性。
var glare := ShaderMaterial.new()
## 机座。
var parent: Node3D

## 将镜组装入 [param host] 原有的万向 [param mask]，工具展览时也运行眼睑。
func _init(host: Rig,mask: MeshInstance3D) -> void:
	parent = host.root
	for side: int in [-1,1]: # 主眼靠拢，两侧小眼沿额际退入。
		for row: Vector4 in ROW: # 外侧眼向耳根偏转，虹膜始终在镜面下。
			var basis := Basis(Vector3.UP,side*row.x*.793)*Basis(Vector3.BACK,side*.438) # 面罩向两侧收拢。
			var size := Vector3(1.04,.941,1.)*row.w # 镜场在水平方向稍长。
			var frame := Transform3D(basis*Basis.from_scale(size),Vector3(side*row.x,row.y,row.z)) # 隐藏安装杆。
			sockets.append(frame)
			var eye := host.put(mask,"ocellus",frame.origin,frame.basis) # 光学玻璃由自身材质驱动变径。
			lenses.append(eye)
			leaves.append(host.put(eye,"occluder"))
			leaves.append(host.put(eye,"occluder"))
	origins.resize(2)
	axes.resize(2)

## 在场地上才有真正的投影，图鉴不用取战斗深度。
func mount() -> void:
	var cone := CylinderMesh.new() # 沿本地 +Y 发射，几何外壳把积分限制在可见像素内。
	cone.height = 1.
	cone.bottom_radius = .09
	cone.top_radius = 1.
	cone.radial_segments = 24
	cone.rings = 1
	for i: int in range(2): # 主束与副束各保留一份强度。
		var mat := ShaderMaterial.new() # 与其他机体互不干扰。
		mat.shader = preload("res://shaders/adventure/clock_tower/searchlight.gdshader")
		mat.set_shader_parameter("primary",1.-float(i))
		mat.render_priority = 3
		lenses_fx.append(mat)
	var disc := QuadMesh.new() # 透镜内部向前散射的孔径边缘。
	disc.size = Vector2.ONE*9.084
	glare.shader = preload("res://shaders/adventure/clock_tower/ruby.gdshader")
	glare.render_priority = 4
	for i: int in range(6): # 各光轴的单位椎体。
		var source := MeshInstance3D.new() # 观察孔本身被前足遮蔽时光斑也会遮断。
		source.mesh = disc
		source.material_override = glare
		source.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		source.position = Vector3(.0,.0,.681)
		lenses[i].add_child(source)
		var ray := MeshInstance3D.new() # 在机体空间中跟随移动，直接从眼罩测得方向。
		parent.add_child(ray)
		ray.mesh = cone
		ray.material_override = lenses_fx[0 if i%3==0 else 1]
		ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ray.hide()
		rays.append(ray)

## 从 [param start] 到 [param goal] 布置第 [param i] 盏灯，末端半径为 [param radius]。
func _focus(i: int,start: Vector3,goal: Vector3,radius: float) -> void:
	var vector := goal-start # 光轴延伸到斜面之后，台面距离由深度测试决定。
	var distance := maxf(.01,vector.length()) # 实际空间距离。
	var direction := vector/distance # 投到阴影的法向轴。
	var length := distance*1.224 # 接触面后的余光。
	var x := direction.cross(Vector3.FORWARD).normalized() # 横向半径轴。
	if x.length_squared()<.01:
		x = direction.cross(Vector3.UP).normalized()
	var z := x.cross(direction) # 保持正行列式，剪掉靠后的面。
	var radius_end := radius*1.224 # 在台面处给定真实投影半径。
	var basis := Basis(x*radius_end,direction*length,z*radius_end) # +Y 窄端朝宽端。
	rays[i].global_transform = Transform3D(basis,start+direction*length*.5)
	rays[i].visible = strength>.009
	if i%3==0:
		origins[i/3] = Vector4(start.x,start.y,start.z,strength)
		range_limit[i/3] = distance
		axes[i/3] = Vector4(direction.x,direction.y,direction.z,radius/distance)

## [param time] 的节拍与 [param phase] 的步态各自控制末梢。[param approach] 为临镜靠近量。
## [param flank] 决定左右灯照到哪条支轨，[param fold] 释放垂落的残骸。
## [param close] 为玻璃接触权重，[param still] 令短暂停驻时的赤色光心对准观察者。
## [param shutter] 为卡齿时遮光片的闭合量，同时熄灭透镜、光柱和托盘上的落斑。
func animate(time: float,phase: float,approach: float,flank: float,fold: float,close := .0,still := .0,shutter := .0) -> void:
	var click := smoothstep(.139,.691,time) # 从极暗处醒来。
	var stare := smoothstep(1.124,1.513,time)*(1.-smoothstep(1.771,2.185,time)) # 发射前双眼骤然聚焦。
	var aperture := click*(1.-smoothstep(.0,.61,fold))*(1.+.287*still)*(1.-shutter) # 残骸本身仍会在跌落的第一拍发光。
	strength = aperture*(.694+.083*sin(time*TAU)+.612*stare)
	for i: int in range(6): # 两个平行的三联镜座。
		var side := -1. if i<3 else 1. # 将两只主眼分别对到相邻一行。
		var j := i%3 # 次镜的开度和外展量不同。
		var blink := smoothstep(.51,.724,absf(sin(time*.774+j*.123+side*.097)))*.033 # 表芯校准时眼睑只移动几度。
		var roll := .147*side*sin(phase*.721+time*.933)+.071*stare # 近镜时向内会聚。
		lenses[i].basis = sockets[i].basis*Basis(Vector3.UP,roll)
		var lift := .41*(1.-aperture)+blink-.084*stare # 角膜之前两片金色遮光片同步开合。
		leaves[2*i].position.y = -lift
		leaves[2*i+1].position.y = lift
		leaves[2*i+1].rotation.z = PI
		if rays.is_empty():
			continue
		var mount_point := lenses[i].global_transform*Vector3(.0,.0,.612) # 位于真实角膜深处。
		var sweep := sin(time*2.721+j*.231)*approach # 腾空时两道扇形光先扫过台面，尾段收束。
		var z := side*(.883+.283*j)+.146*sin(time*3.14159+j)+sweep*2.841 # 两排恒定相差一个通道的中心距。
		var x := -8.976+1.261*sin(phase-.452)+.767*j+approach*(-.853+2.763*cos(time*3.184)) # 在前足之前锁定将被压过的板件。
		var target := parent.to_global(Vector3(x,.069,z)) # 俯冲到落地之间的支点。
		if approach>.0:
			target.x += side*approach*(.717+stare*1.91)
			target.z += flank*approach*(1.-stare)*2.19
			var near_aim := mount_point+Vector3(-10.27+side*.817,-3.22+2.46*sweep+side*1.652+j*.639,3.773+.93*j) # 掠镜时先扫向同一深度的侧面立柱，再俯照台面。
			target = target.lerp(near_aim,approach)
		if close>.0:
			var glass_aim := lenses[i].global_basis.z.normalized() # 眼与光柱在镜前一起掉转方向。
			target = target.lerp(mount_point+glass_aim*4.673,close)
		var breadth := 1.178+.479*stare if j==0 else .481 # 贴镜段收成细束，避免盖住爪端。
		_focus(i,mount_point,target,breadth*(1.-.715*close))
	if not lenses_fx.is_empty():
		glare.set_shader_parameter("exposure",strength*.873)
	for j: int in range(lenses_fx.size()): # 辅光用于聚焦，亮度低一档。
		lenses_fx[j].set_shader_parameter("clock",time)
		lenses_fx[j].set_shader_parameter("intensity",strength*(.863 if j==0 else .221))
