## 反射机位上方的活树冠与焦外枝梢。枝条由圆锥段连成，每片叶有自己的弯度、侧脉与迎光角。
extends RefCounted

## 本关的参数网格工具。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 主相机和林冠相机使用相同的风。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 近枝和远枝共享几何模板。
var near: Array[MultiMesh] = []
## 水面能看到的树冠模板。
var crowns: Array[MultiMesh] = []
## 每个近枝的风与透光参数，保留原序号避免裁切后换色。
var near_data: Array[Color] = []
## 倒影里的枝条也有稳定的个体差异。
var sky_data: Array[Color] = []
## 三种枝条的局部包围球，XYZ 是中心，W 是半径。
var bounds: Array[Vector4] = []
## 两个机位的实际用量。
var count := PackedInt32Array([0,0,0,0,0,0])
## 当前的镜头。
var rig: Optics
## 本地稳定布局，不消费战斗随机序列。
var dice := RandomNumberGenerator.new()
## 林隙的主枝姿态。四个值是正交取景框横坐标、纵坐标、垂向倾斜角和尺寸倍率。
const POSES := [
	Vector4(-115,-135,.56,.78),Vector4(456,-288,1.1,.88),Vector4(989,-155,2.54,.91),
	Vector4(1326,-231,1.08,1.0),Vector4(1764,-185,.92,.87),Vector4(2283,-240,2.19,1.02),
	Vector4(-185,673,-.47,.91),Vector4(499,872,-1.79,.75),Vector4(1293,700,-2.81,.94),
	Vector4(1767,876,-1.68,.81),Vector4(2263,782,-.86,.80),Vector4(2564,737,-2.71,.64)
]

## 两岸树根的固定高度、纵深、倾角和比例。沿岸的位移与风动仍由每帧决定。
var roots: Array[Transform3D] = []
## 冠幅用于球形视锥裁切，按原始精度保留。
var spans := PackedFloat64Array()

## 近枝和倒影共享风势。
var material: ShaderMaterial

## [param optics] 的两层相机共享每株树的结构，倒影里可见中间树梢，前景只露出溪边近枝。
func install(optics: Optics) -> void:
	rig = optics
	dice.seed = 60595
	material = rig.material(preload("res://shaders/adventure/sunlit_stream/hornbeam.gdshader")) # 风向、叶脉和树皮。
	for variant: int in 3: # 三种叉枝形态。
		var geometry := _branch(variant) # 同一枝条在实景与倒影中复用顶点。
		var edge := Loom.batch(rig.branches,"Hornbeam%d"%variant,geometry,material,4,true) # 掠过画幅的虚焦树枝。
		var crown := Loom.batch(rig.reflection,"Canopy%d"%variant,geometry,material,6,true) # 水面倒影里实际发生位移的树梢。
		var box := geometry.get_aabb() # 无风时的局部尺寸。
		var center := box.get_center() # 让包围球落在枝叶中央。
		bounds.append(Vector4(center.x,center.y,center.z,box.size.length()*.5))
		near.append(edge)
		crowns.append(crown)
		for i: int in 4: # 不同枝条的阵风相位。
			near_data.append(Color(dice.randf_range(0.,TAU),dice.randf_range(-.23,.19),.63,1.))
		for i: int in 6: # 倒影里的叶片受光较充分。
			sky_data.append(Color(dice.randf_range(0.,TAU),dice.randf_range(-.32,.13),1.,1.))
	for i: int in 18: # 两岸各九棵，固定姿态不需要逐帧解算。
		var bank := -1. if i<9 else 1. # 远岸和近岸。
		var place := Vector3(0.,3.25+.45*cos(2.46*i),-3.9+bank*(4.24+.83*sin(i*4.))) # 水面镜像上方的树。
		var pose := Basis(Vector3.UP,bank*(1.24+.67*cos(2.36*i)))*Basis(Vector3.RIGHT,.46*cos(i)) # 伸向林中开口的枝梢。
		var size := .93+.41*sin(i*2.82) # 冠层天窗大小各不相同。
		roots.append(Transform3D(pose.scaled(Vector3.ONE*size),place))
		spans.append(size)

## 生成 [param variant] 的母枝和错生枝条，所有位置均为相对锚点的米制坐标。
func _branch(variant: int) -> ArrayMesh:
	var form := Loom.new() # 每个母枝为一张网格。
	var start := Vector3.ZERO # 上一个分叉点。
	var bark := Color("614324") # 树皮原色。
	for n: int in 8: # 主枝按节生长。
		var ratio := float(n+1)/8. # 距第一节的比例。
		var end := Vector3(ratio*2.05,.12*sin(3.1*ratio+variant),.14*sin(4.2*ratio+variant)) # 向光弯曲。
		form.stem(start,end,.029-.022*ratio,.024-.022*ratio,bark,0.)
		start = end
		if n==0:
			continue
		var side := 1. if n%2==0 else -1. # 侧枝方向。
		var fork := end # 本节起点。
		var span := (1.06-ratio*.47)*dice.randf_range(.8,1.17) # 侧枝逐节缩短。
		var count := 3 if n<6 else 2 # 分叉点数。
		for j: int in count: # 侧枝上错开的叶柄。
			var v := float(j+1)/count # 侧枝生长进度。
			var tip := end+Vector3(v*span*.66,.16*sin(v*3.+n),v*span*side*.77) # 侧枝梢。
			form.stem(fork,tip,.013-.008*v,.012-.009*v,bark,0.)
			fork = tip
			var direction := side*(.84+(-1. if j%2==0 else 1.)*.87)+dice.randf_range(-.58,.58) # 叶柄舒展方向。
			_leaf(form,tip,direction,1.)
			if j==count-1:
				_leaf(form,tip,direction-side*1.35,.69)
	return form.mesh()

## 在 [param form] 的 [param origin] 处沿 [param angle] 长一片 [param scale] 倍的叶。
func _leaf(form: Loom, origin: Vector3, angle: float, scale: float) -> void:
	var length := dice.randf_range(.32,.54)*scale # 叶片长度。
	var pose := Basis(Vector3.UP,-angle)*Basis(Vector3.BACK,dice.randf_range(-.59,.48))*Basis(Vector3.RIGHT,dice.randf_range(-1.,.89)) # 叶面朝向。
	var base := origin+pose.x*.056 # 叶柄末端。
	form.stem(origin,base,.005,.003,Color("9c8439"),0.,3)
	var color := Color("479426").lerp(Color("a7cf39"),dice.randf()) # 透光底色。
	color.a = dice.randf()
	form.blade(Transform3D(pose,base),length,length*dice.randf_range(.39,.63),length*.117,length*.046,color,1.,true,7)

## [param close_up] 为入场近摄权重。[param time] 为环境秒钟，[param gust] 为阵风剩余秒数。收场推近时 [param reveal] 给盛开的花留出焦点。
func advance(close_up: float, time: float, gust: float, reveal: float) -> void:
	var pull := smoothstep(.0,2.58,gust)*(1.-smoothstep(3.19,3.9,gust)) # 吹动树梢后向水面放出毛细波。
	var shelter := rig.arch.w*(1.-smoothstep(rig.arch.y-.64,rig.arch.y+1.14,absf(rig.arch.x))) # 贴脸的近枝会进入树荫。
	material.set_shader_parameter(&"shelter",shelter)
	material.set_shader_parameter(&"gust",pull)
	rig.water.set_shader_parameter(&"gust",pull)
	var camera := rig.camera # 当前机位。
	var arm := camera.position.distance_to(rig.target) # 自适应镜头推进。
	count.fill(0)
	var depth := arm*.62 # 保持近枝在实景之上。
	var unit := 2.*depth*tan(deg_to_rad(camera.fov)*.5)/600. # 每逻辑像素的物理尺寸。
	var facing := camera.basis*Basis(Vector3.RIGHT,PI*.5) # 当前景深上的十几根树梢朝向同一镜头。
	for i: int in (POSES.size() if camera.position.y>=.274 else 0): # 沉入水中后不再提交近枝。
		var row: Vector4 = POSES[i] # 枝条锚点与角度。
		var x := fposmod(row.x-rig.distance*178.+710.,2850.)-710. # 前景视差大于远景。
		var pixel := Vector2(x,row.y) # 画幅外的根部锚点。
		pixel.y += (-1. if i<6 else 1.)*(46.-close_up*48.-shelter*(38.+23.*close_up)+reveal*(42.+shelter*53.))
		var anchor := camera.project_position(pixel/Optics.FRAME*Vector2(rig.view.size),depth) # 真实三维空间的近物。
		var basis := facing*Basis(Vector3.UP,-row.z-.023*sin(time*.49+i)) # 正面接近镜面。
		var size := unit*177.*row.w # 各自离焦尺度。
		_emit(i,Transform3D(basis.scaled(Vector3.ONE*size),anchor),size,false)
	for i: int in roots.size(): # 只有河岸方向的坐标随漂流进度循环。
		var crown := roots[i] # 复用每棵树原有的形状和朝向。
		crown.origin.x = fposmod(3.13*i-rig.distance+10.,28.)-14.
		_emit(i,crown,spans[i],true)
	for i: int in 3: # 数量由本帧通过的裁切结果决定。
		near[i].visible_instance_count = count[i]
		crowns[i].visible_instance_count = count[i+3]

## 第 [param index] 枝位于 [param pose]，带 [param size] 倍缩放，按 [param sky] 选择机位和材质参数。
func _emit(index: int, pose: Transform3D, size: float, sky: bool) -> void:
	var shape := index%3 # 三个网格原型。
	var box := bounds[shape] # 当前枝条的局部包围球。
	var center := pose*Vector3(box.x,box.y,box.z) # 转入世界空间。
	if not rig.visible(center,box.w*size+.338,sky):
		return
	var batch := crowns[shape] if sky else near[shape] # 全组只提交可见实例。
	var slot := shape+3 if sky else shape # 独立批次计数器。
	var at := count[slot] # 紧凑数组中的下一个空位。
	batch.set_instance_transform(at,pose)
	batch.set_instance_custom_data(at,sky_data[shape*6+index/3] if sky else near_data[shape*4+index/3])
	count[slot] += 1
