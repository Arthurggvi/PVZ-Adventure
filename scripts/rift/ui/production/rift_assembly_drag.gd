## 列表与圆形弹槽共享真实UID拖放；拖动候选不改变存档。
extends Button
class_name RiftAssemblyDrag

signal drag_started(uid: String)
signal drag_ended
signal preview_changed(uid: String,active: bool)
const Gesture = preload("res://scripts/rift/ui/production/rift_assembly_gesture.gd")
var _gesture: Gesture
var _uid: String=""
var _name: String=""
var _art: String=""
var _accept: Callable
var _drop: Callable
var _hover_uid: String=""
var _legal: bool=false
var _payload: Dictionary={}
var _slot_mode: String=""
var _ring: Texture2D
var _selected: bool=false

func configure(gesture: Gesture,uid: String,caption: String,art: String,accept: Callable=Callable(),drop: Callable=Callable()) -> void:
	_gesture=gesture
	_uid=uid
	_name=caption
	_art=art
	_accept=accept
	_drop=drop

func socket_style(texture: Texture2D,selected: bool) -> void:
	_ring=texture
	_selected=selected
	for key: String in ["normal","hover","pressed","focus","disabled"]:
		add_theme_stylebox_override(key,StyleBoxEmpty.new())
	queue_redraw()

func mode(value: String) -> void:
	if _slot_mode==value: return
	_slot_mode=value
	queue_redraw()

func _draw() -> void:
	if _ring==null:
		if _accept.is_valid() and not _hover_uid.is_empty():
			draw_rect(Rect2(Vector2(1,1),size-Vector2(2,2)),RiftAssemblyTheme.color("positive" if _legal else "negative"),false,2.0)
		return
	var d: float=minf(size.x,size.y)
	var at:=Vector2((size.x-d)*.5,0)
	var filled: bool=not _uid.is_empty()
	var engaged: bool=not _slot_mode.is_empty() or not _hover_uid.is_empty()
	draw_texture_rect(_ring,Rect2(at,Vector2(d,d)),false,Color(1,1,1,.90 if filled or engaged else .35))
	if not filled:
		var c: Vector2=at+Vector2(d,d)*.5
		var ink:=Color("9d866a") if engaged else Color("625444")
		draw_line(c-Vector2(5,0),c+Vector2(5,0),ink,1.5,true)
		draw_line(c-Vector2(0,5),c+Vector2(0,5),ink,1.5,true)
	var color: Color={"available":Color("91b587"),"replace":Color("d2b276"),"invalid":Color("9b655a"),"selected":Color("d0ae77"),"filled":Color("9b815d")}.get(_slot_mode,Color(0,0,0,0))
	if not _hover_uid.is_empty():
		color=(Color("d2b276") if _slot_mode=="replace" else RiftAssemblyTheme.color("positive")) if _legal else RiftAssemblyTheme.color("negative")
	if color.a>0:
		draw_arc(at+Vector2(d,d)*.5,d*.465,0,TAU,56,color,2.2 if _selected or not _hover_uid.is_empty() else 1.5,true)

func _get_drag_data(_at: Vector2) -> Variant:
	if _uid.is_empty() or disabled or not is_inside_tree() or _gesture==null or not _gesture.enabled: return null
	drag_started.emit(_uid)
	_payload=_gesture.payload()
	if _payload.is_empty() or _payload.get("rift_ammo")!=_uid: return null
	var preview:=PanelContainer.new()
	preview.add_theme_stylebox_override("panel",RiftAssemblyTheme.flat(Color("3e3228"),RiftAssemblyTheme.GOLD))
	var row:=HBoxContainer.new()
	preview.add_child(row)
	RiftUiArt.picture(row,_art,Vector2(50,50))
	RiftAssemblyTheme.heading(row,_name,19)
	set_drag_preview(preview)
	RiftUiFeedback.cue(self,"card")
	return _payload

func _can_drop_data(_at: Vector2,data: Variant) -> bool:
	if disabled or not is_inside_tree() or _gesture==null or not _gesture.accepts(data) or not _accept.is_valid(): return false
	var uid: String=str(data.rift_ammo)
	var legal: bool=bool(_accept.call(uid))
	if uid!=_hover_uid or legal!=_legal:
		_hover_uid=uid
		_legal=legal
		preview_changed.emit(uid,true)
		queue_redraw()
	return _legal

func _drop_data(at: Vector2,data: Variant) -> void:
	if _can_drop_data(at,data) and _drop.is_valid():
		_drop.call(str(data.rift_ammo))

## 清理原生拖拽及主动撤销共用的目标反馈。
func clear_preview() -> void:
	if _hover_uid.is_empty(): return
	var previous: String=_hover_uid
	_hover_uid=""
	_legal=false
	preview_changed.emit(previous,false)
	queue_redraw()

func _notification(what: int) -> void:
	if what==NOTIFICATION_DRAG_END or what==NOTIFICATION_MOUSE_EXIT:
		clear_preview()
	if what==NOTIFICATION_DRAG_END and not _payload.is_empty():
		var ended: Dictionary=_payload
		_payload={}
		if _gesture!=null and _gesture.accepts(ended):
			drag_ended.emit()
