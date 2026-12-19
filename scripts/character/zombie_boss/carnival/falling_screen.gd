## 禁止回放。将原吊柜的三维网格和仍在播的材质一起转交到战场前景，切碎时冻结同一块显存里的画面。
extends "res://scripts/character/zombie_boss/carnival/flying_prop.gd"

## 柜体由蒙皮、镀边与正在播出的屏幕组成。
const Cabinet := preload("res://scripts/adventure/carnival/cabinet.gd")
## 未离架前的屏幕朝向，包含面板的物理尺寸。
var pane := Basis.IDENTITY
## 解掉左右屏的安装偏角后才在她头顶转动。
var upright := Basis.IDENTITY
## 冻结后使用飞溅画格。
var chips: Array[Chip] = []
## 从第一次接触起计拍。
var clock := -1.0

## 一块玻璃在坠地后仍携带原屏对应的像素。
class Chip:
	## 屏体最后一个三维姿态投影到棋盘的像素三角形。
	var vertices := PackedVector2Array()
	## 在冻结底片上的对应地址，锁定在切开瞬间。
	var uv := PackedVector2Array()
	## 玻璃片自身的重心。
	var center := Vector2.ZERO
	## 侧向碰撞初速。
	var impulse := Vector2.ZERO
	## 竖向起跳量。
	var lift := 0.0
	## 翻滚一圈的方向与角速度。
	var spin := 0.0

## 在 [param source] 的玻璃和箱体进入前景之前预热一个透明 3D 视口，结束后随动作释放。
func prepare(source: Cabinet) -> void:
	focus_camera()
	pane = source._pane
	upright = pane.orthonormalized().inverse()
	for part: MeshInstance3D in source._body.get_children(): # 共享材质实例，视频源、扫描线和灯丝仍由原机更新。
		Wood.fit(hardware,part.mesh,part.material_override).transform = part.transform
	hardware.transform = source._body.transform
	_provenance()

## 扛过肩膀的六帧才看见这面。烤漆透气窗之间贴着真正导播的肖像，随柜体一起翻转。
func _provenance() -> void:
	var badge := QuadMesh.new() # 兔子的笑脸和猜帽环节使用同一张底片。
	badge.size = Vector2.ONE
	var material := Wood.paint() # 只保留贴纸轮廓，不开整柜的半透明排序。
	material.albedo_texture = load("res://assets/adventure/carnival/rush/stooge.webp") as Texture2D
	material.uv1_scale = Vector3(0.496,0.496,1)
	material.uv1_offset = Vector3(0.002,0.502,0)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.42
	var seal := Wood.fit(hardware,badge,material) # 纸边贴着蓝漆面。
	var rear := Basis(-pane.x.normalized(),pane.y.normalized(),-pane.z) # 站在机身背后看，从左往右。
	seal.transform = Transform3D(rear*Basis(Vector3.BACK,-0.13).scaled(Vector3(156,156,1)),rear.z*56.4)
	var back := Wood.new() # 整个后盖的孔栅与铆钉合为一道硬边几何。
	for side: int in [-1,1]: # 一对百叶散热窗。
		var x := pane.x.length()*0.304*side # 离转轴足够远才看得见。
		var dx := rear.x*51.0 # 长边。
		for i: int in 7: # 每一层亮面是单独倾斜的黄铜冲压唇。
			var c := rear*Vector3(x,i*15-45,55.4) # 椭圆螺丝置于两端。
			back.face(c-dx-rear.y*4,c+dx-rear.y*4,c+dx+rear.y*4,c-dx+rear.y*4,Color("101226"),Color("090818"))
			var lip := c+rear.y*2+rear.z*1.3 # 仰头时只看得见铜片下表面。
			back.face(lip-dx,lip+dx,c+dx+rear.y*5,c-dx+rear.y*5,Color("995339"),Color("f7bb80"))
		for end: int in [-1,1]: # 四只十字切槽螺钉。
			var bolt := rear*Vector3(side*(pane.x.length()*0.5-25),end*70,55.9) # 钉头在两道金边以内。
			for j: int in 8: # 冲压出八角钉面。
				var ray := rear.x.rotated(rear.z,j*PI*0.25)*6.0 # 第一弧。
				var next := rear.x.rotated(rear.z,(j+1)*PI*0.25)*6.0 # 第二弧。
				back.face(bolt,bolt+ray,bolt+next,bolt,Color("b76038"),Color("ffce8d") if j<4 else Color("763134"))
			for dir: Vector3 in [rear.x,rear.y]: # 十字嵌口。
				var gap := dir.cross(rear.z) # 槽宽。
				var pos := bolt+rear.z*0.5 # 切口保留一层深色油。
				back.face(pos-dir*4-gap,pos+dir*4-gap,pos+dir*4+gap,pos-dir*4+gap,Color("381222"))
	Wood.fit(hardware,back.bake(),Wood.paint())

## 取最后一次在吊架上的姿势 [param origin]，在 [param blend] 内接到手腕，之后完全由演员控制。
## [param focus] 是台面投影锚点，[param scale_3d] 以纵深控制近大远小，[param turns] 是俯仰偏航和横滚弧度。
## [param edge] 为纵向握住的下边缘位置，0 为屏心，0.5 为下沿。
func expose(origin: Transform3D, blend: float, focus: Vector2, scale_3d: float, turns: Vector3, edge: float) -> void:
	show()
	var facing := Basis.from_euler(turns)*upright # 旋转包含 54 像素厚度，不以平面剪切顶替。
	var center := Plan.lift(focus,scale_3d)+facing*pane.y*edge # 下沿沿着演员掌心走。
	var to := Transform3D(facing,center) # 从剧院深处到棋盘的一次位移。
	hardware.transform = origin.interpolate_with(to,clampf(blend,0.0,1.0))
	plate.render_target_update_mode = SubViewport.UPDATE_ONCE

## [param uv] 是柜面相对位置。开始破裂时只投射顶点，不在主线程回读像素。
func _screen(uv: Vector2) -> Vector2:
	var p := pane*Vector3(uv.x-0.5,0.5-uv.y,0.0) # 屏面的三维相对位置。
	return camera.unproject_position(hardware.transform*p)*(1600.0/plate.size.x)

## 利用 [param rng] 切出不同斜边。停掉摄影和翻面，改为本片窗碎片。
func smash(rng: RandomNumberGenerator) -> void:
	glass.hide()
	plate.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var grid := PackedVector2Array() # 玻璃上的不规则顶点，相邻碎片共用。
	for y: int in 4: # 三层玻璃。
		for x: int in 6: # 五列，大块到足以看清回放。
			var p := Vector2(x*0.2,y/3.0) # 外圈维持矩形，内圈引入裂纹。
			if x>0 and x<5:
				p.x += rng.randf_range(-0.051,0.051)
			if y>0 and y<3:
				p.y += rng.randf_range(-0.09,0.09)
			grid.append(_screen(p))
	var pole := _screen(Vector2(0.5,0.5)) # 侧向冲量从屏心向两边传播。
	for j: int in 18: # 每行六点，末点没有下一片。
		if j%6==5:
			continue
		var quad := PackedInt32Array([j,j+1,j+7,j+6]) # 共享断面。
		var phase := rng.randi_range(0,1) # 两种不同切角。
		for half: int in 2: # 前后两块从同样的玻璃裂开。
			var chip := Chip.new() # 上一个机位逐三角投影。
			for vertex: int in 3: # 保留着色与三维透视关系。
				var p := grid[quad[(phase+half*2+vertex)%4]] # 在 1600 像素宽度上的坐标。
				chip.vertices.append(p)
				chip.uv.append(p/Vector2(1600,900))
				chip.center += p/3.0
			chip.impulse = (chip.center-pole)*Vector2(0.8,1.24)+Vector2(rng.randf_range(-72,85),16)
			chip.spin = rng.randf_range(-4.0,4.0)
			chip.lift = rng.randf_range(49,224)
			chips.append(chip)
	scatter(0.0)

## [param age] 为冲击后的拍数。沉底以后只留断索和舞台洞口。
func scatter(age: float) -> void:
	clock = age
	if clock>2.5:
		hide()
	queue_redraw()

## 以初速度、落地时间和一次衰减反弹决定碎片的最后采样。
func _draw() -> void:
	if clock<0.0:
		return
	var t := minf(2.5,clock) # 第一拍摔落，之后只反弹一次。
	var u := minf(1.0,t/1.34) # 落地相位。
	var rebound := clampf((t-1.34)/0.61,0,1) # 第二次落地后静止。
	var distance := 1.0-pow(1.0-u,2.0)+0.13*rebound # 横向滑行。
	var opacity := 1.0-smoothstep(1.42,2.49,t) # 不留挡住操作的道具。
	for chip: Chip in chips: # 两个三角共享原帧，角速度各异。
		var h := chip.lift*(u*(1.0-u)*4.0+rebound*(1.0-rebound)*0.81) # 垂直于地面的抛物线。
		var center := chip.center+chip.impulse*distance-Vector2(0,h) # 飞行中没有屏幕空间补间。
		var polygon := PackedVector2Array() # 映射到画面上的新轮廓。
		var flat := 1.0-0.68*smoothstep(0.64,1.0,u) # 地面投影收扁。
		for p: Vector2 in chip.vertices: # 绕单片重心转动。
			polygon.append(center+(p-chip.center).rotated(chip.spin*distance)*Vector2(1.0,flat))
		draw_polygon(polygon,PackedColorArray([Color(1,1,1,opacity)]),chip.uv,glass.texture)
		polygon.append(polygon[0])
		draw_polyline(polygon,Color(1.0,0.91,0.64,opacity*0.82),1.84,true)
