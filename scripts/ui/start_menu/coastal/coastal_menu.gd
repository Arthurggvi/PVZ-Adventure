extends Control
## 正式海滨主菜单：真实档案/功能入口＋本机日周期，制作工具不参与玩家运行。
## 唯一运行数据包；只读res资源，不引用ArtControl绝对路径。
const PACK := "res://assets/adventure/main_menu/coastal"
## 场景合成、日周期、原有交互与真实HUD组件。
const Host=preload("res://scripts/ui/start_menu/coastal/scene_host.gd")
## 和家园共用正式海滨日周期的配置入口。
const MenuClock := preload("res://scripts/ui/start_menu/coastal/menu_clock.gd")
const Entries=preload("res://scripts/ui/start_menu/building_entry_layer.gd")
const Profile=preload("res://scripts/adventure/ui/adventure_profile_hud.gd")
const Dialogs=preload("res://scripts/ui/start_menu/coastal/menu_dialogs.gd")
## 仅在上次资源未完成时创建诊断复制入口，平时无额外 UI。
const LoadReportLink=preload("res://scripts/ui/start_menu/coastal/menu_loading_report_link.gd")
## 与加载器共享断点状态，不涉及用户档案。
const LoadCheckpoint=preload("res://scripts/ui/transitions/resource_load_checkpoint.gd")
const FONT=preload("res://assets/fonts/方正少儿_GBK.ttf")
## 与实际贴图读取器共用同一份运行资源映射。
const AssetStore = preload("res://scripts/ui/start_menu/coastal/asset_store.gd")
## 预热与实际光照使用相同的工作底图判定。
const Lighting := preload("res://scripts/ui/start_menu/coastal/scene_lighting.gd")
## 告示栏的原位铆钉与大厅册页共用同一画片坐标。
const NoticePin := preload("res://scripts/daily_trial/ui/daily_trial_notice_pin.gd")
## 码头外侧、船桩前的实景海面，使用海滨母图坐标。
const NAVIGATION_WATER := Vector2(1546.0, 540.0)
## 近海镜头俯望的最大倍率增量，出港后沿原画边缘延续到外海。
const NAVIGATION_PUSH := 0.82
## 只作为交付核对钩子，实际功能通过同一门面。
signal feature_requested(entry_id: String, accepted: bool)
## 可复用合成/时钟实例；随菜单退出一起释放。
var host: Node
## 跟随菜单退出的动作、显示时钟及窗口状态。
var _playback := preload("res://scripts/ui/start_menu/coastal/menu_playback.gd").new()
## 制作和验收可注入本地时钟，正式运行默认用系统时间。
var clock := _playback.clock
## 同一原画坐标画布，命中和标签随其统一缩放。
var canvas: Control
var entry_layer: Control
var profile_hud: Control
var dialogs: CanvasLayer
## 可查询或指定明确的制作动作时间。
var elapsed: float:
	get: return _playback.elapsed
	set(value): _playback.elapsed = value
## 制作回放可冻结动作，由工具手动指定相位。
var motion_paused: bool:
	get: return _playback.motion_paused
	set(value): _playback.motion_paused = value
## 原生关闭策略恢复值与场景准备状态。
var _old_auto_quit := true
## 保存成功后退出不可撤销；重复确认及关闭通知不能抢先结束音频回收。
var _exit_committed: bool = false
var initialized := false
## 仅覆盖启动时的不可见状态，后续隐藏可直接停渲染。
var _has_first_frame := false
## 航海图不透明地盖住背景时保留最近一次合成，不继续调度离屏绘制。
var _navigation_covers_background := false
## 相机围绕实际压点的短行程，以自然构图为 0。
var _notice_pressure := 0.0
## 航海图临时机位，归零为固定的主城构图。
var _navigation_view := 0.0
## 固定在原画纸角上的铆钉。
var _notice_pin: Node2D
## 档案卡固定在屏幕，仍按海滨母图尺寸适配。
var _profile_mount: Control
## 已由受光、风和港口合成的实际城镇显示，供近景复制其底图。
var _land_view: TextureRect
## 可横向拓展的海岸线，画带按正式主城场景的生命周期进出。
const Shores := preload("res://scripts/ui/start_menu/coastal/mobile_shores.gd")
## 固定桌面画幅不持有扩绘资源。
var _shores: Shores

## 冷启动与回城都在离开来源场景前准备城镇贴图；目录无效时拒绝交接。
static func get_initial_resource_paths() -> Variant:
	var catalog: Dictionary = AssetStore.read_catalog(PACK) # 只解析清单，不加载贴图。
	if catalog.is_empty():
		push_error("城镇贴图目录缺失或无效：" + PACK)
		return null
	var paths := PackedStringArray() # 由 SceneTransition 的有限并发批次持有贴图。
	var warm_working := _profiles_need_working_base() # 只为可能在首次合成使用的旧底图持有强引用。
	for key: String in catalog: # 清单中的每条映射都必须指向包内纹理。
		var relative: Variant = catalog[key] # 先验证所有映射，再决定本批次是否需要实际纹理。
		if not relative is String or not relative.begins_with("textures/") or ".." in relative:
			push_error("城镇贴图目录包含无效路径：" + str(relative))
			return null
		if key != Lighting.WORKING_BASE or warm_working:
			paths.append(PACK.path_join(relative))
	if Global.mobile.enabled:
		paths.append(Shores.ATLAS)
		paths.append(Shores.VERTICAL)
	paths.append(NoticePin.BOARD_PRINT)
	return paths

## 入树会先应用旧预览时态，再提交本地日周期。任一配置需要旧地表或溢光即交给现有批次预热。
static func _profiles_need_working_base() -> bool:
	var preview_profile: Variant = JSON.parse_string(FileAccess.get_file_as_string(PACK.path_join("config/time_profile.json"))) # 首次合成用的旧预览参数。
	for data: Variant in [preview_profile, MenuClock.read_coastal_config()]: # 启动会读到的两份美术时态。
		if not data is Dictionary or not data.get("keyframes") is Array or data.keyframes.is_empty():
			return true
		for frame: Variant in data.keyframes: # 参数线性插值，仅当端点均为中性时才可省去原工作底图。
			if not frame is Dictionary or not frame.get("uniforms") is Dictionary or Lighting.needs_working_base(frame.uniforms):
				return true
	return false

## 在控件进入尺寸协商之前让窗口使用横向扩展，切回战场时由移动服务恢复。
func _enter_tree() -> void:
	Global.mobile.use_wide(self)

## 海滨、扩景、建筑和导航都在同一原画坐标系下构造。
func _ready() -> void:
	AdventureSession.adventure_active=false
	Global.time_scale=1.0
	Engine.time_scale=1.0
	hide() # 首次只显示当前时段，避免先闪白天再变夜晚。
	_old_auto_quit=get_tree().auto_accept_quit
	get_tree().auto_accept_quit=false
	var transition := preload("res://scenes/ui/transitions/SceneTransition.tscn").instantiate() # 沿用统一首帧屏障。
	var handoff: Dictionary = get_meta(transition.PRESENTATION_META, {}) # 目标入树时接住上一场景画面。
	var staggered := is_instance_valid(handoff.get("route_bridge")) # 来源画面保留时可分帧构造目标。
	if staggered:
		_mount_transition(transition)
		await get_tree().process_frame
	clock.configure(MenuClock.read_coastal_config())
	host=Host.new()
	add_child(host)
	host.first_composited.connect(_show_composited, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	canvas=Control.new()
	canvas.name="SceneCanvas"
	canvas.size=Vector2(1672,941)
	canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	var art := TextureRect.new() # 唯一动态场景显示，不保存另一份日/夜图片。
	art.size=canvas.size
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(art)
	_land_view = art
	await host.configure(PACK, false, art, staggered)
	if Global.mobile.enabled:
		_shores = Shores.new()
		_shores.build(canvas.size, clock.values)
		canvas.add_child(_shores)
	if staggered:
		await get_tree().process_frame
	_notice_pin=NoticePin.new()
	_notice_pin.position=NoticePin.ANCHOR
	_notice_pin.board_print = load(NoticePin.BOARD_PRINT) as Texture2D
	_notice_pin.board_tint = NoticePin.broadside_tint(clock.current_hour)
	canvas.add_child(_notice_pin)
	_playback.apply_time(host)
	dialogs=Dialogs.new()
	add_child(dialogs)
	dialogs.exit_confirmed.connect(_confirm_exit)
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(PACK+"/config/entries.json")) # 已通过的建筑命中与表现。
	entry_layer=Entries.new()
	canvas.add_child(entry_layer)
	entry_layer.configure(data,AdventureToolbar.feature_status,AdventureToolbar.request_feature,_entries_blocked,FONT)
	entry_layer.highlight_changed.connect(host.set_entry_hover)
	entry_layer.guide_changed.connect(host.set_entry_guide)
	_playback.drawable_changed.connect(entry_layer.set_process)
	entry_layer.action_requested.connect(func(id: String, accepted: bool):feature_requested.emit(id,accepted))
	if staggered:
		await get_tree().process_frame
	var layout: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(PACK+"/config/ui_layout.json")) # 已确认布局，不把UI烘焙进背景。
	profile_hud=Profile.new()
	profile_hud.theme=preload("res://scripts/adventure/island_ui.gd").make_theme()
	profile_hud.configure_coastal_presentation()
	profile_hud.configure_canvas_layout(float(layout.profile_scale),Vector2(layout.profile_action[0],layout.profile_action[1]))
	_profile_mount = Control.new()
	_profile_mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_profile_mount)
	_profile_mount.add_child(profile_hud)
	profile_hud.position = Vector2(layout.profile_position[0], layout.profile_position[1])
	profile_hud.add_action("存档",_open_profiles)
	profile_hud.mouse_filter=Control.MOUSE_FILTER_STOP
	if LoadCheckpoint.has_interruption(): # 上次加载异常才显示与主菜单同色的轻量复制按钮。
		canvas.add_child(LoadReportLink.new())
	if not staggered:
		_mount_transition(transition)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	SoundManager.play_town_bgm()
	SoundManager.setup_ui_start_menu_sound(self)
	initialized=true
	add_child(preload("res://scripts/ui/start_menu/coastal/lilizi_secret_input.gd").new(self)) # 隐藏秘钥入口随正式主菜单退出。
	_playback.start(host, get_window(), true)
	if DisplayServer.get_name() == "headless":
		_show_composited()

## [param transition] 启动和切回主城共用同一遮幕与输入锁。
func _mount_transition(transition: CanvasLayer) -> void:
	transition.name = "SceneTransition"
	if OS.has_feature("android"):
		transition.revealed.connect(_log_android_menu_ready, CONNECT_ONE_SHOT)
	add_child(transition)

## 真实离屏结果先完成，下一渲染帧才显示城镇并允许过渡计帧。
func _show_composited() -> void:
	if is_inside_tree():
		_has_first_frame = true
		show()

## 供 SceneTransition 查询首次合成。航海图盖住当前菜单时，已提交的城镇画面仍就绪。
func is_visual_ready() -> bool:
	return initialized and _has_first_frame and visible and (_playback.drawable or _navigation_covers_background)

## [param covered] 为航海图是否已完全展开并盖住城镇。恢复时从当前窗口状态重新调度。
func set_navigation_background_covered(covered: bool) -> void:
	if _navigation_covers_background == covered:
		return
	_navigation_covers_background = covered
	if initialized:
		_playback.sync_window(host, get_window(), _can_draw(), Time.get_ticks_usec())

## 仅在 Android 的真实菜单首帧和揭幕均完成后留一条诊断，区分引擎启动与资源准备。
## 查询卡牌门面状态不触发模板加载，便于核对正式包仍保留惰性启动。
func _log_android_menu_ready() -> void:
	print("PVZ startup: menu_interactive elapsed_ms=", Time.get_ticks_msec(),
		" card_catalog_materialized=", AllCards.is_catalog_materialized())

## 视口变化时重新计算城镇基础取景及告示栏的局部推进。
func _fit() -> void:
	if canvas==null or size.x < 1.0 or size.y < 1.0:
		return
	var factor := minf(size.x/NoticePin.CANVAS.x,size.y/NoticePin.CANVAS.y) # 主城各项继续共用一份仿射变换。
	var paper_push := NoticePin.LENS_PUSH * maxf(_notice_pressure, 0.0) # 轻推镜头，焦点固定在实际钉头。
	var lift := smoothstep(0.02, 0.33, _navigation_view) # 先近看船和码头，再向外海推移。
	var water_push := NAVIGATION_PUSH * lift # 近海机位沿真实码头水面推进。
	var sail := smoothstep(0.13, 0.50, _navigation_view) # 横移与放大共同改变实际机位。
	var pitch := smoothstep(0.16, 0.37, _navigation_view) # 低头看水时将真实海平线抬出画面。
	var coast := Vector2(NoticePin.CANVAS.x * 1.85 * sail, NoticePin.CANVAS.y * 0.151 * (1.0 + water_push) * pitch)
	var lens := 1.0 + paper_push + water_push # 所有城镇绘制层共用同一机位倍率。
	var origin := (size - NoticePin.CANVAS * factor) * 0.5 # 相机静置时的画幅左上角。
	var scene_scale := Vector2.ONE * factor * lens
	var scene_origin := origin - (NoticePin.ANCHOR * paper_push + coast) * factor
	if canvas.scale != scene_scale:
		canvas.scale = scene_scale
	if canvas.position != scene_origin:
		canvas.position = scene_origin
	if _notice_pin.board_lens != lens:
		_notice_pin.scale = Vector2.ONE / lens
		_notice_pin.board_lens = lens
		_notice_pin.queue_redraw()
	if _shores != null:
		_shores.fit(origin / factor)
		# 大屏沿用原画的建筑位置，档案卡则放在挖孔外，保持与画布缩放无关的触控尺寸。
		var area := Global.mobile.safe_rect(12.0) # 功能区只进入系统允许交互的部分。
		var zoom := minf(0.88 * Global.mobile.ui_scale, area.size.y * 0.205 / Profile.COASTAL_FRAME_SIZE.y) # 让出下方房屋。
		_profile_mount.position = (area.position - profile_hud.position * zoom).round()
		_profile_mount.scale = Vector2.ONE * zoom
	else:
		_profile_mount.position = origin
		_profile_mount.scale = Vector2.ONE * factor

## [param pressure] 为纸角到支承面的行程。通过切镜时两端使用完全相同的值。
func set_daily_trial_pressure(pressure: float) -> void:
	if is_equal_approx(_notice_pressure, pressure):
		return
	_notice_pressure = pressure
	_notice_pin.set_pressure(pressure)
	_fit()

## 提供已合成的城镇画面和纸张受光。近景复用输出，不开启全图预览链路。
func notice_picture() -> Dictionary:
	return {"terrain": _land_view.texture, "material": _land_view.material,
		"tint": _notice_pin.board_tint}

## [param presence] 只调整档案卡和建筑牌匾，港口和悬赏报仍按场景本身的光照呈现。
func set_daily_trial_foreground(presence: float) -> void:
	_set_foreground(presence)

## [param amount] 移动真实港口机位。[param presence] 只控制档案卡、路牌和贴边工具图标。
func set_navigation_camera(amount: float, presence: float) -> void:
	if not is_equal_approx(amount, _navigation_view):
		_navigation_view = amount
		_fit()
	_set_foreground(presence)

## 返回和活动机位、窗口缩放一致的海面锚点。
func navigation_water_point() -> Vector2:
	return canvas.get_global_transform() * NAVIGATION_WATER

## 返回实际城镇母图的光栅范围，外海补图只铺在相机已经经过的边缘。
func navigation_canvas_rect() -> Rect2:
	return canvas.get_global_rect()

## 返回实景显示正在采样的纹理，供外海沿其边缘取色。
func navigation_texture() -> Texture2D:
	return _land_view.texture

## [param presence] 供主城的两条取景复用，街景仍由原渲染调度器提交。
func _set_foreground(presence: float) -> void:
	if is_equal_approx(_profile_mount.modulate.a, presence):
		return
	_profile_mount.modulate.a = presence
	entry_layer.modulate.a = presence
	AdventureToolbar.set_notice_foreground(self, presence)

## 每帧先检查可见性，再提交时态或动作。
func _process(_delta: float) -> void:
	if initialized:
		_playback.advance(host, get_window(), _can_draw())
		if _shores != null:
			_shores.relight(clock.values, _land_view.texture)
		var ink_tint := NoticePin.broadside_tint(clock.current_hour) # 微小钟摆变化留给下一次有效更新。
		if not ink_tint.is_equal_approx(_notice_pin.board_tint):
			_notice_pin.board_tint = ink_tint
			_notice_pin.queue_redraw()

## 首次合成发生在菜单揭幕前，之后只为没有被航海图盖住的可见菜单持续绘制。
func _can_draw() -> bool:
	return not _has_first_frame or (is_visible_in_tree() and not _navigation_covers_background)

## [param hour] 为制作/验收显示覆盖，不修改系统时钟或动作计时。
func set_preview_hour(hour: float) -> void:
	_playback.preview(host, hour)

## 平滑切回实际当地时刻。
func use_local_time() -> void:
	_playback.use_local_time(host)

func is_adventure_toolbar_blocked() -> bool:
	return dialogs!=null and dialogs.is_open()

func _entries_blocked() -> bool:
	return is_adventure_toolbar_blocked() or AdventureToolbar.scene_entries_blocked()

func _open_profiles() -> void:
	if not _entries_blocked():
		dialogs.open_profiles()

func _confirm_exit() -> void:
	if _exit_committed:
		return
	if not Global.user_manager.curr_user_name.is_empty():
		if not Global.save_service.is_current_profile_loaded() or not Global.save_service.save_now():
			dialogs.show_save_error()
			return
	_exit_committed = true
	SoundManager.quit_after_audio_release()
	queue_free()

## [param what] 包含系统焦点、应用暂停和关闭请求。
func _notification(what: int) -> void:
	if _exit_committed:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_RESUMED:
		_playback.application_paused = what == NOTIFICATION_APPLICATION_PAUSED
		if initialized:
			_playback.sync_window(host, get_window(), _can_draw(), Time.get_ticks_usec())
	if not initialized:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_playback.focus(host, get_window(), _can_draw())
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		AdventureToolbar.close_map_navigation()
		dialogs.open_exit_confirmation(not Global.user_manager.curr_user_name.is_empty())

## Android 的 [param event] 在没有更上层窗口时打开现有的保存退出确认。
func _unhandled_key_input(event: InputEvent) -> void:
	if Global.mobile.enabled and event.is_action_pressed(&"ui_cancel") and initialized \
			and get_tree().current_scene == self and not _entries_blocked() and not $SceneTransition.busy:
		get_viewport().set_input_as_handled()
		dialogs.open_exit_confirmation(not Global.user_manager.curr_user_name.is_empty())

func _exit_tree() -> void:
	if not _exit_committed:
		get_tree().auto_accept_quit=_old_auto_quit

## 调参工具的显式入口；不重新加载档案、重建场景或改变动作计时。
func reload_visual_effects() -> Dictionary:
	return host.reload_effects() if initialized else {"ok":false,"error":"菜单尚未完成初始化"}
