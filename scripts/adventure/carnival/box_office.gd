## 本场的票房印刷品。只替换金币、旗帜和续场问询的绘制资源，沿用真实波次、焦点、回调及钥匙消耗。
extends Node

## 波次标记、演出收入和叉号共用的小图集。
const ICONS := preload("res://assets/adventure/carnival/house/usher.svg")
## 对开票根。希望继续的人也得再剪一次票。
const ADMIT := preload("res://assets/adventure/carnival/house/encore.svg")
## 色卡与印刷字体。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 正式库存问询，只有续战的这一个实例换纸。
const Question := preload("res://scripts/adventure/ui/inventory_dialog.gd")
## 当前轮战斗，结算时一起销毁。
var _game: MainGameManager
## 场次和波号的小字。
var _legend: Label
## 波次依照原控制器广播更新。
var _waves: ZombieWaveManager

## 将 [param battle] 画布中已有的币值、旗帜绘制改用本剧院图集。
func setup(battle: MainGameManager) -> void:
	_game = battle
	_game.canvas_layer_ui.child_entered_tree.connect(_maybe_offer)
	var purse := _game.get_node(^"CanvasLayerUI/CoinBankLabel/TextureRect") as TextureRect # 保留原飞入坐标。
	purse.texture = _cut(0,0,128,40)
	var money := purse.get_node(^"LabelCoinValue") as Label # 金额和自动收起由钱袋维护。
	_ink(money,16,Art.GOLD)
	money.add_theme_constant_override(&"outline_size",1)
	_waves = _game.zombie_manager.zombie_wave_manager
	var rail := _waves.flag_progress_bar # 使用原生追赶进度与旗帜抬起动画。
	rail.texture_progress_bar.texture_under = _cut(160,0,158,27)
	rail.texture_progress_bar.texture_progress = _cut(160,32,158,27)
	rail.mini_zombie.texture = _cut(64,48,25,25)
	_flag(rail.flag)
	for flag: FlagProgressBarFlag in rail.flag_arr: # 初场旗帜可能在选卡前已经完成创建。
		_flag(flag)
	rail.child_entered_tree.connect(_new_flag)
	if is_instance_valid(rail.mobile_caption):
		# 手机沿用原生的大字铭牌，保留演出的套色和字形。
		_ink(rail.mobile_caption, Global.mobile.font_size(11, 15, 18), Art.GOLD)
		return
	rail.get_node(^"TextureRect").hide()
	_legend = _label(rail,Vector2(28,10),Vector2(102,16),11)
	_waves.adventure_wave_started.connect(_announce)
	_announce(_waves.curr_wave+1)

## [param x]、[param y] 表示左上角，按 [param w] 和 [param h] 读取不越界的图样。
func _cut(x: int, y: int, w: int, h: int) -> AtlasTexture:
	var image := AtlasTexture.new() # AtlasTexture 限制跨区采样。
	image.atlas = ICONS
	image.region = Rect2(x,y,w,h)
	image.filter_clip = true
	return image

## 重建旗帜时，只有 [param child] 是原生分段标记才更新。
func _new_flag(child: Node) -> void:
	if child is FlagProgressBarFlag:
		_flag(child)

## [param flag] 的杆和旗是两个独立零件，抬起时只升旗。
func _flag(flag: FlagProgressBarFlag) -> void:
	flag.get_node(^"Pole").texture = _cut(0,48,25,25)
	flag.get_node(^"Flag").texture = _cut(32,48,25,25)

## 在 [param wave] 广播后更新印刷式读数；第一波进场前不把零当成波号。
func _announce(wave: int) -> void:
	_legend.text = "%02d  /  %02d"%[maxi(1,wave),_waves.max_wave]

## 把 [param label] 的文字改成 [param px] 号、[param color] 油墨，禁用原界面荧光阴影。
func _ink(label: Label, px: int, color: Color) -> void:
	label.add_theme_font_override(&"font",Art.TYPE)
	label.add_theme_font_size_override(&"font_size",px)
	label.add_theme_color_override(&"font_color",color)
	label.add_theme_color_override(&"font_outline_color",Art.INK)
	label.add_theme_color_override(&"font_shadow_color",Color.TRANSPARENT)
	label.add_theme_constant_override(&"shadow_outline_size",0)
	label.add_theme_constant_override(&"outline_size",0)

## 在 [param parent] 的 [param pos] 处排版 [param size] 的居中字样，指定 [param px] 号字。文字不吞输入。
func _label(parent: Node, pos: Vector2, size: Vector2, px: int) -> Label:
	var label := Label.new() # 新增字样不参与父控件焦点管理。
	label.position = pos
	label.size = size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink(label,px,Art.GOLD)
	parent.add_child(label)
	return label

## 只为 [param child] 中夜场的选卡说明及正式续场弹窗更换底纸，等原控件完成布局。
func _maybe_offer(child: Node) -> void:
	if child is AdventureJourneyTip and child._step == "guide_night":
		_print_notice.call_deferred(child)
	elif child is Question and is_instance_valid(_game.adventure_continuation) and _game.adventure_continuation.dialog==child:
		child.ready.connect(_print_ticket.bind(child),CONNECT_ONE_SHOT)

## 夜场说明 [param tip] 排在对手脚下的栏板，保留原文、关闭热区和档案阅读状态。
func _print_notice(tip: AdventureJourneyTip) -> void:
	if not is_instance_valid(tip) or not is_instance_valid(tip._label):
		return
	tip.bottom_anchor = Vector2(731,585)
	var paper := StyleBoxFlat.new() # 隔着栏板仍清晰的深色票纸。
	paper.bg_color = Color("301224fa")
	paper.border_color = Color("dd9c58")
	paper.set_border_width_all(2)
	paper.set_corner_radius_all(7)
	paper.content_margin_left = 15
	paper.content_margin_right = 8
	paper.content_margin_top = 6
	paper.content_margin_bottom = 6
	tip.add_theme_stylebox_override(&"panel",paper)
	tip._label.add_theme_font_size_override(&"font_size",17)
	tip._label.add_theme_color_override(&"font_color",Art.IVORY)
	tip.reset_size()

## 保留 [param dialog] 的原提示、动效和交互；不把错误信息、物品名盖在装饰下面。
func _print_ticket(dialog: Question) -> void:
	var sheet := dialog._canvas # 采用问询画布的真实尺寸和关闭流程。
	if not is_instance_valid(sheet) or dialog.design_size()!=Vector2(620,280) or dialog._message.length()>44:
		return
	for node: Node in sheet.get_children(): # 只处理这张票的现有控件。
		if node is NinePatchRect:
			node.hide()
		elif node is Label:
			# 钥匙名需要全字库，保留原字体。
			node.position = Vector2(72,87)
			node.size = Vector2(476,89)
			node.add_theme_font_size_override(&"font_size",21)
			node.add_theme_color_override(&"font_color",Art.IVORY)
			node.add_theme_constant_override(&"outline_size",0)
		elif node is Button:
			_action(node,node==dialog._confirm_button)
		elif node is TextureButton:
			var close := _cut(96,48,40,40) # 不改变关闭控件的命中区域。
			node.texture_normal = close
			node.texture_hover = close
			node.texture_pressed = close
	var stock := TextureRect.new() # 不改原库存界面的九宫格引用。
	stock.texture = ADMIT
	stock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(stock)
	sheet.move_child(stock,0)
	var title := _label(sheet,Vector2(222,33),Vector2(176,47),27) # 节目单题签。
	title.text = "深 夜 加 演"

## [param button] 是原生确认或取消，[param proceed] 区分朱红确认与墨蓝退场，保留键盘焦点轮廓。
func _action(button: Button, proceed: bool) -> void:
	button.add_theme_font_override(&"font",Art.TYPE)
	button.add_theme_font_size_override(&"font_size",23)
	button.add_theme_constant_override(&"outline_size",0)
	for key: StringName in [&"normal",&"hover",&"pressed",&"disabled",&"focus"]: # 不覆盖按下、禁用和选中差异。
		var style := StyleBoxFlat.new() # 原按钮和焦点位置保持不动。
		style.bg_color = Color("9a1e44") if proceed else Color("232036")
		if key==&"hover":
			style.bg_color = style.bg_color.lightened(0.14)
		elif key in [&"pressed",&"disabled"]:
			style.bg_color = style.bg_color.darkened(0.27)
		elif key==&"focus":
			style.draw_center = false
			style.set_expand_margin_all(3.0)
		style.set_corner_radius_all(7)
		style.set_border_width_all(2 if key==&"focus" else 1)
		style.border_color = Art.GOLD if key in [&"focus",&"hover"] else Color("cf955d")
		button.add_theme_stylebox_override(key,style)
