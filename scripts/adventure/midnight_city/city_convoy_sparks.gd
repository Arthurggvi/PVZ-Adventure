## 不日城制动失控的近侧火星，复用车体材质和同一三维相机。
## 仅失守期间为三处轮组挂接共享网格，沿用已在车辆上绘制的程序和原车材质。
extends Node3D

## 三处轮组每处八枚，总实例数不会随演出时间增长。
const SPARK_COUNT: int = 24
## 车体局部坐标中的三个接地点，正 X 为相对道路向后的拖曳方向。
const CONTACTS := [Vector3(-11.6, 0.18, 5.44), Vector3(-7.8, 0.18, 5.44), Vector3(5.2, 0.18, 5.44)]
## 火星在道路重力下回落，单位沿用车体世界坐标。
const GRAVITY: float = 9.0
## 共用原先的彩色双面三角形，局部顶点仍参与车体材质采样。
var _mesh: ArrayMesh
## 与车身共用的原始动态材质。
var _material: ShaderMaterial
## 首次制动失守才挂接，随本局场景释放，不占用正常战斗的绘制或节点。
var _sparks: Array[MeshInstance3D] = []
## 初始化后固定的出射速度，不在每帧分配数组或随机生成器。
var _velocities := PackedVector3Array()
## 各实例使用独立固定寿命，避免整齐同步闪烁。
var _lifetimes := PackedFloat32Array()
## 均匀错开的发射相位，取决于实例编号而非帧率。
var _phases := PackedFloat32Array()
## 各接地点的小范围分布，随车体父节点一起移动。
var _origins := PackedVector3Array()

## [param material] 为世界渲染器已配置光场的车体材质，直接复用而不复制。
## 该节点由调用方放在玩家车体原点；重复设置只替换材质，不增加节点。
func setup(material: ShaderMaterial) -> void:
	_material = material
	if _mesh != null:
		for spark: MeshInstance3D in _sparks: # 重复配置只替换材质，不重新分配网格。
			spark.material_override = material
		return
	var arrays: Array = [] # 只在初始化分配的 ArrayMesh 通道。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.5, -0.5, 0.0), Vector3(0.5, 0.0, 0.0), Vector3(-0.5, 0.5, 0.0),
		Vector3(-0.5, 0.5, 0.0), Vector3(0.5, 0.0, 0.0), Vector3(-0.5, -0.5, 0.0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK,
		Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(3.5, 0.0), Vector2(3.5, 0.0),
		Vector2(3.5, 0.0), Vector2(3.5, 0.0), Vector2(3.5, 0.0), Vector2(3.5, 0.0)])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(0.8, 0.1), Vector2(0.8, 0.1),
		Vector2(0.8, 0.1), Vector2(0.8, 0.1), Vector2(0.8, 0.1), Vector2(0.8, 0.1)])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color(1.0, 0.53, 0.14), Color(1.0, 0.83, 0.38),
		Color(1.0, 0.53, 0.14), Color(1.0, 0.53, 0.14), Color(1.0, 0.83, 0.38), Color(1.0, 0.53, 0.14)])
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for index: int in range(SPARK_COUNT): # 分组并交错相位，每个轮组持续有少量火星。
		var seed: float = fposmod(float(index) * 0.61803398875, 1.0) # 固定非整倍数离散序列。
		_velocities.append(Vector3(2.8 + seed * 3.1, 1.1 + seed * 1.25, (seed - 0.5) * 0.38))
		_lifetimes.append(0.24 + seed * 0.25)
		_phases.append(seed)
		_origins.append(CONTACTS[index % CONTACTS.size()] + Vector3((seed - 0.5) * 0.22, 0.0, (seed - 0.5) * 0.08))
	visible = false


## 车体已用单网格绘制，复用同一程序以免火星第一次显现时再编译实例化变体。
## 一局只可能失守一次，额外绘制只发生在车队制动的可见区间。
func _attach_sparks() -> void:
	for _index: int in range(SPARK_COUNT): # 与各轮组的速度、寿命和相位一一对应。
		var spark := MeshInstance3D.new() # 每枚使用自己的模型空间，保留原材质局部坐标。
		spark.mesh = _mesh
		spark.material_override = _material
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(spark)
		_sparks.append(spark)


## [param progress] 是 0—1 失守进度；[param clock] 是单调推进的环境实际秒时钟。
## 只改失守阶段的火星变换。尾部缩短并回落，不依赖透明排序或额外粒子材质。
func advance(progress: float, clock: float) -> void:
	if _mesh == null:
		return
	if progress >= 0.0 and _sparks.is_empty():
		_attach_sparks()
	visible = progress > 0.18 and progress < 0.92
	if not visible:
		return
	var envelope: float = smoothstep(0.18, 0.28, progress) * (1.0 - smoothstep(0.73, 0.92, progress)) # 接触建立与退出。
	for index: int in range(SPARK_COUNT): # 仅有预定的二十四个 Transform3D 值更新。
		var lifetime: float = _lifetimes[index] # 该火星固定循环寿命。
		var age: float = fposmod(clock + _phases[index] * lifetime, lifetime) # 与渲染帧率无关。
		var ratio: float = age / lifetime # 飞行归一化进度。
		var velocity: Vector3 = _velocities[index] # 已初始化的出射速度。
		var point: Vector3 = _origins[index] + velocity * age + Vector3(0.0, -0.5 * GRAVITY * age * age, 0.0) # 抛物线轨迹。
		var energy: float = envelope * (1.0 - ratio) * smoothstep(0.0, 0.045, age) # 出射、冷却与尾段消隐。
		if point.y < 0.035:
			energy = 0.0 # 到达路面即消失，避免穿入道路后从倒影露出。
		var axis: Vector3 = (velocity + Vector3(0.0, -GRAVITY * age, 0.0)).normalized() # 沿瞬时速度拉伸。
		var side: Vector3 = Vector3(0.0, 0.35, 1.0).cross(axis).normalized() # 窄面朝向本关斜视相机。
		var length: float = maxf(0.001, (0.12 + velocity.x * 0.065) * energy) # 米制短尾迹，避免满屏长线。
		var width: float = maxf(0.0001, 0.018 * energy) # 暖色细尖随能量一起缩小。
		var transform_basis := Basis(axis * length, side * width, axis.cross(side)) # 值类型变换，不生成新资源。
		_sparks[index].transform = Transform3D(transform_basis, point)
