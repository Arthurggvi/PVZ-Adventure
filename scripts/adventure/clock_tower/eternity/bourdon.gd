## 左右主祷钟挂在承台后方。摆臂、钟轭、铜壁和钟舌分别绕各自的轴转动。
extends "res://scripts/adventure/clock_tower/eternity/rig.gd"

## 由玩家镜头反求两个承点并保留真实的撞击坐标。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 钟锤最宽处半径 0.618 米，到轴心 2.636 米。钟腔母线与锤头在此角度相切。
const TOUCH := .51083
## 靠左的钟向右摆，右侧相反。
var side: float
## 发声处以战场像素标定，供建筑回声和击波共享。
var mouth: Vector2
## 支架下方的承重横轴。
var yoke: Node3D
## 钟肩挂点，钟壁在此绕水平轴摆动。
var crown: Node3D
## 钟腹内的独立转轴。
var tongue: Node3D

## [param parent] 与甲板共用视口，[param index] 按敲击次序取零、一。
## 在安装时先求一次撞锤姿态，将该帧的碰撞点作为发声处。
func _init(parent: Node3D,index: int) -> void:
	super(parent)
	side = 1. if index==0 else -1.
	surface.set_shader_parameter("night",.738)
	put(root,"cantilever")
	yoke = axis(root,Vector3.DOWN*13.82)
	put(yoke,"bell_stock")
	crown = axis(yoke,Vector3.DOWN*2.438)
	var casing := axis(crown,Vector3.DOWN*2.353) # 钟口和舌轴在同一副钟冠下。
	put(casing,"bourdon",Vector3.ZERO,UP)
	tongue = axis(casing,Vector3.UP*.41)
	put(tongue,"tongue",Vector3.ZERO,UP)
	ring(.0,.0)
	var goal := Vector2(146.+index*1227.,139.-index*17.) # 让开主眼、七行和两侧的种植操作。
	var center := Deck.camera()*(Vector3(goal.x-711.,400.-goal.y,-Deck.FOCAL)*46.519/Deck.FOCAL) # 承台深处。
	root.position += center-casing.global_position
	mouth = Deck.project(tongue.global_transform*Vector3(.618*side,-2.636,.0))
	root.hide()

## [param elapsed] 以锤头抵达内壁的时刻为零。负数放下重臂，正数由上方卷盘回收。
## [param fall] 沿用天井的食相；左右各自保有余程，第二响不会中断第一口钟。
func ring(elapsed: float,fall: float) -> void:
	root.visible = elapsed>-.924 and elapsed<1.139
	if not root.visible:
		return
	var sweep := smoothstep(-.919,.062,elapsed)*(1.-smoothstep(.089,1.129,elapsed)) # 铜壁就位前 62 毫秒锤头先到，余程交给钟轭。
	var follow := smoothstep(-.71,.062,elapsed)*(1.-smoothstep(.134,.997,elapsed)) # 铜壁稍迟才跟进。
	var age := maxf(.0,elapsed) # 一次接触后力量逐渐交给承重梁。
	var after := sin(age*13.18)*exp(-5.628*age) # 只保留一次明显回弹。
	# 摆臂只转约 37 度，玩家能看完进入、制动与返程。撞锤推着钟壁再走少许。
	root.rotation.z = side*(-.292+.65*sweep+.011*after)
	yoke.rotation.z = side*(.157-.236*follow+.126*(sweep-follow))
	crown.rotation.x = -.326-.828*follow+.131*after
	var travel := clampf((elapsed+.397)/.397,.0,1.) # 过垂点时锤头仍落在后侧。
	var angle := -.273+(.273+TOUCH)*travel*travel # 触壁前角速度非零。
	if elapsed>=.0:
		angle = TOUCH*(cos(11.371*age)-.246*sin(11.371*age))*exp(-3.142*age)
	tongue.rotation.z = side*angle
	var pulse := exp(-8.719*age) if elapsed>=.0 else .0 # 铜壁反射从接触处亮起。
	surface.set_shader_parameter("seconds",elapsed+1.)
	surface.set_shader_parameter("plunge",fall)
	surface.set_shader_parameter("pressure",.187*follow+.657*pulse)
	surface.set_shader_parameter("strike",.217*pulse)
	surface.set_shader_parameter("concussion",Vector2(side,elapsed))
