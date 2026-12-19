## 镜头前八拍的牙琴。上、下两排都有独立的齿冠和咬合面，和黑键共用同一个透视镜头。
extends RefCounted

## 曲面道具的底板。
const Wood := preload("res://scripts/adventure/carnival/joinery.gd")
## 每侧琴键数，留足镜头下探时的出血。
const RANGE := 13
## 每个牙根的铰链。黑键固定在琴框上，白键按次序沉下。
var _lower: Array[MeshInstance3D] = []
## 上颌与琴架分离，咬到桌面时从前方经过演员。
var _upper: Array[MeshInstance3D] = []
## 各自的顶灯滤纸，只在弹起时变色。
var _filters: Array[StandardMaterial3D] = []
## 全部琴身在同一架弧形支架上。
var rail := Node3D.new()

## 返回 [param x] 处琴键顶面上的接触点。到眼角同时上翘和朝观众弯过来。
static func hinge(x: float) -> Vector3:
	return Vector3(x,-2.41+0.029*x*x,0.016*x*x)

## 按 [param y] 高度给每个外翻的角磨两刀。[param half]、[param front]、[param back] 分别为截面的半宽、前后缘，
## [param bevel] 为边缘倒角。迎面的长边排在最前。
static func _edge(y: float, half: float, front: float, back: float, bevel: float) -> PackedVector3Array:
	var x := half-bevel # 磨去齿缝的尖口。
	var nose := front-bevel # 三角高光留在圆角上。
	var heel := back+bevel # 榫头向琴框里收。
	return PackedVector3Array([
		Vector3(-x,y,front),Vector3(x,y,front),Vector3(half,y,nose),Vector3(half,y,heel),
		Vector3(x,y,back),Vector3(-x,y,back),Vector3(-half,y,heel),Vector3(-half,y,nose)])

## [param tooth] 为尖牙。两颗尖牙跟上颌一起落下来，演出上是重音。
static func crown(tooth: bool) -> ArrayMesh:
	var g := Wood.new() # 牙龈、咬肌投影、迎光倒角、牙冠。
	var foot := _edge(-2.83,0.472,1.46,0.02,0.085) # 牙根。
	var shadow := _edge(-1.06,0.487,1.69,-0.2,0.142) # 背光折线。
	var lower := _edge(-0.58,0.491,1.774,-0.26,0.104) # 牙尖的明暗交界。
	var cut := _edge(-0.124,0.471,1.75,-1.99,0.066) # 牙尖往里延成长键。
	var edge := _edge(-0.023,0.439,1.675,-2.2,0.084) # 顶面高光。
	var top := _edge(0.0,0.425,1.618,-2.2,0.066) # 象牙釉层。
	if tooth:
		cut = _edge(-0.01,0.33,1.739,0.21,0.061)
		edge = _edge(0.67,0.147,1.754,0.91,0.054)
		top = _edge(1.08,0.048,1.71,1.57,0.024)
	g.skin(foot,shadow,[Color("210018"),Color("100109"),Color("060009"),Color("41011e")])
	g.skin(shadow,lower,[Color("cc2341"),Color("750633"),Color("590724"),Color("af0c36")])
	g.skin(lower,cut,[Color("ffc59b"),Color("e43950"),Color("791737"),Color("aa3154"),Color("812541"),Color("310320"),Color("681a3c"),Color("fa604b")])
	g.skin(cut,edge,[Color("ffe5b6"),Color("ffac9d"),Color("bc6574"),Color("e59070")])
	g.skin(edge,top,[Color("ffffef"),Color("ffebd3"),Color("d55e61"),Color("ffe7bd")])
	g.cap(top,Color("fff3da"))
	return g.bake()

## 同一组琴键里较窄的升降音。很少的反光，只在琴盖迎光面给一条细红线。
static func sharp() -> ArrayMesh:
	var g := Wood.new() # 黑键只需要三个截面。
	var root := _edge(-1.35,0.297,0.0,-2.41,0.061) # 嵌在白键之间。
	var lip := _edge(0.326,0.264,-0.136,-2.34,0.057) # 近端收窄。
	var key := _edge(0.38,0.221,-0.206,-2.33,0.042) # 玫瑰金薄边。
	g.skin(root,lip,[Color("0e0717"),Color("360c25"),Color("110716"),Color("5a0c2d")])
	g.skin(lip,key,[Color("fc4063"),Color("461230"),Color("31102b"),Color("361235")])
	g.cap(key,Color("1e1025"))
	return g.bake()

## [param booth] 为只在这一段显影的独立三维摄影棚。白键共用一张网格，只换灯色。
func assemble(booth: SubViewport) -> void:
	booth.add_child(rail)
	var key := crown(false) # 前后两排共享。
	var fang := crown(true) # 两侧犬齿。
	var accidental := sharp() # 按钢琴的二、三分组。
	var edge := Wood.paint(Color("ffefd9")) # 上颌迎光面稍暖。
	var black := Wood.paint() # 全部黑键。
	for i: int in range(-RANGE,RANGE+1): # 从观众左手排到右手。
		var lamp := Wood.paint() # 每颗牙内部独立亮起。
		var button := Wood.fit(rail,key,lamp) # 下排键面。
		button.position = hinge(i)
		button.rotation.z = atan(0.058*i)
		_lower.append(button)
		_filters.append(lamp)
		var top := Wood.fit(rail,fang if absi(i) in [4,5] else key,edge) # 合上下颌前从台口上方俯冲。
		top.rotation.z = PI+button.rotation.z
		_upper.append(top)
		if posmod(i+2,7) in [2,6]:
			continue
		var short := Wood.fit(rail,accidental,black) # 短键在后排。
		short.position = hinge(i+0.5)
		short.rotation.z = atan(0.058*(i+0.5))

## [param t] 为最后这八拍的进度，[param target] 是当下承重键的编号，[param close] 为张合量。
## 前半段以四串极快的轮指应答，后半段切为三连音，每颗键在击中后独立回弹。
func play(t: float, target: int, close: float) -> void:
	var run := floori(t) # 进入三连音之前是每拍后半段八分之一拍的连打。
	var s := fposmod(t,1.0) # 连打从右向左或从左向右回到靴底。
	var triplet := t>=4.0 # 最后一声滑音之前，共有九次三连触键。
	var strike := fposmod(s*3.0,1.0) if triplet else s # 踢踏舞封在台上的节奏。
	var lead := target if triplet or s<0.5 else target-1+floori((s-0.5)*8.0) # 琴身带起的第二波泛音。
	var accent := (1.0-smoothstep(0.06,0.85 if triplet else 0.48,strike))*float(run<7) # 回到原位。
	for j: int in _lower.size(): # 一枚枚琴键组成下颌曲线。
		var i := j-RANGE # 坐标原点在正中。
		var base := hinge(i) # 弧形承重架平时不动。
		var hammer := accent if target==i else 0.0 # 靴跟落点加深。
		var echo := maxf(0.0,1.0-absf(i-lead)*0.5)*(1.0 if s>=0.5 else 0.0) if not triplet else 0.0 # 小音群。
		var glint := maxf(hammer,echo*0.79) # 琴键在强击和半击时分别亮灯。
		_lower[j].position = base+Vector3(0,-hammer*0.344-echo*0.18+close*2.264,0)
		if i==0:
			_lower[j].position.y -= 3.95*smoothstep(6.9,7.31,t)*(1.0-smoothstep(7.36,7.51,t))
		_filters[j].albedo_color = Color.WHITE.lerp(Color("ff1042"),glint)
		_upper[j].position = base+Vector3(0,lerpf(9.83+0.02*i*i,2.27,close),0.022)
