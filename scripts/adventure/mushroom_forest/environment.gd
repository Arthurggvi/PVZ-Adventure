## 只在蘑菇森林场景中创建。统一时钟、低频微风及局部光场；无全局缓存。
extends Node2D
## 单一时钟驱动的凝露事件绘制。
const Condensation := preload("res://scripts/adventure/mushroom_forest/condensation.gd")
## 菌体根部固定的局部变形及受光材质。
const FUNGUS_SHADER := preload("res://shaders/adventure/wonderland/mushroom_fungus.gdshader")
## 低频薄雾材质，不读取屏幕或建立全屏中间纹理。
const FOG_SHADER := preload("res://shaders/adventure/wonderland/mushroom_fog.gdshader")
## 场景依赖预先随战场载入的四组菌体，不在 _ready 中同步读盘。
@export var fungus_textures: Array[Texture2D] = []
## 底图材质与环境共用时钟，即使两者处于不同绘制层。
@export var board_art: Sprite2D
## 唯一的战斗行容器，菌体根据各行脚点确定绘制深度。
@export var zombie_rows: Node2D
## 独立菌体在原图 1695×928 像素坐标中的左上角。
const ORIGINS := [Vector2(845,211), Vector2(166,380), Vector2(1117,612), Vector2(528,638)]
## 菌柄落地点，亦为局部光照和虚拟孢子高度基准。
const ROOTS := [Vector2(941,335), Vector2(308,565), Vector2(1250,777), Vector2(600,724)]
## 各菌盖下缘孢子发射点。
const GILLS := [Vector2(940,280), Vector2(305,485), Vector2(1250,692), Vector2(600,678)]
## 固定孢子数量，避免战斗中增配节点。
const SPORE_COUNT := 96
## 固定萤火虫数量，与孢子共用批次。
const FLY_COUNT := 6
## 环境模拟更新间隔（秒），限制为约 30 Hz。
const STEP := 1.0 / 30.0
## 本场确定性随机数，不扰动战斗随机序列。
var _rng := RandomNumberGenerator.new()
## 四组菌体的独立着色器参数。
var _mats: Array[ShaderMaterial] = []
## 根部漫射光实例，复用一张径向纹理。
var _glows: Array[Sprite2D] = []
## 孢子与萤火虫的唯一批量渲染节点。
var _batch: MultiMeshInstance2D
## 本场薄雾材质。
var _fog: ShaderMaterial
## 底部叶片的统一时钟材质。
var _edge: ShaderMaterial
## 战斗环境累计模拟秒数。
var _elapsed := 0.0
## 等待下次环境更新的累计秒数。
var _accumulator := 0.0
## 下一次森林脉动的起始时间（环境秒）。
var _pulse_at := 80.0
## 本局凝露表现，统一时钟调用，无独立 process。
var _condensation: Condensation
## 孢子地面投影坐标。
var _pos := PackedVector2Array()
## 孢子离地虚拟高度（像素）。
var _height := PackedFloat32Array()
## 每个孢子已存在的环境秒数。
var _age := PackedFloat32Array()
## 每个孢子的总寿命（秒）。
var _life := PackedFloat32Array()
## 每个孢子独立连续摆动相位。
var _seed := PackedFloat32Array()
## 每个孢子独立的基础平移速度（像素/秒）。
var _velocity := PackedVector2Array()
## 创建固定数量的本场渲染资源。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.seed = 482713
	_edge = board_art.material as ShaderMaterial
	var glow := _make_glow() # 共享的光晕/粒子纹理。
	for i in range(4): # 当前固定实例编号。
		var light := Sprite2D.new() # 单组菌体的地面漫射光。
		light.texture = glow
		light.position = ROOTS[i]
		light.scale = Vector2(2.2, 0.8) * (1.0 if i != 3 else 0.55)
		light.modulate = Color(0.81, 0.72, 0.47, 0.10)
		light.z_index = 0
		add_child(light)
		_glows.append(light)
		var fungus := Sprite2D.new() # 当前菌体装饰实例。
		fungus.texture = fungus_textures[i]
		fungus.centered = false
		fungus.position = ORIGINS[i]
		fungus.z_index = _fungus_depth(ROOTS[i])
		var mat := ShaderMaterial.new() # 当前菌体专有的材质参数。
		mat.shader = FUNGUS_SHADER
		fungus.material = mat
		add_child(fungus)
		_mats.append(mat)
	var mist := ColorRect.new() # 战场边缘薄雾覆盖层。
	mist.size = Vector2(1695,928)
	mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mist.z_index = 2
	_fog = ShaderMaterial.new()
	_fog.shader = FOG_SHADER
	# 仅创建一次低分辨率可平铺噪声，不分配全屏中间缓冲。
	var noise := FastNoiseLite.new() # 确定性的低频雾气分布。
	noise.seed = 482713
	noise.frequency = 0.045
	noise.fractal_octaves = 2
	var noise_texture := NoiseTexture2D.new() # 32 KiB 以下的噪声源。
	noise_texture.width = 128
	noise_texture.height = 64
	noise_texture.seamless = true
	noise_texture.generate_mipmaps = false
	noise_texture.noise = noise
	_fog.set_shader_parameter("fog_noise", noise_texture)
	mist.material = _fog
	add_child(mist)
	_batch = MultiMeshInstance2D.new()
	_batch.texture = glow
	_batch.z_index = 3
	var quad := QuadMesh.new() # 用于批渲染的单一方形网格。
	quad.size = Vector2.ONE
	var mm := MultiMesh.new() # 粒子批次共享实例数据。
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = SPORE_COUNT + FLY_COUNT
	_batch.multimesh = mm
	add_child(_batch)
	_pos.resize(SPORE_COUNT)
	_height.resize(SPORE_COUNT)
	_age.resize(SPORE_COUNT)
	_life.resize(SPORE_COUNT)
	_seed.resize(SPORE_COUNT)
	_velocity.resize(SPORE_COUNT)
	for i in range(SPORE_COUNT): # 当前固定实例编号。
		_reset_spore(i, true)
	_condensation = Condensation.new()
	_condensation.z_index = 3
	add_child(_condensation)
	_condensation.configure(ROOTS, _rng)
	_update_visuals(0.0)

## 根据 [param root] 的落地点返回绘制深度，让后排僵尸被遮挡、前排单位盖在菌体上。
func _fungus_depth(root: Vector2) -> int:
	var ground_y: float = to_global(root).y # 菌柄脚点与各行出生标记使用同一世界坐标。
	var depth: int = 1 # 无战斗行的编辑器预览中只覆盖底图。
	for row: ZombieRow in zombie_rows.get_children(): # 攻击行按从画面上方到下方装配。
		if ground_y < row.zombie_create_position.global_position.y:
			# 与上一行弹体和下一行植株之间留出层级，避免同层时依赖节点顺序。
			return row.z_index - 25
		depth = row.z_index + 20 # 根部在最后一行下方时覆盖该行的普通单位与弹体。
	return depth

## 生成一次 64×64 径向纹理，供光晕及粒子共享。
func _make_glow() -> GradientTexture2D:
	var gradient := Gradient.new() # 从中心到边缘的柔光颜色。
	gradient.offsets = PackedFloat32Array([0.0,0.16,0.45,1.0])
	gradient.colors = PackedColorArray([Color(1,1,1,1),Color(1,1,1,0.58),Color(1,1,1,0.16),Color(1,1,1,0)])
	var tex := GradientTexture2D.new() # 共享径向纹理。
	tex.width = 64
	tex.height = 64
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5,0.5)
	tex.fill_to = Vector2(1.0,0.5)
	return tex
## 重置 [param i] 对应的孢子；[param initial] 为首次填充时分散年龄和位置。
func _reset_spore(i: int, initial: bool) -> void:
	var source: Vector2 = GILLS[i % 4] # 所属菌盖的孢子出生位置。
	_pos[i] = Vector2(source.x + _rng.randf_range(-65,65), ROOTS[i % 4].y + _rng.randf_range(-25,25))
	_height[i] = maxf(12.0, _pos[i].y-source.y) + _rng.randf_range(0,22)
	_velocity[i] = Vector2(_rng.randf_range(-4,4), _rng.randf_range(-1.5,2.0))
	_life[i] = _rng.randf_range(10,24)
	_age[i] = _rng.randf_range(0,_life[i]) if initial else 0.0
	_seed[i] = _rng.randf_range(0,TAU)
	if initial:
		_pos[i] += Vector2(_rng.randf_range(-180,180),_rng.randf_range(-70,70))
		_height[i] = maxf(0,_height[i]-_age[i]*2.0)
## 返回 [param p] 原图坐标位置的共享风速（像素/秒）。
func _wind(p: Vector2) -> Vector2:
	var wave := sin(p.x*0.004+p.y*0.003-_elapsed*0.33) # 风场横向连续波。
	return Vector2(3.2+5.0*wave, 1.3*sin(p.x*0.003+_elapsed*0.19))
## 按 [param delta] 游戏秒数推进环境；暂停期间不执行。
func _process(delta: float) -> void:
	_accumulator += minf(delta,0.1)
	if _accumulator < STEP:
		return
	var dt := minf(_accumulator,0.1) # 此次实际模拟步长（秒）。
	_accumulator = 0.0
	_elapsed += dt
	_update_visuals(dt)
## 以 [param dt] 秒推进所有局部光、粒子和凝露。
func _update_visuals(dt: float) -> void:
	# 同一缓慢脉动沿森林横向传递；不做全屏亮灭。
	if _elapsed > _pulse_at+12.0:
		_pulse_at = _elapsed + _rng.randf_range(65,110)
	for i in range(4): # 当前固定实例编号。
		var root: Vector2 = ROOTS[i] # 所属菌体落地点。
		var event := exp(-pow((_elapsed-_pulse_at-root.x*0.002)/2.1,2.0)) # 传播至本菌体的森林脉动包络。
		var breath := 0.5+0.5*sin(_elapsed*0.28+i*1.9) # 缓慢非同步发光相位。
		_mats[i].set_shader_parameter("sway",_wind(root).x*0.00065)
		_mats[i].set_shader_parameter("pulse",0.035+0.045*breath+0.035*event)
		_glows[i].modulate.a = 0.075+0.03*breath+0.045*event
	_fog.set_shader_parameter("clock",_elapsed)
	if _edge != null:
		_edge.set_shader_parameter("clock",_elapsed)
	var mm := _batch.multimesh # 粒子批次共享实例数据。
	for i in range(SPORE_COUNT): # 当前固定实例编号。
		_age[i] += dt
		if _age[i] >= _life[i]:
			_reset_spore(i,false)
		_pos[i] += (_velocity[i]+_wind(_pos[i]))*dt
		_height[i] = maxf(0.0,_height[i]-(1.8+0.8*sin(_elapsed*0.4+_seed[i]))*dt)
		var screen := _pos[i]-Vector2(0,_height[i]) # 由地面坐标减虚拟高度获得的画面位置。
		var u := _age[i]/_life[i] # 当前生命或溅射归一化进度。
		var alpha := sin(PI*u)*0.48 # 孢子淡入淡出的透明度。
		var radius := 3.0+2.0*(0.5+0.5*sin(_seed[i])) # 当前孢子的纹理显示尺度。
		mm.set_instance_transform_2d(i,Transform2D(0.0,Vector2.ONE*radius,0.0,screen))
		mm.set_instance_color(i,Color(0.83,0.86,0.66,alpha))
	for i in range(FLY_COUNT): # 当前固定实例编号。
		var index := SPORE_COUNT+i # 萤火虫在共享批次内的索引。
		var t := _elapsed*0.24+i*2.13 # 萤火虫独立运动相位。
		var center := Vector2(230.0+i*243.0,350.0+sin(i*2.4)*180.0) # 萤火虫活动区域的中心。
		var pos := center+Vector2(sin(t*0.79)*75.0,cos(t*1.13)*43.0) # 萤火虫的当前画面位置。
		var brightness := pow(0.5+0.5*sin(t*5.8+sin(t*1.3)),4.0) # 非同步发光包络。
		mm.set_instance_transform_2d(index,Transform2D(0.0,Vector2.ONE*13.0,0.0,pos))
		mm.set_instance_color(index,Color(0.96,0.92,0.59,brightness*0.48))
	_condensation.advance(_elapsed, dt)
