## 真实熔炉隔离预览入口；不调用生产死亡、血量、奖杯或通关钩子。
extends RefCounted

const Score = preload("../score.gd")
const Stage = preload("res://tests/adventure/joe_acceptance_stage.gd")
const State = preload("state.gd")
const Camera = preload("camera.gd")
const Lighting = preload("lighting.gd")
var game: MainGameManager # 正式Stage.open返回的原生四路棋盘。
var joe: ZB000Base # 仅本次预览创建的正式Joe演员。
var john: ZB000Base # 继续段保留的正式John；终场为null。
var furnace: Node # 本场唯一环境导演。
var native_body: Node2D # 隐藏但未销毁的原生身体，供借用环境尺度。
var origin: Vector2 # native_body的世界脚点，独立rig应放到此处。
var fx_owner: Node2D # game直属身份；其子节点共享世界画布。
var disk: Texture2D # 已存在的炉盘纹理。
var _host: Node # 发起预览的导演节点。
var _host_mode: int # 进入前的导演处理模式。
var _old_scene: Node # 进入前的preview场景，close后可归还。
var _state: State = State.new() # 暂停与可见性租约。
var _camera: Camera = Camera.new() # 仅终场允许近景。
var _lighting: Lighting = Lighting.new() # 原生表面与彩色光源登记。
var _continuing: bool = true # 绑定时确定的一档时间线。
var _active: bool = false # 幂等清理和中途退出保护。

## await bind(owner, continuing)；返回前场景、演员和FX身份均已就绪。
func bind(owner: Node, continuing: bool) -> Dictionary:
	if is_instance_valid(game):
		push_error("Close the existing Joe preview before binding another stage"); return {}
	if not is_instance_valid(owner) or not owner.is_inside_tree(): return {}
	if not OS.get_user_data_dir().contains("furnace-review"):
		push_error("Joe preview requires an isolated furnace-review user directory"); return {}
	_host = owner; _host_mode = owner.process_mode; _continuing = continuing
	owner.process_mode = Node.PROCESS_MODE_ALWAYS
	_old_scene = owner.get_tree().current_scene
	if _old_scene == owner or (is_instance_valid(_old_scene) and _old_scene.is_ancestor_of(owner)):
		owner.get_tree().current_scene = null # 正式切场不能释放仍负责录制的preview导演。
	game = await Stage.open(owner, false, true, false)
	if not is_instance_valid(game):
		owner.process_mode = _host_mode
		if is_instance_valid(_old_scene) and owner.get_tree().current_scene == null:
			owner.get_tree().current_scene = _old_scene
		return {}
	furnace = game.get_node("FurnaceDirector")
	_state.bind(game)
	_state.arrange_review_actors()
	var manager: ZombieManager = game.zombie_manager # 使用生产登记入口，不造IsShow替身。
	if continuing:
		john = manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
		assert(is_instance_valid(john))
		john.place_boss_at_spawn(manager, john.get_default_boss_spawn_position(manager, 1))
		_state.suspend_boss(john)
	joe = manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	assert(is_instance_valid(joe))
	joe.place_boss_at_spawn(manager, joe.get_default_boss_spawn_position(manager, 2))
	_state.suspend_boss(joe)
	_state.pause(manager.get_node_or_null("FurnaceBossReinforcements"))
	await owner.get_tree().create_timer(.8).timeout # 沿用旧正式舞台的出生稳定窗口。
	var presentation: Node2D = joe.get("presentation") as Node2D # 保留原材质来源，不重挂生产身体。
	native_body = presentation.get("_body") as Node2D
	assert(is_instance_valid(native_body))
	origin = native_body.global_position
	_state.freeze_actors(); _state.pause(joe)
	if is_instance_valid(john): _state.pause(john)
	# 待机前导必须使用实际原生Joe，死亡触发时才交接。
	fx_owner = Node2D.new()
	fx_owner.name = "JoeDeathReconstructionFX"
	fx_owner.z_as_relative = false
	fx_owner.z_index = _canvas_depth(native_body) # 继承正式乔的行深度，不能丢掉BossRoot的3600层。
	assert(fx_owner.z_index <= 4000)
	print("JOE_NATIVE_DEPTH native_body=", fx_owner.z_index, " owner_absolute=true")
	game.add_child(fx_owner)
	fx_owner.global_transform = Transform2D.IDENTITY
	assert(fx_owner.get_parent() == game)
	_lighting.bind(game, native_body, fx_owner, continuing)
	disk = _lighting.disk
	_camera.bind(game, origin, continuing)
	_active = true
	owner.tree_exiting.connect(restore, CONNECT_ONE_SHOT)
	return {"game": game, "joe": joe, "john": john, "furnace": furnace,
		"origin": origin, "native_body": native_body, "fx_owner": fx_owner, "disk": disk}

func begin_death()->void:
	_state.hide(joe.get("presentation"))
	if not _continuing:_state.hide_final_hud()

## 累计原演员的实际画布层级；遇绝对层或独立CanvasLayer时停止继承。
func _canvas_depth(item: CanvasItem) -> int:
	var depth: int = 0 # CanvasItem的有效Z，包含角色所在行及BossRoot层。
	var cursor: Node = item # 沿现有父链读取，不修改生产演员。
	while is_instance_valid(cursor):
		if cursor is CanvasLayer: break
		if cursor is CanvasItem:
			depth += cursor.z_index
			if not cursor.z_as_relative: break
		cursor = cursor.get_parent()
	return depth

## 身体shader应已包含phase_two/joe_light.gdshaderinc；保持姿态材质和原画不变。
func configure_body(materials: Array[ShaderMaterial]) -> bool:
	if not _active: return false
	return _lighting.configure_body(materials)

## sources为世界Vector4(x,y,radius,gain)，颜色与场压经原生有界租约池共享。
func publish_lights(sources: Array[Vector4], strain: float = 0.0, color: Color = Color(.25, .70, 1.0)) -> void:
	if not _active or not is_instance_valid(furnace) or not is_instance_valid(fx_owner): return
	_lighting.strain = clampf(strain, 0.0, 1.0) if is_finite(strain) else 0.0
	furnace.call("set_skill_lights", fx_owner.get_instance_id(), sources, _lighting.strain, color)

## 每帧在rig/FX与publish_lights之后调用；返回当前表面uniform供其它自有材质只读取用。
func sample(t: float, main_at: float, continuing: bool) -> Dictionary:
	if not _active or not is_instance_valid(game): return {}
	assert(continuing == _continuing)
	var time: float = maxf(0.0, t) # 预留负数领片不倒放环境。
	var surface: Dictionary = _lighting.sample(time, main_at, continuing)
	_camera.sample(time, main_at, continuing)
	if time >= Score.duration(not continuing):
		furnace.call("clear_skill_lights", fx_owner.get_instance_id())
	return surface

## 显式在停止呈现后调用；恢复Joe原presentation，不能在最后可见帧前调用。
func restore() -> void:
	if not _active: return
	_active = false
	if is_instance_valid(_host) and _host.tree_exiting.is_connected(restore):
		_host.tree_exiting.disconnect(restore)
	if is_instance_valid(furnace) and is_instance_valid(fx_owner):
		furnace.call("clear_skill_lights", fx_owner.get_instance_id())
	_lighting.restore(); _camera.restore(); _state.restore()
	if is_instance_valid(fx_owner): fx_owner.queue_free()
	fx_owner = null; disk = null
	if is_instance_valid(_host): _host.process_mode = _host_mode

## 可选完整退出：恢复后走既有Stage.close；本类不停止进程、不操作音量。
func close() -> void:
	restore()
	if is_instance_valid(game) and is_instance_valid(_host):
		await Stage.close(_host, game)
	game = null; joe = null; john = null; native_body = null; furnace = null
	if is_instance_valid(_host) and is_instance_valid(_old_scene):
		if _host.get_tree().current_scene == null: _host.get_tree().current_scene = _old_scene
	_old_scene = null; _host = null

