## 四个纯展示巨人只保留原身体与250轨道idle；准备在动作开始前分帧完成。
extends Node2D

## 由原生节点逐属性提取的轻量场景，资源批次只需准备这个根路径。
const SCENE: String = "res://scenes/character/zombie_boss/joe/joe_gargantuar_visual.tscn"
## 直接引用正式idle资源，不复制、降采样或改写动画轨道。
const IDLE: StringName = &"Zombie_gargantuar_idle"
## 该着色器只做原画受光，不含乔身体的姿态形变或专属UV。
const LIGHT: Shader = preload("res://shaders/character/joe/limb.gdshader")
## 与召唤特效、事件和原音轨相同的四个落地时刻，单位秒。
const IMPACTS: Array[float] = [2.02, 2.18, 2.36, 2.54]
## 共享世界上下文，不另算落点。
var _context: Dictionary = {}
## 当前四个展示实例、原生播放器与裁片的局部资料。
var _actors: Array[Dictionary] = []
## 演出独占的共享受光材质，原生图像不复制。
var _light: ShaderMaterial
## 本次动作持有的场景引用，结束时随演员一并释放。
var _scene: PackedScene
## 当前尚未发布的单名演员；取消时也须清除，可能还未加入树。
var _building: Node2D
## 当前演员的原生播放器，阶段完成后移入演员记录。
var _building_player: AnimationPlayer
## 准备阶段：0实例化、1入树、2绑定原动画、3绑定材质并发布。
var _build_phase: int = 0
## 本次实际所需人数，沿用原来的最多四个真实落点。
var _expected: int = 0
## 同一个游戏帧不重复推进，确保每帧至多准备一名演员。
var _prepared_frame: int = -1
## 失败后停止准备；只有新的configure可以重新提交。
var _failed: bool = false

## [param ctx] 给出真实落点；[param prepared_scene] 必须来自现有ResourceBatch，不同步读取。
## true只表示接纳配置；调用方应轮询 [method prepare_next]，全部就绪才启动动作时钟。
func configure(ctx: Dictionary, prepared_scene: PackedScene = null) -> bool:
	stop()
	var points: PackedVector2Array = ctx.get("summon_points", PackedVector2Array()) # 与四根光柱完全同源。
	if prepared_scene == null or points.is_empty():
		return false
	_context = ctx
	_scene = prepared_scene
	_expected = mini(4, points.size())
	_light = ShaderMaterial.new()
	_light.shader = LIGHT
	_light.set_shader_parameter("energy", 0.0)
	return true

## [param budget_usec] 为阶段间让帧预算；单次instantiate/seek不可抢占，不承诺硬耗时上限。
## 返回ResourceLoader的IN_PROGRESS、LOADED或FAILED；容器入树后才在主线程推进。
func prepare_next(budget_usec: int = 4000) -> int:
	if _failed or _scene == null:
		return ResourceLoader.THREAD_LOAD_FAILED
	if is_prepared():
		return ResourceLoader.THREAD_LOAD_LOADED
	if not is_inside_tree():
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	var frame: int = Engine.get_process_frames() # 防止同一帧被两个调用入口重复推进。
	if frame == _prepared_frame:
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	_prepared_frame = frame
	var deadline: int = Time.get_ticks_usec() + maxi(1, budget_usec) # 当前帧只使用本次有限准备预算。
	while true:
		if _build_phase == 0:
			var candidate: Node = _scene.instantiate() # 仅构造44个视觉节点，没有战斗组件和角色脚本。
			if not candidate is Node2D:
				if candidate != null: candidate.free()
				return _fail_preparation()
			_building = candidate as Node2D
			_building.hide()
			_building.process_mode = Node.PROCESS_MODE_DISABLED
			_building.z_as_relative = true
			_building.z_index = _actors.size() - 4
			_build_phase = 1
		elif _build_phase == 1:
			add_child(_building)
			_build_phase = 2
		elif _build_phase == 2:
			_building_player = _building.get_node_or_null("AnimationPlayer") as AnimationPlayer
			if _building_player == null or not _building_player.has_animation(IDLE) or not _building.has_node("Body"):
				return _fail_preparation()
			_building_player.play(IDLE)
			_building_player.pause()
			_building_player.seek(0.0, true)
			_build_phase = 3
		else:
			for child: Node in _building.get_node("Body").find_children("*", "Sprite2D", true, false): # 每名只扫描并绑定一次。
				var sprite: Sprite2D = child as Sprite2D # 原图裁片共用本招唯一的受光材质。
				if sprite.texture != null and sprite.material == null:
					sprite.material = _light
			var offset: float = float(_actors.size()) * 0.13 # 先按原零帧绑定材质，再恢复本演员原有错拍。
			if offset != 0.0: _building_player.seek(offset, true)
			_actors.append({"actor": _building, "player": _building_player, "scale": _building.scale, "duration": _building_player.get_animation(IDLE).length, "sampled_at": offset})
			_building = null
			_building_player = null
			_build_phase = 0
			if is_prepared(): sample(0.0)
			return ResourceLoader.THREAD_LOAD_LOADED if is_prepared() else ResourceLoader.THREAD_LOAD_IN_PROGRESS
		if Time.get_ticks_usec() >= deadline:
			return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	return ResourceLoader.THREAD_LOAD_IN_PROGRESS

## 仅当本招全部演员已发布才就绪，准备中和释放后均为false。
func is_prepared() -> bool:
	return not _failed and _expected > 0 and _actors.size() == _expected

## 失败先回收部分演员，再保留失败终态；重复stop不会留下半成品。
func _fail_preparation() -> int:
	stop()
	_failed = true
	return ResourceLoader.THREAD_LOAD_FAILED

## [param t] 是唯一动作时钟；自由落体恰在约定时刻触地，脚点固定后承重压缩再回正。
func sample(t: float) -> void:
	if not is_prepared():
		return
	var points: PackedVector2Array = _context.get("summon_points", PackedVector2Array()) # 本帧共享脚点。
	var bounds: Rect2 = _context.get("bounds", Rect2()) # 从实际画面上方进入。
	for index: int in range(_actors.size()): # 各演员以不同impact时间产生自然错拍。
		var record: Dictionary = _actors[index] # 原生实例及动画采样资料。
		var actor: Node2D = record.actor # 仅含视觉节点，不进入战斗登记。
		var age: float = t - IMPACTS[index] # 负数为坠落，零为真实脚点接触。
		actor.visible = age >= -0.72
		var player: AnimationPlayer = record.player # 显式采样，禁用状态机仍保留原生呼吸。
		var animation_time: float = fposmod(maxf(0.0, age) + float(index) * 0.13, maxf(0.01, float(record.duration))) # 完全保留原来的idle采样时刻。
		if animation_time != float(record.sampled_at): # 坠落前反复采样同一时间没有像素变化，精确相等时才跳过。
			player.seek(animation_time, true)
			record.sampled_at = animation_time
		var progress: float = clampf(1.0 + age / 0.72, 0.0, 1.0) # 自由落体的归一时间。
		var height: float = maxf(360.0, points[index].y - bounds.position.y + 250.0) # 从视域之外完整落下。
		var compression: float = 0.0 if age < 0.0 else 1.7 * (1.0 - exp(-age * 35.0)) * exp(-age * 5.2) # 接触后的短时膝部承重。
		actor.global_position = points[index] - Vector2(0.0, height * (1.0 - progress * progress))
		actor.scale = Vector2(record.scale) * Vector2(1.0 + compression * 0.055, 1.0 - compression * 0.17)
		actor.rotation = -0.025 * compression
		actor.modulate.a = 1.0 - smoothstep(5.12, 5.6, t)
	if _light != null:
		_light.set_shader_parameter("clock", t)

## [param sources] 最多四个银蓝世界光源；[param disk] 借用既有熔炉纹理，无新增渲染目标。
func set_lighting(sources: Array[Vector4], disk: Texture2D) -> void:
	if _light == null:
		return
	var filled: Array[Vector4] = sources.slice(0, 4) # 着色器固定四槽。
	var count: int = filled.size() # 仅激活实际光源。
	while filled.size() < 4:
		filled.append(Vector4.ZERO)
	_light.set_shader_parameter("light_sources", filled)
	_light.set_shader_parameter("light_count", count)
	_light.set_shader_parameter("furnace_disk", disk)
	_light.set_shader_parameter("has_furnace", disk != null)

## 结束、打断或离场时清除全部展示巨人，不向僵尸管理器发送死亡或刷新信号。
func stop() -> void:
	if is_instance_valid(_building):
		if _building.get_parent() == null: _building.free()
		else: _building.queue_free()
	_building = null
	_building_player = null
	for record: Dictionary in _actors: # 只清理本招拥有的演员。
		var actor: Node = record.actor # 原生展示实例可能已随父场景退出。
		if is_instance_valid(actor):
			actor.queue_free()
	_actors.clear()
	if _light != null:
		_light.set_shader_parameter("furnace_disk", null)
	_light = null
	_scene = null
	_context = {}
	_expected = 0
	_build_phase = 0
	_prepared_frame = -1
	_failed = false

## 单独删除表现根也必须归还演员与共享纹理引用。
func _exit_tree() -> void:
	stop()
