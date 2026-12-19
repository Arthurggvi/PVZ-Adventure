## 坠入塔心后显出的外层授时轮。铸带始终环绕整座神座，离台时不会追着六翼扫过玩家。
extends "res://scripts/adventure/clock_tower/eternity/rig.gd"

## 眼与刻圈各自占用真实景深。观察者方向以甲板相机为准。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 只让负责六翼的天光照到眼睛。
const Day := preload("res://scripts/adventure/clock_tower/eternity/daybreak.gd")
## 神座在机台上方的轴心。
const THRONE := Vector2(829.,107.)
## 近弧下缘也要在远端输送桥之后。两轮共心，内轮外缘和外轮内缘相隔逾三米。
const DISTANCE := 98.4
## 每一铸造单位在这座环架上的真实尺度。
const MAGNIFICATION := 2.618
## 青铜带朝向镜头的一段安放十三枚眼杯。
var eyes := MultiMesh.new()
## 眼带外缘的整周游标。
var scale_ring: MeshInstance3D
## 世界坐标中的悬置轴，X、Y 分别与镜头水平和垂直方向对齐。
var seat: Transform3D
## 上次测得神座卸载的演出时刻。离席与归位共用，不按帧累加角位移。
var measured := .0
## 双轴卸载后的实际开度和随动速度。两道刻圈始终共心。
var opening := .0
## 开度对演出秒的导数。
var velocity := .0

## [param parent] 只持有当前战斗的立体空间。[param glaze] 与六翼共用角膜光学。
func _init(parent: Node3D,glaze: ShaderMaterial) -> void:
	super(parent)
	root.visible = false
	surface.set_shader_parameter("night",.63)
	put(root,"witness_belt")
	scale_ring = put(root,"nimbus",Vector3.ZERO)
	var camera := Deck.camera() # 眼轮和主眼共用世界坐标，不随主眼转身。
	var n := THRONE-Deck.VIEW*.5 # 投影上靠近神座的铅垂线。
	var offset := Vector3(n.x,-n.y,-Deck.FOCAL)*DISTANCE/Deck.FOCAL # 从甲板镜头到主轴的射线。
	seat = camera*Transform3D(face(-offset),offset)
	var group := MultiMeshInstance3D.new() # 眼球各自朝向环形外法线。
	eyes.mesh = BANK.get_item_mesh(BANK.find_item_by_name("witness"))
	eyes.transform_format = MultiMesh.TRANSFORM_3D
	eyes.use_custom_data = true
	eyes.instance_count = 13
	eyes.custom_aabb = AABB(Vector3(-9.,-15.,-1.),Vector3(18.,5.,2.))
	group.multimesh = eyes
	group.material_override = glaze
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.layers = Day.SEALS
	root.add_child(group)
	for i: int in range(13): # 开口中心间距是铸带整圈的七十八分之一。
		var theta := (i-6.)*TAU/78.-PI*.5 # 瞳孔中心朝外，水平线平行相邻两座眼杯的连线。
		var normal := Vector3(cos(theta),sin(theta),.0) # 安放到铸造时标注的凹穴。
		var frame := face(normal,Vector3.BACK) # 眼球的竖直方向垂直于环的截面。
		var radius := .143+.033*cos((i-6.)*TAU/6.) # 与骨杯金边大小相合。
		eyes.set_instance_transform(i,Transform3D(frame*Basis.from_scale(Vector3(1.129,.846,1.057)*radius),normal*14.258))

## 按 [param t] 的分度时钟开始转动。[param fall] 是失重进度，[param power] 对应蓄力，[param end] 对应解体。
## [param vacant] 是离座程度。卸载时两根轮轴被同一个阻尼器缓慢拨开，让出井底的光源。
## [param borrowed] 让衬环少走相应秒数；阻尼器永远不会随时针反解。
func settle(t: float,fall: float,power: float,end: float,vacant: float,borrowed := .0) -> void:
	root.visible = fall>.012 and end<.97
	if not root.visible:
		return
	var dawn := smoothstep(.012,.993,fall) # 坠落时沿悬轴由近及远压至近乎侧立，从银幕四角依次掠入。
	# 临界阻尼的解析解，俯冲中不会重复回弹；两条大弧在归航后才慢慢抱回原位。
	var dt := clampf(t-measured,.0,.12) # 一次真实曝光覆盖的时长。
	measured = t
	var goal := smoothstep(.344,.987,vacant) # 线视时适度让开三束圣光。
	var stiffness := 5.487 if goal>opening else 3.743 # 回座时由下方齿盘承担重量。
	var error := opening-goal # 载荷变化不能瞬间改变轮速。
	var push := velocity+stiffness*error # 解析解中的线性项。
	var damp := exp(-stiffness*dt) # 角惯量耗散。
	opening = goal+(error+dt*push)*damp
	velocity = (velocity-dt*push*stiffness)*damp
	var open := .158+.012*sin(t*TAU/23.)+.496*opening # 翼离开以后，原来的十字阴影展开成椭圆。
	var tilt := lerpf(1.357,open,dawn)*(1.-end)+1.142*end # 终局时两个子午圈朝相反方向折拢。
	var roll := .444+.201*sin(t*TAU/51.) # 悬轴进动，倾角始终给主眼留出净空。
	var spin := .091*sin(t*TAU/31.) # 十三枚瞳绕轴滑过约一个节距。
	var frame := Basis(Vector3.BACK,roll)*Basis(Vector3.RIGHT,-PI*.5+tilt)*Basis(Vector3.BACK,spin) # 眼轮主轴。
	var expansion := 1.+.829*(1.-smoothstep(.035,.42,dawn))+.816*smoothstep(.751,.979,end) # 掠过外圈后，内外刻度恢复真实比例。
	root.transform = seat*Transform3D(frame.scaled(Vector3.ONE*MAGNIFICATION*expansion),Vector3.ZERO)
	var tick := floorf(t-borrowed)+smoothstep(.0,.189,fposmod(t-borrowed,1.)) # 内圈的刻度随擒纵每拍走六度。
	var opposite := Basis(Vector3.BACK,-1.107+.212*sin(t*TAU/38.))*Basis(Vector3.RIGHT,-PI*.5-tilt-.091) # 反向的进动平面。
	scale_ring.basis = frame.inverse()*opposite*Basis(Vector3.BACK,-tick*TAU/60.)*Basis.from_scale(Vector3(4.093,4.093,1.339))
	surface.set_shader_parameter("seconds",t)
	surface.set_shader_parameter("pressure",power)
	surface.set_shader_parameter("dying",end)
	for i: int in range(13): # 一次传向两边的睁眼，夹住分度尺合拢的最后一拍。
		var k := float(i-6) # 相对于主视轴的位置。
		var lift := smoothstep(.327,.768,fall-.031*absf(k)) # 到达各位置后才抬起眼皮。
		var beat := fposmod(t+.072*k,13.) # 十三拍对焦一次。
		var close := smoothstep(.0,.076,beat)*(1.-smoothstep(.141,.303,beat)) # 眼睑接续。
		eyes.set_instance_custom_data(i,Color(-.044*k,-.042,maxf(1.-lift,maxf(close,smoothstep(.0,.23,end))),i/13.))
