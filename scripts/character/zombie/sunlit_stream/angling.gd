## 逐节变化的竹竿与悬垂钓线。握点、梢头和浮标共用原生角色的坐标，收竿时鱼钩会越过水线。
extends RefCounted

## 原稿的浮漂与钓获。
const Parts := preload("res://scripts/character/zombie/sunlit_stream/art.gd")
## 圆端竹节与丝线。
const Kit := preload("res://scripts/character/zombie/sunlit_stream/equipment.gd")
## 鱼线与弯竿位于角色前方。
var rod := Node2D.new()
## 轮圈始终挂在握点附近。
var reel: Sprite2D
## 红白浮漂与事件共用同一落点。
var bob: Sprite2D
## 小鱼出水后会扭身两下。
var fish: Sprite2D
## 另一种钓获来自角色同一套旧鞋。
var shoe := Sprite2D.new()
## 杆身轮廓、表皮和高光。
var cane: Array[Line2D] = []
## 五道扎线的长度与线宽固定，逐帧只转动和移动各自的笔画。
var wraps: MultiMesh
## 暗底和光线分别按半透明丝绘制。
var line: Array[Line2D] = []
## 抛竿和回收相位跟随动画，不参与命中计算。
var phase := .0
## 原画中手掌的局部握点。
var hold := Vector2.ZERO

## 将各个部件放在 [param parent] 的局部空间，图鉴同样保留一截短线。
func mount(parent: Node2D) -> void:
	rod.name = "Cast"
	parent.add_child(rod)
	line = [Kit.line(rod,1.38,Color("293c38b2")),Kit.line(rod,.68,Color("ffffddbd"))]
	cane = [Kit.line(rod,4.21,Color("211b12")),Kit.line(rod,2.46,Color("d08c39")),Kit.line(rod,.78,Color("ffe598"))]
	for stripe: Line2D in cane: # 靠近梢头逐渐变细，竿根保持可握粗度。
		stripe.width_curve = Curve.new()
		stripe.width_curve.add_point(Vector2(0.,1.43))
		stripe.width_curve.add_point(Vector2(1.,.39))
	wraps = Kit.strokes(rod,5)
	for i: int in wraps.instance_count: # 笔画的尺寸和颜色只在装配时写一次。
		wraps.set_instance_color(i,Color("492811"))
		wraps.set_instance_custom_data(i,Color(2.1-i*.24,1.11 if i<3 else .795,.0,.0))
	reel = Parts.piece(rod,&"fishing_reel")
	reel.scale *= .72
	bob = Parts.piece(rod,&"bobber")
	bob.scale *= .57
	fish = Parts.piece(rod,&"fry")
	fish.scale *= .68
	shoe.texture = preload("res://assets/reanim/Zombie_outerleg_foot.png")
	shoe.scale = Vector2.ONE*.62
	rod.add_child(shoe)

## [param actor] 提供投线节拍和真实钓点，[param water] 为本体局部水线，[param hand] 锚在持竿的手掌。
func animate(actor: Variant, water: float, hand: Vector2) -> void:
	var u := clampf(float(actor.cast_time)/float(actor.SPANS[actor.cast]),.0,1.) # 当前小节。
	var time: float = actor.age # 自身节拍。
	var active: bool = actor.live and actor.is_swimming and not actor.is_attack # 未触水时竿梢收拢，避免穿入卡栏。
	var pull := .0 # 竿尖扬起的相位。
	var cast := .0 # 从掌边到真实落点的进度。
	var dip := .0 # 下探两次，提供收竿预告。
	if active:
		match actor.cast:
			actor.Cast.THROW:
				cast = smoothstep(.04,1.,u)
				pull = sin(PI*smoothstep(.0,.83,u))*.8
			actor.Cast.FLOAT:
				cast = 1.
			actor.Cast.DIP:
				cast = 1.
				dip = pow(sin(TAU*u),4.)
			actor.Cast.REEL:
				cast = 1.-smoothstep(.31,1.,u)
				pull = smoothstep(.0,.42,u)
			actor.Cast.LIFT:
				pull = 1.-smoothstep(.57,1.,u)
	phase = pull
	hold = hand+Vector2(5.*pull,-6.*pull)
	var tilt := -.58-.51*pull+.29*cast+.052*sin(2.1*time) # 以向左水平为零。
	var dir := Vector2(-cos(tilt),sin(tilt)) # 竿梢方向。
	var ray := dir*(102. if active else 69.) # 备战时收竿。
	var curve := PackedVector2Array([hold-dir*24.]) # 第一段为手下的短把。
	var load_bend := 8.+12.*cast+27.*cast*pull+2.*sin(time*4.) # 钓线张力压弯竿尖，松手后回弹。
	for i: int in 13: # 可弯曲的十二段竹节。
		var s := i/12. # 沿杆归一化弧长。
		curve.append(hold+ray*s+Vector2(0.,load_bend*s*s*s))
	for spine: Line2D in cane: # 共用中心曲线。
		spine.points = curve
	for i: int in wraps.instance_count: # 按当前切线绑扎。
		var j := i*3+1 # 节点下标。
		var tangent := (curve[j]-curve[j-1]).normalized() # 杆身弯曲到此处的切线。
		var span := (2.22 if i<3 else 1.59)+4. # 含抗锯齿外沿的短轴，单位像素。
		wraps.set_instance_transform_2d(i,Transform2D(tangent.orthogonal()*(span+4.2-i*.48),tangent*span,curve[j]))
	reel.position = hold-dir*12.+Vector2(.0,5.)
	reel.rotation = time*.18+pull*4.
	var tip := curve[-1] # 浮标离水时仍随竿尖。
	var end := Vector2(tip.x+5.+8.*sin(3.2*time),minf(water-5.,tip.y+lerpf(48.,66.,pull))) # 离水侧。
	if cast>.0:
		var pin := rod.to_local(actor.float_pin) # 在世界空间跟随钩上的睡莲，不把整条线绑到人上。
		end = end.lerp(pin,cast)
		if actor.cast==actor.Cast.THROW:
			end.y -= sin(PI*cast)*50.
	end.y += sin(time*4.33)*1.43+dip*6.
	if actor.cast==actor.Cast.LIFT and actor.catch_kind!=&"":
		end = end.lerp(hand+Vector2(-26.,-21.),smoothstep(.0,.38,u))
	bob.position = end
	bob.rotation = sin(time*4.1)*.17+pull*.48
	var wet := smoothstep(.0,.94,cast) # 线的最低点随张力抬高。
	var sag := 8.+9.*wet-14.*cast*pull # 最大垂度。
	var cable := PackedVector2Array() # 平缓区间用抛物线近似悬链线。
	for i: int in 13: # 两端固定在相同几何锚点。
		var s := i/12. # 从竿尖到浮漂。
		var p := tip.lerp(end-Vector2(0.,6.),s) # 无风时的直线。
		cable.append(p+Vector2(-3.*sin(time*1.41),sag)*4.*s*(1.-s))
	for thread: Line2D in line: # 白色细丝在阴影处仍可见。
		thread.points = cable
	fish.visible = actor.catch_kind==&"fry" and cast<.3
	shoe.visible = actor.catch_kind==&"shoe" and cast<.3
	fish.position = end+Vector2(1.,10.)
	fish.rotation = -.9+.41*sin(time*24.)
	shoe.position = end+Vector2(3.,10.)
	shoe.rotation = .72+.32*cos(time*6.)
