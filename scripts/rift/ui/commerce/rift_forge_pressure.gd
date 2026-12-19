## 工序的局部接触反光和金属碎光。只在击点短暂绘制，工序结束时随暂态部件释放。
extends RefCounted
class_name RiftForgePressure

## 此回执拥有的灯，完成后随工装释放。
var lamp:=OmniLight3D.new()
## 少量碎光沿不同方向离开实际接触面，不采用屏幕覆盖或随机发射。
const FLAKES: Array[Vector3] = [Vector3(.33,.38,.18), Vector3(-.36,.23,.15), Vector3(.48,.13,.12),
	Vector3(-.19,.45,.08), Vector3(.16,.32,.21), Vector3(-.42,.07,.14)]
## 同一个低面数实例网格显示全部小亮边。
var filings := MultiMeshInstance3D.new()
## 剩余亮度的短衰减补间。
var fade:Tween

## [param parent] 临时工装节点；一次只保留一个小接触光源。
func build(parent:Node3D)->void:
	parent.add_child(lamp)
	lamp.name="ContactReflection"
	lamp.light_color=Color("ffd79e")
	lamp.omni_range=.59
	lamp.light_energy=0
	lamp.shadow_enabled=false
	lamp.light_cull_mask=1
	var chip := BoxMesh.new() # 细长亮屑与灯光共用短尾，不参与投影。
	chip.size = Vector3.ONE
	var metal := StandardMaterial3D.new() # 铜屑从接触点带出一点热色。
	metal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	metal.albedo_color = Color("ffc782")
	chip.material = metal
	var swarm := MultiMesh.new() # 一个提交批次，省去逐片创建节点。
	swarm.transform_format = MultiMesh.TRANSFORM_3D
	swarm.mesh = chip
	swarm.instance_count = FLAKES.size()
	filings.multimesh = swarm
	filings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	filings.hide()
	parent.add_child(filings)

## [param point] 实际接触坐标，[param strength] 高光强度，[param spark] 金属是否在此处接触。
func pulse(point:Vector3,strength:float,spark:bool) -> void:
	if fade!=null and fade.is_valid(): fade.kill()
	lamp.global_position = point + Vector3(.05,.13,.16)
	filings.global_position = point + Vector3(.0,.012,.06)
	filings.visible = spark
	_sample(0.0, strength)
	fade=lamp.create_tween()
	fade.tween_method(_sample.bind(strength), 0.0, 1.0, .175)
	fade.tween_callback(filings.hide)

## [param t] 碎光飞行进度，[param strength] 接触力度。网格大小快速衰减，落入台面前已消失。
func _sample(t: float, strength: float) -> void:
	var falloff: float = pow(1.0 - t, 2.0) # 原有平缓衰减改为短促起光。
	lamp.light_energy = .88 * strength * falloff
	if not filings.visible: return
	for i: int in FLAKES.size(): # 碎光在空间里飞出，小亮边顺着各自运动方向。
		var ray: Vector3 = FLAKES[i] # 本次压印释放的方向与行程。
		var direction: Vector3 = ray.normalized() # 屑的长轴对准速度。
		var cross: Vector3 = direction.cross(Vector3.BACK).normalized() # 另外两轴形成实际截面。
		var chip := Basis(direction * (.078 * falloff + .001), cross * (.014 * falloff + .001), direction.cross(cross) * (.009 * falloff + .001)) # 一拍之后迅速细下去。
		filings.multimesh.set_instance_transform(i, Transform3D(chip, ray * (.045 + t) * strength + Vector3.DOWN * .15 * t * t))
