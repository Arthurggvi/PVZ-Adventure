## 织布机的独立陈列视口。原生预览角色只给出脚点，不在图鉴里创建战斗组件、碰撞或报时机构。
extends Sprite2D

## 机身、关节、调速轮与眼里的镜片沿用实战网格。
const Loom := preload("res://scripts/adventure/clock_tower/eternity/spider.gd")
## 随陈列节点销毁，无需接入战斗的机芯阵列。
var spider: Loom
## 三分之四侧前方。长足之间须留出间隙才能看清扣地的支点。
var lens := Camera3D.new()
## 保持落脚姿态，只把呼吸和走时传给关节。
var time := .0

## 只从已挂树的预览根上安装，陈列空间不会覆盖菜单相机。
func _ready() -> void:
	var glass := SubViewport.new() # 单独的深度缓冲与光照。
	glass.size = Vector2i(512,512)
	glass.msaa_3d = Viewport.MSAA_2X
	glass.own_world_3d = true
	glass.gui_disable_input = true
	glass.transparent_bg = true
	glass.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(glass)
	texture = glass.get_texture()
	position = Vector2(0.,-64.)
	scale = Vector2.ONE*.347
	var deck := Node3D.new() # 八足锁在原本的立面和顶部支点。
	glass.add_child(deck)
	deck.add_child(lens)
	lens.fov = 27.74
	lens.make_current()
	var key := _lamp(deck,Vector3(-47.,-69.,.0),"ffecd7",1.11) # 上方暖色主灯。
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 41.
	_lamp(deck,Vector3(-24.,132.,.0),"b9cbff",1.34)
	_lamp(deck,Vector3(25.,-7.,-95.),"ffffff",.376)
	spider = Loom.new(deck)
	_process(.0)

## [param deck] 的局部方向 [param aim] 按度数给出。[param tint] 和 [param energy] 指定灯面与照度，返回灯体。
func _lamp(deck: Node3D,aim: Vector3,tint: String,energy: float) -> DirectionalLight3D:
	var lamp := DirectionalLight3D.new() # 只照亮本陈列窗。
	lamp.rotation_degrees = aim
	lamp.light_color = Color(tint)
	lamp.light_energy = energy
	deck.add_child(lamp)
	return lamp

## [param delta] 为陈列秒，七秒内镜头缓慢绕过镂空舱盖。
func _process(delta: float) -> void:
	time += delta
	spider.exhibit(delta)
	var eye := Vector3(-28.,13.12,12.37).rotated(Vector3.UP,.053+.124*cos(.451*time)) # 先看面罩，再让主簧出现在轮廓线上。
	lens.look_at_from_position(eye,Vector3(-2.24,1.443,.0),Vector3.UP)
