## 单个地图节点的图片、标签、锁定灰显与标题悬停反馈。
extends TextureButton

## UI 构造工具。
const UI = preload("res://scripts/adventure/island_ui.gd")
## 锁定图标的非破坏性灰度材质。
const LOCKED_SHADER = preload("res://shaders/adventure/locked_stage.gdshader")
## 关卡标题，悬停反馈只作用于该文字层。
var title_label: Label
## 已开放或允许查看提示时显示的关卡原名。
var _stage_title: String
## 节点是否开放，决定边框灰显和标题的悬停高亮。
var is_unlocked := false
## 仅展示提示的锁定节点仍保留地名、鼠标交互和键盘焦点。
var _preview_when_locked := false

## [param stage] 提供节点外观及可选的 [code]preview_when_locked[/code]；[param unlocked] 是初始开放状态。
## [param _cleared] 保留既有调用签名，不再显示通关状态文字；[param callback] 负责地图层的导航判断。
## [param label_offsets] 由地图一次性读取；独立编辑器/验收入口可省略并使用原布局。
func configure(stage: Dictionary, unlocked: bool, _cleared: bool, callback: Callable,
		label_offsets: Dictionary = {}) -> void:
	texture_normal = load(str(stage.get("button_path", "res://assets/adventure/zombie_island/" + str(stage.get("button", "")))))
	ignore_texture_size = true
	stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	var dimensions: Array = stage.get("button_size", [200, 200]) # 新地图可复用较紧凑的节点尺寸。
	size = Vector2(dimensions[0], dimensions[1])
	pivot_offset = size / 2
	position = Vector2(stage.position_normalized[0] * 1920, stage.position_normalized[1] * 1080) - pivot_offset
	# 文字偏移独立配置，避开相邻节点和底部提示；节点中心仍取原 layout.json。
	var offsets: Dictionary = label_offsets # 正式地图复用传入数据，不逐按钮重读 JSON。
	if offsets.is_empty():
		offsets = JSON.parse_string(FileAccess.get_file_as_string("res://resources/adventure/island_label_offsets.json"))
	var configured: Array = offsets.get(str(int(stage.id)), [0, 0]) # 未配置时沿用下方标签。
	var shift := Vector2(configured[0], configured[1]) # 只作用于文字层。
	var width: float = float(stage.get("label_width", 340)) # 名称独立于图标宽度，长地名保持一行。
	_stage_title = str(stage.name)
	_preview_when_locked = bool(stage.get("preview_when_locked", false))
	title_label = UI.label(self, _stage_title, Rect2(Vector2((size.x-width)/2, size.y+2) + shift, Vector2(width, 48)), int(stage.get("label_font_size", 36)))
	if Global.mobile.enabled:
		# 标题只放大字形，不平移已配好的圆章和关卡按钮。
		var points := int(stage.get("label_font_size", 36)) # 设计字号随岛屿和世界地图而异。
		title_label.add_theme_font_size_override("font_size", roundi(points * minf(Global.mobile.text_scale, 1.35)))
		title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	set_unlocked(unlocked)
	mouse_entered.connect(_update_title_highlight)
	mouse_exited.connect(_update_title_highlight)
	focus_entered.connect(_update_title_highlight)
	focus_exited.connect(_update_title_highlight)
	pressed.connect(callback)

## 在节点已配置后，用 [param unlocked] 同步交互、灰显与标题。
func set_unlocked(unlocked: bool) -> void:
	is_unlocked = unlocked
	var can_interact: bool = unlocked or _preview_when_locked # 未开放地标仍可查看状态提示。
	disabled = not can_interact
	focus_mode = Control.FOCUS_ALL if can_interact else Control.FOCUS_NONE
	if unlocked:
		material = null
	elif material == null:
		var grayscale := ShaderMaterial.new() # 只处理按钮贴图，文字颜色由标签单独维护。
		grayscale.shader = LOCKED_SHADER
		material = grayscale
	title_label.text = _stage_title if can_interact else "？"
	accessibility_name = _stage_title if can_interact else Global.localization.revision_text("ui.adventure.island_stage_button.set_unlocked", "未解锁")
	_update_title_highlight()

## 已开放节点支持高亮，仅提供提示的未开放地名始终为灰色。
func _update_title_highlight() -> void:
	var color := Color.WHITE # 普通地名与未解锁问号的默认颜色。
	if is_unlocked and (is_hovered() or has_focus()):
		color = Color.YELLOW
	elif not is_unlocked and _preview_when_locked:
		color = Color("a9a9a9")
	title_label.add_theme_color_override("font_color", color)
