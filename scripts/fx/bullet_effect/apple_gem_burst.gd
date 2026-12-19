## 一个战斗时钟驱动断面、环境投光和实际溅射点的二次碎裂。
extends Node2D

## 最后一粒碎晶消隐后通知脱离弹体的命中特效回收。
signal finished
## 沿用飞行时的矿物色板。
const Art = preload("res://scripts/fx/bullet_effect/apple_gem_art.gd")
## 直击和溅射的静态断面网格。
const Fracture = preload("res://scripts/fx/bullet_effect/apple_gem_fracture.gd")
## 角色平面与地面的真实点光。
const GemLight = preload("res://scripts/fx/bullet_effect/apple_gem_light.gd")
## 折光、翻滚和弹道共同在局部空间计算。
const CRYSTAL := preload("res://shaders/adventure/apple_gem_shards.gdshader")
## 碎晶最迟在碰撞后 0.72 战斗秒消失。
const LIFE := 0.72
## 溅射最长寿命为 0.70 / 1.62 秒，主光退场时已经完全透明。
var _echoes: MultiMeshInstance2D
## 当次命中的所有晶体共用一个材质，溅射沿用同一帧的矿物和运动进度。
var _crystal: ShaderMaterial
## 命中光源随本次碎裂退场，不修改任何受光角色的状态颜色。
var _light: GemLight
## 附在最大晶体上的次光源，翻面与落地时仍能照到近旁的接收面。
var _core_light: GemLight
## 果心碎片的横向位移和向上初速。取自撞击相位，不使用战斗随机数。
var _throw: Vector2
## 命中位置相对脚下地面的高度，单位为世界像素。
var _height: float
## 仅随战斗推进的已过秒数。
var _age := 0.0

## [param kind] 为本弹的矿物，[param radius] 是棋盘上的溅射半径，[param contacts] 为相对爆心的真实接触点。
## [param phase] 使相邻爆散错开，[param spin] 继承果体命中时的转角，单位均为弧度。[param height] 是碰撞时离地的像素数。
func _init(kind: StringName, radius: Vector2, contacts: PackedVector2Array, phase: float, spin: float, height: float) -> void:
	var stone: Array = Art.STONES[kind] # 与飞行刻面保持一致。
	_crystal = Art.mineral_material(CRYSTAL, stone)
	_crystal.set_shader_parameter(&"phase", phase)
	_crystal.set_shader_parameter(&"spin", spin)
	_height = maxf(height, 0.0)
	_crystal.set_shader_parameter(&"ground", _height)
	_light = GemLight.new(stone[4], radius)
	add_child(_light)
	var tint: Color = stone[4] # 第二次折射偏向矿物亮面，欧泊和钻石允许分色。
	var highlight: Color = stone[3] # 金属、玛瑙和有色宝石沿用飞行色板。
	if kind == &"opal" or kind == &"diamond":
		highlight = Color("56ffe2") if kind == &"opal" else Color("9a9fff")
	_core_light = GemLight.new(tint.lerp(highlight, 0.76 if kind == &"opal" else 0.38), radius * 0.74)
	add_child(_core_light)
	_crystal.set_shader_parameter(&"lens", GemLight.lens())
	_throw = Vector2((-1.0 if cos(phase) < 0.0 else 1.0) * (33.0 + 13.0 * absf(cos(phase))), 116.0 + 32.0 * sin(phase))
	if not contacts.is_empty():
		_add_splashes(contacts, spin)
	var shell := MeshInstance2D.new() # 主断面仍最后绘制，保持近处大晶块的遮挡。
	shell.mesh = Fracture.mesh(false)
	shell.material = _crystal
	add_child(shell)

## 地面和投光节点都入树后再读世界位置。
func _ready() -> void:
	_light.begin_impact(_height)
	_update_core()
	_sync_transmission()

## 相邻两列分别传入光源几何与通量。大晶块、溅射只读本次命中已有的两盏灯，共用一次材质提交。
func _sync_transmission() -> void:
	var source := _light.emitter() if _light != null else Vector4(0.0, 0.0, 0.0, 1.0) # 熄灭后保留有效分母。
	var power := _light.flux() if _light != null else Vector4.ZERO # 主光已经离场时只有果心能透光。
	_crystal.set_shader_parameter(&"sources", Projection(source, power, _core_light.emitter(), _core_light.flux()))

## 让台面、接光角和离地高度共享一条抛物线。落地后只弹起一次，避免整簇碎片同步闪白。
func _update_core() -> void:
	var x := _throw.x * (1.0 - exp(-6.8 * _age)) # 刚脱离果体时横向速度最高。
	var y := _age * (550.0 * _age - _throw.y) # 屏幕坐标向下为正。
	var bounce := clampf((y - _height) / 58.0, 0.0, 1.0) # 越过地面后改为短促弹跳。
	y = minf(y, _height) - 6.0 * sin(PI * bounce)
	var angle := _age * 9.6 + 0.82 * bounce # 大块果心缓慢翻面，与着色器台面法线共用转角。
	_crystal.set_shader_parameter(&"core", Vector3(x, y, angle))
	_core_light.position = Vector2(x, y)
	var face := pow(absf(cos(angle)), 5.0) # 翻到窄侧时折向周围的光通量降低。
	var energy := smoothstep(0.035, 0.126, _age) * (1.0 - smoothstep(0.27, 0.56, _age)) # 主光消退后保留一瞬落地反光。
	_core_light.flight(_height - y, energy * (0.34 + 0.85 * face))

## 把 [param contacts] 的全部溅射断面按原顺序一次提交。[param spin] 是大果体自转弧度，各接触点仍有独立方位。
func _add_splashes(contacts: PackedVector2Array, spin: float) -> void:
	var batch := MultiMesh.new() # 单次命中的小断面共享时钟、法线网格和透射材质。
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.mesh = Fracture.mesh(true)
	batch.instance_count = contacts.size()
	for i: int in contacts.size(): # 逐个保留真实接触点，不按距离合并受击目标。
		var offset := contacts[i] # 受击点在爆心坐标系内的位置。
		batch.set_instance_transform_2d(i, Transform2D(offset.angle() - spin, Vector2.ONE * 0.60, 0.0, offset))
	_echoes = MultiMeshInstance2D.new()
	_echoes.multimesh = batch
	_echoes.material = _crystal
	add_child(_echoes)

## [param delta] 是战斗经过的秒数，暂停时灯光和碎晶保持在同一帧。
func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LIFE:
		set_physics_process(false)
		finished.emit()
		return
	_crystal.set_shader_parameter(&"age", _age)
	_update_core()
	if _light != null:
		if _age >= GemLight.DURATION:
			_light.queue_free()
			_light = null
			if _echoes != null:
				_echoes.queue_free()
				_echoes = null
		else:
			_light.impact(_age)
	_sync_transmission()
