## 由真实档案驱动的天梯独立页，沿用航海图的配色、标题和操作控件。
extends Control

## 灯塔、商店背景扩展到屏幕边缘，内容面板采用同一套安全区。
func _enter_tree() -> void:
	Global.mobile.use_wide(self)

## 页面、轨道与成绩共用的配色和控件皮肤。
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")
## 顶栏和晶石商店共用积分牌。
const PointsPlate = preload("res://scripts/ladder/ui/ladder_points_plate.gd")
## 航海图正文、标题与正式操作按钮。
const AtlasStyle = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 固定五层窗口及滑动。
const Rail = preload("res://scripts/ladder/ui/ladder_floor_rail.gd")
## 右栏的成绩与头像快照。
const Detail = preload("res://scripts/ladder/ui/ladder_floor_detail.gd")
const Rewards = preload("res://scripts/ladder/progression/ladder_reward_rules.gd")
const IntroGuide = preload("res://scripts/ladder/ui/ladder_intro_guide.gd")
## 只准备所选楼层的敌人。
const EnemyPreview = preload("res://scripts/ladder/ui/ladder_enemy_preview.gd")
## 本页三种导航目的地，用于定位失败入口和恢复焦点。
enum Route { BATTLE, TOWN, SHOP }

## 当前真实玩家的天梯仓库。
var _repo: LadderRepository
## 最近一次有效只读进度；空字典代表没有可用档案。
var _data: Dictionary = {}
## 当前选择，包括翻页时浏览的未解锁层。
var _selected: LadderFloorDefinition
## 面向任意窗口等比布置页面内容。
var _canvas: Control
## 标题、剩余次数、兑换和返回城镇的控件。
var _header: Control
## 包含轨道、详情和开战控件。
var _body: Control
## 当前楼层窗口。
var _rail: Rail
## 限制新旧快照过渡的唯一裁剪区域。
var _detail_clip: Control
## 最新选择的右栏内容。
var _detail: Detail
## 正在退出的读数层；始终最多一份。
var _outgoing: Detail
## 详情动画可以在任意采样姿态重新接续。
var _detail_motion: Tween
## 战斗、航海图和商店共用的导航锁。
var _routing := false
## 上一次导航的真实目标，用于失败反馈。
var _route: Route = Route.BATTLE
## 从商店返回后，优先把焦点交还给入口。
var _back_from_shop := false
## 是否需要在失败恢复后重新准备当前层头像。
var _preview_pending := false
## 通用批次接收者；只交付最近一次选择。
var _preview: EnemyPreview
## 航海图同款衬线标题。
var _heading: Font
## 最快成绩使用便于比较的数字字形。
var _number_face: Font

## 返回滨海城镇的操作。
var _back: Button
## 余额与晶石商店入口在同一个顶栏控件内。
var _wallet: Button
var _intro: Control
var _intro_considered: bool = false
## 当前楼层的行动按钮。
var _start: Button
## 图例开关，每次进入页面时默认折叠。
var _help: Button
## 左轨较高五层入口。
var _up: Button
## 左轨较低五层入口。
var _down: Button
## 一键找回进度前沿。
var _highest: Button
## 今日挑战的实心与空心标记。
var _attempts: Panel
## 图例展开时为触屏和键盘玩家解释顶部余量。
var _attempt_hint: Label
## 原生商店入口内的积分牌。
var _points: PointsPlate
## 仅在挑战受限或失败时显示的说明。
var _notice: Label
## 单次加载失败或请求未接纳的提示。
var _route_notice := ""

## 独立页原画外观，自选渲染关闭时只使用静态绘制。
@onready var _tower: TextureRect = $SpiralTower
## 保留原来海浪与云带材质，切换显示设置无须重建页面。
@onready var _atmosphere: Material = _tower.material
## 与地图和战场共用的切场器，拥有加载期间的输入。
@onready var _transition: Node = $SceneTransition

## [param floor_number] 和 [param show_help] 来自往返前的界面；不提交挑战。
func restore_shop_context(floor_number: int, show_help: bool) -> void:
	_back_from_shop = true
	_help.set_pressed_no_signal(show_help)
	_help.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_page.restore_shop_context", "收起指标说明") if show_help else Global.localization.revision_text("ui.ladder.ladder_page.restore_shop_context", "显示指标说明")
	_help.tooltip_text = _help.accessibility_name
	if floor_number >= 1 and floor_number <= LadderFloorCatalog.MAX_FLOOR and floor_number != _selected.number:
		_show_floor(floor_number, false)
	else:
		_detail.set_metric_labels_visible(show_help)
		_sync_controls()

## 页面只预热共用曲目；阵容仍在选中楼层后按需准备。
static func get_initial_resource_paths() -> PackedStringArray:
	return PackedStringArray(["res://assets/adventure/audio/mus_town.wav"])

## 恢复中断凭证，构建固定控件并从真实进度定位初始楼层。
func _ready() -> void:
	if Global.mobile.enabled:
		preload("res://scripts/ui/mobile/scenic_background.gd").attach(_tower, Rect2(0.205, 0, 0.38, 1))
		Global.mobile.layout_changed.connect(_fit_canvas)
	_apply_display_settings(Global.config_service.optional_rendering_disabled)
	Global.config_service.optional_rendering_changed.connect(_apply_display_settings)
	theme = AtlasStyle.make_theme()
	SoundManager.play_town_bgm()
	_heading = AtlasStyle.title_font(theme.default_font)
	_number_face = Chrome.display_font(ThemeDB.fallback_font, 0.6)
	_repo = LadderEntry.repository()
	if _repo != null and not _repo.recover_interrupted():
		_repo = null
	_read_data()
	_build()
	_preview = EnemyPreview.new()
	add_child(_preview)
	_preview.prepared.connect(_show_prepared_enemies)
	_transition.transition_failed.connect(_on_transition_failed)
	_transition.revealed.connect(_on_revealed)
	resized.connect(_fit_canvas)
	_fit_canvas()
	_show_floor(_frontier(), false)
	if not _transition.busy:
		_consider_intro.call_deferred()

## [param disabled] 为现有可选渲染开关；塔身及全部交互控件始终保持清晰。
func _apply_display_settings(disabled: bool) -> void:
	_tower.material = null if disabled else _atmosphere
	Chrome.style_curtain(_transition, disabled)

## 原画铺满视口，互动内容在同一设计画布内等比布局。
func _build() -> void:
	_canvas = Control.new()
	_canvas.name = "LadderCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(self, _canvas, Rect2(Vector2.ZERO, Chrome.DESIGN))
	_build_header()
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(_canvas, _body, Rect2(Vector2.ZERO, Chrome.DESIGN))
	_build_rail()
	_build_detail()
	if Global.mobile.enabled:
		_header.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_body.set_anchors_preset(Control.PRESET_FULL_RECT)
		_attempts.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_wallet.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_back.size = Vector2(54, 54)
		_back.position.y = 25
		for i: int in 3: # 楼层导航的上一组、下一组、定位各占独立的手指宽度。
			var nav: Button = [_up, _down, _highest][i] # 与触摸滚动并行保留单点翻页。
			nav.position.x = 21 + i * 62
			nav.size = Vector2(54, 54)

## 顶栏保留挑战余量，并把积分和正式商店入口组成一枚按钮。
func _build_header() -> void:
	_header = Control.new()
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(_canvas, _header, Rect2(0, 0, Chrome.DESIGN.x, 82))
	_back = Chrome.icon_button(_header, Rect2(32, 30, 47, 46), &"back", Global.localization.revision_text("ui.ladder.ladder_page._build_header", "返回滨海城镇"))
	_back.name = "BackToTown"
	_back.pressed.connect(_leave)
	var title := Chrome.label(_header, Rect2(94, 20, 226, 62), Global.localization.revision_text("ui.ladder.ladder_page._build_header", "天梯"), 49, Chrome.CREAM, _heading) # 标题与地图使用同一衬线字。
	title.add_theme_color_override(&"font_shadow_color", Color(Chrome.INK, 0.86))
	title.add_theme_constant_override(&"shadow_offset_y", 2)
	_attempts = Panel.new()
	_attempts.name = "DailyAttempts"
	_attempts.mouse_filter = Control.MOUSE_FILTER_PASS
	_attempts.add_theme_stylebox_override(&"panel", Chrome.flat(Color(Chrome.INK, 0.92), Chrome.STEEL))
	Chrome.place(_header, _attempts, Rect2(693, 30, 86, 46))
	_attempts.draw.connect(_draw_attempts)
	_attempt_hint = Chrome.label(_attempts, Rect2(0, 50, 86, 22), "", Global.mobile.font_size(15, 17, 18), Chrome.CREAM)
	_attempt_hint.add_theme_stylebox_override(&"normal", Chrome.flat(Color(Chrome.INK, 0.93), Color.TRANSPARENT, 4))
	_attempt_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_attempt_hint.hide()
	_wallet = AtlasStyle.button(_header, Rect2(789, 25, 240, 54), "")
	_wallet.pressed.connect(_open_shop)
	_wallet.name = "OpenCrystalShop"
	_points = PointsPlate.new()
	Chrome.place(_wallet, _points, Rect2(Vector2.ZERO, _wallet.size))
	_points.build(_number_face, _wallet)

## 实心菱章表示可用，空心加横线表示已消耗；档案未就绪时仅画破折号。
func _draw_attempts() -> void:
	if _data.is_empty():
		_attempts.draw_line(Vector2(35, 23), Vector2(51, 23), Chrome.MUTE, 1.5, true)
		return
	for index: int in LadderCheckpoint.DAILY_LIMIT: # 标记数等于正式每日上限。
		var center := Vector2(43.0 + (index - (LadderCheckpoint.DAILY_LIMIT - 1) * 0.5) * 21, 23) # 标记组水平居中。
		var active := index < _remaining() # 已消耗的标记留在同一位置。
		var rim := PackedVector2Array([center + Vector2(0, -8), center + Vector2(7, 0),
			center + Vector2(0, 8), center - Vector2(7, 0)]) # 沿用海图地标的菱形。
		if active:
			_attempts.draw_colored_polygon(rim, Chrome.MINT)
		else:
			_attempts.draw_line(center - Vector2(2.3, 0), center + Vector2(2.3, 0), Chrome.MUTE, 1.25, true)
		rim.append(rim[0])
		_attempts.draw_polyline(rim, Chrome.MINT if active else Chrome.MUTE, 1.15, true)

## 左侧沿航线浏览楼层，下方图标用于翻层和定位当前进度。
func _build_rail() -> void:
	_rail = Rail.new()
	_rail.name = "FloorRail"
	Chrome.place(_body, _rail, Rect2(36, 121, 120, 297))
	_rail.floor_selected.connect(_navigate)
	_rail.page_requested.connect(_page)
	_up = Chrome.icon_button(_body, Rect2(32, 439, 43, 44), &"up", Global.localization.revision_text("ui.ladder.ladder_page._build_rail", "向上翻五层"))
	_up.pressed.connect(_page.bind(1))
	_down = Chrome.icon_button(_body, Rect2(82, 439, 43, 44), &"down", Global.localization.revision_text("ui.ladder.ladder_page._build_rail", "向下翻五层"))
	_down.pressed.connect(_page.bind(-1))
	_highest = Chrome.icon_button(_body, Rect2(132, 439, 43, 44), &"frontier", Global.localization.revision_text("ui.ladder.ladder_page._build_rail", "回到当前可挑战的最高层"))
	_highest.pressed.connect(_jump_highest)
	_rail.focus_transfer_needed.connect(_highest.grab_focus)

## 海青情报栏承载楼层内容，主操作和图例开关固定在下方。
func _build_detail() -> void:
	var plate := Panel.new() # 让风景透出少量色调，保持文字和头像边缘清楚。
	var shell := Chrome.flat(Color(Chrome.SURFACE, 0.95), Color("829185"), 9) # 情报栏与航海图保留同一细边。
	shell.shadow_color = Color(Chrome.INK, 0.48)
	shell.shadow_size = 13
	shell.shadow_offset = Vector2(0, 5)
	plate.add_theme_stylebox_override(&"panel", shell)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(_body, plate, Rect2(590, 126, 439, 388))
	plate.draw.connect(func() -> void:
		plate.draw_line(Vector2(24, 81), Vector2(414, 81), Color(Chrome.STEEL, 0.83), 1.0, true))
	_detail_clip = Control.new()
	_detail_clip.clip_contents = true
	_detail_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(_body, _detail_clip, Rect2(Detail.ORIGIN, Detail.EXTENT))
	_start = AtlasStyle.button(_body, Rect2(614, 433, 337, 46), Global.localization.revision_text("ui.ladder.ladder_page._build_detail", "开战"), true)
	_start.name = "StartBattle"
	_start.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_page._build_detail", "开战")
	_start.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_start.pressed.connect(_enter)
	_help = Chrome.icon_button(_body, Rect2(960, 433, 44, 46), &"info", Global.localization.revision_text("ui.ladder.ladder_page._build_detail", "显示指标说明"))
	_help.name = "MetricHelp"
	_help.toggle_mode = true
	_help.toggled.connect(_toggle_help)
	_notice = Chrome.label(_body, Rect2(614, 483, 390, 22), "", 15, Chrome.MUTE)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if Global.mobile.enabled:
		for part: Control in [plate, _detail_clip, _start, _help, _notice]: # 与积分入口同靠安全区右侧。
			part.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		plate.size.y = 408
		_start.size = Vector2(324, 56)
		_start.add_theme_font_size_override("font_size", Global.mobile.font_size(20, 23, 26))
		_help.position.x -= 12
		_help.size = Vector2(56, 56)
		_notice.position.y = 493
		_notice.size.y = 32
		_notice.add_theme_font_size_override("font_size", Global.mobile.font_size(15, 18, 21))

## [param shown] 决定是否显示简短指标图例与扣次提示。
func _toggle_help(shown: bool) -> void:
	_help.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_page._toggle_help", "收起指标说明") if shown else Global.localization.revision_text("ui.ladder.ladder_page._toggle_help", "显示指标说明")
	_help.tooltip_text = _help.accessibility_name
	_detail.set_metric_labels_visible(shown)
	if is_instance_valid(_outgoing):
		_outgoing.set_metric_labels_visible(shown)
	_sync_controls()
## 等比居中，并在宽窄窗口保留页面安全边距。
func _fit_canvas() -> void:
	if Global.mobile.enabled:
		Chrome.fit_mobile(_canvas)
		return
	var factor := minf(size.x / Chrome.DESIGN.x, size.y / Chrome.DESIGN.y) * 0.96 # 预留平台安全区。
	_canvas.scale = Vector2.ONE * factor
	_canvas.position = ((size - Chrome.DESIGN * factor) * 0.5).round()

## 从当前档案刷新只读进度；读取不会因翻页而写盘。
func _read_data() -> void:
	_data = _repo.view() if _repo != null else {}

## 返回已开放的进度前沿，满层后定位最后一层。
func _frontier() -> int:
	return clampi(int(_data.get("highest", 0)) + 1, 1, LadderFloorCatalog.MAX_FLOOR)

## 任务导航在揭幕完成后交付楼层焦点。
func is_navigation_ready() -> bool:
	return is_node_ready() and not is_queued_for_deletion() and not _routing and not _transition.busy

## [param number] 为任务提供的正式楼层；只定位已有条目，不提交挑战或消耗次数。
func focus_floor(number: int) -> bool:
	if not is_navigation_ready() or number < 1 or number > LadderFloorCatalog.MAX_FLOOR:
		return false
	var floor: LadderFloorDefinition = LadderFloorCatalog.floor_at(number) # 发行可用性仍由正式目录判断。
	if floor == null or not floor.is_available():
		return false
	_read_data()
	if _data.is_empty():
		return false
	if number != _selected.number:
		_show_floor(number, false)
		if is_instance_valid(_intro):
			_intro.retarget()
	if is_instance_valid(_intro):
		return true
	if not _rail.focus_selected():
		_highest.grab_focus() # 当前地标暂不可聚焦时保留导航入口。
	return true

## 返回真实剩余次数；无法读取档案时由顶栏显示缺省。
func _remaining() -> int:
	return LadderCheckpoint.DAILY_LIMIT - int(_data.get("used", 0))

## 将 [param number] 显示为当前楼层；[param animate] 在后续选择时启动轨道和右栏动效。
func _show_floor(number: int, animate: bool = true) -> void:
	_selected = LadderFloorCatalog.floor_at(number)
	_route_notice = ""
	_rail.show_floor(number, int(_data.get("highest", 0)), animate)
	_replace_detail(animate)
	_preview_pending = true
	_preview.request(_selected)
	_sync_controls()

## 从可见权重较大的上一快照续播，使连点也不会清空详情。
## [param animate] 为 false 时直接显示初始姿态。
func _replace_detail(animate: bool) -> void:
	if _detail_motion != null and _detail_motion.is_valid():
		_detail_motion.kill()
	if _outgoing != null and _outgoing.modulate.a > _detail.modulate.a:
		_clear_detail(_detail)
		_detail = _outgoing
	else:
		_clear_detail(_outgoing)
	_outgoing = _detail
	_detail = Detail.new()
	_detail.name = "FloorDetail%d" % _selected.number
	Chrome.place(_detail_clip, _detail, Rect2(Vector2.ZERO, Detail.EXTENT))
	var best: Dictionary = _data.get("records", {}).get(str(_selected.number), {}) # 只显示当前层持久化最快记录。
	_detail.present(_selected, best, _heading, _number_face, Rewards.quote(_data, _selected))
	_detail.set_metric_labels_visible(_help.button_pressed)
	if not animate or _outgoing == null:
		_clear_detail(_outgoing)
		_outgoing = null
		return
	_outgoing.set_content_input(false)
	_detail.modulate.a = 0.0
	_detail_motion = _motion()
	_detail_motion.tween_property(_outgoing, "modulate:a", 0.0, 0.16)
	_detail_motion.tween_property(_detail, "modulate:a", 1.0, 0.24)
	_detail_motion.chain().tween_callback(_release_outgoing)

## 把 [param detail] 即刻移出绘制和命中树，帧末释放它持有的头像。
func _clear_detail(detail: Control) -> void:
	if is_instance_valid(detail):
		_detail_clip.remove_child(detail)
		detail.queue_free()

## 一次详情动效结束后释放上一页。
func _release_outgoing() -> void:
	_clear_detail(_outgoing)
	_outgoing = null

## 只有 [param number] 仍是当前选择时，才把 [param rows] 交付给详情。
func _show_prepared_enemies(number: int, rows: Array[Dictionary]) -> void:
	if number == _selected.number:
		_preview_pending = false
		_detail.show_enemies(rows)

## 顶栏与按钮从同一个档案视图计算，不虚构次数或积分。
func _sync_controls() -> void:
	var points := int(_data.get("points", 0)) # 余额也提供给辅助技术。
	_attempts.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_page._sync_controls", "挑战次数不可用") if _data.is_empty() else Global.localization.revision_text("ui.ladder.ladder_page._sync_controls", "今日剩余 %d/%d 次") % [_remaining(), LadderCheckpoint.DAILY_LIMIT]
	_attempts.tooltip_text = _attempts.accessibility_name
	_attempts.queue_redraw()
	_attempt_hint.text = Global.localization.revision_text("ui.ladder.ladder_page._sync_controls", "剩 %d 次") % _remaining()
	_attempt_hint.visible = _help.button_pressed and not _data.is_empty()
	_points.set_points("—" if _data.is_empty() else str(points))
	_wallet.disabled = _routing
	_up.disabled = _selected.number >= LadderFloorCatalog.MAX_FLOOR
	_down.disabled = _selected.number <= 1
	var reason := _blocked_reason() # 只解释当下真实的挑战门槛。
	_start.disabled = _routing or not reason.is_empty()
	_start.tooltip_text = Global.localization.revision_text("ui.ladder.ladder_page._sync_controls", "开战后消耗一次每日次数") if reason.is_empty() else reason
	_start.text = Global.localization.revision_text("ui.ladder.ladder_page._sync_controls", "准备中") if _routing and _route == Route.BATTLE and _route_notice.is_empty() else Global.localization.revision_text("ui.ladder.ladder_page._sync_controls", "开战")
	_back.disabled = _routing
	_notice.text = _route_notice if not _route_notice.is_empty() else reason
	if _notice.text.is_empty() and _help.button_pressed:
		_notice.text = Global.localization.revision_text("ui.ladder.ladder_page._sync_controls", "开战后扣 1 次并开始计时")
	_notice.modulate = Chrome.ALERT if not _route_notice.is_empty() else Color.WHITE

## 解释当前不可开战的首个原因；可挑战时返回空文本。
func _blocked_reason() -> String:
	if _data.is_empty():
		return Global.localization.revision_text("ui.ladder.ladder_page._blocked_reason", "档案不可用")
	if not _selected.is_available():
		return Global.localization.revision_text("ui.ladder.ladder_page._blocked_reason", "本层暂未开放")
	if _selected.number > _frontier():
		return Global.localization.revision_text("ui.ladder.ladder_page._blocked_reason", "通关第 %d 层解锁") % (_selected.number - 1)
	if _remaining() <= 0:
		return Global.localization.revision_text("ui.ladder.ladder_page._blocked_reason", "今日次数用完")
	if not _data.get("active", {}).is_empty():
		return Global.localization.revision_text("ui.ladder.ladder_page._blocked_reason", "已有挑战进行中")
	if Global.global_game_state.adventure_state.cards.is_empty():
		return Global.localization.revision_text("ui.ladder.ladder_page._blocked_reason", "先获得出战卡牌")
	return ""

## [param number] 由楼层按钮或左栏导航提供；快速选择会中止过期的备料。
func _navigate(number: int) -> void:
	if not _can_interact() or number == _selected.number:
		return
	_read_data()
	_show_floor(number)

## 沿 [param direction] 翻五层，保留浏览任意分组和回到前沿的能力。
func _page(direction: int) -> void:
	_navigate(clampi(_selected.number + direction * Rail.WINDOW_SIZE, 1, LadderFloorCatalog.MAX_FLOOR))

## 定位当前档案可访问的最高层。
func _jump_highest() -> void:
	if _can_interact():
		_read_data()
		_navigate(_frontier())
		_sync_controls()

## 统一遮幕与受理期间暂停普通页面操作。
func _can_interact() -> bool:
	return not _routing and not _transition.busy and not is_instance_valid(_intro)

## 前往独立晶石商店，浏览位置随正式切场交接。
func _open_shop() -> void:
	if not _can_interact():
		return
	_route_notice = ""
	_route = Route.SHOP
	_routing = true
	_sync_controls()
	if LadderEntry.open_shop(_transition, _selected.number, _help.button_pressed):
		_preview.cancel()
	else:
		_restore_page(Global.localization.revision_text("ui.ladder.ladder_page._open_shop", "商店暂不可进入"))

## 开战先给出按键反馈，下一帧由原有入口接纳场景；加载失败不会扣次数。
func _enter() -> void:
	if not _can_interact() or _start.disabled:
		return
	_read_data()
	if not _blocked_reason().is_empty():
		_sync_controls()
		return
	_route_notice = ""
	_route = Route.BATTLE
	_routing = true
	_sync_controls()
	# 给真实画面一帧响应，再沿用原入场计划准备本局数据。
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	if LadderEntry.open_floor(_transition, _selected.number, _repo):
		_preview.cancel()
	else:
		_restore_page(Global.localization.revision_text("ui.ladder.ladder_page._enter", "本层暂不可进入，请重试。"))

## 经统一切场返回滨海城镇。
func _leave() -> void:
	if not _can_interact():
		return
	_route_notice = ""
	_route = Route.TOWN
	_routing = true
	_sync_controls()
	if LadderEntry.return_to_town(_transition):
		_preview.cancel()
	else:
		_restore_page(Global.localization.revision_text("ui.ladder.ladder_page._leave", "暂时无法返回滨海城镇，请重试。"))

## 加载失败时保留本层和真实次数。
func _on_transition_failed() -> void:
	if _routing:
		match _route:
			Route.BATTLE: _restore_page(Global.localization.revision_text("ui.ladder.ladder_page._on_transition_failed", "战场加载失败，请重试。"))
			Route.TOWN: _restore_page(Global.localization.revision_text("ui.ladder.ladder_page._on_transition_failed", "滨海城镇加载失败，请重试。"))
			Route.SHOP: _restore_page(Global.localization.revision_text("ui.ladder.ladder_page._on_transition_failed", "商店加载失败，请重试。"))

## 用 [param message] 解释失败；仅补回未完成的阵容请求。
func _restore_page(message: String) -> void:
	_route_notice = message
	_routing = _transition.busy
	_read_data()
	if _preview_pending:
		_preview.request(_selected)
	_sync_controls()
	if not _routing:
		_on_revealed()

## 揭幕完成才恢复接受开战请求。
func _on_revealed() -> void:
	_routing = false
	_sync_controls()
	# 给任务导航一个自然帧交付目标，首次指向真实当前指标。
	_consider_intro.call_deferred()
	_focus_page()

## 仅首次有效页面揭幕后的可选教学，永不改变业务解锁或扣次。
func _consider_intro() -> void:
	if _intro_considered or _transition.busy or _routing or _data.is_empty():
		return
	_intro_considered=true
	var wallet: GlobalGameState = Global.global_game_state
	if wallet == null or not Global.save_service.is_current_profile_loaded() or not IntroGuide.pending(wallet.adventure_state,_data):
		return
	_present_intro(wallet,_persist_intro.bind(wallet))

## 写入时仍核验当前档案身份；过时对话不能把阅读记录写入其他玩家。
func _persist_intro(wallet: GlobalGameState) -> bool:
	return wallet == Global.global_game_state and Global.save_service.is_current_profile_loaded() and Global.save_service.save_now()

## 只注入所属档案、真实控件及同一通关报价，方便独立验证。
func _present_intro(wallet: GlobalGameState,persist: Callable) -> void:
	if is_instance_valid(_intro):
		return
	_intro=IntroGuide.new()
	Chrome.place(_canvas,_intro,Rect2(Vector2.ZERO,Chrome.DESIGN))
	if Global.mobile.enabled:
		_intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_intro.closed.connect(_intro_closed)
	_intro.open(wallet.adventure_state,wallet,persist,_intro_target,_intro_quote,Global.config_service.optional_rendering_disabled)

func _intro_target(index: int) -> Control:
	match index:
		0: return _attempts
		1: return _detail.reward_metric()
		2: return _wallet
	return null

func _intro_quote() -> int:
	return Rewards.quote(_data,_selected)

func _intro_closed(saved: bool) -> void:
	_intro=null
	if not saved:
		_route_notice=Global.localization.revision_text("ui.ladder.ladder_page._intro_closed", "引导未保存")
	_sync_controls()
	_focus_page()

## 揭幕后聚焦当前楼层或失败的原操作。
func _focus_page() -> void:
	if not _can_interact():
		return
	if _back_from_shop:
		_back_from_shop = false
		_wallet.grab_focus()
		return
	var retry_button: Button = _start # 起始焦点默认回到正式开战操作。
	match _route:
		Route.TOWN: retry_button = _back
		Route.SHOP: retry_button = _wallet
	if not _route_notice.is_empty() and not retry_button.disabled:
		retry_button.grab_focus()
	elif not _rail.focus_selected():
		_back.grab_focus()

## 所有页面 Tween 使用不受游戏倍速影响的短缓出。
func _motion() -> Tween:
	return create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_ignore_time_scale(true)

## [param event] 提供返回和 PageUp/PageDown 备用键；普通方向键使用原生焦点导航。
func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(_intro):
		if event.is_action_pressed(&"ui_cancel"):
			_intro.finish()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"ui_cancel"):
		_leave()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and _can_interact():
		if event.keycode == KEY_PAGEUP or event.keycode == KEY_PAGEDOWN:
			_page(1 if event.keycode == KEY_PAGEUP else -1)
			get_viewport().set_input_as_handled()

## 退出时让统一批次接管未完成的敌人请求。
func _exit_tree() -> void:
	if is_instance_valid(_preview):
		_preview.cancel()
