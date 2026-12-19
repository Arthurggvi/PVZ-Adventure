## 植物收藏展示：品质光场、真实装配点、无常驻槽号和连线。
extends Control
class_name RiftAssemblyStage

signal base_selected
signal slot_selected(index: int)
signal dropped(index: int,uid: String)
signal drag_candidate(uid: String)
signal drag_finished
signal target_hover(index: int,uid: String,active: bool)
var _title: Label
var _stars: HBoxContainer
var _notice: Label
var _portrait: TextureRect
var _slots: Array[RiftAssemblyDrag]=[]
var _uid: String=""
var _species: int=-1
var _selected: int=-1
const Gesture = preload("res://scripts/rift/ui/production/rift_assembly_gesture.gd")
var _gesture: Gesture
var _compact: bool
var _stage_art: Texture2D
var _recess: Texture2D
var _light: GradientTexture2D
var _equipped: Array[String]=[]
var _platform: Rect2
var _notice_version: int=0
var _tier: Color=Color("c9c4b8")
var _grade: int=-1
var _unload: Button
func setup(gesture: Gesture,compact: bool=false) -> void:
	_gesture=gesture
	_compact=compact
	_stage_art=load("res://assets/rift/ui/assembly_pedestal.webp") as Texture2D
	_recess=load("res://assets/rift/ui/assembly_recess.webp") as Texture2D
	_light=GradientTexture2D.new()
	_light.width=128
	_light.height=128
	_light.fill=GradientTexture2D.FILL_RADIAL
	_light.fill_from=Vector2(.5,.5)
	_light.fill_to=Vector2(1,.5)
	_light.gradient=Gradient.new()
	custom_minimum_size=Vector2(240,275 if compact else 380)
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	_title=RiftAssemblyTheme.heading(self,"",34 if compact else 44)
	_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_stars=HBoxContainer.new()
	_stars.alignment=BoxContainer.ALIGNMENT_CENTER
	_stars.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_stars)
	_portrait=TextureRect.new()
	_portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter=Control.MOUSE_FILTER_STOP
	_portrait.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	_portrait.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed: base_selected.emit())
	add_child(_portrait)
	RiftAssemblyHover.bind(_portrait,{})
	_notice=RiftUiStyle.label(self,"",17 if compact else 20,RiftAssemblyTheme.MUTED)
	_notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_notice.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_unload=RiftUiStyle.button(self,"×",func(): dropped.emit(_selected,""))
	_unload.add_theme_font_size_override("font_size",32 if Global.mobile.enabled else 24)
	_unload.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color("2c231c"),Color("69533d"),12))
	_unload.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("50362b"),Color("cf8278"),12))
	_unload.custom_minimum_size=Vector2(56,56) if Global.mobile.enabled else Vector2(32,32)
	RiftAssemblyHover.bind(_unload,{"kind":"fact","title":"卸下弹药","body":"保留在收纳区，可重新装配。"})
	_unload.hide()
	resized.connect(_layout)
func update(build: RiftBuildState,uid: String,slot: int,can_equip: Callable,owners: Dictionary) -> void:
	_uid=uid
	_selected=slot
	_notice_version+=1
	_notice.text=""
	for button: RiftAssemblyDrag in _slots:
		remove_child(button)
		button.queue_free()
	_slots.clear()
	RiftUiStyle.clear(_stars)
	_equipped=build.sockets(uid)
	var record: Dictionary=build.inventory.card(uid)
	if record.is_empty():
		_title.text=Global.localization.revision_text("ui.rift.ui.production.rift_assembly_stage.update", "选择基座")
		_portrait.texture=null
		RiftAssemblyHover.change(_portrait,{})
		_species=-1
		_grade=-1
		_tier=Color("c9c4b8")
		_title.add_theme_color_override("font_color",RiftAssemblyTheme.TEXT)
		_unload.hide()
		_layout()
		return
	_title.text=RiftCardText.display_name_for(build,record)
	var tier: Color=RiftAssemblyTheme.tier(int(record.score))
	_title.add_theme_color_override("font_color",tier)
	var grade: int=RiftRarity.tier(int(record.score))
	if grade!=_grade:
		_tier=tier
		_grade=grade
		_update_light(grade)
	if int(record.stars)>0: RiftAssemblyRow.stars(_stars,int(record.stars),_compact)
	var species: int=int(build.base_definition(uid).species)
	if _species!=species:
		_species=species
		var path: String="res://assets/rift/ui/portraits/base_%d.webp"%species
		_portrait.texture=load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else RiftUiArt.texture("base_%d"%species)
		RiftUiFeedback.reveal(_portrait,.16)
	RiftAssemblyHover.change(_portrait,RiftAssemblyModel.card(build,uid,owners))
	for index: int in _equipped.size(): _add_slot(build,_equipped[index],index,can_equip,owners)
	mark_targets("",can_equip)
	_layout()
## 静态、低照度、平滑衰减，无逐帧着色器或呼吸闪烁。
func _update_light(grade: int) -> void:
	var strength: float=[.09,.18,.26,.30][clampi(grade,0,3)]
	_light.gradient.offsets=PackedFloat32Array([0,.36,.74,1])
	_light.gradient.colors=PackedColorArray([Color(_tier,strength),Color(_tier,strength*.57),Color(_tier,strength*.12),Color(_tier,0)])
func _add_slot(build: RiftBuildState,ammo: String,index: int,can_equip: Callable,owners: Dictionary) -> void:
	var card: Dictionary=build.inventory.card(ammo)
	var title: String="空置" if card.is_empty() else RiftCardText.display_name_for(build,card)
	var art: String="" if card.is_empty() else RiftUiArt.card_key(build,card)
	var button:=RiftAssemblyDrag.new()
	add_child(button)
	_slots.append(button)
	button.socket_style(_recess,index==_selected)
	if not art.is_empty():
		var icon:=RiftUiArt.picture(button,art,Vector2.ZERO)
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left=15
		icon.offset_right=-15
		icon.offset_top=15
		icon.offset_bottom=-15
	button.configure(_gesture,ammo,title,art,func(candidate: String): return can_equip.call(index,candidate),func(candidate: String): dropped.emit(index,candidate))
	RiftAssemblyHover.bind(button,{"kind":"slot","slot":index,"item":RiftAssemblyModel.card(build,ammo,owners)})
	button.drag_started.connect(drag_candidate.emit)
	button.drag_ended.connect(drag_finished.emit)
	button.preview_changed.connect(func(candidate: String,active: bool): target_hover.emit(index,candidate,active))
	RiftUiFeedback.bind_button(button)
	button.pressed.connect(func():
		if button.is_inside_tree(): slot_selected.emit(index))
## 主动取消手势时不依赖系统迟到的 DRAG_END 信号。
func clear_drop_previews() -> void:
	for button: RiftAssemblyDrag in _slots:
		button.clear_preview()

func mark_targets(ammo: String,can_equip: Callable) -> void:
	for i: int in _slots.size():
		var mode: String="selected" if i==_selected and not _equipped[i].is_empty() else ("filled" if not _equipped[i].is_empty() else "")
		if not ammo.is_empty() and ammo!=_equipped[i]:
			mode=("replace" if not _equipped[i].is_empty() else "available") if bool(can_equip.call(i,ammo)) else "invalid"
		_slots[i].mode(mode)
	_unload.visible=ammo.is_empty() and _selected>=0 and _selected<_equipped.size() and not _equipped[_selected].is_empty()
	_layout()
func flash(message: String,ok: bool,index: int=-1) -> void:
	_notice_version+=1
	var version: int=_notice_version
	_notice.text=message
	_notice.add_theme_color_override("font_color",RiftAssemblyTheme.color("positive" if ok else "negative"))
	if index>=0 and index<_slots.size(): RiftUiFeedback.pulse(_slots[index],ok)
	get_tree().create_timer(1.3).timeout.connect(func():
		if is_instance_valid(self) and version==_notice_version: _notice.text="")
func _layout() -> void:
	if _title==null: return
	var top: float=67 if _compact else 86
	_title.position=Vector2(0,12)
	_title.size=Vector2(size.x,44 if _compact else 55)
	_stars.position=Vector2(0,51 if _compact else 65)
	_stars.size=Vector2(size.x,25)
	_notice.position=Vector2(0,size.y-27)
	_notice.size=Vector2(size.x,27)
	var bottom: float=size.y-28
	var height: float=maxf(100,bottom-top)
	var count: int=_slots.size()
	var rows: int=maxi(1,ceili(count/2.0))
	var edge: float=clampf(minf((height-rows*22)/rows,size.x*.16),40,82 if _compact else 100)
	var step: float=edge+22
	var inner: float=size.x-2*(edge+20) if count>0 else size.x-22
	var w: float=minf(maxf(96,inner*.91),300 if _compact else 360)
	var platform_y: float=bottom-w*.275
	_platform=Rect2((size.x-w)*.5,platform_y-w*.147,w,w*216.0/512.0)
	var bounds: Rect2=RiftAssemblyPortraitBounds.bounds(_species)
	var factor: float=minf(minf(inner*.94/maxf(1,bounds.size.x),(height-w*.14)/maxf(1,bounds.size.y)),1.12)
	var hero: float=320*maxf(.20,factor)
	_portrait.size=Vector2(hero,hero)
	_portrait.position=Vector2(size.x*.5-bounds.get_center().x*hero/320.0,platform_y-bounds.end.y*hero/320.0+2)
	for i: int in count:
		var side: int=i%2
		var row: int=i/2
		var side_count: int=ceili(float(count-side)/2.0)
		var y: float=top+(height-(side_count*step-22))*.5+row*step
		var curve: float=absf(float(row)-(side_count-1)*.5)*12.0
		_slots[i].position=Vector2(9+curve if side==0 else size.x-edge-9-curve,y)
		_slots[i].size=Vector2(edge,edge)
	if _unload.visible and _selected<_slots.size():
		_unload.position=_slots[_selected].position+Vector2(edge-24,0)
		if Global.mobile.enabled:
			# 左右插槽都向内让开包边，避免点卸下时误选相邻槽位。
			_unload.position.x=clampf(_slots[_selected].position.x+edge-16, 0, size.x-_unload.size.x)
			_unload.position.y-=16
		move_child(_unload,get_child_count()-1)
	queue_redraw()
func _draw() -> void:
	if size.x<1 or size.y<1 or _uid.is_empty(): return
	if _light!=null:
		var w: float=minf(size.x*.94,size.y*.95)
		draw_texture_rect(_light,Rect2(Vector2((size.x-w)*.5,size.y*.12),Vector2(w,size.y*.76)),false)
	if _stage_art!=null: draw_texture_rect(_stage_art,_platform,false)
