## 贴水植物与漂流物的结构。所有部位保留真实高度和独立法线，折射、风向和背光在运行时求值。
extends RefCounted

## 共享的参数曲面。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 部位和花材着色器的分支对应。活动露珠通过所有睡莲共用的批次提交。
enum Part { FROND, PAD, PETAL, POLLEN, PEARL, LEAF, PAPER, FLAP, SEAL, ROOT, SEPAL }

## [param variant] 为双生或多生浮萍；每枚子叶由穹形叶面、折边和短根组成。
static func duckweed(variant: int) -> ArrayMesh:
	var plant := Loom.new() # 一簇在水面上成对出芽的浮萍。
	var sites := [Vector3(0,0,0),Vector3(.103,0,.031),Vector3(-.086,0,.092),Vector3(.05,0,-.084)] # 子株相对位置。
	for i: int in 1+variant: # 多株之间保留水隙。
		var anchor: Vector3 = sites[i] # 单株根系。
		var base_root := anchor+Vector3(0.,.007,.0) # 两段细根入水后向下游弯。
		var mid := anchor+Vector3(.006,-.027-.009*i,.005) # 成对生长的浮萍有深浅不一的根。
		var tip := anchor+Vector3(.037,-.056-.019*i,.015) # 主根渐细消失于水中。
		plant.stem(base_root,mid,.0027,.0017,Color("728948"),Part.ROOT,3)
		plant.stem(mid,tip,.0017,.00054,Color("6d8053"),Part.ROOT,3)
		for j: int in 3: # 初生叶片叶龄和大小不同。
			var angle := 2.31*i+2.1*j+variant*.67 # 各叶朝向。
			var scale := .65+.28*sin(i*4.21+j+variant*.47) # 芽期尺寸。
			var base := Transform3D(Basis(Vector3.UP,angle),anchor+Vector3(0.,.006,.0)) # 柄部。
			var green := Color("499622").lerp(Color("c4e93d"),.48+.4*cos(i*1.27+j*1.95+variant)) # 幼叶更透亮。
			plant.blade(base,.104*scale,.084*scale,.009*scale,-.0031*scale,green,Part.FROND,false,8)
	return plant.mesh()

## 以叶柄为原点，返回 [param angle] 弧度方向的叶缘距离。网格和叶面滚珠共用同一条轮廓。
static func blade_radius(angle: float) -> float:
	var lobe := .026*sin(11.*angle+1.)+.015*cos(5.*angle)+.009*sin(19.*angle) # 天然边缘起伏。
	return .365+lobe+.025*cos(angle)

## [param angle] 决定上卷幅度，[param v] 是网格从叶心到叶缘的进度，返回局部表面高度，单位米。
static func blade_height(angle: float, v: float) -> float:
	var rim := .042*pow(v,6.)*(.61+.35*cos(4.*angle)+.27*sin(7.*angle)) # 叶缘的卷曲随主脉变化。
	return .017+rim+.003*sin(angle*20.)*v+.009*pow(1.-v,3.)

## 所有睡莲共用一颗可缩放的水珠。[param compact] 为真时用较少的经纬线。
static func pearl(compact: bool) -> ArrayMesh:
	var bead := Loom.new() # 接触面稍扁，顶端保留足够细分以看到倒影。
	bead.oval(Transform3D.IDENTITY,Vector3(1.,.76,.976),Color.WHITE,Part.PEARL,5 if compact else 6,8 if compact else 10)
	return bead.mesh()

## 一片沉水睡莲，主脉从叶柄上方放射，真实缺口不靠透明材质裁出。[param bloom] 决定是否长出白花。
static func lily(bloom: bool) -> ArrayMesh:
	var pad := Loom.new() # 外缘略向上卷起的荷叶。
	const SEGMENTS := 96 # 保证微距缺口足够圆滑。
	const RINGS := 10 # 径向分段。
	for i: int in RINGS+1: # 叶心到外沿。
		var v := float(i)/RINGS # 径向进度。
		for j: int in SEGMENTS+1: # 留下一道天然切口。
			var u := float(j)/SEGMENTS # 环向进度。
			var angle := lerpf(.025,TAU-.025,u)+(.16-.32*u)*v*v # 切口靠近外缘时自然张开。
			var radius := blade_radius(angle)*pow(maxf(.0001,v),.83) # 以叶柄为径向原点。
			var height := blade_height(angle,v) # 珠心以同一曲面确定离水高度。
			var p := Vector3(cos(angle)*radius,height,sin(angle)*radius*.93) # 叶片的局部曲面。
			var base := Color("91c338").lerp(Color("337738"),v*.97+.03*sin(angle*14.)) # 叶心较亮。
			pad.add(p,Vector2(u,v),base,Part.PAD,v)
	pad.stitch(RINGS,SEGMENTS)
	var stem := Vector3(.0,.026,.0) # 叶柄的根部会隐入水下深处。
	for i: int in 8: # 迎流弯曲的暗色长柄。
		var step := (i+1.)/8. # 沿叶柄向下。
		var next := Vector3(.123*step*step,.026-.392*step,-.13*step-.02*sin(step*7.)) # 带一点天然弯折。
		pad.stem(stem,next,.009-.00104*i,.009-.00104*(i+1),Color("62742f"),Part.ROOT,6)
		stem = next
	if bloom:
		_flower(pad)
	return pad.mesh()

## 给 [param pad] 添加三层交错的白睡莲花瓣、花萼和独立金色雄蕊。
static func _flower(pad: Loom) -> void:
	var root := Vector3(-.157,.062,-.131) # 从叶片一侧伸出的花梗。
	pad.stem(root-Vector3(-.028,.221,.017),root,.006,.011,Color("778538"),Part.ROOT,6)
	pad.stem(root-Vector3(-.133,.472,.137),root-Vector3(-.028,.221,.017),.00024,.006,Color("535e32"),Part.ROOT,6)
	pad.oval(Transform3D(Basis.IDENTITY,root-Vector3.UP*.012),Vector3(.057,.033,.057),Color("618531"),Part.ROOT,7,15)
	for i: int in 7: # 基部的七枚萼片托住花冠。
		var pose := Basis(Vector3.UP,i*TAU/7.)*Basis(Vector3.BACK,.125+.11*cos(i*2.14)) # 微向上卷的绿色花萼。
		var start := pad.traits.size() # 花萼紧贴花苞，展开时才后翻。
		pad.blade(Transform3D(pose,root-Vector3.UP*.012),.153,.098,.005,.013,Color("639439"),Part.SEPAL,true,11)
		for k: int in range(start,pad.traits.size()): # 保留每枚萼片相对花托的方位。
			pad.traits[k].y = i
	for i: int in 27: # 外层舒展，内层包住花蕊。
		var depth := float(i)/26. # 向内逐渐变小。
		var theta := i*2.39996 # 螺旋错生的角度。
		var axis := Basis(Vector3.UP,theta)*Basis(Vector3.BACK,.124+depth*.778+.071*cos(i*1.4)) # 挺立角。
		var span := .241-.113*depth # 花瓣长度。
		var color := Color("fff9ef").lerp(Color("ffbfd2"),.16+.33*sin(i)*sin(i)) # 白玉色中一点胭脂。
		var first := pad.traits.size() # 每枚瓣的铰接序号决定旋转轴和开放顺序。
		pad.blade(Transform3D(axis,root+axis.x*.017+Vector3.UP*.009),span,.135-.064*depth,-.023,.016,color,Part.PETAL,false,13)
		for index: int in range(first,pad.traits.size()): # 第二通道交给顶点阶段，花瓣原有的径向坐标在 UV.x。
			pad.traits[index].y = i
	pad.oval(Transform3D(Basis.IDENTITY,root+Vector3.UP*.036),Vector3(.047,.018,.047),Color("cc6f11"),Part.POLLEN,7,16)
	for i: int in 25: # 雄蕊内侧较高。
		var heading := Vector3(cos(2.4*i),0.,sin(2.4*i)) # 花蕊方向。
		var r := .060*sqrt(float(i)/25.) # 在圆盘内匀布。
		var start := root+heading*r*.74+Vector3.UP*.022 # 花丝基部。
		var top := root+heading*r+Vector3.UP*(.115-r*.57+.006*sin(i)) # 花药位置。
		pad.stem(start,top,.005,.0035,Color("e89421"),Part.POLLEN,5)
		pad.oval(Transform3D(Basis.IDENTITY,top),Vector3(.005,.011,.005),Color("ffe469"),Part.POLLEN,3,5)

## [param petal] 为真时选用粉白花瓣，否则为落下的细叶。
static func drift(petal: bool) -> ArrayMesh:
	var form := Loom.new() # 局部原点设在重心。
	var pose := Transform3D(Basis.IDENTITY,Vector3(-.115,.011,0.)) # 迎水端微微翘起。
	if petal:
		form.blade(pose,.173,.081,-.006,.018,Color("fff0e4"),Part.PETAL,false,8)
	else:
		form.blade(pose,.253,.109,.008,.014,Color("cfdb44"),Part.LEAF,true,10)
		form.stem(pose.origin,pose.origin-Vector3(.06,-.005,.0),.0036,.0014,Color("a58534"),Part.ROOT,4)
	return form.mesh()

## 被打湿的情书。四边卷曲，封舌与信封分层，心形火漆沿独立封缄曲线立体拉伸。
static func letter() -> ArrayMesh:
	var form := Loom.new() # 信封与折页共用一个薄面材质。
	const CUTS := 30 # 在少见的近镜头保留被打湿的纸边。
	for page: int in 2: # 后一层为上翻的三角封舌。
		for i: int in CUTS+1: # 从封口到下沿。
			for j: int in CUTS+1: # 左右两端纸纤维发生不同变形。
				var u := float(j)/CUTS # 横向比例。
				var v := float(i)/CUTS # 纵向比例。
				if page==1:
					v *= .59*(1.-absf(2.*u-1.))
				var p := Vector3((u-.5)*.59,.017,(v-.5)*.386) # 信纸坐标。
				p.y += .025*pow(absf(u-.43)*1.73,3.)+.004*sin(u*7.+v*4.) +.006*page
				p.y += smoothstep(.64,1.,u*v)*.045
				var fibre := .7*sin(v*46.1)*cos(v*94.)+.45*cos(v*73.) # 湿边纸纤维破损。
				p.x += .0046*fibre*pow(1.-u,14.)
				p.y += .004*sin(u*23.+v*11.)*pow(1.-u,5.)+.003*sin(u*58.)*pow(v,15.)
				form.add(p,Vector2(u,v),Color("e5c899"),Part.PAPER+page)
		form.stitch(CUTS,CUTS)
	var sections := [Vector2(.79,.022),Vector2(.98,.029),Vector2(1.,.033),Vector2(.949,.041),Vector2(.786,.044),Vector2(.729,.041),Vector2(.56,.047),Vector2(.0,.047)] # 向内压出火漆边缘与浅浮雕。
	for layer: int in sections.size(): # 封蜡凹槽与嵌入的心形压印。
		var size: Vector2 = sections[layer] # 横向倍率和离纸高度。
		for j: int in 49: # 心形轮廓。
			var a := float(j)*TAU/48. # 一周参数。
			var x := 16.*sin(a)*sin(a)*sin(a) # 横向半径。
			var z := -13.*cos(a)+5.*cos(2.*a)+2.*cos(3.*a)+cos(4.*a) # 心形顶部凹口。
			var factor := .00371*size.x*(1.+.029*cos(a*9.)+.024*sin(6.*a)) # 边缘流蜡的微小凸起。
			var point := Vector3(x*factor,size.y,.009+z*factor*1.09) # 局部封蜡。
			var uv := Vector2(.5+point.x/.59,.5+point.z/.386) # 印章和信纸共用水波弯曲坐标。
			form.add(point,uv,Color("b52935"),Part.SEAL,float(layer)/7.)
	form.stitch(sections.size()-1,48)
	for bead: Vector3 in [Vector3(.762,.71,.011),Vector3(.82,.67,.004),Vector3(.723,.835,.005),Vector3(.357,.193,.006)]: # 右下折痕和封舌上残留的水珠。
		var u := bead.x # 纸面宽度比例。
		var v := bead.y # 纸面长度比例。
		var high := .017+.025*pow(absf(u-.43)*1.73,3.)+.004*sin(u*7.+v*4.) # 纸面弯度。
		high += smoothstep(.64,1.,u*v)*.045+(.006 if v<.38 else .0)
		var first := form.points.size() # 水珠与纸上对应一点共用波底。
		var base := Vector3((u-.5)*.59,high+bead.z*.53,(v-.5)*.386) # 触纸位置。
		form.oval(Transform3D(Basis.IDENTITY,base),Vector3(1.,.77,.96)*bead.z,Color.WHITE,Part.PEARL,7,10)
		for index: int in range(first,form.points.size()): # 不让抬起的纸角甩掉凝珠。
			form.coords[index] = Vector2(u,v)
	return form.mesh()
