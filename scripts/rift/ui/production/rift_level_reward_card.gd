## 领奖用的实印纸卡。数量、触发条件和图章来自已冻结的奖励效果。
extends Button

## 与商店纸张同一宽高比，命中区域覆盖真实纸边。
const EXTENT := Vector2(302,423)
## 商店已经压过纹的纸芯，材质按奖励种类取用。
const PRINTS := "res://assets/rift/ui/commerce/v3/handheld/"
## 铭章与数值的版心。
const SEAL := Vector2(151,142)
## 类型使用独立印色，既有正式奖励和旧规则都按实际配置读取。
const EFFECTS := {
	"capacity":["额外容量","capacity","argent",Color("80a9a7")],
	"bonus_sun":["每胜阳光","economy","gilt",Color("e8ba68")],
	"sun":["阳光","economy","gilt",Color("e8ba68")],
	"xp":["经验","growth","gilt",Color("dfb77d")],
	"draw_cards":["随机构筑卡","cards","cotton",Color("b4b479")],
	"card":["构筑卡","cards","cotton",Color("b4b479")],
	"draw_catalog_books":["随机附魔书","book","violet",Color("b3a5ca")],
	"draw_books":["随机附魔书","book","violet",Color("b3a5ca")],
	"book":["附魔书","book","violet",Color("b3a5ca")]
}

## 当前冻结选项的业务身份。
var id: String
## 本牌采用的纸芯。
var _paper: Texture2D
## 共享局内纸卡投影。
var _shadow: Texture2D
## 铭章所用的纯数值及印色。
var _record: Dictionary
## 当前鼠标是否位于实物上。
var _hot := false
## 该牌是否已经收到成功回执。
var _owned := false
## 键盘和鼠标使用同一个高亮压边。
var _rim: StyleBoxFlat
## 跟纸纹一起转动的圆角纸芯和 UV；创建时只裁一次。
var _silhouette := PackedVector2Array()
## 同一纸芯的原材质坐标。
var _paper_uv := PackedVector2Array()
## 斜光下露出的纸页厚度。
var _edge: StyleBoxFlat

## [param state] 当前冻结候选。只读取实际随选择而增加的数值，保底容量单独展示。
static func options(state: RiftRunState) -> Array[Dictionary]:
	var items: Array[Dictionary] = [] # 冻结顺序作为桌面摆放顺序。
	for key: String in state.data.level_offers:
		var info: Dictionary = state.rules.level_rewards[key] # 原事务选项配置。
		var lines: Array[Dictionary] = [] # 合成奖励的其他收益也保留在同一张牌上。
		for effect: Dictionary in info.get("effects",[]):
			var op: String = str(effect.op) # 只由实际奖励类型决定用什么印章。
			if not EFFECTS.has(op): continue
			var style: Array = EFFECTS[op] # 图案、短名及纸料成组分配。
			var amount: String = "+%d"%int(effect.amount) if effect.has("amount") else "×%d"%int(effect.get("count",1)) # 单张配置没有 count。
			var percent: int = int(effect.get("chance_bp",RiftRewardBundle.CHANCE_SCALE)) # 旧配置可能是概率收益。
			if percent<RiftRewardBundle.CHANCE_SCALE:
				amount += " · "+str(snappedf(float(percent)*.01,.01)).trim_suffix(".0")+"%"
			lines.append({"name":style[0],"glyph":style[1],"print":style[2],"ink":style[3],"amount":amount})
		if lines.is_empty():
			lines.append({"name":str(info.label).get_slice(" · ",0),"glyph":"growth","print":"cotton","ink":Color("b4b479"),"amount":""})
		var main: Dictionary = lines.pop_front() # 当前正式奖励为单项，也允许带附加效果。
		main.id=key
		main.extra=lines
		items.append(main)
	return items

## [param item] 冻结的主收益，[param shadow] 温室纸牌的柔边投影。
func setup(item: Dictionary,shadow: Texture2D) -> void:
	_record=item
	id=str(item.id)
	_paper=load(PRINTS+str(item.print)+"_face.webp") as Texture2D
	_shadow=shadow
	size=EXTENT
	pivot_offset=size*.5
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new() # 安静的原生命中区，外观全部留在纸面上。
	for key: String in ["normal","hover","pressed","disabled","focus"]:
		add_theme_stylebox_override(key,empty)
	_rim=RiftUiStyle.style(Color.TRANSPARENT,Color("f5daa1"),10)
	_rim.set_border_width_all(2)
	_edge=RiftUiStyle.style(Color("9b8a62"),Color("5e533c"),10)
	_cut_paper()
	mouse_entered.connect(_light.bind(true))
	mouse_exited.connect(_light.bind(false))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	if item.glyph in ["capacity","economy"]:
		var icon := RiftAssemblyGlyph.icon(self,str(item.glyph),69) # 立方体和太阳保持与 HUD 的图形一致。
		icon.size=Vector2(69,69)
		icon.position=SEAL-icon.size*.5
		icon.tint=Color("fff0c5")
	_caption(str(item.amount),Rect2(25,302,252,57),52 if str(item.amount).length()<7 else 37,Color("f7dfac"))
	_caption(str(item.name),Rect2(21,365,260,38),26,Color("f3edda"))
	var reading := PackedStringArray([str(item.name)+" "+str(item.amount)]) # 屏幕阅读器也按同一事实读出。
	var extras := PackedStringArray() # 只有规则真实声明附加收益才使用这处空白。
	for effect: Dictionary in item.extra:
		extras.append(str(effect.name)+" "+str(effect.amount))
	reading.append_array(extras)
	if not extras.is_empty():
		var detail: Label = _caption(" · ".join(extras),Rect2(37,230,228,61),20,Color("2d392e")) # 兼容其他配置的合成奖励。
		detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	accessibility_name="，".join(reading)

## 成功保存以后，真实牌边才压亮并留下暖金印。
func mark_claimed() -> void:
	_owned=true
	queue_redraw()

## [param active] 鼠标光随本牌响应，保持其他选项静止。
func _light(active: bool) -> void:
	_hot=active
	queue_redraw()

## 圆角与 UV 一起切出，选中时只改变受光颜色。
func _cut_paper() -> void:
	var radius := 8.0 # 圆角以实际设计像素为基准。
	var corners := [Vector2(radius,radius),Vector2(EXTENT.x-radius,radius),EXTENT-Vector2.ONE*radius,
		Vector2(radius,EXTENT.y-radius)] # 从左上角开始顺时针。
	for index: int in 4:
		for point: int in range(5):
			var angle: float = PI+index*PI*.5+point*PI*.125 # 每个圆角取四小段。
			var offset: Vector2 = corners[index]+Vector2.RIGHT.rotated(angle)*radius # 纹理与同样的几何位置。
			_silhouette.append(offset)
			_paper_uv.append(offset/EXTENT)

## 接触影、铜印和纸纹在同一张实物上。静止时没有连续绘制。
func _draw() -> void:
	if _record.is_empty(): return
	var lit: bool = _owned or _hot or has_focus() # 焦点和被领中的牌比其他牌更暖。
	var ink: Color = _record.ink # 收益类别对应的铜、青或紫釉。
	var bounds := Rect2(Vector2.ZERO,EXTENT) # 本地印版范围。
	draw_texture_rect(_shadow,Rect2(Vector2(-17,-9),EXTENT+Vector2(44,49)),false,Color(1,1,1,.78))
	draw_style_box(_edge,Rect2(Vector2(1,4),EXTENT))
	draw_colored_polygon(_silhouette,Color.WHITE if lit else Color("e1dece"),_paper_uv,_paper)
	if lit: draw_style_box(_rim,bounds.grow(-3))
	draw_circle(SEAL+Vector2(4,9),62,Color("28292152"),true,-1,true)
	draw_circle(SEAL,61,ink,true,-1,true)
	draw_circle(SEAL,57,ink.darkened(.64),true,-1,true)
	draw_circle(SEAL,48,ink.darkened(.47),true,-1,true)
	draw_arc(SEAL,60,3.12,5.55,26,Color("fff2cddd"),1.5,true)
	draw_arc(SEAL,52,0,TAU,34,Color(ink,.82),1.0,true)
	match str(_record.glyph):
		"cards":
			for index: int in 3: # 只压出一叠构筑卡轮廓，不展示尚未抽中的物种。
				var shape := Rect2(SEAL+Vector2(-30+index*9,-18-index*5),Vector2(36,50)) # 实物厚度由叠边表达。
				draw_rect(shape,ink.darkened(.37))
				draw_rect(shape,Color("fff0c5"),false,1.9)
		"book":
			var points := PackedVector2Array([SEAL+Vector2(0,23),SEAL+Vector2(-29,14),SEAL+Vector2(-29,-22),
				SEAL+Vector2(-13,-22),SEAL+Vector2(0,-15),SEAL+Vector2(13,-22),SEAL+Vector2(29,-22),SEAL+Vector2(29,14),
				SEAL+Vector2(0,23),SEAL+Vector2(0,-15)]) # 书脊中线与展开的封皮。
			draw_polyline(points,Color("fff0c5"),2.9,true)
			for side: float in [-1.0,1.0]: # 开页上的两行短线是图案，不使用实际文字。
				draw_line(SEAL+Vector2(side*7,-2),SEAL+Vector2(side*20,-7),Color("ecd5a9"),1.75,true)
				draw_line(SEAL+Vector2(side*7,7),SEAL+Vector2(side*20,2),Color("ecd5a9"),1.75,true)
		"growth":
			draw_polyline(PackedVector2Array([SEAL+Vector2(-23,3),SEAL+Vector2(0,-20),SEAL+Vector2(23,3)]),Color("fff0c5"),3,true)
			draw_polyline(PackedVector2Array([SEAL+Vector2(-23,19),SEAL+Vector2(0,-4),SEAL+Vector2(23,19)]),Color("fff0c5"),3,true)

## [param text] 必要收益文字，[param at] 版位，[param points] 字号，[param ink] 套印颜色。
func _caption(text: String,at: Rect2,points: int,ink: Color) -> Label:
	var label: Label = RiftRouteConfig.caption(self,text,at.position,at.size,points) # 复用路线桌衬线。
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color",ink)
	return label
