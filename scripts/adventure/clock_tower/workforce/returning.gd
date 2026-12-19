## 怀表和逆写的三秒回溯共用一条短暂的归路。受击物已回到真实位置，旧姿势沿记录退回。
extends "res://scripts/adventure/clock_tower/workforce/imprint.gd"

## 时长略早于倒转的秒针完成复位。
const SPAN := .693
## 共用真实的关节采样和图集，不读取新贴图或克隆敌人。
const Print := preload("res://scripts/adventure/clock_tower/workforce/imprint.gd")
## 有效时由首领三次回拨的擒纵角控制，普通怀表保留原来的单次衰减。
var escapement := Callable()
## 只对长途回拨多取一到两次曝光，生命与主投影一致。
var traces: Array[Print] = []
## 只有本体仍存在时才可见。
var subject: Zombie000Base
## 从刚才向三秒前倒排的脚点。
var route := PackedVector2Array()
## 在原行画布中叠印，不生成碰撞、计时器或额外的动画树。
var silver := ShaderMaterial.new()
## 世界秒数。与机台暂停和游戏倍速同进退。
var time := .0

## [param actor] 是已恢复的本体，[param path] 由死亡点或旧位置通向它，[param reborn] 标明复生时的金色残像。
## [param drive] 在首领反击时提供同一根表轴的进度，空值为怀表的局部倒行。
func cast(actor: Zombie000Base,path: PackedVector2Array,reborn: bool,drive := Callable()) -> void:
	escapement = drive
	subject = actor
	route = path
	silver.shader = preload("res://shaders/adventure/clock_tower/rollback.gdshader")
	silver.set_shader_parameter("returning",float(reborn))
	material = silver
	z_index = -1
	subject.add_child(self)
	global_position = route[0]
	if escapement.is_valid():
		silver.set_shader_parameter("unwinding",true)
		var length := path[0].distance_to(path[-1]) # 很短的归程不重叠多张人形。
		var copies := int(length>41.)+int(length>102.) # 快行者最多留下两道淡影。
		for i: int in range(copies): # 所有副本只在绘制命令中采样一次，没有第二套动画树。
			var copy := Print.new() # 靠后的一张更淡。
			copy.self_modulate.a = .482 if i==0 else .246
			copy.material = silver
			copy.z_index = -1
			copy.draw.connect(_expose.bind(copy))
			add_child(copy)
			traces.append(copy)

## 记录回拨当刻的姿势，此后只移动投影。手脚没有第二套动画。
func _draw() -> void:
	_expose(self)

## 在 [param paper] 上按同一个身体坐标系显影。投影跟随原画布的可见性和深度。
func _expose(paper: Print) -> void:
	if not is_instance_valid(subject) or not is_instance_valid(subject.body):
		return
	var basis := subject.global_transform.affine_inverse() # 每个零件先回到身体的脚点。
	for part: Sprite2D in subject.body.find_children("*","Sprite2D",true,false): # 只采集当时还在身体上的关节。
		if part.is_visible_in_tree() and part.texture!=null:
			paper.impress(part,basis*part.global_transform)

## [param delta] 为角色所在世界的时间间隔。空中和换行也沿实际记录推进，最后贴合已继续前行的本体。
func _process(delta: float) -> void:
	time += delta
	var linked := escapement.is_valid() # 由台面时钟直接驱动的短曝光。
	var phase := float(escapement.call()) if linked else time/SPAN # 按真实走齿而非僵尸的慢速时钟。
	if phase>=1. or not is_instance_valid(subject) or subject.is_death or subject.is_queued_for_deletion():
		hide()
		queue_free()
		return
	if linked:
		global_position = _sample(phase).lerp(subject.global_position,smoothstep(.69,.991,phase))
		for j: int in range(traces.size()): # 越靠近最后一齿，余影越快收齐。
			var lag := (.137+.121*j)*(1.-smoothstep(.644,.981,phase)) # 两段尾光也沿历史足迹后退。
			traces[j].global_position = _sample(maxf(.0,phase-lag)).lerp(global_position,smoothstep(.694,.981,phase))
	else:
		global_position = _sample(smoothstep(.019,.941,phase)).lerp(subject.global_position,smoothstep(.471,.921,phase))
	silver.set_shader_parameter("age",phase)

## 沿采样先后顺序插值 [param u]，横跨行线的运动也沿真实归程返回。
func _sample(u: float) -> Vector2:
	var frame := u*float(route.size()-1) # 以时间顺序而非直线距离行进。
	var i := mini(route.size()-2,floori(frame)) # 倒行时相邻的两帧。
	return route[i].lerp(route[i+1],frame-i)
