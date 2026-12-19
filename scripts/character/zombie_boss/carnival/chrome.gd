## 她的旧式大振膜话筒。收音罩、帽檐、六根镀铬格栅、菱形台标和领结全在同一个有体积的模型里。
extends "res://scripts/character/zombie_boss/carnival/flying_prop.gd"

## 每个截面的面数。后端和握把的接缝也对齐。
const N := 40
## 白银镀层的暗部、半调与高光，冲镜时仍沿用平涂的镜面色块。
const SILVER := [Color("2d192f"),Color("6e465e"),Color("b18891"),Color("f2d3c7"),Color("fff7df")]
## 背光的胶木手柄。
const BAKELITE := [Color("170d22"),Color("2c1629"),Color("42263c"),Color("785061"),Color("bd8991")]
## 压在格栅内侧的红丝绒。
const LINER := [Color("160c20"),Color("220f21"),Color("30102a"),Color("59172d"),Color("952445")]
## 领结的里外面。
const RIBBON := [Color("381025"),Color("770f35"),Color("c71449"),Color("fc3263"),Color("ffae99")]
## 奖杯和台标共享黄铜色相。
const BRASS := [Color("481c34"),Color("93393c"),Color("ea8249"),Color("ffd270"),Color("fff2ac")]
## 手心与收音头之间的伸缩柄。
var stem: MeshInstance3D
## 拾音罩及领结的刚体部分。局部纵轴正方向指向收音端。
var bulb := Node3D.new()
## 两根缎带自由端，各绕自己的结点摆动。
var tails: Array[MeshInstance3D] = []

## [param vx] 是角度对应的单位圆分量。[param exponent] 越小，截面越接近抹圆角的矩形。
static func _corner(vx: float, exponent: float) -> float:
	return signf(vx)*pow(absf(vx),exponent)

## 求海绵罩的 [param y] 截面。[param rx]、[param rz] 是半宽与厚度，[param power] 决定方圆。
static func _hoop(y: float, rx: float, rz: float, power: float) -> PackedVector3Array:
	var ring := PackedVector3Array() # 从机身右缘绕到有商标的正面。
	for i: int in N: # 后半也有整套反光带，背面不穿帮。
		var a := TAU*i/N # 径向分段的起角。
		ring.append(Vector3(rx*_corner(cos(a),power),y,rz*_corner(sin(a),power)))
	return ring

## 由 [param swatches] 指定材质条，根据 [param bevel] 调高或压低反光，返回整圈硬边色。
static func _ink(swatches: Array, bevel: int) -> PackedColorArray:
	var strip := PackedColorArray() # 手绘反光从左上扫过镀层，最外侧留墨线。
	for i: int in N: # 密集反光面转到相机时像一笔高光。
		var index: int = [0,1,4,2,1,2,3,3,2,2,2,3,4,4,3,1,1,2,1,0][i%20] # 正面与背面成对。
		strip.append(swatches[clampi(index+bevel,0,4)])
	return strip

## 在 [param tool] 上为 [param profile] 各截面包皮并封口。[param shades] 为五色层级，[param power] 控制圆角。
static func _lathe(tool: Wood, profile: Array, shades: Array, power := 0.62) -> void:
	var previous := PackedVector3Array() # 上一次切面的轮廓。
	for v: Vector4 in profile: # 四分量分别为高度、半宽、半厚、到该截面的色阶偏移。
		var ring := _hoop(v.x,v.y,v.z,power) # 二维轮廓展开为一圈。
		if previous.is_empty():
			tool.cap(ring,shades[0])
		else:
			tool.skin(previous,ring,_ink(shades,roundi(v.w)))
		previous = ring
	tool.cap(previous,shades[2])

## [param tool] 上的台标，刻在 [param base] 的正面，半径为 [param radius]。分别绘制 [param tint] 的明暗面。
static func _gem(tool: Wood, base: Vector3, radius: float, tint: Array) -> void:
	var width := Vector3.RIGHT*radius*0.71 # 竖菱形。
	var height := Vector3.UP*radius # 尖端咬住中间的两根肋骨。
	var top := base+Vector3.BACK*4.3 # 受光的凸面。
	tool.face(base+height,base-width,base-height,base+width,tint[0])
	tool.face(base+height,base-width,base-height,top,tint[3],tint[1])
	tool.face(base+height,base+width,base-height,top,tint[4],tint[2])

## 把实体格栅与内衬加入 [param tool]。远景能读成几道黑条，近景能看见格栅后面的暗红内衬。
static func _shell(tool: Wood) -> void:
	_lathe(tool,[Vector4(-61,31,24,0),Vector4(-48,53.3,38.6,0),Vector4(49,53.3,38.6,0),Vector4(62,31,24,0)],LINER)
	for i: int in 6: # 腰部六根弧面铬条，有自己的倒角和背阴。
		var y := -36.25+14.5*i # 露出约半条宽的空隙。
		_lathe(tool,[Vector4(y-3.41,53.1,38.7,0),Vector4(y-2.3,55,40,-2),
			Vector4(y+1.38,55,40,0),Vector4(y+2.6,53.2,38.7,1)],SILVER)
	for end: int in [-1,1]: # 上下端盖包住内衬。
		_lathe(tool,[Vector4(47*end,48,35,0),Vector4(49*end,55,40,-1),
			Vector4(56*end,54,39,0),Vector4(66*end,46,32,end),Vector4(70*end,32,22,0)],SILVER)
		var z := Vector3(0,0,41.8*end) # 一道竖向中轴和背板。
		var w := Vector3(6,0,0) # 中轴半宽。
		var h := Vector3(0,53,0) # 铆在两端的檐下。
		tool.face(z-h-w,z-h+w,z+h+w,z+h-w,SILVER[1],SILVER[4])
		tool.face(z-h-w,z-h-w*0.59,z+h-w*0.59,z+h-w,SILVER[1])
		for row: int in range(-2,3): # 收音头顶上五个狭缝。在扑镜时能看见。
			var top := Vector3(row*10,70.7*end,0) # 槽心。
			var lip := Vector3.RIGHT*2.8 # 槽的一半宽。
			var length_z := Vector3.BACK*(17.5-absf(row)*1.83) # 边缘略短。
			tool.face(top-lip+length_z,top+lip+length_z,top+lip-length_z,top-lip-length_z,LINER[0])
	_gem(tool,Vector3(0,0,42),19,BRASS)
	_gem(tool,Vector3(0,0,45),12,RIBBON)
	_lathe(tool,[Vector4(-104,14,14,0),Vector4(-94,20,20,1),Vector4(-88,20,20,-1),
		Vector4(-84,15,15,-2),Vector4(-73,15,15,0),Vector4(-69,24,21,1)],SILVER,1.0)

## [param tool] 挂上双层蝴蝶结。外侧翻出一条浅色反光边。
func _bows(tool: Wood) -> void:
	var knot := Vector3(0,-98,22) # 结眼紧贴接口。
	for side: int in [-1,1]: # 两翼和两条飘带。
		var a := knot+Vector3(side*6,8,2) # 里褶上沿。
		var b := knot+Vector3(side*6,-6,2) # 里褶下沿。
		var c := knot+Vector3(side*45,26,9) # 向镜头翻开的上角。
		var d := knot+Vector3(side*58,-13,9) # 向外张开的下角。
		var fold := knot+Vector3(side*44,1,16) # 缎面折痕。
		tool.face(a,c,fold,b,RIBBON[3],RIBBON[2])
		tool.face(b,fold,d,b+Vector3.DOWN*4,RIBBON[2],RIBBON[1])
		tool.face(a,c,c+Vector3(-4*side,0,-23),a+Vector3.BACK*3,RIBBON[4],RIBBON[2])
		tool.face(c,d,d+Vector3(-4*side,0,-23),c+Vector3(-4*side,0,-23),RIBBON[0],RIBBON[1])
		var streamer := Wood.new() # 两个独立的结尾随方向滞后摆动。
		var tip := Vector3(side*59,-112-13*side,7) # 斜裁的燕尾。
		var middle := Vector3(side*51,-42,19) # 折到背面。
		var split := Vector3(side*54,-77,14) # V 形缺口。
		streamer.face(Vector3.ZERO,Vector3(11*side,2,-2),middle,middle-Vector3(25*side,0,0),RIBBON[1],RIBBON[3])
		streamer.face(middle,middle-Vector3(25*side,0,0),tip-Vector3(26*side,2,0),split,RIBBON[3],RIBBON[1])
		streamer.face(middle,split,tip+Vector3(4*side,14,1),tip+Vector3(9*side,26,4),RIBBON[2])
		var ribbon := Wood.fit(bulb,streamer.bake(),Wood.paint()) # 根部独立转轴。
		ribbon.position = knot-Vector3.BACK*14
		tails.append(ribbon)
	_gem(tool,knot+Vector3.BACK*7,16,RIBBON)

## 第一次抢话筒时预制网格。取样只动刚体和飘带，不逐格重建格栅。
func prepare() -> void:
	focus_camera()
	var pen := ShaderMaterial.new() # 剧院前景与动画纸使用同一墨色。
	pen.shader = preload("res://scripts/character/zombie_boss/carnival/etching.gdshader")
	glass.material = pen
	hardware.add_child(bulb)
	var mic := Wood.new() # 固定的金属件。
	_shell(mic)
	_bows(mic)
	Wood.fit(bulb,mic.bake(),Wood.paint())
	var handle := Wood.new() # 两头有铜箍的伸缩柄。总长一百个模型单位。
	_lathe(handle,[Vector4(0,9,9,0),Vector4(3,9,9,0),Vector4(4,6,6,-1),
		Vector4(97,8,8,0),Vector4(100,9,9,0)],BAKELITE,1.0)
	for y: int in [8,15,86]: # 镀金套环。
		_lathe(handle,[Vector4(y-1,8,8,0),Vector4(y,10,10,0),Vector4(y+2,10,10,1),Vector4(y+3,8,8,-1)],BRASS,1.0)
	stem = Wood.fit(hardware,handle.bake(),Wood.paint())

## 以 [param fingers] 为演员握点，[param head] 为收音头中心。通过 [param zoom] 改变纵深。
## [param angle] 为绕杆角度，[param size] 是膨胀程度，[param drag] 令带尾滞后半拍。
func pose(fingers: Vector2, head: Vector2, zoom: float, angle: float, size: float, drag: float) -> void:
	if size<0.025:
		hide()
		return
	var start := Plan.lift(fingers,1.0) # 接触处不能离开握点。
	var end := Plan.lift(head,zoom) # 向玩家一侧冲出。
	var axis := (end-start).normalized() # 杆的长轴。
	var side := axis.cross((Plan.EYE-end).normalized()) # 正面沿镜头方向包住曲率。
	if side.length_squared()<0.0001:
		side = axis.cross(Vector3.UP)
	if side.length_squared()<0.0001:
		hide()
		return
	side = side.normalized()
	var orientation := Basis(side,axis,side.cross(axis))*Basis(Vector3.UP,angle) # 有纵深的滚转。
	var span := start.distance_to(end) # 两端的物理距离。
	var breadth := minf(size,span/108.0) # 收起时不让领结穿过手。
	bulb.transform = Transform3D(orientation.scaled(Vector3.ONE*breadth),end)
	var length_y := maxf(0.04,(span-92.0*breadth-5.0)/100.0) # 柄从拳眼露出，埋入拾音头刚好一节。
	stem.transform = Transform3D(orientation*Basis.from_scale(Vector3(breadth,length_y,breadth)),start+axis*5.0)
	for i: int in tails.size(): # 结的两侧错开角度。
		tails[i].rotation = Vector3(-0.14+drag*0.27,drag*0.36,drag*(0.86+0.13*i))
	plate.render_target_update_mode = SubViewport.UPDATE_ONCE
	show()
