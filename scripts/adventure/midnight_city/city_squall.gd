## 不日城的局地降水。每组实例共用一次碰撞采样，雨丝、溅射和涟漪按同一时钟接力。
extends RefCounted

## 近景接触雨、中景车流与远景天际线的总实例预算，分布写在实例数据里。
const COUNT := 5872
## 三种表面的顶点使用同一个种子和实际光源。
var _stages: Array[MultiMeshInstance3D]=[]
## 区分追击车未抵达时的道路和接驳完成后的金属面。
var _bridge: MeshInstance3D


## 在 [param world] 的真实车队空间中布雨。[param legacy] 保留原生音轨、水膜和轮胎水雾。
func setup(world: Node,legacy: Node) -> void:
	if legacy!=null:
		if legacy is CanvasItem:
			(legacy as CanvasItem).hide()
		var overlay:=legacy.get_node_or_null(^"NearRainBeforeOcclusion") as CanvasLayer # 跨越角色的老雨帘。
		if overlay!=null:
			overlay.hide()
	var stage:=world.get("_main_scene") as Node3D # 参与同一深度测试，灯光跟随现有城市。
	_bridge=world.get("_boarding_bridge") as MeshInstance3D
	var rng:=RandomNumberGenerator.new() # 可重现的散点，不消耗战斗随机序列。
	rng.seed=405019
	var instances:=MultiMesh.new() # 一份静态坐标，落点在 GPU 逐周期抖动。
	instances.transform_format=MultiMesh.TRANSFORM_3D
	instances.use_custom_data=true
	instances.mesh=QuadMesh.new()
	instances.instance_count=COUNT
	instances.custom_aabb=AABB(Vector3(-59.,-.1,-103.),Vector3(113.,26.,64.))
	for i: int in range(COUNT): # XZ 分布覆盖车内外，Y 是初始落点基准。
		var z:=rng.randf_range(-91.,-42.) if i%3!=0 else rng.randf_range(-63.,-45.) # 加密湿路与车顶。
		var pos:=Vector3(rng.randf_range(-23.,39.),0.,z) # 风从左向右掠过相机。
		instances.set_instance_transform(i,Transform3D(Basis.IDENTITY,pos))
		instances.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	for mode: int in range(3): # 雨滴、着水弧和水环。
		var surface:=ShaderMaterial.new() # 三种投影共用同一组着地点。
		surface.shader=preload("res://shaders/adventure/midnight_city/drift_shower.gdshader")
		surface.set_shader_parameter("pass_id",mode)
		surface.set_shader_parameter("lamps",world.get("_light_texture"))
		surface.render_priority=23+mode
		var batch:=MultiMeshInstance3D.new() # 同一个实例缓冲，不复制粒子。
		batch.name=["WindwardRain","HullSpray","SurfaceEchoes"][mode]
		batch.multimesh=instances
		batch.material_override=surface
		batch.layers=1
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visible=false
		stage.add_child(batch)
		_stages.append(batch)


## [param drive] 含时钟、雨量和路段，[param speed] 为实际米速，[param portal] 为洞口横距。
## [param beacon] 标示全息投影中心和亮度，[param power] 是闪电补光，[param reduced] 仅留稀雨。
func advance(drive: Vector4,speed: float,portal: float,beacon: Vector2,power: float,reduced: bool) -> void:
	for i: int in range(_stages.size()): # 降雨量小于阈值时整批剔除。
		var node := _stages[i] # 两组着地反应只在完整画质开启。
		node.visible=drive.z>.008 and (i==0 or not reduced)
		if node.visible:
			var mat:=node.material_override as ShaderMaterial # 让每个 Pass 以相同的相位接续。
			mat.set_shader_parameter("squall",Vector4(drive.y,speed,drive.z*(.43 if reduced else 1.),portal))
			mat.set_shader_parameter("projector",Vector4(beacon.x,beacon.y,power,1. if _bridge.visible and _bridge.scale.x>.96 else 0.))
