## 自然idle时钟对照原生IsShow巨人与轻量巨人；只用于姿态输入验收，不是性能基准。
extends Node

## 正式熔炉和隔离存档入口，复用既有安全退出流程。
const Stage = preload("res://tests/adventure/joe_acceptance_stage.gd")
## 唯一的轻量巨人根路径；该脚本不复制原动画。
const VISUAL: String = "res://scenes/character/zombie_boss/joe/joe_gargantuar_visual.tscn"
## 完整原生场景作为只读对照。
const NATIVE: String = "res://scenes/character/zombie/zombie_024_gargantuar.tscn"
## 两者共同引用的原生动画名。
const IDLE: StringName = &"Zombie_gargantuar_idle"
## 两个完整idle周期内的自然观察时刻，不提前跳动画时间。
const MOMENTS: Array[float] = [0.0, 0.25, 0.5, 0.875, 1.25, 1.74, 2.625, 3.5]
## 影响Node2D像素位置和合成的属性；根visible只用于原/新交替展示。
const DRAW_PROPERTIES: Array[String] = ["position", "scale", "rotation", "skew", "modulate", "self_modulate", "z_index", "z_as_relative", "show_behind_parent", "top_level", "texture_filter", "texture_repeat", "light_mask", "visibility_layer", "clip_children", "use_parent_material", "material"]
## 附加核对Sprite2D的原图、裁剪和采样属性。
const SPRITE_PROPERTIES: Array[String] = ["texture", "centered", "offset", "flip_h", "flip_v", "region_enabled", "region_rect", "region_filter_clip_enabled", "hframes", "vframes", "frame", "frame_coords"]
## 本次正式场景实例。
var _battle: MainGameManager
## 原生对照，仍使用IsShow初始化及完整_ready。
var _native: Zombie000Base
## 被对照的新视觉根节点。
var _visual: Node2D
## 两个暂停自动推进、由同一自然时间采样的原生播放器。
var _players: Array[AnimationPlayer] = []
## 轻量场景的全部44个真实NodePath，供原实例逐项匹配。
var _paths: Array[NodePath] = [NodePath(".")]
## 已记录的代表时刻结果，每个时刻最多记录12个不一致项。
var _checks: Array[Dictionary] = []
## 当前自然游戏秒数，绝不用于修改正式技能时钟。
var _clock: float = 0.0
## 下一代表时刻的序号。
var _next: int = 1
## 只有两者准备完整后才推进自然时钟。
var _active: bool = false
## 所有代表时刻是否保持像素输入相等。
var _passed: bool = true

## 入口不随正式切场释放；外部仍须限制日志大小和设置独立user://。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(180.0, true, false, true).timeout.connect(func():
		push_error("Joe giant visual comparison timeout")
		get_tree().quit(1))
	_run.call_deferred()

## 经正式场景初始化原生对照，至少运行两个idle周期并记录全部代表时刻再退出。
func _run() -> void:
	assert(DisplayServer.get_name() != "headless", "Graphical comparison required")
	_battle = await Stage.open(self, false, false)
	var native_scene: PackedScene = load(NATIVE) as PackedScene # 诊断入口允许冷加载完整原场景，不将其混入性能数据。
	var visual_scene: PackedScene = load(VISUAL) as PackedScene # 与正式准备包相同的新场景。
	_native = native_scene.instantiate() as Zombie000Base
	_native.init_zombie({Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsShow, Zombie000Base.E_ZInitAttr.IsMiniZombie: false, Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false})
	_visual = visual_scene.instantiate() as Node2D
	var feet: Vector2 = _battle.board.cell_at(Vector2i(2, 7)).get_spawn_global_position() # 两者占用完全相同的世界脚点。
	for actor: Node2D in [_native, _visual]: # 复现原驱动的入树、禁自动处理及动画初始绑定顺序。
		actor.hide()
		_battle.add_child(actor)
		actor.process_mode = Node.PROCESS_MODE_DISABLED
		actor.global_position = feet
		actor.z_index = 12
		var tree: AnimationTree = actor.get_node_or_null("AnimationTree") as AnimationTree # 仅原生对照含状态机。
		if tree != null: tree.active = false
		var player: AnimationPlayer = actor.get_node("AnimationPlayer") as AnimationPlayer # 保留同一250轨道资源。
		player.play(IDLE)
		player.pause()
		player.seek(0.0, true)
		_players.append(player)
	for node: Node in _visual.find_children("*", "", true, false): # 只在初始化时建立对照路径。
		_paths.append(_visual.get_path_to(node))
	assert(_paths.size() == 44 and _players[0].get_animation(IDLE) == _players[1].get_animation(IDLE))
	_native.show()
	_checks.append(_compare())
	_active = true
	while _clock < 3.6 or _next < MOMENTS.size():
		await get_tree().process_frame
	_active = false
	var report: Dictionary = {"passed": _passed, "mode": "natural_idle_same_world_position_no_generated_animation", "retained_nodes": _paths.size(), "native_nodes": _native.find_children("*", "", true, false).size() + 1, "shared_tracks": _players[0].get_animation(IDLE).get_track_count(), "checks": _checks} # 保留实际检查输入和节点数。
	var output: String = ProjectSettings.globalize_path("user://joe_giant_visual_compare.json") # 默认仅在隔离用户目录输出。
	for argument: String in OS.get_cmdline_user_args(): # 可由root指定单次验收JSON路径。
		if argument.begins_with("--report="): output = argument.substr(9)
	var file: FileAccess = FileAccess.open(output, FileAccess.WRITE) # 不写正式存档或资源。
	assert(file != null)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("JOE_GIANT_VISUAL_COMPARE ", JSON.stringify(report))
	_native.queue_free()
	_visual.queue_free()
	_players.clear()
	await Stage.close(self, _battle)
	get_tree().quit(0 if _passed else 1)

## [param delta] 自然推进原idle；每半秒交替显示原/新，世界脚点和动画时刻完全相同。
func _process(delta: float) -> void:
	if not _active: return
	_clock += delta
	var phase: float = fposmod(_clock, _players[0].get_animation(IDLE).length) # 两者共用的原动画秒数。
	for player: AnimationPlayer in _players: player.seek(phase, true) # 与正式巨人相同的手动采样方式。
	_native.visible = int(_clock * 2.0) % 2 == 0
	_visual.visible = not _native.visible
	if _next < MOMENTS.size() and _clock >= MOMENTS[_next]:
		_checks.append(_compare())
		_next += 1

## 逐项核对当前姿态、纹理及合成属性；只忽略用于交替展示的根visible。
func _compare() -> Dictionary:
	var errors: Array[String] = [] # 有界差异列表，避免一次错误刷满日志。
	for path: NodePath in _paths: # 同一完整相对路径，不按遍历序号猜测角色部件。
		var expected: Node = _native.get_node_or_null(path) # 正式IsShow实例的真实属性。
		var actual: Node = _visual.get_node(path) # 新场景在同一时刻的对应节点。
		if expected == null:
			if errors.size() < 12: errors.append(String(path) + ":missing_native")
			continue
		if not actual is Node2D: continue
		var properties: Array[String] = DRAW_PROPERTIES.duplicate() # 代表帧专用，绝不进入正式每帧逻辑。
		if path != NodePath("."): properties.append("visible")
		if actual is Sprite2D: properties.append_array(SPRITE_PROPERTIES)
		for property: String in properties: # 相同原动画与原贴图应给出逐值相等的输入。
			if expected.get(property) != actual.get(property) and errors.size() < 12:
				errors.append(String(path) + ":" + property)
		if (expected as Node2D).global_transform != (actual as Node2D).global_transform and errors.size() < 12:
			errors.append(String(path) + ":global_transform")
	for node: Node in _native.find_children("*", "Sprite2D", true, false): # 防止删除了原本确实可见的额外裁片。
		var sprite: Sprite2D = node as Sprite2D # 原生对照中的真实Sprite2D。
		if _visual.get_node_or_null(_native.get_path_to(node)) == null and sprite.texture != null and _locally_visible(sprite):
			if errors.size() < 12: errors.append(String(_native.get_path_to(node)) + ":extra_visible_native")
	_passed = _passed and errors.is_empty()
	return {"time": _clock, "idle_phase": _players[0].current_animation_position, "equal": errors.is_empty(), "mismatches": errors}

## [param item] 在原生根之下的祖先链均可见才计入；忽略根节点的交替展示开关。
func _locally_visible(item: CanvasItem) -> bool:
	var cursor: Node = item # 只沿当前裁片到原生根的有限祖先链。
	while cursor != null and cursor != _native:
		if cursor is CanvasItem and not (cursor as CanvasItem).visible: return false
		cursor = cursor.get_parent()
	return true
