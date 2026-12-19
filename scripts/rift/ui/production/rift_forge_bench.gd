## 锻台的工序、取料口和唯一报价。实际工具与卡片继续由现有三维工位呈现。
extends Control
class_name RiftForgeBench

## [param action] 六把实体工具之一。
signal tool_selected(action: String)
## [param lit] 瞄准状态，[param index] 原有停靠位；反馈直接由机头接收。
signal tool_aimed(lit: bool, index: int)
## 提交当前的实际报价。
signal strike
## [param key] 材料夹，[param index] 同时点中的实际词条序号，普通开匣时为空。
signal socket_selected(key: String,index: Variant)
## [param accept] 付费纸样的最终取舍。
signal decision(accept: bool)
## 翻动同一张实体卡。
signal flip
## 展开已经在台上的书封。
signal open_book

## 后梁实际机头的停靠顺序。
const IDS: Array[String]=["upgrade","fusion","enchant","extract","upgrade_book","reroll"]
## 鼠标或长按时才展开工序，用一句话说出实际效果。
const HINTS: Array[String]=["让基座升一星","用一张同种基座折抵费用","把附魔书镶入选定的词条槽","取下词条并收回为书","提升附魔书或已装词条的品质","洗出同品阶新词条，可保留原词条"]
## 贴在实体泊位上的工具热区。
const ToolChoice := preload("res://scripts/rift/ui/production/rift_forge_tool_choice.gd")
## 下沿共用的开放式输入面。
const InkAction := preload("res://scripts/rift/ui/production/rift_forge_ink_action.gd")
## 实际变化、费用及材料代价的公共语义。
const Readout:=preload("res://scripts/rift/ui/production/rift_forge_readout.gd")
## 六把机头的原生命中区。
var tools: Dictionary={}
## 一般加工及跟随工序出现的专项余量。
var _meters: Array[HBoxContainer]=[]
## 使用固定数字样式的余量文本。
var _counts: Array[Label]=[]
## 单一收费手柄，实际操作仍走权威仓库。
var handle: InkAction
## 当前工序的动词和实际价格。
var _verb: Label
## 价格可用时才显示阳光标记。
var _sun: Control
## 真实阳光费用。
var _price: Label
## 缺料、余额或仓储失败时才显示一条说明。
var note: Label
## 工件上的旧、新属性。
var _result: HBoxContainer
## 确定会发生的消耗、覆盖和返还。
var _risks: HBoxContainer
## 工件变化和代价在同一水平阅读线上，只在两边都有东西时用短铜线相隔。
var _reading: HBoxContainer
## 报价以外的实际后果开始处。
var _crease: ColorRect
## 校样共享一片柔和的读取阴影，真实纸样和砧台仍在上方看得见。
var _proof_shade: TextureRect
## 两份已经持久化的纸样及决定。
var reveal_tray: HBoxContainer
## 工件和副料共用短刻字及真实物件热区。
var holders: Array[InkAction]=[]
## 翻面入口。
var turn: Button
## 仅当展示书时出现的开合按钮。
var pages: Button
## 同样的报价只更新一次结果图形。
var _last_bundle: Array=[]
## 已经在显示的待取舍样品。
var _proof: Dictionary={}

## 先布置公共图标和原生热区；不会为工具再生成三维替身。
func build() -> void:
	custom_minimum_size=Vector2(1440,810)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	for i: int in IDS.size(): # 短名和下方的三维机头共用固定热区。
		var action: String=IDS[i] # 实际业务身份不由装饰文本决定。
		var button := ToolChoice.new() # 玩家直接指向机件，刻线和金工面一同响应。
		add_child(button)
		place(button, Vector2(RiftForgeRig.PARK_X[i] - 54, 20), Vector2(108, 157 if i == 1 or i == 5 else 149))
		button.build(str(RiftForgeSelection.NAMES[action]))
		button.pressed.connect(tool_selected.emit.bind(action))
		button.aimed.connect(tool_aimed.emit.bind(i))
		RiftForgeSkin.info(button,{"kind":"fact","title":button.accessibility_name,"body":HINTS[i]},false)
		tools[action]=button
	for i: int in 3: # 只显示剩余一般次数与当前工具用到的专项余量。
		var line:=HBoxContainer.new() # 用既有星形和工具图案代替三行常驻说明。
		line.mouse_filter=Control.MOUSE_FILTER_PASS
		line.add_theme_constant_override("separation",8)
		add_child(line)
		place(line,Vector2(51,106 if i==0 else 150 if Global.mobile.enabled else 140),Vector2(150,28))
		if i==1:
			RiftForgeSkin.stamp(line,"stars",22)
		else:
			RiftAssemblyGlyph.icon(line,"forge" if i==0 else "reroll",26).tint=Color("d7b882")
		_meters.append(line)
		_counts.append(RiftAssemblyTheme.number(line,"",Global.mobile.font_size(18,24,29),Color("ddc99b")))
	for i: int in 3: # 同一个热区包含实际副料与下方的槽名，一次输入只选一个匣位。
		var holder:=RiftForgeSkin.ink(self,"",_slot.bind(i),18,0.0 if i==0 else 128.0) # 实物落脚后留出一段短字的呼吸空间。
		holders.append(holder)
		place(holder,Vector2(242,674) if i==0 else Vector2(191+(i-1)*167,359),Vector2(72,51) if i==0 else Vector2(102,171))
	turn=RiftForgeSkin.ink(self,"翻面",flip.emit)
	turn.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_forge_bench.build", "翻面")
	turn.tooltip_text=turn.accessibility_name
	place(turn,Vector2(319,674),Vector2(60,51))
	pages=RiftForgeSkin.ink(self,"开合",open_book.emit)
	pages.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_forge_bench.build", "合上或翻开书")
	pages.tooltip_text=pages.accessibility_name
	place(pages,Vector2(382,674),Vector2(62,51))
	_reading=_strip(Vector2(454,674),Vector2(394,51),13)
	_result=_part(_reading,7)
	_crease=ColorRect.new()
	_crease.color=Color("b89e706f")
	_crease.custom_minimum_size=Vector2(1,17)
	_crease.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	_crease.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_reading.add_child(_crease)
	_risks=_part(_reading,11)
	note=RiftForgeSkin.label(self,"",17,Color("f0c08e"))
	note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	place(note,Vector2(836,729),Vector2(238,45))
	var press:=RiftForgeSkin.ink(self,"",strike.emit,24) # 真实压杆和左侧报价使用同一入口。
	press.line_shift=-41.0
	handle=press
	place(handle,Vector2(849,628),Vector2(240,105))
	press.hit_areas=[Rect2(0,42,156,63),Rect2(137,3,103,102)]
	var inlay:=_strip(Vector2(3,46),Vector2(151,51),9,handle) # 左半部沿读数线居中，右边覆盖整段实际压柄行程。
	_verb=RiftForgeSkin.label(inlay,"",24,Color("f7e0b4"))
	_sun=RiftAssemblyGlyph.icon(inlay,"economy",22)
	_price=RiftAssemblyTheme.number(inlay,"",24,Color("efcc83"))
	_price.add_theme_constant_override("outline_size",4)
	_price.add_theme_color_override("font_outline_color",Color("221913"))
	press.light_face(inlay)
	if Global.mobile.enabled:
		for face: Button in [holders[0], turn, pages]: # 只改下方铭牌，不移动挂在三维模型上的工件触区。
			face.add_theme_font_size_override("font_size",Global.mobile.font_size(18,22,25))
		place(holders[0], Vector2(217, 664), Vector2(90, 70))
		place(turn,Vector2(310,664),Vector2(73,70))
		place(pages,Vector2(385,664),Vector2(70,70))
		_verb.add_theme_font_size_override("font_size",Global.mobile.font_size(24,26,28))
		_price.add_theme_font_size_override("font_size",Global.mobile.font_size(24,26,28))
		note.add_theme_font_size_override("font_size",Global.mobile.font_size(17,22,24))
	_proof_shade=RiftForgeCompare.shade(self)
	_proof_shade.hide()
	reveal_tray=_strip(Vector2(350,566),Vector2(710,178),24)
	reveal_tray.hide()

## [param at] 上左像素，[param extent] 可用范围，[param gap] 项间距，[param parent] 宿主；为空时属于工作台。
func _strip(at: Vector2,extent: Vector2,gap: int,parent: Control=null) -> HBoxContainer:
	var strip:=_part(parent if parent!=null else self,gap) # 定位后让子项平行排布。
	place(strip,at,extent)
	return strip

## [param parent] 位置所属的控件，[param gap] 刻字和统一图形的间距。
func _part(parent: Control,gap: int) -> HBoxContainer:
	var strip:=HBoxContainer.new() # 这个容器只做布局和原生输入传递。
	strip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	strip.alignment=BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation",gap)
	parent.add_child(strip)
	return strip

## [param index] 砧边铭牌位置。保持实际工具的对应目标。
func _slot(index: int) -> void:
	socket_selected.emit(str(holders[index].get_meta("field","target")),null)

## [param node] 待定位控件，[param at] 左上角，[param extent] 设计像素。
static func place(node: Control,at: Vector2,extent: Vector2) -> void:
	RiftForgeSkin.place(node,at,extent)

## [param model] 权威工件与费用。阶段、余额或公开后果才会改变中央读数。
func refresh(model: RiftForgeSelection) -> void:
	set_locked(false)
	var ledger: Dictionary=model.state.data.commerce # 余额与每种实际余量同一快照。
	var limits: Vector2i=model.state.rules.commerce.forge_limits(int(model.state.data.floor)) # 随路段更新总额度。
	var rerolls: int=model.state.rules.commerce.reroll_count # 洗炼剩余次数独立于升星。
	_meter(0,limits.x-int(ledger.used),limits.x,"剩余加工")
	_meter(1,limits.y-int(ledger.stars),limits.y,"剩余升星")
	_meter(2,rerolls-int(ledger.rerolls),rerolls,"剩余洗炼")
	_meters[1].visible=model.action in ["upgrade","fusion"]
	_meters[2].visible=model.action=="reroll"
	var pending: Dictionary=ledger.pending # 需要决定时先读持久化的旧、新纸样。
	var ready: bool=pending.is_empty() # 纸样决定与新加工完全互斥。
	var fields: Array[String]=model.fields() # 每把工具需要的材料接口可能不同。
	for i: int in holders.size(): # 本工位未使用的放料孔不出现。
		var b: Button=holders[i] # 固定手感及焦点通过原生按钮保留。
		b.visible=ready and i<fields.size()
		if b.visible: _holder(model,b,i,fields[i])
	focus_field(model.field)
	for action: String in tools: # 忙碌时收暗短名和刻线，机件仍保留在当前工位。
		var b: ToolChoice=tools[action] # 同一原生热区保持键盘及长按入口。
		var active: bool=action==model.action or (action=="upgrade_book" and model.action=="upgrade_affix") # 淬质共用一把工具。
		b.set_active(active)
		b.set_available(ready)
	turn.visible=ready and not model.record(fields[0]).is_empty()
	pages.visible=turn.visible and fields[0]=="book"
	handle.visible=ready
	_reading.visible=ready
	_proof_shade.visible=not ready
	reveal_tray.visible=not ready
	if not ready:
		note.hide()
		if _proof!=pending:
			_proof=pending.duplicate(true)
			RiftForgeCompare.show(self,model.state,pending)
		return
	_proof.clear()
	var quote: Dictionary=model.offer() # 只公开可支付的费用及已知结果。
	var identity: Array=[model.state.data.revision,model.action,model.args.duplicate(),quote] # 换匣保留同一报价行。
	if _last_bundle!=identity:
		_last_bundle=identity
		Readout.fill(_result,_risks,model,quote)
		_risks.visible=_risks.get_child_count()>0
		_crease.visible=_risks.visible and _result.get_child_count()>0
	_verb.text=str(RiftForgeSelection.NAMES[model.action])
	_price.text=str(quote.cost)
	_price.visible=int(quote.cost)>=0
	_sun.visible=_price.visible
	handle.accessibility_name=_verb.text+((Global.localization.revision_text("ui.rift.ui.production.rift_forge_bench.refresh", "，%d 阳光")%int(quote.cost)) if _price.visible else "")
	show_status(str(quote.reason))
	handle.disabled=not bool(quote.enabled)
	handle.relight()

## [param text] 当前阻塞或仓储错误，没有说明时让桌面保持干净。
func show_status(text: String) -> void:
	note.text=text
	note.visible=not text.is_empty()

## [param active] 锻打或回执期间冻结控件，舞台原有镜头和演出继续。
func set_locked(active: bool) -> void:
	if active:
		for button: ToolChoice in tools.values(): button.set_available(false) # 解除机头预览，再锁住整个工位的热区。
		handle.disabled=true
		handle.relight()
	mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED if active else Control.MOUSE_BEHAVIOR_INHERITED
	focus_behavior_recursive=Control.FOCUS_BEHAVIOR_DISABLED if active else Control.FOCUS_BEHAVIOR_INHERITED

## [param key] 当前匣位。对应实体下的短刻线随选择变化。
func focus_field(key: String) -> void:
	for button: InkAction in holders: # 仅实际使用的材料夹能选中。
		if button.visible:
			button.lined=button.get_meta("field","")==key
			button.queue_redraw()

## [param index] 固定读数，[param available] 剩余次数，[param maximum] 此处总次数，[param text] 可访问名称。
func _meter(index: int,available: int,maximum: int,text: String) -> void:
	_counts[index].text="%d／%d"%[available,maximum]
	_meters[index].tooltip_text=text+" "+_counts[index].text
	_meters[index].accessibility_name=_meters[index].tooltip_text
	_counts[index].modulate=Color.WHITE if available>0 else Color("c1ae86")

## [param model] 当前选物，[param button] 物料接口，[param index] 铭牌编号，[param field] 实际字段。
func _holder(model: RiftForgeSelection,button: Button,index: int,field: String) -> void:
	var label: String=str(RiftForgeSelection.LABELS[field]) # 实际匣位的可访问名称不依赖书或卡的插画。
	var occupied: bool=not model.record(field).is_empty() # 空工件依然提供可点的选物入口。
	button.set_meta("field",field)
	button.text=(Global.localization.revision_text("ui.rift.ui.production.rift_forge_bench._holder", "换") if occupied else Global.localization.revision_text("ui.rift.ui.production.rift_forge_bench._holder", "选"))+(Global.localization.revision_text("ui.rift.ui.production.rift_forge_bench._holder", "书") if field=="book" else Global.localization.revision_text("ui.rift.ui.production.rift_forge_bench._holder", "卡")) if index==0 else label
	button.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_forge_bench._holder", "选择")+label
	RiftForgeSkin.info(button,{"kind":"fact","title":button.accessibility_name})

## [param key] 实体键，[param point] 落点，[param stage] 舞台，[param model] 卡槽，[param locked] 工具锁。
## 点击实际镶片会打开那个槽的相容材料，其余位置打开主工件。
func tap(key: String,point: Vector2,stage: RiftPhysicalStage,model: RiftForgeSelection,locked: Callable) -> void:
	if key!="forge_main" or locked.call(): return
	var obj:=stage.get_object(key) # 点击的是当前实际可旋转的物件。
	var field: String=model.fields()[0] # 卡面和书封切换回主工件。
	var picked: Variant=null # 命中真实词条后，由房间统一改变选择。
	if obj!=null and "affix" in model.fields() and obj.global_transform.basis.z.dot(Vector3(stage.ray_for_view(point).origin)-obj.position)>0:
		var nearest: float=22.0 # 保留原来的触屏命中容差。
		for row: Dictionary in model.options("affix"): # 只允许选择本次工序真正能用的镶片。
			var index: int=int(row.value) if int(row.value)>=0 else Array(obj.data.affixes).size() # 最后一格可能为空位。
			var anchor: Vector2=stage.project_for_view(obj.to_global(obj.anchor("affix",index))) # 与旋转后的实物一致。
			var distance: float=point.distance_to(anchor) # 使用容差内最近的可用槽。
			if distance<nearest:
				nearest=distance
				picked=row.value
				field="affix"
	socket_selected.emit(field,picked)
