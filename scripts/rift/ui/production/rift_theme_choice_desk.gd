## 首领后的下一章。签过的契纸打开勘景照片，选中的地图带着三层刻印交给真实路线。
extends Control

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")

## 两张实景印片和其艺术工艺。
const Photo := preload("res://scripts/rift/ui/production/rift_theme_photo.gd")
## 正交温室实景，聚光与相纸投影共用同一世界。
const TableLight := preload("res://scripts/rift/ui/production/rift_theme_table_light.gd")
## 已有的窗光迁移与原纸张拟音。
const LIGHT := preload("res://shaders/rift/rift_table_arrival.gdshader")
const Foley := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 植物纹样封套只在旧纸打开时出现。
const COVER := "res://assets/rift/ui/commerce/v3/handheld/gilt_cover.webp"
## 旧契纸展开的纸芯，位置以温室桌设计像素计。
const UNFOLD := {"x":960.0,"y":508.0,"w":473.0,"h":332.0,"z":0.0,"rx":0.0,"ry":0.0,"rz":0.0,"alpha":1.0}
## 复用大厅、战果和路线的比例。
const DESIGN := RiftRouteConfig.DESIGN

## 当前冻结的正式主题；放大只表示试阅。
var _state: RiftRunState
## 仍由权威选择控制器写入存档。
var _request: Callable
## 静止时唯一的舞台，所有实体和触区共用缩放。
var _stage: Control
## 同一片温室木纹。
var _table: TextureRect
## 大厅来时的短窗光迁移。
var _lighting: ShaderMaterial
## 只在选中时落在木纹上的低分辨率反光。
var _reflection: TextureRect
## 木面、相纸厚度及可移动聚光。
var _spot: TableLight
## 交来打开勘景册的原始相纸。
var _lead: RiftRouteCard
## 温室接触影与展开封套。
var _shadow: Texture2D
var _cover: Texture2D
## 正式照片，始终保持权威冻结顺序。
var _photos: Array[Photo]=[]
## 只记录实际下一章三个编号。
var _ruler: ChapterRuler
## 原桌面工具与无文案的确认箭头。
var _chrome: RiftRouteChrome
var _confirm: Button
## 只在存档失败时显示。
var _notice: Label
## 此次试阅位置，-1 表示尚未拿起任何相片。
var _selected := -1
## 等待保存的实际主题身份。
var _pending := ""
## 动作及菜单期间阻止抢选。
var _moving := true
var _menu := false
## 交接和试阅各自只有一条短时间轴。
var _motion: Tween
var _inspect: Tween
## 悬停相片及其唯一的追光动作。
var _hovered := -1
var _hover_motion: Tween

## [param state] 首领后的冻结去向。
static func accepts(state: RiftRunState) -> bool:
	return state!=null and state.rules.cycle!=null and state.data.phase==RiftRunState.THEME

## [param state] 只读取当前要展开的地图照片和一组共用素材。
static func arrival_resources(state: RiftRunState) -> PackedStringArray:
	var paths := PackedStringArray([COVER,TableLight.GRAIN,RiftRouteConfig.texture_path("table"),RiftRouteConfig.texture_path("shadow"),
		RiftRouteConfig.ART+"RiftSerif.otf",Foley.EVENT_ROOT+"transfer.ogg",Foley.EVENT_ROOT+"page.ogg",Foley.EVENT_ROOT+"locate.ogg",
		RiftUiFeedback.SOUND_ROOT+"launch_air.ogg"]) # 窗光与桌面资源沿用相邻场景。
	for key: String in state.data.theme_offers: # 不提早载入任何实际战斗或其他候选。
		var path: String=Photo.path_for(state,key) # 通用封皮已经在清单内。
		if not path.is_empty() and not paths.has(path):
			paths.append(path)
	return paths

## [param state] 冻结主题，[param requested] 原控制器，[param visual] 遮幕上的照片。
func setup(state: RiftRunState,requested: Callable,visual: Dictionary={}) -> void:
	_state=state
	_request=requested
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	_stage=Control.new()
	_stage.size=DESIGN
	_stage.clip_contents=true
	_stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_table=_image(RiftRouteConfig.texture("table"),Rect2(Vector2.ZERO,DESIGN))
	_spot=TableLight.new()
	_stage.add_child(_spot)
	_spot.setup(_table.texture)
	_reflection=_image(_wash(),Rect2(397,72,1126,810))
	_reflection.modulate.a=0.0
	_cover=load(COVER) as Texture2D
	_shadow=RiftRouteConfig.texture("shadow")
	_ruler=ChapterRuler.new()
	_stage.add_child(_ruler)
	_ruler.setup(int(state.data.floor)+1)
	_ruler.modulate.a=0.0
	var foil: Texture2D=Photo.make_foil() # 全桌共用一张窄边亮度采样。
	for id: String in state.data.theme_offers: # 同一材质的对象就是最终被选中的那一件。
		var photo := Photo.new() # 触区覆盖地图与真实地名。
		_stage.add_child(photo)
		photo.setup(state,id,_cover,_shadow,foil)
		_spot.add_photo(photo.art,photo.ink)
		photo.modulate.a=0.0
		photo.pressed.connect(_preview.bind(_photos.size()))
		photo.mouse_entered.connect(_hover.bind(true,_photos.size()))
		photo.mouse_exited.connect(_hover.bind(false,_photos.size()))
		_photos.append(photo)
	_lead=RiftRouteCard.new()
	_lead.shadow_texture=_shadow
	_stage.add_child(_lead)
	_take_photo(visual)
	_build_confirm()
	_notice=RiftRouteConfig.caption(_stage,"",Vector2(480,988),Vector2(960,48),24)
	_notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_color_override("font_color",Color("f0cdab"))
	_chrome=RiftRouteChrome.new()
	_stage.add_child(_chrome)
	_chrome.setup(state,requested,true)
	_chrome.overlay_changed.connect(_overlay)
	_chrome.modulate.a=0.0
	_sync_input()
	if Global.mobile.enabled:
		Global.mobile.use_wide(self)
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	_prepare_lighting()

## [param launch] 大厅原窗光，导入完成后释放材质。
func prepare_table_light(launch: Texture2D) -> void:
	if launch==null: return
	_lighting=ShaderMaterial.new()
	_lighting.shader=LIGHT
	_lighting.set_shader_parameter(&"before_light",launch)
	_table.material=_lighting

## 前一个旧版页面仍留在下面时先保留其首帧。
func cover_layout() -> void:
	_table.modulate.a=0.0

## [param state] 允许同批快照重读，不改照片及其选中状态。
func matches(state: RiftRunState) -> bool:
	return accepts(state) and state.data.run_id==_state.data.run_id and state.data.floor==_state.data.floor \
		and state.data.theme_offers==_state.data.theme_offers and state.data.get("theme_history",[])==_state.data.get("theme_history",[])

## [param state] 读回原拍照批次，[param message] 保存失败还显示实际信息。
func reconcile(state: RiftRunState,message: String) -> void:
	if not matches(state) or not preload("res://scripts/rift/ui/production/rift_view_revision.gd").accepts(_state,state): return
	_state=state
	_chrome.update_state(state)
	_pending=""
	_notice.text=message
	_sync_input()

## [param carry] 大厅或签契原件，[param finished] 布局就绪后开放实际选择。
func enter(carry: Dictionary,finished: Callable) -> void:
	if not carry.is_empty(): _take_photo(carry)
	_motion=_tween()
	_lead.front_texture=_cover
	var from: Dictionary=_lead.get_pose() # 第一个镜头保留上一环节的准确纸心。
	_motion.tween_method(_unfold.bind(from),0.0,RiftRouteTrajectory.TURN_SECONDS,.56)
	_motion.tween_property(_lead,"modulate:a",0.0,.15).set_delay(.46)
	if _table.modulate.a<1.0:
		_motion.tween_property(_table,"modulate:a",1.0,.32)
	if _lighting!=null:
		_motion.tween_method(_table_light,0.0,1.0,.56)
	_motion.tween_property(_ruler,"modulate:a",1.0,.29).set_delay(.32)
	_motion.tween_property(_ruler,"position:y",_ruler.position.y,.34).from(_ruler.position.y+15).set_delay(.32)
	_motion.tween_property(_chrome,"modulate:a",1.0,.24).set_delay(.49)
	_motion.tween_method(_open_light,0.0,1.0,.65).set_delay(.21)
	for index: int in _photos.size(): # 两张纸从同一本勘景集各自展开。
		var photo: Photo=_photos[index] # 与真实点击区域同步。
		var delay: float=.30+.081*index # 按纸厚度错开发牌，同源又不叠声。
		photo.position=Vector2(UNFOLD.x,UNFOLD.y)-Photo.PRINT_SIZE*.5
		photo.scale=Vector2.ONE*_scale_cards()*.73
		photo.rotation=-.075
		_motion.tween_property(photo,"position",_rest(index),.48).set_delay(delay).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		_motion.tween_property(photo,"scale",Vector2.ONE*_scale_cards(),.44).set_delay(delay)
		_motion.tween_property(photo,"rotation",_angle(index),.46).set_delay(delay)
		_motion.tween_property(photo,"modulate:a",1.0,.17).set_delay(delay)
		_motion.tween_method(photo.sweep.bind(.67),0.0,1.0,.47).set_delay(delay+.10)
	if DisplayServer.get_name()!="headless":
		_show_lit_stage()
		_motion.tween_property(_spot,"modulate:a",1.0,.32).set_delay(.18)
		var settle_time: float=.78+.081*maxi(0,_photos.size()-1) # 最后一张照片平移落稳时停止补帧。
		_motion.tween_method(_match_geometry,0.0,1.0,settle_time)
	_motion.tween_callback(Foley.contact.bind(self,"transfer_rub",.42)).set_delay(.24)
	_motion.tween_callback(Foley.contact.bind(self,"page_settle",.35)).set_delay(.67)
	_motion.finished.connect(_ready_pictures.bind(finished),CONNECT_ONE_SHOT)

## [param carry] 实物交接的数据；冷开时从中性勘景套取出照片。
func _take_photo(carry: Dictionary) -> void:
	var artwork: Texture2D=carry.get("art") as Texture2D # 旧契纸的图面不改色。
	if artwork==null and carry.has("face"):
		artwork=RiftRouteConfig.texture(str(carry.face))
	_lead.back_texture=artwork if artwork!=null else _cover
	_lead.set_pose(carry.get("pose",{"x":960.0,"y":493.0,"w":304.0,"h":445.0,"rz":.085,"alpha":0.0}))

## [param seconds] 原发牌姿态曲线真实秒，[param origin] 准确接过的原纸。
func _unfold(seconds: float,origin: Dictionary) -> void:
	_lead.set_pose(RiftRouteTrajectory.turn_pose(seconds,origin,UNFOLD))

## [param amount] 封套打开的一次短窗光，从金色扩开后落回桌面。
func _open_light(amount: float) -> void:
	var flare: float=sin(PI*amount) # 出发和收束都在暗部的同一原始木纹。
	_reflection.modulate=Color(.96,.82,.56,.42*flare*flare)

## [param amount] 大厅和温室的短交接曝光率。
func _table_light(amount: float) -> void:
	_lighting.set_shader_parameter(&"light_travel",amount)
	if is_equal_approx(amount,1.0):
		_table.material=null
		_lighting=null

## [param finished] 只有两张相片落稳才可拿起其中之一。
func _ready_pictures(finished: Callable) -> void:
	_lead.hide()
	_lead.back_texture=null
	_lead.front_texture=null
	for photo: Photo in _photos: # 停止刮光，不让已铺好的桌面保持任何动态材质。
		photo.clear_glint()
	_moving=false
	_sync_input()
	RiftTutorialCue.offer(self,"rift_theme","选下一个主题",_photos,false,func(): return not _moving and not _menu and _pending.is_empty())
	if finished.is_valid(): finished.call()

## 生效的是牌宽和肩距，罕见的旧配置超过两张也会自动布开。
func _scale_cards() -> float:
	return minf(1.0,1536.0/maxf(Photo.PRINT_SIZE.x,(_photos.size()-.11)*751.0))

## [param index] 冻结顺序的光学中心。
func _rest(index: int) -> Vector2:
	var offset: float=index-float(_photos.size()-1)*.5 # 摊开的两张地图都获得大面积。
	return Vector2(960+offset*752.0*_scale_cards(),516+8*absf(offset))-Photo.PRINT_SIZE*.5

## [param index] 同一张实物的轻微斜置。
func _angle(index: int) -> float:
	return clampf((index-float(_photos.size()-1)*.5)*.086,-.047,.047)

## 旧桌或原场景遮幕仍在时预热一次材质与阴影，不占用第一拍展纸。
func _prepare_lighting() -> void:
	if DisplayServer.get_name()=="headless": return
	for index: int in _photos.size(): # 先以落位的实体预热，入场会重置隐藏的初始姿态。
		var photo: Photo=_photos[index] # 二维原件仍透明。
		photo.position=_rest(index)
		photo.scale=Vector2.ONE*_scale_cards()
		photo.rotation=_angle(index)
	_spot.render(_photos,0.0,true)

## 照片露出前即启用同一实体；随原窗光渐显，不在落桌帧切换纸面。
func _show_lit_stage() -> void:
	_spot.modulate.a=0.0
	_spot.show()
	for photo: Photo in _photos: # 角花、读数和交互仍使用同一触区。
		photo.use_physical_print()
	_sync_lighting()

## [param active] 光标是否在地图内，[param index] 光锥跟随的相纸。
func _hover(active: bool,index: int) -> void:
	if _moving or _menu or not _pending.is_empty() or not _spot.visible: return
	if not active:
		if _hovered==index: _release_spot()
		return
	_hovered=index
	if _hover_motion!=null and _hover_motion.is_valid(): _hover_motion.kill()
	var photo: Photo=_photos[index] # 追光目标是这张相纸的当前姿态。
	var origin: Vector2=_light_center(photo) if _spot.focus<.035 else _spot.center # 暗场直接就位，亮场沿原光位滑行。
	_hover_motion=_tween()
	_hover_motion.tween_property(_spot,"hue",Color("fff0d9").lerp(photo.ink.lightened(.5),.22),.29)
	_hover_motion.tween_method(_aim_spot.bind(photo,origin,_spot.focus),0.0,1.0,.29)

## [param photo] 当前照亮的印片；灯珠略偏左下，让纸边的投影可见并照到铭签。
func _light_center(photo: Photo) -> Vector2:
	return photo.position+photo.pivot_offset+Vector2(-49,38)*photo.scale

## [param progress] 移灯进度，[param photo] 当前目标，[param origin] 动画开始时的光位，[param exposure] 起始焦度。
func _aim_spot(progress: float,photo: Photo,origin: Vector2,exposure: float) -> void:
	_spot.center=origin.lerp(_light_center(photo),progress)
	_set_focus(lerpf(exposure,1.0,progress))

## [param progress] 收纸进度，[param photo] 被移交的原片，[param origin] 原聚光中心，[param exposure] 起始焦度。
func _follow_departure(progress: float,photo: Photo,origin: Vector2,exposure: float) -> void:
	_spot.center=origin.lerp(_light_center(photo),smoothstep(0.0,.38,progress))
	_set_focus(lerpf(exposure,0.0,smoothstep(.19,.96,progress)))

## 鼠标离开或换章时按原亮度缓速退回，快速移动可打断。
func _release_spot() -> void:
	_hovered=-1
	if _hover_motion!=null and _hover_motion.is_valid(): _hover_motion.kill()
	_hover_motion=_tween()
	_hover_motion.tween_method(_set_focus,_spot.focus,0.0,.27)

## [param amount] 归一化焦度；按变换完成的当前姿态重绘灯光。
func _set_focus(amount: float) -> void:
	_spot.focus=amount
	_sync_lighting()

## 按当前焦度同步场景；灯和纸的变换在渲染器刷新图集前提交。
func _sync_lighting() -> void:
	if _spot.visible: _render_light(_spot.focus)

## [param amount] 0 为原窗光，1 为全聚焦。材质与光锥在独立世界内合成。
func _render_light(amount: float) -> void:
	_spot.render(_photos,amount)
	_reflection.self_modulate.a=1.0-amount
	_ruler.self_modulate=_spot.ink_at(Vector2(960,176))
	_chrome.modulate=Color(_spot.ink_at(Vector2(70,80)),_chrome.modulate.a)
	_confirm.modulate=Color(_spot.ink_at(_confirm.position+_confirm.size*_confirm.scale*.5),_confirm.modulate.a)
	for photo: Photo in _photos: # 铭签和角花跟着自己所在的桌面亮区。
		var at: Vector2=photo.position+photo.pivot_offset # 原光学中心，与模型枢轴一致。
		photo.set_lit_ink(_spot.ink_at(at),_spot.ink_at(at+Vector2(0,Photo.PRINT_SIZE.y*.59*photo.scale.y)))

## [param _weight] 仅用于沿用姿态时间轴；以本帧实际相纸变换合成。
func _match_geometry(_weight: float) -> void:
	_sync_lighting()

## 只有明确拿起照片才出现前往箭头。
func _build_confirm() -> void:
	_confirm=Button.new()
	_confirm.position=Vector2(903,888)
	_confirm.size=Vector2(114,65)
	_confirm.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	_confirm.add_theme_stylebox_override("normal",RiftUiStyle.style(Color("2a3026"),Color("c4ae7a"),11))
	_confirm.add_theme_stylebox_override("hover",RiftUiStyle.style(Color("414736"),Color("ebcf94"),11))
	_confirm.add_theme_stylebox_override("pressed",RiftUiStyle.style(Color("211f17"),Color("d1b378"),11))
	_confirm.add_theme_stylebox_override("focus",RiftUiStyle.style(Color.TRANSPARENT,Color("efcf91"),11))
	_confirm.pressed.connect(_submit)
	_confirm.mouse_entered.connect(_confirm_hover.bind(true))
	_confirm.mouse_exited.connect(_confirm_hover.bind(false))
	_stage.add_child(_confirm)
	var icon:=TextureRect.new() # 直接使用全模式原箭头，水平镜像为前往。
	icon.texture=RiftRouteConfig.icon("back")
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.flip_h=true
	icon.size=Vector2(52,44)
	icon.position=(_confirm.size-icon.size)*.5
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_confirm.add_child(icon)
	_confirm.hide()

## [param active] 贴在相片铭签上的前往箭头仍处于同一光池。
func _confirm_hover(active: bool) -> void:
	if _selected>=0:
		_hover(active,_selected)

## [param index] 先拿起照片试阅，由明确的箭头动作落存档。
func _preview(index: int) -> void:
	if _moving or _menu or not _pending.is_empty() or index==_selected: return
	_selected=index
	_notice.text=""
	if _inspect!=null and _inspect.is_valid(): _inspect.kill()
	var was_visible: bool=_confirm.visible # 照片间切换时确认箭头不反复闪烁。
	_confirm.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_theme_choice_desk._preview", "前往 ")+_photos[index].place
	_confirm.show()
	_inspect=_tween()
	var confirmation: Vector2=_rest(index)+Photo.PRINT_SIZE*.5+Vector2(199,229)*_scale_cards()-Vector2(0,17) # 前往箭头随本图铭签留在圆光内。
	_confirm.scale=Vector2.ONE*maxf(.69,_scale_cards())
	if not was_visible: _confirm.position=confirmation+Vector2(0,11)
	_inspect.tween_property(_confirm,"position",confirmation,.19)
	for entry: int in _photos.size(): # 沿原位置抬起选中的相纸。
		var photo: Photo=_photos[entry] # 两侧仍可直接点选。
		var picked: bool=entry==index # 非选中的照片保持清楚内容。
		photo.clear_glint()
		photo.set_selected(picked)
		_inspect.tween_property(photo,"position",_rest(entry)+Vector2(0,-18 if picked else 0),.20)
		_inspect.tween_property(photo,"scale",Vector2.ONE*_scale_cards()*(1.034 if picked else 1.0),.22)
		_inspect.tween_property(photo,"rotation",_angle(entry)*(.71 if picked else 1.0),.22)
		_inspect.tween_property(photo,"lift",1.0 if picked else 0.0,.22)
		_inspect.tween_property(photo,"modulate:a",1.0 if picked else .90,.20)
	var active: Photo=_photos[index] # 地图自己的材质颜色在桌上只留下淡淡反射。
	var center_x: float=_rest(index).x+Photo.PRINT_SIZE.x*.5 # 追光照在已选实体的中心。
	_inspect.tween_property(_reflection,"position:x",center_x-_reflection.size.x*.5,.34)
	_inspect.tween_property(_reflection,"modulate",Color(active.ink,.61),.26)
	_inspect.tween_method(active.sweep.bind(.90),0.0,1.0,.57).set_delay(.035)
	Foley.contact(self,"transfer_rub",.30)
	_ruler.set_ink(active.ink)
	if not was_visible:
		_inspect.tween_property(_confirm,"modulate:a",1.0,.18).from(0.0)
	_inspect.tween_method(_match_geometry,0.0,1.0,.22)
	_sync_input()
	if not _photos[index].is_hovered():
		_confirm.grab_focus()
		if _hovered<0: _hover(true,index)

## 对三层去向只提交一次，失败时留在原照片。
func _submit() -> void:
	if _selected<0 or _moving or _menu or not _pending.is_empty(): return
	_pending=_photos[_selected].id
	_notice.text=""
	_sync_input()
	_request.call("theme",_pending,{})

## [param state] 已正式进入的下一章，[param id] 成功保存的主题，[param finished] 原照片接入路线。
func play_committed(state: RiftRunState,id: String,finished: Callable) -> bool:
	if _selected<0 or id!=_pending or id!=_photos[_selected].id or str(state.data.theme)!=id:
		return false
	RiftTutorialCue.complete(self,"rift_theme")
	_moving=true
	if _inspect!=null and _inspect.is_valid(): _inspect.kill()
	if _hover_motion!=null and _hover_motion.is_valid(): _hover_motion.kill()
	_hovered=-1
	_sync_input()
	var chosen: Photo=_photos[_selected] # 始终沿用玩家点中的那一张地图。
	_stage.move_child(chosen,_lead.get_index()-int(chosen.get_index()<_lead.get_index()))
	_motion=_tween()
	_motion.tween_property(_confirm,"modulate:a",0.0,.20)
	_motion.tween_property(_chrome,"modulate:a",0.0,.20)
	_motion.tween_property(_reflection,"position:x",960-_reflection.size.x*.5,.56)
	_motion.tween_property(_reflection,"modulate",Color(chosen.ink,.76),.36)
	_motion.tween_property(chosen,"position",Vector2(960,551)-Photo.PRINT_SIZE*.5,.64)
	_motion.tween_property(chosen,"scale",Vector2.ONE*1.16,.64)
	_motion.tween_property(chosen,"rotation",0.0,.59)
	_motion.tween_property(chosen,"lift",0.0,.64)
	_motion.tween_property(chosen.readout,"modulate:a",0.0,.25).set_delay(.17)
	_motion.tween_property(chosen.trim_layer(),"modulate:a",0.0,.19).set_delay(.53)
	_motion.tween_property(chosen,"self_modulate:a",0.0,.19).set_delay(.53)
	_motion.tween_method(chosen.sweep.bind(1.0),0.0,1.0,.50).set_delay(.075)
	_motion.tween_method(_ruler.trace,0.0,1.0,.51).set_delay(.075)
	for index: int in _photos.size(): # 剩下的未选照片滑回桌边。
		var other: Photo=_photos[index] # 只移动在同一桌上的原件。
		if other==chosen: continue
		other.clear_glint()
		var drift: float=signf(other.position.x-chosen.position.x) # 离场方向继续使用原摆位。
		_motion.tween_property(other,"position",other.position+Vector2(drift*280,93),.42).set_trans(Tween.TRANS_CUBIC)
		_motion.tween_property(other,"rotation",other.rotation+drift*.10,.43)
		_motion.tween_property(other,"modulate:a",0.0,.34)
	_motion.tween_callback(RiftUiFeedback.cue.bind(self,"launch_air")).set_delay(.13)
	for beat: int in RiftCycleRules.FLOORS_PER_CYCLE: # 薄铜触点逐一配合三层印记。
		_motion.tween_callback(Foley.contact.bind(self,"stamp_locate",.19+beat*.045)).set_delay(.14+beat*.139)
	_motion.tween_callback(Foley.contact.bind(self,"page_settle",.34)).set_delay(.49)
	_motion.tween_method(_follow_departure.bind(chosen,_spot.center,_spot.focus),0.0,1.0,.64)
	_motion.chain().tween_property(_ruler,"modulate:a",0.0,.22).set_trans(Tween.TRANS_SINE)
	_motion.parallel().tween_property(_reflection,"modulate:a",0.0,.22)
	_motion.finished.connect(_carry_forward.bind(chosen,finished),CONNECT_ONE_SHOT)
	return true

## [param chosen] 同一张相片，[param finished] 下一手牌消费这一帧的真实边界。
func _carry_forward(chosen: Photo,finished: Callable) -> void:
	var center: Vector2=chosen.position+chosen.pivot_offset # 印纸与视角一起承接。
	var size_px: Vector2=Photo.PRINT_SIZE*chosen.scale # 纸宽和相片纹理保持连续。
	finished.call({"x":center.x,"y":center.y,"w":size_px.x,"h":size_px.y,
		"z":0.0,"rx":0.0,"ry":0.0,"rz":chosen.rotation,"alpha":1.0},chosen.art)

## [param active] 原生暂停工具保持输入独占。
func _overlay(active: bool) -> void:
	_menu=active
	_sync_input()

## 装配相纸和保存期间，保留原生按钮规则。
func _sync_input() -> void:
	var locked: bool=_moving or not _pending.is_empty() # 一次真实提交，不让离场的候选拦下点击。
	for photo: Photo in _photos:
		photo.disabled=locked or _menu
		photo.focus_mode=Control.FOCUS_NONE if photo.disabled else Control.FOCUS_ALL
	_confirm.disabled=locked or _menu or _selected<0
	_chrome.set_locked(locked)
	if _menu:
		if _hovered>=0: _release_spot()
		return
	if locked: return
	# 交还输入时光标可能已停在原处，重新确认光照目标。
	if _confirm.visible and _confirm.is_hovered():
		_confirm_hover(true)
		return
	for index: int in _photos.size():
		if _photos[index].is_hovered():
			_hover(true,index)
			return

## [param texture] 共用桌纹或掠过的微光，[param bounds] 同一设计画布位置。
func _image(texture: Texture2D,bounds: Rect2) -> TextureRect:
	var node := TextureRect.new() # 低分辨率柔光只有一张，不依赖全屏后处理。
	node.texture=texture
	node.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	node.position=bounds.position
	node.size=bounds.size
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_stage.add_child(node)
	return node

## 仅用小纹理亮起新地图的窗光，没有持续粒子。
func _wash() -> GradientTexture2D:
	var ramp := Gradient.new() # 暖亮中心至原木桌。
	ramp.offsets=PackedFloat32Array([0.0,.50,1.0])
	ramp.colors=PackedColorArray([Color("fff2d487"),Color("fff2d43c"),Color("fff2d400")])
	var result := GradientTexture2D.new() # 低带宽静态反射。
	result.width=128
	result.height=80
	result.gradient=ramp
	result.fill=GradientTexture2D.FILL_RADIAL
	result.fill_from=Vector2(.5,.47)
	result.fill_to=Vector2(1,.47)
	return result

## 横向照片和工具一起等比适配。
func _fit() -> void:
	if not is_instance_valid(_stage) or not _stage.is_inside_tree():
		return
	Phone.fit_photo(self, _stage, _table)
	var pixels: Vector2=Vector2(get_window().size) # 使用物理窗口大小，牵引受限的三维视口。
	_spot.fit(minf(pixels.x/DESIGN.x,pixels.y/DESIGN.y))
	_sync_lighting()

## 动作沿真实秒完成，战场倍速不改变纸张手感。
func _tween() -> Tween:
	return create_tween().set_ignore_time_scale(true).set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 新章节的三层印记。中心唯一的线刻给出路线，最后一个为守关形状。
class ChapterRuler extends Control:
	## 铜刻间距及刻线中心，单位为设计像素。
	const FIRST := Vector2(66,51)
	const GAP := 133.0
	## 真正下一章三个层号。
	var _digits: Array[int]=[]
	## 只排版一次的数字行与字墨中心，单位为设计像素。
	var _face: Font
	var _numerals: Array[TextLine]=[]
	var _ink_centers := PackedVector2Array()
	## 本张地图的铜纹色。
	var _ink := Color("baa988")
	## 选定后沿层印依次前行的光位，0 到 1。
	var _trace := 0.0

	## [param first] 下一章实际第一层。显示数字和守关形状。
	func setup(first: int) -> void:
		position=Vector2(761,125)
		size=Vector2(398,108)
		mouse_filter=Control.MOUSE_FILTER_IGNORE
		_face=RiftRouteConfig.font() # TextLine 只持有字形 RID，铜刻留住它对应的字库。
		var last: int=first+RiftCycleRules.FLOORS_PER_CYCLE-1 # 同组多位数共用字号。
		var points: int=mini(40,roundi(90.0/str(last).length())) # 三位及以上仍落在印边里面。
		for index: int in RiftCycleRules.FLOORS_PER_CYCLE: # 与真实循环长度一致。
			var layer: int=first+index # 层号而非章节 UI 编号。
			_digits.append(layer)
			var numeral := TextLine.new() # 字墨边界独立于字体为中文预留的行高。
			numeral.add_string(str(layer),_face,points)
			_numerals.append(numeral)
			_ink_centers.append(_glyph_center(numeral))
		accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_theme_choice_desk._tween", "第%d至%d层，末层有守关者")%[_digits.front(),_digits.back()]

	## [param line] 排版后的数字行。用实际渲染字墨居中，消除行框留白和字侧承。
	func _glyph_center(line: TextLine) -> Vector2:
		var server: TextServer=TextServerManager.get_primary_interface() # 读取当前字体的真实缓存。
		var pen := Vector2(0,line.get_line_ascent()) # TextLine 顶边到首个字基线。
		var bounds := Rect2() # 所有可见数字的并集。
		for glyph: Dictionary in server.shaped_text_get_glyphs(line.get_rid()):
			var face: RID=glyph.font_rid # 支持字库回退后得到的实际曲线。
			var px := Vector2i(glyph.font_size,0) # 未描边的字图缓存规格。
			var index: int=glyph.index # 塑形得到的字形 ID。
			server.font_render_glyph(face,px,index)
			var offset: Vector2=server.font_get_glyph_offset(face,px,index) # 墨迹左上角相对于基线。
			var extent: Vector2=server.font_get_glyph_size(face,px,index) # 该字真正的画面尺寸。
			var cell := Rect2(pen+offset,extent) # 不计算左右字侧留白。
			bounds=bounds.merge(cell) if bounds.has_area() else cell
			pen.x+=float(glyph.advance)
		return bounds.get_center() if bounds.has_area() else line.get_size()*.5

	## [param ink] 相片原世界的边框色。
	func set_ink(ink: Color) -> void:
		_ink=ink
		queue_redraw()

	## [param value] 从第一印到最后一印的光迹。
	func trace(value: float) -> void:
		_trace=value
		queue_redraw()

	## 印线、节点与 Boss 菱形在一层画布上，只有交接时扫光。
	func _draw() -> void:
		if _digits.is_empty(): return
		var end: Vector2=FIRST+Vector2(GAP*(_digits.size()-1),0) # 三层全部可见。
		draw_line(FIRST-Vector2(37,-2),end+Vector2(37,2),Color("111710bf"),4.7,true)
		draw_line(FIRST-Vector2(37,0),end+Vector2(37,0),Color(_ink,.32),1.4,true)
		if _trace>0.0:
			var progress: Vector2=(FIRST-Vector2(30,0)).lerp(end+Vector2(31,0),_trace) # 光迹越过最后一层作为完整的收势。
			draw_line(FIRST-Vector2(30,0),progress,Color(_ink,.87),2.6,true)
		for index: int in _digits.size(): # 节点形状不依赖色觉。
			var at: Vector2=FIRST+Vector2(GAP*index,0) # 铜托与相应数字一起受光。
			var crossing: float=(index+.14)/_digits.size() # 每层各被点亮一次。
			var lit: bool=_trace>0.0 and _trace>=crossing
			var flash: float=clampf(1.0-(_trace-crossing)*6.2,0.0,1.0) if lit else 0.0 # 外铜纹释放一次轻微余光。
			if flash>0.0:
				draw_arc(at,40+(1-flash)*13.0,0,TAU,48,Color(_ink,flash*.64),2.1,true)
			if index==_digits.size()-1:
				var crown := PackedVector2Array([at+Vector2(0,-37),at+Vector2(36,0),at+Vector2(0,37),at-Vector2(36,0)]) # 最后一层留尖拱铁印。
				draw_colored_polygon(crown,Color("5c412a") if lit else Color("342820"))
				crown.append(crown[0])
				draw_polyline(crown,Color("deb780") if lit else Color("b98770"),1.8,true)
			else:
				draw_circle(at+Vector2(0,3),30,Color("161913db"),true,-1.0,true)
				draw_circle(at,30,Color("4e4932") if lit else Color("293027"),true,-1.0,true)
				draw_arc(at,30,0,TAU,42,Color(_ink,1.0 if lit else .76),1.65,true)
				draw_arc(at,26,3.4,5.3,16,Color(_ink,.38),1.0,true)
			_numerals[index].draw(get_canvas_item(),at-_ink_centers[index],Color("f0e4c8"))
