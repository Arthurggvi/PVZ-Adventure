## 胜负的实物舞台；展示已保存的战果，只发出继续或重试意图。
extends Control
class_name RiftBattleResult

## 奖励展台只承接当前页的可见实物。
const Spoils = preload("res://scripts/rift/ui/battle/rift_battle_spoils.gd")
## 沿用选关的坐标和画框，成片后可以原位置接牌。
const DESIGN := RiftRouteConfig.DESIGN
## 回温室桌前的最终牌姿，单位为选关设计像素及弧度。
const RETURN_POSE := {"x":960.0,"y":548.0,"z":0.0,"w":490.0,"h":735.0,"rx":0.0,"ry":0.0,"rz":0.0,"alpha":1.0}
## 开场最短秒数，防止最后一击或残留释放越过回执。
const INPUT_DELAY := 0.59

## 玩家主动请求继续或重试事务。
signal continue_requested
## [param data] 实际物件详情，[param rect] 视口中的锚点。
signal inspected(data: Dictionary, rect: Rect2)
## 主动翻页、收起或退出。
signal inspection_ended

## 暖光或冷影始终压在真实棋盘上。
var _wash: ColorRect
## 与路线牌共用固定画布，等比缩放位置和热区。
var _stage: Control
## 返回路线或打开终局时先在真实温室木桌上放稳相片。
var _table: TextureRect
## 平滑覆盖棋盘的环境光。
var _light: TextureRect
## 展陈及继续按钮在同一件物体退场时收起。
var _copy: Control
## 与进战共用的牌芯、透视和图像。
var _photo: RiftRouteCard
## 本场胜负静止姿态。
var _rest: Dictionary
## 严格复用本房的实际插画或牌背键。
var _face_key: String = ""
## 主标题与真实房间位置。
var _title: Label
var _place: Label
## 保留的实际错误、旧验证摘要。
var _footer: Label
## 唯一继续动作。
var _next: Button
## 只读入账珠位及生命扣。
var _metrics: Control
## 实物陈列放在独立透视舞台。
var _spoils: Spoils
## 保存回执重试时不泄漏上一份物件。
var _receipt: Dictionary = {}
## 待保存不是已提交战果。
var _saving: bool = false
## 入场或离场期间不再接受重入。
var _locked: bool = true
## 实物和题签入场已完成。
var _introduced: bool = false
## 视觉连续收起中。
var _departing: bool = false
## 当前一段转场只允许一个补间。
var _clock: Tween

## 创建一次无底操作区，原生结果暂停期间照常处理鼠标和键盘。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 95
	if not has_theme_icon(&"specimen",&"RiftBattleArt"):
		theme = RiftBattleSkin.theme()
	_wash = ColorRect.new()
	_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wash)
	_wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage = Control.new()
	_stage.size = DESIGN
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_table = _picture(_stage,Rect2(Vector2.ZERO,DESIGN))
	_table.modulate.a = 0.0
	_light = _picture(_stage,Rect2(Vector2.ZERO,DESIGN))
	_light.stretch_mode = TextureRect.STRETCH_SCALE
	_photo = RiftRouteCard.new()
	_stage.add_child(_photo)
	_copy = Control.new()
	_copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_copy)
	_place = RiftRouteConfig.caption(_copy,"",Vector2.ZERO,Vector2(720,58),Global.mobile.font_size(30,34,39))
	_title = RiftRouteConfig.caption(_copy,"",Vector2.ZERO,Vector2(790,101),76)
	_footer = RiftRouteConfig.caption(_copy,"",Vector2.ZERO,Vector2(790,88),Global.mobile.font_size(27,31,36))
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_metrics = Control.new()
	_metrics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_copy.add_child(_metrics)
	_spoils = Spoils.new()
	_copy.add_child(_spoils)
	_spoils.inspected.connect(inspected.emit)
	_spoils.inspection_ended.connect(inspection_ended.emit)
	_spoils.settled.connect(_enable)
	_next = Button.new()
	_next.size = Vector2(308,88) if Global.mobile.enabled else Vector2(241,65)
	_next.focus_mode = Control.FOCUS_NONE
	_next.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_next.add_theme_font_override("font",RiftRouteConfig.font())
	_next.add_theme_font_size_override("font_size",Global.mobile.font_size(33,38,42))
	_next.pressed.connect(_request)
	_copy.add_child(_next)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit) # 真实窗口变化也刷新展台需求。
	_fit()
	hide()
	set_process_input(false)

## [param parent] 当前舞台，[param bounds] 贴图的局部尺寸。保留选关桌面的照片比例。
func _picture(parent: Control,bounds: Rect2) -> TextureRect:
	var layer := TextureRect.new() # 单份纹理面，不截获鼠标。
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.position = bounds.position
	layer.size = bounds.size
	parent.add_child(layer)
	return layer

## [param receipt] 已成功存盘的战果，[param build] 本局只读物件目录。
func present(receipt: Dictionary,build: RiftBuildState) -> void:
	if receipt.is_empty() or (visible and not _saving and _receipt==receipt):
		return
	RiftTutorialCue.clear(self)
	_receipt = receipt.duplicate(true)
	_saving = false
	var won: bool = bool(receipt.get("victory",false)) # 胜负始终从真实回执取得。
	var terminal: bool = bool(receipt.get("terminal",false)) # 真实去向可能是等级或终局。
	var heading: String = "战斗胜利" if won else "战斗失利" # 终局仍保留不同情绪。
	if terminal:
		heading = "旅途完成" if won else "旅途终结"
	var goods: Array[Dictionary] = RiftBattleRewardSheet.objects(receipt,build) # 每一张卡和每一本书都由实际回执决定。
	var values: Array[Dictionary] = RiftBattleRewardSheet.metrics(receipt) # 实际发生金额才在木托上出现。
	var phase: String = str(receipt.get("next_phase","")) # 由已保存的去向决定动作。
	var action: String = {RiftRunState.ROUTE:"回到路线   ›",RiftRunState.FLOOR:"试炼   ›",RiftRunState.LEVEL:"升级   ›"}.get(phase,"结算   ›" if terminal else "继续   ›")
	_begin(heading,action,won,not goods.is_empty())
	if receipt.has("floor") and receipt.has("room"):
		_place.text = Global.localization.revision_text("ui.rift.ui.battle.rift_battle_result.present", "第 %d 层 · 第 %d 房") % [int(receipt.floor),int(receipt.room)]
		if bool(receipt.get("boss",false)):
			_place.text = Global.localization.revision_text("ui.rift.ui.battle.rift_battle_result.present", "第 %d 层 · 首领") % int(receipt.floor)
	_spoils.present(goods)
	_make_metrics(values,won)
	_footer.text = str(receipt.get("legacy",""))
	_clock.chain().tween_callback(_finish_intro)
	RiftUiFeedback.cue(self,"victory" if won else "defeat")

## [param victory] 旧展示调用，[param summary] 原始摘要，其文案不作为发放依据。
func play(victory: bool,summary: String) -> void:
	present({"victory":victory,"legacy":summary},null)

## [param message] 实际保存错误。保持原重试事务，不提前显示物件。
func saving_failed(message: String) -> void:
	RiftTutorialCue.clear(self)
	_receipt.clear()
	_saving = true
	_begin("战果尚未保存","重试保存   ›",false,false)
	_spoils.present([])
	_footer.text = message
	_clock.chain().tween_callback(_finish_intro)

## [param heading] 当前战果，[param action] 已知操作，[param won] 光色及牌势，[param goods] 摆上奖励时为展台留出竖向空间。
func _begin(heading: String,action: String,won: bool,goods: bool) -> void:
	inspection_ended.emit()
	_departing = false
	_locked = true
	_introduced = false
	for child: Node in _metrics.get_children(): # 新回执复用舞台，旧印件立即退场。
		_metrics.remove_child(child)
		child.queue_free()
	_table.modulate.a = 0.0
	_place.text = ""
	_title.text = heading
	_next.text = action
	_next.accessibility_name = action.trim_suffix("   ›")
	_next.disabled = true
	_footer.text = ""
	_layout_copy(won,goods)
	_palette(won)
	var kind: String = "elite" if str(_receipt.get("room_kind","")) in ["boss","elite"] else "combat" # 与实际进战使用同一类房间牌。
	_face_key = "front_"+kind if won and not bool(_receipt.get("boss",false)) else "back_"+kind
	_photo.back_texture = RiftRouteConfig.texture(_face_key)
	_photo.front_texture = RiftRouteConfig.texture("back_"+kind)
	_photo.shadow_texture = RiftRouteConfig.texture("shadow")
	_rest = RiftRouteProjection.normalized({"x":623.0 if won else 647.0,"y":543.0 if won else 593.0,
		"w":427.0 if won else 421.0,"h":640.5 if won else 626.0,"z":65.0 if won else -85.0,
		"rx":-0.13 if won else 0.28,"ry":-0.12 if won else 0.34,"rz":-0.09 if won else 0.14}) # 胜利抬离棋盘，失败斜沉。
	var origin: Dictionary = _rest.duplicate() # 同一牌重力由起始深度与下降方向表达。
	origin.x += 38.0 if won else -52.0
	origin.y += 111.0 if won else -58.0
	origin.z += -63.0 if won else 94.0
	origin.ry += 0.47 if won else -0.37
	origin.alpha = 0.0
	_photo.set_pose(origin)
	_photo.modulate = Color.WHITE if won else Color("aab59f")
	_copy.modulate.a = 0.0
	_light.modulate.a = 0.0
	_wash.modulate.a = 0.0
	show()
	set_process_input(true)
	_clock = _motion()
	_clock.tween_interval(INPUT_DELAY)
	_clock.tween_property(_wash,"modulate:a",1.0,0.42)
	_clock.tween_property(_light,"modulate:a",1.0,0.53).set_delay(0.07)
	_clock.tween_method(_move_photo.bind(origin,_rest),0.0,1.0,0.52 if won else 0.57)
	_clock.tween_property(_copy,"modulate:a",1.0,0.32).set_delay(0.20)

## [param won] 暖灯的方向，[param goods] 是否存在真实奖品。
func _layout_copy(won: bool,goods: bool) -> void:
	var top: float = (206.0 if won else 169.0) if goods else (298.0 if won else 318.0) # 物件少时缩紧构图。
	_place.position = Vector2(980,top-49.0)
	_title.position = Vector2(975,top)
	_spoils.position = Vector2(958,top+115.0)
	_metrics.position = Vector2(977,top+(460.0 if goods else 157.0))
	_next.position = Vector2(979,top+(570.0 if goods else 315.0))
	_footer.position = _next.position+Vector2(0,_next.size.y + 10)
	if _saving:
		_next.position.y -= 29.0

## [param won] 灯色和压印颜色以动作结果区分。
func _palette(won: bool) -> void:
	var ivory := Color("f1e5c8") if won else Color("e5dfd5") # 题签在动态棋盘前始终可读。
	var edge := Color("c1a675") if won else Color("aa9385") # 胜利暖铜、失败沉铁。
	_wash.color = Color("13190fdf") if won else Color("10171be9")
	_title.add_theme_color_override("font_color",ivory)
	_place.add_theme_color_override("font_color",edge)
	_footer.add_theme_color_override("font_color",Color("dcc8b3"))
	var glow := GradientTexture2D.new() # 一张低分辨率色光直接蒙在棋盘上。
	glow.width = 256
	glow.height = 144
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.58,0.44) if won else Vector2(0.34,0.56)
	glow.fill_to = glow.fill_from+Vector2(0.33,0.0) # 四边在光晕衰减结束后才离开画面。
	glow.gradient = Gradient.new()
	glow.gradient.offsets = PackedFloat32Array([0.0,0.40,1.0])
	var light: Color = Color("c39d5d") if won else Color("7e8f8d") # 使用同色透明端点保持柔光无脏边。
	glow.gradient.colors = PackedColorArray([Color(light,0.20 if won else 0.17),Color(light,0.075),Color(light,0.0)])
	_light.texture = glow
	for key: String in ["normal","hover","pressed","disabled","focus"]: # 借用进战桌的单边收口。
		var line := StyleBoxFlat.new() # 普通态值随边缘，不画出大矩形。
		line.bg_color = Color(edge,0.12 if key=="hover" else (0.19 if key=="pressed" else 0.04))
		line.border_color = Color(edge,0.8 if key!="disabled" else 0.34)
		line.border_width_bottom = 2
		line.content_margin_left = 9
		_next.add_theme_stylebox_override(key,line)
		_next.add_theme_color_override("font_"+key+"_color",ivory)
	_next.add_theme_color_override("font_color",ivory)

## [param values] 实际变动的账目，[param won] 战果。条目较多时换行，保持金额字号。
func _make_metrics(values: Array[Dictionary],won: bool) -> void:
	var inset: float = 0.0 # 失败优先让生命状态落在视线第一层。
	if not won and _receipt.has("lives_before") and _receipt.has("lives_after"):
		_make_lives(int(_receipt.lives_before),int(_receipt.lives_after))
		inset = 104.0
	if values.is_empty():
		return
	var columns: int = mini(4,values.size()) # 每枚印记留出完整的金额宽度。
	var rows: int = ceili(float(values.size())/columns) # 终局可能同时结算主档金币和积分。
	_next.position.y = maxf(_next.position.y,_metrics.position.y+inset+(rows-1)*81.0+99.0)
	_footer.position = _next.position+Vector2(0,_next.size.y + 10)
	for index: int in values.size(): # 数额和热区一一对应。
		var item := RiftBattleRewardItem.new() # 实体铜筹以及按需拆账。
		_metrics.add_child(item)
		var line_y: float = inset+floori(float(index)/float(columns))*81.0 # 当前行落下的逻辑高度。
		item.position = Vector2((index%columns)*173.0,line_y)
		item.size = Vector2(173,81)
		item.setup(values[index],true)
		item.inspected.connect(inspected.emit)
		item.inspection_ended.connect(inspection_ended.emit)
		item.modulate.a = 0.0
		_clock.tween_property(item,"modulate:a",1.0,0.23).set_delay(0.22+index*0.055)
		_clock.tween_property(item,"position:y",line_y,0.28).from(line_y+14.0).set_delay(0.21+index*0.055)

## [param before] 实际结算前生命，[param after] 实际结算后生命。本场确实扣掉的铜扣沉下并变暗。
func _make_lives(before: int,after: int) -> void:
	var hue := Color("d59883") # 暗红珐琅与剩下的牌不争光。
	for index: int in clampi(maxi(before,after),0,RiftRunRules.INITIAL_LIVES): # 只画真正存在的生命。
		var seal := Control.new() # 一枚旧扣，描边和心形图共享中心。
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal.position = Vector2(index*91,0)
		seal.size = Vector2(78,78)
		seal.pivot_offset = seal.size*0.5
		_metrics.add_child(seal)
		seal.draw.connect(_life_rim.bind(seal,hue))
		var glyph := RiftAssemblyGlyph.icon(seal,"heal",39) # 与战斗常驻同一生命图案。
		glyph.tint = hue
		glyph.position = Vector2(19.5,19.5)
		glyph.size = Vector2(39,39)
		if index>=after:
			_clock.tween_property(seal,"modulate:a",0.28,0.23).set_delay(0.37)
			_clock.tween_property(seal,"position:y",12.0,0.28).set_delay(0.37)
			_clock.tween_property(seal,"scale",Vector2.ONE*0.86,0.28).set_delay(0.37)
	var shown: Label = RiftRouteConfig.caption(_metrics,"%d → %d"%[before,after] if before!=after else str(after),
		Vector2(maxi(before,after)*91+11,11),Vector2(210,62),39) # 不把生命扣账藏在颜色里。
	shown.add_theme_color_override("font_color",hue)

## [param seal] 生命铜扣，[param ink] 冷影下的受光色。
func _life_rim(seal: Control,ink: Color) -> void:
	var center: Vector2 = seal.size*0.5 # 框和原生命图同一圆心。
	seal.draw_circle(center+Vector2(3,6),37.0,Color("0e1615ae"),true,-1.0,true)
	seal.draw_circle(center,35.0,Color("272923"),true,-1.0,true)
	seal.draw_arc(center,34.0,0.0,TAU,45,Color(ink,0.61),2.0,true)
	seal.draw_arc(center,30.0,deg_to_rad(209),deg_to_rad(326),20,Color(ink,0.25),1.3,true)

## 保存画面和奖品都稳定后才让出继续按钮。
func _finish_intro() -> void:
	_introduced = true
	_enable()

## 可重复接收两条并行动作的完成信号。
func _enable() -> void:
	if not _departing and _introduced and not _spoils.busy:
		_locked = false
		_next.disabled = false
		_next.focus_mode = Control.FOCUS_ALL
		_tutorial_result()

## [param message] 原切场器的失败，恢复同一份已落盘的画面及可重试操作。
func allow_retry(message: String="") -> void:
	if not visible:
		return
	_departing = false
	_footer.text = message
	_table.modulate.a = 0.0
	_light.modulate.a = 1.0
	_copy.modulate.a = 1.0
	_photo.set_pose(_rest)
	_photo.modulate = Color.WHITE if bool(_receipt.get("victory",false)) else Color("aab59f")
	_enable()

## 收起结算时先完整交接画牌，再沿原入口请求离场。
func _request() -> void:
	if not is_visible_in_tree() or _locked:
		return
	RiftTutorialCue.complete(self,_tutorial_result_key())
	_locked = true
	_next.disabled = true
	if _saving:
		continue_requested.emit()
		return
	_departing = true
	inspection_ended.emit()
	_clock = _motion()
	_clock.tween_property(_copy,"modulate:a",0.0,0.23)
	_clock.tween_property(_light,"modulate:a",0.0,0.27)
	if RiftRunBattleBridge.returns_to_desk(str(_receipt.get("next_phase",""))):
		_table.texture = RiftRouteConfig.texture("table")
		_clock.tween_property(_table,"modulate:a",1.0,0.39)
		_clock.tween_property(_photo,"modulate",Color.WHITE,0.36)
		_clock.tween_method(_move_photo.bind(_photo.get_pose(),RETURN_POSE),0.0,1.0,0.40)
	else:
		var out: Dictionary = _photo.get_pose() # 其他去向不消费实体牌姿，继续向远处收束。
		out.alpha = 0.54
		out.y += 47.0
		out.z -= 65.0
		_clock.tween_method(_move_photo.bind(_photo.get_pose(),out),0.0,1.0,0.27)
	_clock.chain().tween_callback(continue_requested.emit)

## 当前离场就绪的原姿态，只通过已接受的原生切场交接一次。
func route_visual() -> Dictionary:
	if not _departing or not RiftRunBattleBridge.returns_to_desk(str(_receipt.get("next_phase",""))):
		return {}
	return {"pose":_photo.get_pose(),"face":_face_key}

## [param weight] 归一化时间，[param origin] 真实起点，[param target] 真实终点。
func _move_photo(weight: float,origin: Dictionary,target: Dictionary) -> void:
	var pose: Dictionary = origin.duplicate() # 同一牌厚度和光学中心。
	for key: String in ["x","y","z","w","h","rx","ry","rz","alpha"]: # 进场与离场使用统一的牌面字段。
		pose[key] = lerpf(float(origin[key]),float(target[key]),weight)
	_photo.set_pose(pose)

## 统一暂停时也能播完，重试清除过期动作。
func _motion() -> Tween:
	if _clock!=null and _clock.is_valid():
		_clock.kill()
	return create_tween().set_parallel(true).set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## [param event] 回车是新输入；有焦点的奖品可以主动查看。
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		return
	if get_viewport().gui_get_focus_owner() is RiftBattleRewardItem and not _departing:
		return
	get_viewport().set_input_as_handled()
	if event.pressed and not event.echo:
		_request()

## 与选关一样在窗口中仅做一次等比缩放。
func _fit() -> void:
	var factor: float = minf(size.x/DESIGN.x,size.y/DESIGN.y) # 两个界面的纸心始终重合。
	if factor>0.0:
		if Global.mobile.enabled:
			Global.mobile.fit(_stage, DESIGN, 0)
		else:
			_stage.scale = Vector2.ONE*factor
			_stage.position = (size-DESIGN*factor)*0.5
		_spoils.fit_render_scale(RiftPhysicalStage.output_scale(self,DESIGN))

## 只按真实结算回执说明收益、生命或待回溯状态。
func _tutorial_result_key() -> String:
	if bool(_receipt.get("victory",false)): return "rift_victory"
	if int(_receipt.get("lives_before",0))==int(_receipt.get("lives_after",0)) and not bool(_receipt.get("terminal",false)): return "rift_rewind"
	return "rift_defeat"

func _tutorial_result() -> void:
	if _saving or not _receipt.has("next_phase"): return
	var key: String=_tutorial_result_key()
	var words: String="阳光 + 经验" if key=="rift_victory" else "回溯 · 继续选择" if key=="rift_rewind" else "生命 −1"
	if bool(_receipt.get("terminal",false)) and not bool(_receipt.get("victory",false)):
		words="本局结束"
	RiftTutorialCue.offer(self,key,words,[_next],false,func(): return not _locked and not _departing and not _saving)
