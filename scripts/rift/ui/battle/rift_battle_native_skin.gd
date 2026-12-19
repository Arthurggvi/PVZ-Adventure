## 正式乱流战场右上角的原生按钮饰面；唯一新增节点只绘制暂停纹章。
extends Control
class_name RiftBattleNativeSkin

## 避免同一场重复安装的节点名。
const MARK_NAME: StringName = &"RiftPauseMark"
## 标记已装饰的原生倍速按钮。
const SPEED_MARK: StringName = &"_rift_speed_skin"
## 原有菜单按钮，继续接收所有输入。
var _menu: BaseButton
## 原按钮内已有的衬板。
var _plate: Panel
## 本菜单的正常、悬停、按压和禁用衬面。
var _faces: Dictionary = {}
## 上次绘制模式，跳过相同状态的样式更新。
var _mode: int = -1
## 键盘焦点只增加包边的内刻线。
var _focus_ring: bool = false

## [param game] 已绑定的正式战场；原有菜单和倍速各自保持位置、可见性与操作逻辑。
static func apply(game: MainGameManager) -> void:
	if not is_instance_valid(game): return
	var menu: BaseButton = game.get_node_or_null("%MainGameMenuButton") as BaseButton # 原互动节点。
	if menu!=null and not menu.has_node(NodePath(String(MARK_NAME))):
		var panel: Panel = menu.get_node_or_null("Panel") as Panel # 只覆盖此实例的旧紫石面。
		if panel!=null:
			var caption: Label = menu.get_node_or_null("Label") as Label # 原来的荧绿常驻文字。
			if caption!=null: caption.hide()
			menu.accessibility_name=Global.localization.revision_text("ui.rift.ui.battle.rift_battle_native_skin.apply", "战斗菜单")
			menu.accessibility_description=Global.localization.revision_text("ui.rift.ui.battle.rift_battle_native_skin.apply", "打开暂停菜单，查看本场操作。")
			menu.tooltip_text=Global.localization.revision_text("ui.rift.ui.battle.rift_battle_native_skin.apply", "打开暂停菜单")
			var mark: RiftBattleNativeSkin = RiftBattleNativeSkin.new() # 只读装饰，不是代理按钮。
			mark.name=MARK_NAME
			mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
			mark.focus_mode=Control.FOCUS_NONE
			mark._menu=menu
			mark._plate=panel
			mark._faces=_faces_for_button()
			menu.add_child(mark)
			mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			menu.draw.connect(mark._sync_menu)
			mark._sync_menu()
	var speed: Button = game.get_node_or_null("%BattleSpeedButton") as Button # 显示当前战斗倍率的原生控件。
	if speed!=null and not speed.has_meta(SPEED_MARK):
		_speed_face(speed)
		speed.set_meta(SPEED_MARK,true)

## 无参数。只创建本场实例使用的有限样式。
static func _faces_for_button() -> Dictionary:
	var normal: StyleBox = StyleBoxEmpty.new() # 角位工具静止时无底。
	var hover: StyleBoxFlat = RiftBattleSkin.panel(Color(.12,.18,.14,.65),Color.TRANSPARENT,0) # 鼠标悬停收光。
	var pressed: StyleBoxFlat = RiftBattleSkin.panel(RiftBattleSkin.MOSS,RiftBattleSkin.COPPER,0) # 按压或倍速启用。
	var inactive: StyleBoxFlat = RiftBattleSkin.panel(Color(.10,.14,.11,.3),Color.TRANSPARENT,0) # 原生禁用状态。
	return {BaseButton.DRAW_NORMAL:normal,BaseButton.DRAW_HOVER:hover,BaseButton.DRAW_PRESSED:pressed,
		BaseButton.DRAW_HOVER_PRESSED:pressed,BaseButton.DRAW_DISABLED:inactive}

## [param speed] 原生倍速按钮。主题覆盖只影响衬面、焦点边和现有数字字色。
static func _speed_face(speed: Button) -> void:
	var faces: Dictionary = _faces_for_button() # 主题资源属于该节点，不改共用 Theme。
	speed.add_theme_stylebox_override("normal",faces[BaseButton.DRAW_NORMAL])
	speed.add_theme_stylebox_override("hover",faces[BaseButton.DRAW_HOVER])
	speed.add_theme_stylebox_override("pressed",faces[BaseButton.DRAW_PRESSED])
	speed.add_theme_stylebox_override("hover_pressed",faces[BaseButton.DRAW_HOVER_PRESSED])
	speed.add_theme_stylebox_override("disabled",faces[BaseButton.DRAW_DISABLED])
	var focus: StyleBoxFlat = RiftBattleSkin.panel(Color.TRANSPARENT,RiftBattleSkin.COPPER,0) # 无填充键盘焦点边。
	focus.draw_center=false
	focus.shadow_size=0
	speed.add_theme_stylebox_override("focus",focus)
	speed.add_theme_font_override("font",RiftRouteConfig.font())
	speed.add_theme_color_override("font_color",RiftBattleSkin.TEXT)
	for state: String in ["font_pressed_color","font_hover_pressed_color"]: # 按下和按下悬停均提高字形对比。
		speed.add_theme_color_override(state,RiftBattleSkin.LIGHT)
	speed.add_theme_color_override("font_hover_color",RiftBattleSkin.TEXT)
	speed.add_theme_color_override("font_focus_color",RiftBattleSkin.TEXT)
	speed.add_theme_color_override("font_disabled_color",RiftBattleSkin.MUTED)

## 无参数。跟随原生绘制模式。原按钮负责按压位移、声音与弹出菜单。
func _sync_menu() -> void:
	var mode: int = _menu.get_draw_mode() # 来自原生鼠标/键盘交互。
	var focused: bool = _menu.has_focus() # 与原按钮的焦点生命周期一致。
	if mode==_mode and focused==_focus_ring: return
	_mode=mode
	_focus_ring=focused
	_plate.add_theme_stylebox_override("panel",_faces.get(mode,_faces[BaseButton.DRAW_NORMAL]))
	queue_redraw()

## 无参数。无底双刻线与选关暂停工具保持同一语言。
func _draw() -> void:
	if size.x<18 or size.y<12: return
	var center: Vector2=(size*.5).round() # 不移动原有命中区。
	var ink: Color=RiftBattleSkin.LIGHT if _mode in [BaseButton.DRAW_HOVER,BaseButton.DRAW_PRESSED] else RiftBattleSkin.TEXT # 跟随原生按钮状态受光。
	for side: float in [-1.0,1.0]: # 暂停符号的两条对称刻线。
		draw_line(center+Vector2(side*4,-7),center+Vector2(side*4,7),Color(0,0,0,.4),3,true)
		draw_line(center+Vector2(side*4,-7),center+Vector2(side*4,7),ink,1.5,true)
	if _focus_ring: draw_rect(Rect2(center-Vector2(13,13),Vector2(26,26)),ink,false,1,true)
