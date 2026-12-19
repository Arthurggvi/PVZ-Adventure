## 在钟楼仍由开场流程接管时，用三帧离屏小样覆盖单独出战和同场的受光组合。
## 兼容渲染器只在真正提交相应网格时链接程序。预读贴图无法消除第一次开灯的停顿。
extends SubViewport

## 取用已随本关装入的原网格，保持顶点通道、法线和切线格式一致。
const Rig := preload("res://scripts/adventure/clock_tower/eternity/rig.gd")
## 织布机的烤蓝钢、金饰和受光白釉共享这一种材质。
const SHELL := preload("res://shaders/adventure/clock_tower/carapace.gdshader")
## 预绘与实战共用的游丝、金星和铜火。
const Daze := preload("res://scripts/adventure/clock_tower/eternity/daze.gd")
## 只在出现投影、飞掠和逆行时启用的画布效果。
const SURFACES := [
	preload("res://shaders/adventure/clock_tower/near_pass.gdshader"),
	preload("res://shaders/adventure/clock_tower/vesper.gdshader"),
	preload("res://shaders/adventure/clock_tower/depletion.gdshader"),
	preload("res://shaders/adventure/clock_tower/hour_mark.gdshader"),
	preload("res://shaders/adventure/clock_tower/negative.gdshader"),
	preload("res://shaders/adventure/clock_tower/cinder.gdshader"),
	preload("res://shaders/adventure/clock_tower/rollback.gdshader")
]

## [param host] 为本关战斗节点，[param samples] 与正式舞台同步多重采样。小样不登记敌人，输出纹理不接入玩家画面。
func prepare(host: Node,samples: Viewport.MSAA) -> void:
	size = Vector2i(48,32)
	msaa_3d = samples
	transparent_bg = true
	own_world_3d = true
	world_2d = World2D.new()
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	host.add_child(self)
	var eye := Camera3D.new() # 小样相机只覆盖离屏的道具。
	eye.position.z = 5.
	add_child(eye)
	# 井壁上的钟轮由背板相机单独拍摄。这台相机只看自发光表面，场内没有方向光。
	var metal := preload("res://shaders/adventure/clock_tower/bellmetal.gdshader") # 外层的整轮和十三颗小行星。
	_sample(metal,Rig.BANK.get_item_mesh(Rig.BANK.find_item_by_name("epoch")))
	_sample(metal,Rig.BANK.get_item_mesh(Rig.BANK.find_item_by_name("sun_drive")),true)
	_sample(preload("res://shaders/adventure/clock_tower/relic.gdshader"),Rig.BANK.get_item_mesh(Rig.BANK.find_item_by_name("hourhand")))
	_sample(preload("res://shaders/adventure/clock_tower/ratchet.gdshader"),Rig.BANK.get_item_mesh(Rig.BANK.find_item_by_name("hourhand")))
	_sample(preload("res://shaders/adventure/clock_tower/searchlight.gdshader"),CylinderMesh.new())
	_sample(preload("res://shaders/adventure/clock_tower/ruby.gdshader"),QuadMesh.new())
	_sample(Daze.FILIGREE,Daze.geometry())
	_sample(preload("res://shaders/adventure/clock_tower/footprint.gdshader"),PlaneMesh.new())
	_sample(preload("res://shaders/adventure/clock_tower/falling_shadow.gdshader"),PlaneMesh.new())
	_sample(preload("res://shaders/adventure/clock_tower/syzygy.gdshader"),QuadMesh.new())
	_sample(preload("res://shaders/adventure/clock_tower/aboard.gdshader"),QuadMesh.new(),true)
	_sample(preload("res://shaders/adventure/clock_tower/filings.gdshader"),QuadMesh.new(),true)
	_sample(preload("res://shaders/adventure/clock_tower/prism.gdshader"),QuadMesh.new(),true)
	_sample(preload("res://shaders/adventure/clock_tower/retrace.gdshader"),QuadMesh.new(),true)
	_sample(preload("res://shaders/adventure/clock_tower/ray.gdshader"),CylinderMesh.new())
	_sample(preload("res://shaders/adventure/clock_tower/diaphragm.gdshader"),BoxMesh.new(),true)
	_sample(preload("res://shaders/adventure/clock_tower/rosette.gdshader"),BoxMesh.new(),true)
	_sample(preload("res://shaders/adventure/clock_tower/spall.gdshader"),QuadMesh.new(),true)
	# 最后一只织布机会在接管战场后继续坠落，提前覆盖撞梁时首次绘制的顶点色火星。
	var spark := MultiMeshInstance3D.new() # 只用离屏池中的首个实例，不推进脱扣时钟。
	spark.multimesh = preload("res://scripts/adventure/clock_tower/eternity/runout.gd").make_chips(Vector3.ZERO)
	spark.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	spark.multimesh.set_instance_color(0, Color.WHITE)
	spark.multimesh.visible_instance_count = 1
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spark)
	for sheet: Shader in SURFACES: # 不引用玩家渲染结果，避免加入正式合成链。
		var frame := ColorRect.new() # 小片幕布的大小只需足以触发一次绘制。
		frame.size = Vector2(8.,8.)
		frame.material = _paint(sheet)
		add_child(frame)
	RenderingServer.frame_post_draw.connect(_single,CONNECT_ONE_SHOT)

## 外缘首次出现织布机时，本体只有一盏投影灯。
func _single() -> void:
	if not is_inside_tree():
		return
	_lamp(true)
	_sample(SHELL,Rig.BANK.get_item_mesh(Rig.BANK.find_item_by_name("arachne")),false,true)
	# 与主体共用灯光和同一渲染帧，覆盖八足的实例化着色路径。
	_sample(SHELL,Rig.BANK.get_item_mesh(Rig.BANK.find_item_by_name("femur")),true,true)
	render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(_company,CONNECT_ONE_SHOT)

## [param program] 是实际用于绘制的着色器。临时参数实例随小样一并回收。
func _paint(program: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new() # 不覆盖正在使用的真实材质参数。
	material.shader = program
	return material

## [param program] 作用于 [param shape]。用 [param instanced] 区分合批布局，[param lit] 同时预绘受光和阴影。
func _sample(program: Shader,shape: Mesh,instanced := false,lit := false) -> void:
	var part: GeometryInstance3D # 不实际创建生物、骨架或伤害区域。
	if instanced:
		var group := MultiMeshInstance3D.new() # 多实例版本的顶点通道与独立绘制不同。
		var row := MultiMesh.new() # 一个带自定义数据的样本足以链接对应变体。
		row.transform_format = MultiMesh.TRANSFORM_3D
		row.use_custom_data = true
		row.mesh = shape
		row.instance_count = 1
		row.set_instance_transform(0,Transform3D.IDENTITY)
		group.multimesh = row
		part = group
	else:
		var item := MeshInstance3D.new() # 使用舞台上相同的表面类型。
		item.mesh = shape
		part = item
	part.material_override = _paint(program)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if lit else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)

## [param shadow] 控制该灯是否生成正交深度图，与织布机和圣堂的光源布局一致。
func _lamp(shadow: bool) -> void:
	var window := DirectionalLight3D.new() # 只照亮小样的独立三维空间。
	window.shadow_enabled = shadow
	window.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	window.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(window)

## 最后一帧加进圣堂的天窗和反照光，准备双织布机与本体在同一次绘制中出现的情况。
func _company() -> void:
	if not is_inside_tree():
		return
	_lamp(true)
	_lamp(false)
	var bounce := OmniLight3D.new() # 甲板在钟响后的反照，和天窗同时照亮同一个眼球样本。
	bounce.omni_range = 71.84
	add_child(bounce)
	render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(queue_free,CONNECT_ONE_SHOT)
