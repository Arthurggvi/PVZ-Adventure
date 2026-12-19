## 终局的木桌陈列。绘制实体落点、分数刻度和实际入账的奖品。
extends Control

## 墨印、奖品、导航全部建好后才能在桌上播放；构建期间不会移交输入。
signal assembled

## 只查询已有物件的正式画稿。
const ItemArt := preload("res://scripts/adventure/ui/inventory_item_art.gd")
## 主数字使用温室桌同一字面，字色取旧铜高光。
const GOLD := Color("ffe5a3")
## 四枚分数印件的玩家可识别名称。
const SOURCES := ["进度","构筑","击破","战绩"]
## 三档生长剂由绿、蓝和紫光区分，同时保留原道具图案。
const REWARD_COLORS := [Color("eec679"),Color("a7cf86"),Color("86bbd3"),Color("c2a6e8")]
## 主分数计数的视觉轴。
const SCORE_CENTER := Vector2(960,343)
## 所有滚筒沿同一个数字基线，按分数位数定时收住。
const FIRST_DIGIT_LOCK := .23
## 个位起向左逐格停止，间隔为真实秒。
const DIGIT_INTERVAL := .115
## 分数印件下缘到奖品上缘之间保留独立呼吸带。
const CHIP_Y := 509.0
## 未获得奖励时也要保持按钮和计分留白平衡。
var _reward_count: int
## 滚动数字和右侧的单位一起做最终落点。
var _digits: Control
## 大字只展示从权威数值计算出的整数。
var _score: Label
## 与数字边缘一起移动的单位。
var _unit: Label
## 滚筒和逗号共享原数字中心，收分前不绘制。
var _reels: Control
## 从个位向高位保存每个小裁剪窗口的两个字形。
var _wheels: Array[Dictionary] = []
## 仅真实破纪录时才构造的压印。
var _record: Control
## 依索引保留四枚评分来源印件。
var _chips: Array[Control] = []
## 实际奖品按揭晓顺序索引，不为零数量预留物件位。
var _prizes: Array[Control] = []
## 操作在演出完成后一起入场。
var _actions: Control
## 只展示真实故障或返回失败的信息。
var _notice: Label
## 一枚飞向主数字的计分光屑，不持有单独粒子系统。
var _trail: TextureRect
## 背光随总分落章短暂抬升。
var _halo: TextureRect
## 当前页的软阴影共用一张图。
var _shadow: Texture2D
## 所有光晕共享同一张渐变，只以各物件的颜色上色。
var _light_texture: GradientTexture2D
## 衬线字体的数字等宽，按字符数缓存当前演出中出现过的宽度。
var _number_widths: Dictionary = {}
## 结算结构只搭建一次，进入首拍前完成。
var is_assembled: bool = false
## 在分帧创建控件时保留可能收到的首个错误反馈。
var _pending_notice: String = ""

## [param state] 已冻结终局，[param beats] 四项实际显示增量，[param goods] 已获得奖励，
## [param record] 是否真正破纪录，[param from_abandon] 是否回到原大厅，[param request] 现有导航。
func setup(state: RiftRunState, beats: Array[int], goods: Array[Dictionary], record: bool, from_abandon: bool, request: Callable) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = RiftRouteConfig.DESIGN
	# 桌面与相片已经可画。趁遮幕/叠化把字体、印件及奖品分帧准备。
	await get_tree().process_frame
	if not is_inside_tree(): return
	_shadow = RiftRouteConfig.texture("shadow")
	_light_texture = _make_light()
	_reward_count = goods.size()
	_halo = picture(self,_light_texture,Rect2(416,68,1088,576))
	_halo.modulate = Color(Color("d8b86f"),.18)

	var heading: Label = caption(self,"旅途终结",Rect2(119,91,310,67),53,Color("e4e6d8")) # 每页只有一处标题。
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var info: String = "%d 层" % int(state.data.floor) # 关卡进度沿用选关里短读数。
	var floor_label: Label = caption(self,info,Rect2(1450,108,114,43),28,Color("d0d4c3"))
	floor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_glyph(self,"speed",Rect2(1603,115,26,26),Color("b5bba8"))
	caption(self,RiftSettlementPanel.duration(int(state.data.payout_receipt.get("elapsed_ms",0))),Rect2(1637,108,157,43),28,Color("d0d4c3"))

	_digits = Control.new()
	_digits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_digits.position = SCORE_CENTER
	add_child(_digits)
	_score = caption(_digits,"0",Rect2(-602,-125,1204,245),185,GOLD)
	_score.add_theme_color_override("font_shadow_color",Color("171a13dc"))
	_score.add_theme_constant_override("shadow_offset_y",5)
	_unit = caption(_digits,"分",Rect2(0,39,53,45),30,Color("cbb686"))
	show_score(0)
	if record:
		_make_record()
	await get_tree().process_frame
	if not is_inside_tree(): return
	_make_reels(int(state.data.payout_receipt.get("score",0)))

	for index: int in beats.size(): # 顺序与权威公式的四项结构一致。
		if index%2==0:
			await get_tree().process_frame
			if not is_inside_tree(): return
		_make_chip(index,beats[index])
	_trail = picture(self,_light_texture,Rect2(0,0,30,30))
	_trail.modulate = GOLD
	_trail.hide()
	for index: int in goods.size(): # 按真实个数排列同一排托台。
		await get_tree().process_frame
		if not is_inside_tree(): return
		_make_prize(goods[index],index)
	await get_tree().process_frame
	if not is_inside_tree(): return
	_make_actions(from_abandon,request)
	notice(_pending_notice)
	is_assembled = true
	assembled.emit()

## 生成一次小尺寸软光图，供舞台所有光位共用。
func _make_light() -> GradientTexture2D:
	var ramp := Gradient.new() # 半径内亮芯和边缘各用一个软过渡。
	ramp.offsets = PackedFloat32Array([0.0,.35,.72,1.0])
	ramp.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.55),Color(1,1,1,.09),Color(1,1,1,0)])
	var glow := GradientTexture2D.new() # 缩放由使用者的矩形决定。
	glow.width = 128
	glow.height = 128
	glow.gradient = ramp
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(.5,.5)
	glow.fill_to = Vector2(1,.5)
	return glow

## [param parent] 所在物件，[param art] 正式材质，[param bounds] 贴图框。光影不遮挡热区。
static func picture(parent: Control, art: Texture2D, bounds: Rect2) -> TextureRect:
	var photo := TextureRect.new() # 所在物件的 GPU 贴图层。
	photo.texture = art
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_SCALE
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.position = bounds.position
	photo.size = bounds.size
	parent.add_child(photo)
	return photo

## [param parent] 所在物件，[param title] 短文字，[param bounds] 设计坐标，
## [param points] 字号，[param ink] 受光字色。返回原生可访问标签。
static func caption(parent: Control, title: String, bounds: Rect2, points: int, ink: Color) -> Label:
	var label: Label = RiftRouteConfig.caption(parent,title,bounds.position,bounds.size,points) # 与路线共用字体。
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color",ink)
	return label

## [param parent] 所在物件，[param kind] 共用图标键，[param bounds] 设计坐标，[param ink] 笔画受光色。
func _glyph(parent: Control, kind: String, bounds: Rect2, ink: Color) -> void:
	var icon := RiftAssemblyGlyph.icon(parent,kind,bounds.size.x) # 容量与战场使用同一轮廓。
	icon.tint = ink
	icon.position = bounds.position
	icon.size = bounds.size

## [param fill] 部件材质，[param rim] 银铜边，[param radius] 圆角，[param depth] 设计像素的厚度。
func _trim(fill: Color, rim: Color, radius: int, depth: int) -> StyleBoxFlat:
	var bevel := StyleBoxFlat.new() # 分数印件、奖牌、按钮使用同一倒角尺度。
	bevel.bg_color = fill
	bevel.set_corner_radius_all(radius)
	bevel.set_border_width_all(1)
	bevel.border_color = rim
	bevel.shadow_color = Color("10130eba")
	bevel.shadow_size = depth
	bevel.shadow_offset = Vector2(1,depth)
	return bevel

## [param parent] 组件父节点，[param bounds] 材质尺寸，[param bevel] 公用倒角。
func _plate(parent: Control, bounds: Rect2, bevel: StyleBoxFlat) -> Panel:
	var panel := Panel.new() # 保持可用按钮和只读内容的命中层独立。
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = bounds.position
	panel.size = bounds.size
	panel.add_theme_stylebox_override("panel",bevel)
	parent.add_child(panel)
	return panel

## 破纪录的短印叠在主数字右上方，避开全范围位数。
func _make_record() -> void:
	_record = _plate(self,Rect2(1165,205,167,55),_trim(Color("485447"),Color("daba7f"),5,5))
	_record.pivot_offset = _record.size*.5
	_record.rotation = -.075
	caption(_record,"新纪录",Rect2(0,0,167,55),28,Color("fff1c1"))
	_record.hide()

## [param index] 来源序号，[param delta] 非负/负分均按最终可见实际贡献显示。
func _make_chip(index: int, delta: int) -> void:
	var ink: Color = Color("e6a58f") if delta<0 else (GOLD if delta>0 else Color("a9b19f")) # 负分还以减号区分。
	var chip: Panel = _plate(self,Rect2(chip_rest(index),Vector2(164,84)),_trim(Color("222c24"),Color("6e7560"),8,6)) # 镌入独立的小铜签。
	chip.pivot_offset = chip.size*.5
	chip.rotation = (index-1.5)*.018
	chip.mouse_filter = Control.MOUSE_FILTER_PASS
	chip.tooltip_text = "%s   %s" % [SOURCES[index],_signed(delta)]
	chip.accessibility_name = chip.tooltip_text
	_plate(chip,Rect2(5,5,154,72),_trim(Color("00000000"),Color("a9ac8523"),5,0))
	if index==0:
		picture(chip,RiftRouteConfig.icon("journey"),Rect2(15,23,34,34)).modulate = ink
	else:
		_glyph(chip,["capacity","damage","defense"][index-1],Rect2(16,24,33,33),ink)
	caption(chip,_signed(delta),Rect2(55,12,96,56),34,ink)
	chip.hide()
	_chips.append(chip)

## [param delta] 四项加总所用的可见整数。减号用衬线字面中的一致符号。
func _signed(delta: int) -> String:
	if delta==0:
		return "0"
	return ("−" if delta<0 else "+")+_group(absi(delta))

## [param item] 入账快照中的名称、数量和等级，[param index] 实物揭晓顺序。
func _make_prize(item: Dictionary, index: int) -> void:
	var tier: int = int(item.tier) # 金币为零，玻璃瓶从一级开始逐档升色。
	var hue: Color = REWARD_COLORS[tier] # 台灯和奖品一一对应。
	var display := Control.new() # 每份奖品的接触阴影、光与铭牌一起入场。
	display.mouse_filter = Control.MOUSE_FILTER_PASS
	display.size = Vector2(218,223)
	display.position = Vector2(960+(index-(_reward_count-1)*.5)*226-109,691)
	display.pivot_offset = Vector2(109,178)
	display.tooltip_text = "%s   ×%s" % [str(item.name),_group(int(item.amount))]
	display.accessibility_name = display.tooltip_text
	add_child(display)
	display.draw.connect(_draw_dais.bind(display,hue))
	picture(display,_light_texture,Rect2(1,-22,216,192)).modulate = Color(hue,.48)
	var uri: String = prize_art(tier) # 物品使用游戏内本来形状。
	var art: Texture2D = load(uri) as Texture2D if not uri.is_empty() else null # 缺图时仍然显示实际数量和通用标志。
	if art!=null:
		var icon: TextureRect = picture(display,art,Rect2(39,0,140,147)) # 保留道具画稿原始比例。
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	else:
		_glyph(display,"economy",Rect2(71,33,76,76),hue)
	_plate(display,Rect2(38,154,142,48),_trim(Color("222a23"),Color(hue,.54),8,4))
	caption(display,("×" if tier>0 else "+")+_group(int(item.amount)),Rect2(38,154,142,46),35,hue.lightened(.22))
	display.hide()
	_prizes.append(display)

## [param tier] 金币为零、三档生长剂为一至三。预热和陈列查询同一张物件图。
static func prize_art(tier: int) -> String:
	return "res://assets/adventure/ui/player/icons/coin_badge.png" if tier==0 else ItemArt.icon_uri("growth_agent_lv%d"%tier)

## [param display] 实物本地坐标系，[param hue] 当前台灯色。画承重台、椭圆倒角和边缘亮面。
func _draw_dais(display: Control, hue: Color) -> void:
	if _shadow!=null:
		display.draw_texture_rect(_shadow,Rect2(3,118,212,87),false,Color(0,0,0,.85))
	display.draw_set_transform(Vector2(109,155),0,Vector2(1,.25))
	display.draw_circle(Vector2(0,23),88,Color("151b16"),true,-1,true)
	display.draw_circle(Vector2.ZERO,88,Color("393f30"),true,-1,true)
	display.draw_arc(Vector2.ZERO,86,0,TAU,64,Color(hue,.58),2.2,true)
	display.draw_arc(Vector2.ZERO,73,0,TAU,60,Color(hue,.25),2.0,true)
	display.draw_set_transform(Vector2.ZERO)

## [param from_abandon] 大厅已经存在，[param request] 使用原有场景控制进行返回或重开。
func _make_actions(from_abandon: bool, request: Callable) -> void:
	_actions = Control.new()
	_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_actions.position.y = 959.0 if _reward_count>0 else 801.0
	add_child(_actions)
	var main: Button = _button(Global.localization.revision_text("ui.rift.ui.production.rift_final_display._make_actions", "返回大厅   →") if from_abandon else Global.localization.revision_text("ui.rift.ui.production.rift_final_display._make_actions", "再次启程   →"),
		"return_abandon" if from_abandon else "restart",748 if from_abandon else 981,424 if from_abandon else 294,true,request) # 主操作的视觉重量最大。
	if not from_abandon:
		_button(Global.localization.revision_text("ui.rift.ui.production.rift_final_display._make_actions", "‹   返回城镇"),"exit",645,294,false,request)
	_notice = caption(_actions,"",Rect2(436,-48,1048,44),24,Color("e8b9a0"))
	_notice.hide()
	main.focus_neighbor_left = main.get_path_to(_actions.get_child(1)) if not from_abandon else NodePath()
	_actions.hide()

## [param title] 操作文字，[param command] 请求键，[param x] 起点，[param width] 热区宽度，
## [param primary] 是否主操作，[param request] 操作发射器。
func _button(title: String, command: String, x: float, width: float, primary: bool, request: Callable) -> Button:
	var button := Button.new() # 使用原生焦点和键盘激活。
	button.text = title
	button.position = Vector2(x,0)
	button.size = Vector2(width,63)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font",RiftRouteConfig.font())
	button.add_theme_font_size_override("font_size",29)
	button.add_theme_color_override("font_color",Color("e8e7d2"))
	button.add_theme_stylebox_override("normal",_trim(Color("354437") if primary else Color("1a211cc9"),Color("a7a286") if primary else Color("77806e"),8,5))
	button.add_theme_stylebox_override("hover",_trim(Color("485f49"),Color("f2d399"),8,6))
	button.add_theme_stylebox_override("pressed",_trim(Color("29352b"),Color("a6bc99"),8,2))
	button.add_theme_stylebox_override("focus",_trim(Color.TRANSPARENT,Color("f1d7a5"),8,0))
	button.pressed.connect(request.bind(command,"",{}))
	_actions.add_child(button)
	return button

## [param details] 仅非空的真实错误在操作旁显示。
func notice(details: String) -> void:
	_pending_notice = details
	if not is_instance_valid(_notice): return
	_notice.text = details
	_notice.visible = not details.is_empty()

## [param value] 当前计数或最终真值。数字千分位提高大分读速。
func show_score(value: int) -> void:
	_score.text = _group(value)
	var digits: int = _score.text.length() # 分隔符只在增加位数时出现。
	if not _number_widths.has(digits):
		_number_widths[digits] = _score.get_theme_font("font").get_string_size(_score.text,HORIZONTAL_ALIGNMENT_LEFT,-1.0,185).x
	_unit.position.x = float(_number_widths[digits])*.5+18.0

## [param value] 最终总分。提前建好各列，滚动时只替换两个字形和偏移。
func _make_reels(value: int) -> void:
	_reels = Control.new()
	_reels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_digits.add_child(_reels)
	var text: String = _group(value) # 位置保留千分位，只有数字翻动。
	var face: Font = _score.get_theme_font("font") # 与落定的主字精确对齐。
	var total: float = face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,185).x # 大数字的总宽度。
	var left: float = -total*.5 # 从最左侧排到个位。
	for index: int in text.length(): # 遍历显示列，逗号没有音符或滚动。
		var symbol: String = text[index] # 单个数字或分隔符。
		var width: float = face.get_string_size(symbol,HORIZONTAL_ALIGNMENT_LEFT,-1,185).x # 仅在准备帧测量字宽。
		if symbol==",":
			caption(_reels,symbol,Rect2(left,-125,width,245),185,GOLD)
		else:
			var port := Control.new() # 独立窗口保证相邻滚筒不会互相遮挡。
			port.position = Vector2(left,-116)
			port.size = Vector2(width,230)
			port.clip_contents = true
			port.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_reels.add_child(port)
			var current: Label = caption(port,symbol,Rect2(0,-9,width,245),185,GOLD) # 当前滚过窗口中心的字。
			var following: Label = caption(port,"",Rect2(0,164,width,245),185,GOLD) # 紧跟在下方的下一格。
			for label: Label in [current,following]: # 延用静态总分的阴影高度。
				label.add_theme_color_override("font_shadow_color",Color("171a13dc"))
				label.add_theme_constant_override("shadow_offset_y",5)
			_wheels.push_front({"current":current,"following":following,"target":int(symbol)})
		left += width
	_reels.hide()

## [param preceding] 刚显示的累计分。将其逐列接到滚筒并返回锁分总时长。
func begin_digit_lock(preceding: int) -> float:
	var digits: String = str(preceding) # 从个位取当前字形，首次滚动没有数值跳切。
	for index: int in _wheels.size(): # 由低位向高位对齐。
		var at: int = digits.length()-1-index # 当前屏幕与最终分可能跨越一个千分位。
		var initial: int = int(digits[at]) if at>=0 else 0 # 新出现的高位从零起轮转。
		var wheel: Dictionary = _wheels[index] # 滚动格数保证起点、终点同时精确。
		wheel["travel"] = 10+10*index+posmod(int(wheel.target)-initial,10)
	_score.hide()
	_reels.show()
	roll_digits(0.0)
	return FIRST_DIGIT_LOCK+(_wheels.size()-1)*DIGIT_INTERVAL+.042

## [param elapsed] 收分起点之后的真实秒。返回已落定的位数，个位一定先停。
func roll_digits(elapsed: float) -> int:
	var stopped: int = 0 # 用实际跨过的落点触发每个独立音符。
	for index: int in _wheels.size(): # 个位、十位、百位依次完成。
		var wheel: Dictionary = _wheels[index] # 当前一列的目标和现有节点。
		var current: Label = wheel.current # 滚入或停在基线。
		var following: Label = wheel.following # 从下侧滑来的字形。
		var end: float = FIRST_DIGIT_LOCK+index*DIGIT_INTERVAL # 高位拥有略长减速距离。
		var remaining: float = maxf(0.0,1.0-elapsed/end) # 到达这一列的机械止点前保持高速。
		var offset: float = float(wheel.target)-float(wheel.travel)*pow(remaining,1.55) # 连续滚到应有的最终数字。
		var whole: int = floori(offset) # 当前画面上的完整字格。
		var y: float = -9.0-(offset-float(whole))*173.0 # 相邻两格保留连续的纵向位移。
		current.text = str(posmod(whole,10))
		current.position.y = y
		if remaining>0:
			following.text = str(posmod(whole+1,10))
			following.position.y = y+173.0
		else:
			stopped += 1
		following.visible = remaining>0
	return stopped

## [param score] 已冻结的总分。快进和完整滚字都回到同一个可访问静态字面。
func finish_digit_lock(score: int) -> void:
	_reels.hide()
	show_score(score)
	_score.show()

## [param value] 分数或金币。保持与动画范围一致的整数格式。
func _group(value: int) -> String:
	var formatted: String = str(value) # 从个位往左分隔，保留金币完整位数。
	var mark: int = formatted.length()-3 # 首个可能的千分位。
	while mark>0:
		formatted = formatted.insert(mark,",")
		mark -= 3
	return formatted

## [param index] 当前评分来源。返回其独立印件供时间轴落桌。
func chip(index: int) -> Control:
	return _chips[index]

## [param index] 当前评分来源。提供印件起落共享的木桌落点。
static func chip_rest(index: int) -> Vector2:
	return Vector2(960+(index-1.5)*186-82,CHIP_Y)

## [param index] 当前实物。返回可定位的同一件展品。
func prize(index: int) -> Control:
	return _prizes[index]

## [param index] 起始印件，[param weight] 飞过的比例。抵达数字后自行隐藏。
func trail(index: int, weight: float) -> void:
	var start: Vector2 = chip(index).position+Vector2(82,30) # 从该枚刻印收光。
	var finish: Vector2 = SCORE_CENTER+Vector2((index-1.5)*20,72) # 各束在数字底部会合。
	var mid: Vector2 = Vector2(start.x,421) # 弧线前半轻轻抬起，停在主数字的光面。
	_trail.position = start.bezier_interpolate(mid,finish+Vector2(0,24),finish,weight)-Vector2(15,15)
	_trail.modulate.a = sin(weight*PI)*.88
	_trail.visible = weight>0.0 and weight<1.0

## 数字后方用压印弧纹衔接路线牌。纹样不参与输入和逐帧动画。
func _draw() -> void:
	var ink := Color("a294692f") # 暗刻痕只在桌面受侧光时出现。
	draw_set_transform(SCORE_CENTER+Vector2(0,-3),0,Vector2(1,.62))
	for radius: float in [264.0,278.0]: # 两道不闭合的铜刻线为主数字留出横向空间。
		draw_arc(Vector2.ZERO,radius,deg_to_rad(205),deg_to_rad(335),50,ink,1.4,true)
		draw_arc(Vector2.ZERO,radius,deg_to_rad(25),deg_to_rad(155),50,ink,1.4,true)
	draw_set_transform(Vector2.ZERO)
	for side: int in [-1,1]: # 左右各一枚菱形定位与印面相同。
		var at := SCORE_CENTER+Vector2(294*side,0) # 与数字字面错开。
		draw_colored_polygon(PackedVector2Array([at+Vector2(0,-6),at+Vector2(6,0),at+Vector2(0,6),at-Vector2(6,0)]),ink)
