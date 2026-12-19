## 把两张书页排成一份常驻墨版。每本被检视的书只在印文变更时绘制一次，弯页只读纸面 UV。
extends SubViewport

## 本地化仅用于展示，不改写原始身份及规则。
const RiftText = preload("res://scripts/localization/rift_text.gd")

## 当前印文已进入 GPU 纹理，便于书页安全接入初次的墨版。
signal rendered

## 单页与实体 2.18 × 3.10 纸片同宽高比，像素用于中文字体排印。
const PAGE:=Vector2i(448,640)
## 正文与标题的墨色。
const INK:=Color("282124")
## 章名、条件与重点数值的朱砂印色。
const RED:=Color("7e3040")
## 辅助信息与等级的次级墨色。
const SMALL_INK:=Color("62534b")
## 书口的装订边不进入版心，横向量以单页像素计。
const MARGIN: float=61.
## 两道导线之间留给正文的宽度。
const COLUMN: float=326.
## 与富文本采用相同的断行方式，支持长中文词条。
const BREAKS: int=TextServer.BREAK_MANDATORY|TextServer.BREAK_WORD_BOUND|TextServer.BREAK_ADAPTIVE|TextServer.BREAK_TRIM_START_EDGE_SPACES|TextServer.BREAK_TRIM_END_EDGE_SPACES
## 确有数值的单位与前缀，匹配的文字仍由目录提供。
const VALUE_PATTERN: String="[+×−-]?[0-9]+(?:\\.[0-9]+)?(?:%|％|秒|点|颗|格|次|段|株|阳光)?"

## 当前页版已有第一帧，开启中不再改变字形的可见性。
var has_ink: bool=false
## 通过单个画布绘制满白纸版，白色在 3D 页面上保持无墨。
var _plate:=Node2D.new()
## 真正排过版的正文节点，可只替换印文。
var _effect:RichTextLabel
## 在该墨版存活期间保留同一套字形，避免画布命令失去它引用的字形纹理。
var _fonts:Dictionary={}
## 当前书目的正式展示资料。
var _content:Dictionary
## 当前准备的排版版本，防止上一份印样完成时覆盖新书目。
var _version:int=0

## 一份墨版纹理约 2.2 MiB，没有三维缓冲或逐帧更新。
func _ready()->void:
	size=Vector2i(PAGE.x*2,PAGE.y)
	disable_3d=true
	gui_disable_input=true
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(_plate)
	_plate.draw.connect(_draw_plate)

## [param facts] 当前书目。原生详情明确分开的触发才单列，其余规则由目录正文承载。
static func trigger_for(facts:Dictionary)->String:
	var info:Dictionary=facts.get("hover",{}) # 部分固定词条的快捷分类是总括。
	var trigger:String=str(info.get("trigger","")) # 直接取真实触发说明。
	return RiftText.trigger(trigger) if bool(info.get("separate_trigger",false)) and trigger!="效果" else ""

## [param facts] 可实际阅读的书目；同一张纸按最新正文重印。
func typeset(facts:Dictionary)->void:
	var info:Dictionary=facts.get("hover",{}) # 实际类别、安装条件和计算描述都来自读卡投影。
	var affixes:Array=facts.get("affixes",[]) # 兼容只给一个旧式词条的书样。
	var entry:Dictionary=affixes.front() if not affixes.is_empty() else {} # 真正的已注册印章资料。
	var tier:int=clampi(int(facts.get("rarity",0)),0,RiftRarity.LABELS.size()-1) # 不从效果计算第二套稀有度。
	var constraints:=PackedStringArray() # 限制专门写明适用基座，弹药依然按词条原规则。
	var slots:int=int(info.get("min_slots",0)) # 合法基座必须满足最低实有槽数。
	if slots>0: constraints.append("基座至少 %d 个弹槽"%slots)
	if bool(info.get("ordered",false)): constraints.append("基座须为串行或并发发射")
	_content={
		"title":RiftText.affix_field(info, "name") if info.has("name") else str(entry.get("title",facts.get("title",""))),
		"category":RiftText.affix_field(info, "category") if info.has("category") else str(RiftAssemblyAffix.CATEGORIES.get(entry.get("category",""),"")),
		"rarity":RiftAssemblyTheme.rarity(RiftRarity.MINIMUMS[tier]),
		"quality":RiftText.affix_field(info, "grade"),
		"usage":RiftText.affix_field(info, "targets"),
		"constraints":constraints,
		"trigger":trigger_for(facts),
		"effect":(RiftText.affix_field(info, "plain") if info.has("plain") else str(entry.get("detail",facts.get("detail","")))).replace("；","\n"),
	}
	if is_instance_valid(_effect):
		_plate.remove_child(_effect)
		_effect.queue_free()
	_effect=_paragraph(_content.effect,254. if not str(_content.trigger).is_empty() else 128.)
	_plate.queue_redraw()
	render_target_update_mode=SubViewport.UPDATE_ONCE
	_version+=1
	_publish(_version)

## [param version] 此次重印的编号。等待画布已绘制，首帧不取样尚未填白的纹理。
func _publish(version:int)->void:
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or version!=_version: return
	has_ink=true
	rendered.emit()

## 绘制真实文档的版心、两栏和分类章框；章的分类图样由纸面上的独立墨层取样。
func _draw_plate()->void:
	_plate.draw_rect(Rect2(Vector2.ZERO,Vector2(size)),Color.WHITE)
	var right:=float(PAGE.x) # 右页与左页返回同一张纹理，页间不含装饰性拼缝。
	var thin:=Color("b5a083") # 传统排印的细栏线，用于切分题名与资料。
	var wash:=Color("f5ece8") # 只用于有明确触发时机的规则栏。
	_print(_content.category,Vector2(MARGIN,70),COLUMN,22,650,RED)
	_print(_content.rarity,Vector2(MARGIN,70),COLUMN,20,590,SMALL_INK,true)
	_plate.draw_line(Vector2(MARGIN,87),Vector2(MARGIN+COLUMN,87),thin,1.25,true)
	_plate.draw_line(Vector2(MARGIN,87),Vector2(MARGIN+34,87),RED,2.,true)
	_print(_content.title,Vector2(MARGIN-2,166),COLUMN+4.,63,735,INK)
	_print(_content.quality,Vector2(MARGIN,214),COLUMN,23,590,SMALL_INK)
	var mark:=Vector2(PAGE.x*.5,326.) # 与着色器里的左页章位重合。
	_plate.draw_circle(mark,75.,Color("f5eee0"),true,-1.,true)
	_plate.draw_arc(mark,75.,0.,TAU,72,thin,1.5,true)
	_plate.draw_arc(mark,64.,-.10,TAU-.10,68,Color("c6b694"),1.,true)
	for angle:float in [0.,PI*.5,PI,PI*1.5]: # 章沿留白处的印刷十字定位点。
		var axis:=Vector2.from_angle(angle) # 划线方向朝印章边缘。
		_plate.draw_line(mark+axis*72.,mark+axis*83.,RED,1.25,true)
	_plate.draw_line(Vector2(MARGIN,435),Vector2(MARGIN+COLUMN,435),thin,1.25,true)
	if not str(_content.usage).is_empty():
		_print("适用对象",Vector2(MARGIN,485),126.,22,650,RED)
		_print(_content.usage,Vector2(MARGIN+124,485),COLUMN-124.,28,590,INK)
	for i:int in _content.constraints.size(): # 两条限制进入同一正文网格，清楚标出是基座条件。
		_print(_content.constraints[i],Vector2(MARGIN,526.+33.*i),COLUMN,22,590,SMALL_INK)
	_print("附魔效果",Vector2(right+MARGIN,73),COLUMN,34,735,INK)
	_plate.draw_line(Vector2(right+MARGIN,98),Vector2(right+MARGIN+COLUMN,98),thin,1.25,true)
	if str(_content.trigger).is_empty(): return
	_plate.draw_rect(Rect2(right+MARGIN,120.,COLUMN,88.),wash)
	_plate.draw_line(Vector2(right+MARGIN,120),Vector2(right+MARGIN,208),RED,2.1,true)
	_print("触发时机",Vector2(right+MARGIN+14.,151.),COLUMN-28.,20,650,RED)
	_print(_content.trigger,Vector2(right+MARGIN+14.,190.),COLUMN-28.,27,650,INK)
	_print("结算规则",Vector2(right+MARGIN,244.),COLUMN,20,650,RED)

## [param weight] 该纸本实际使用的字重。当前排版所用字形随印件保留到离场。
func _font(weight:int)->Font:
	if not _fonts.has(weight): _fonts[weight]=RiftPhysicalInk.folio_font(weight)
	return _fonts[weight]

## [param text] 单行文字，[param anchor] 版心左侧基线，[param width] 可用像素宽度，[param nominal] 首选字号。
## [param weight] 真实可变字重，[param color] 墨色，[param align_right] 是否使用右齐标识。
func _print(text:String,anchor:Vector2,width:float,nominal:int,weight:int,color:Color,align_right:bool=false)->void:
	if text.is_empty(): return
	var font:=_font(weight) # 标题与章名用同一骨架的真实不同字重。
	var size_px:int=nominal # 先试读本段完整宽度，字号由实际字形收束。
	var glyphs:float=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,nominal).x # 包含标点和拉丁数字的字距。
	if glyphs>width: size_px=maxi(15,floori(nominal*width/glyphs))
	_plate.draw_string(font,anchor,text,HORIZONTAL_ALIGNMENT_RIGHT if align_right else HORIZONTAL_ALIGNMENT_LEFT,width,size_px,color)

## [param text] 当前真实效果，[param top] 正文的起版位置。数值独立采用朱砂墨与稍高字重。
func _paragraph(text:String,top:float)->RichTextLabel:
	var label:=RichTextLabel.new() # 只进入墨版画布，不出现在可交互的界面树。
	var regular:=_font(555) # 正文用略厚的宋体，手持远看仍保留笔画。
	var figures:=_font(735) # 把当前数值作为排印强调，含义由原描述提供。
	var available:float=585.-top # 页末留出装订和纸角，不挤断行。
	var fontsize:int=_body_size(text,regular,available) # 根据真实断行留出版心，尽量不把孤字落在最后一行。
	label.position=Vector2(PAGE.x+MARGIN,top)
	label.size=Vector2(COLUMN,available)
	label.scroll_active=false
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.language="zh_CN"
	label.add_theme_font_override("normal_font",regular)
	label.add_theme_font_size_override("normal_font_size",fontsize)
	label.add_theme_constant_override("line_separation",roundi(fontsize*.27))
	label.add_theme_color_override("default_color",INK)
	_plate.add_child(label)
	var number:=RegEx.create_from_string(VALUE_PATTERN) # 只改变目录当前已打印的数字与单位样式。
	var cursor:int=0 # 上一个登记数值之后的原文位置。
	for match_value:RegExMatch in number.search_all(text): # 完整保留触发、条件、收益与代价的文字顺序。
		label.add_text(text.substr(cursor,match_value.get_start()-cursor))
		label.push_color(RED)
		label.push_font(figures)
		label.add_text(match_value.get_string())
		label.pop()
		label.pop()
		cursor=match_value.get_end()
	label.add_text(text.substr(cursor))
	return label


## [param text] 正文，[param face] 正文的活字，[param available] 到纸边留白前的高度，单位像素。
func _body_size(text:String,face:Font,available:float)->int:
	var largest:int=17 # 正文太长时仍保证完整进入书页。
	var found:bool=false # 同一文字的多个字号不会占用额外墨版。
	for size_px:int in range(32,16,-1): # 优先更大的字，遇孤行才向相邻字号修正。
		var measure:=TextParagraph.new() # 与最终富文本采用同一列宽和断行规则。
		measure.width=COLUMN
		measure.break_flags=BREAKS
		measure.add_string(text,face,size_px,"zh_CN")
		var lines:int=measure.get_line_count() # 实际分行数，包括换段后较短的末行。
		if measure.get_size().y+maxi(0,lines-1)*roundi(size_px*.27)>available: continue
		if not found:
			largest=size_px
			found=true
		if lines<2 or measure.get_line_size(lines-1).x>=COLUMN*.235: return size_px
	return largest
