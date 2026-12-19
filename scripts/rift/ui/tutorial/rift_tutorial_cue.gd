## 非模态实物引导：纸签入场、墨迹描线、真实拖动路径；不截获游戏操作。
extends Control
class_name RiftTutorialCue

const KEY := "RiftTutorialCue"
## 纸签与步骤定位共用的局部笔迹。
const Prompt := preload("res://scripts/rift/ui/tutorial/rift_tutorial_prompt_art.gd")
## 节点与档案绑定、目标和输入资格。
var _step: String
var _profile: AdventureState
var _anchors: Array=[]
var _copy: String
var _drag: bool=false
var _gate: Callable
## 可选的手势路径提供器，返回已投影到视口的两个端点。
var _trace: Callable
## 最近一次取样的路径，随页面位置调整。
var _trace_points := PackedVector2Array()
## 实体纸签和确认扣。
var _tag: Panel
var _label: Label
var _dismiss: Button
## 当前实际视口几何及有限时间轴。
var _rects: Array[Rect2]=[]
var _elapsed: float=0.0
var _sample: float=0.0
var _muted: bool=true
var _target_pos: Vector2
var _laid_out: bool=false
var _retiring: bool=false
var _font_size: int=0

## [param host] 页面，[param step] 稳定节点，[param copy] 短提示，[param anchors] 实际控件/投影矩形。
## [param drag] 是否演示拖放，[param gate] 当前可操作条件。
## [param trace] 可选的实物手势路径，返回视口坐标的起止点。
static func offer(host: Control,step: String,copy: String,anchors: Array=[],drag: bool=false,gate: Callable=Callable(), trace: Callable=Callable()) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree(): return
	var state: AdventureState=RiftTutorialProgress.profile()
	if not RiftTutorialProgress.pending(state,step): return
	var existing:=host.get_node_or_null(KEY) as RiftTutorialCue
	if existing!=null:
		if existing._step==step:
			var changed: bool=existing._copy!=copy or existing._anchors!=anchors or existing._drag!=drag
			existing._anchors=anchors
			existing._copy=copy
			existing._drag=drag
			existing._gate=gate
			existing._trace=trace
			existing._label.text=copy
			if changed:
				existing._elapsed=0
				existing._sample=0
			return
		existing._retire()
	var cue:=RiftTutorialCue.new()
	cue.name=KEY
	cue._profile=state
	cue._step=step
	cue._copy=copy
	cue._anchors=anchors
	cue._drag=drag
	cue._gate=gate
	cue._trace=trace
	host.add_child(cue)
	cue.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## [param host] 页面，[param step] 实际完成的操作。
static func complete(host: Control,step: String) -> void:
	if not is_instance_valid(host): return
	var cue:=host.get_node_or_null(KEY) as RiftTutorialCue
	if cue!=null and cue._step==step: cue._ack()

## 页面离场立即清理，不给失效控件保留尾帧。
static func clear(host: Control) -> void:
	if not is_instance_valid(host): return
	var cue:=host.get_node_or_null(KEY) as RiftTutorialCue
	if cue!=null: cue._remove()

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	z_index=60
	_tag=Panel.new()
	_tag.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_tag.add_theme_stylebox_override("panel", Prompt.tag_skin())
	add_child(_tag)
	_tag.draw.connect(func(): Prompt.mark_tag(_tag, _drag or _trace.is_valid()))
	_label=Label.new()
	_label.text=_copy
	_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color",Prompt.LETTERS)
	_label.add_theme_font_override("font",RiftRouteConfig.font())
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tag.add_child(_label)
	_dismiss=Button.new()
	_dismiss.text="×"
	_dismiss.accessibility_name=Global.localization.revision_text("ui.rift.ui.tutorial.rift_tutorial_cue._ready", "关闭本条引导")
	_dismiss.focus_mode=Control.FOCUS_NONE
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]: # 收起动作沿用纸签墨色。
		_dismiss.add_theme_color_override(state, Prompt.LETTERS)
	_dismiss.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_dismiss.add_theme_stylebox_override("hover", Prompt.tag_skin(true))
	_dismiss.add_theme_stylebox_override("pressed", Prompt.tag_skin(true))
	_dismiss.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_tag.add_child(_dismiss)
	_dismiss.pressed.connect(_ack)
	_tag.hide()
	resized.connect(func(): _laid_out = false)

## 活动期完整刷新；安静后每秒二十次检查实际锚点，几何不变不重绘。
func _process(delta: float) -> void:
	if not RiftTutorialProgress.pending(_profile,_step):
		_remove()
		return
	_sample+=delta
	if (_elapsed>=Prompt.DURATION or _muted) and _sample<.05: return
	var dt: float=_sample
	_sample=0
	var old: Array[Rect2]=_rects.duplicate()
	var was_muted: bool=_muted
	_muted=(_gate.is_valid() and not bool(_gate.call())) or get_viewport().gui_is_dragging()
	_rects.clear()
	if not _muted:
		_project()
	_muted=_muted or (not _anchors.is_empty() and _rects.is_empty()) or (_drag and _rects.size() != 2)
	var old_trace: PackedVector2Array = _trace_points # 静止后只在封条位置实际改变时重绘。
	_trace_points = _trace.call() if not _muted and _trace.is_valid() else PackedVector2Array()
	_tag.visible=not _muted
	if _muted:
		if not was_muted: queue_redraw()
		return
	var moving: bool=_elapsed<Prompt.DURATION
	_elapsed=minf(_elapsed+dt,Prompt.DURATION)
	if not _laid_out or old!=_rects or moving or was_muted or old_trace != _trace_points:
		_layout_tag(dt)
		queue_redraw()

## 投影实际控件四角，不使用屏幕硬编码热区。
func _project() -> void:
	var inverse: Transform2D=get_global_transform_with_canvas().affine_inverse()
	for item: Variant in _anchors:
		var rect:=Rect2()
		if item is Rect2:
			rect=item
		elif typeof(item) == TYPE_OBJECT and is_instance_valid(item) and item is Control and item.is_visible_in_tree():
			var matrix: Transform2D=item.get_global_transform_with_canvas()
			rect=Rect2(matrix*Vector2.ZERO,Vector2.ZERO)
			for corner: Vector2 in [Vector2(item.size.x,0),item.size,Vector2(0,item.size.y)]:
				rect=rect.expand(matrix*corner)
		else: continue
		if rect.size.x>1 and rect.size.y>1:
			_rects.append(Rect2(inverse*rect.position,inverse.basis_xform(rect.size)).abs())

## 先测纸签尺寸，再用实际目标的外侧空间；锚点移动时低通跟随。
func _layout_tag(dt: float) -> void:
	var px: int=clampi(roundi(size.y * 0.035), 16, 32)
	if px!=_font_size:
		_font_size=px
		_label.add_theme_font_size_override("font_size",px)
		_dismiss.add_theme_font_size_override("font_size",px+6)
	var line: float=_label.get_theme_font("font").get_string_size(_copy,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var margin: float = px * 1.58 # 左侧容纳真实操作记号，右侧是关闭热区。
	_tag.size = Vector2(minf(maxf(1.0, size.x - 20.0), line + margin * 2.0 + 14.0), maxf(36.0, px * 1.80))
	_label.position = Vector2(margin + 5.0, 0)
	_label.size = Vector2(maxf(1.0, _tag.size.x - margin * 2.0 - 10.0), _tag.size.y)
	_dismiss.position = Vector2(_tag.size.x - margin - 3.0, 3.0)
	_dismiss.size = Vector2(margin, _tag.size.y - 6.0)
	_tag.queue_redraw()
	var bounds: Rect2=_rects[0] if not _rects.is_empty() else Rect2(Vector2(size.x*.5,size.y*.17),Vector2.ZERO)
	if not _drag:
		for rect: Rect2 in _rects: bounds=bounds.merge(rect)
	var top: float = bounds.position.y - _tag.size.y - 14.0 # 先把说明放在物件外。
	var y: float = top if top >= 8.0 else bounds.end.y + 14.0 # 上方放不下时改放在下方。
	var x: float = bounds.get_center().x - _tag.size.x * 0.5 # 单目标或卡组居中。
	if _drag and _rects.size() == 2:
		var landing: Vector2 = _rects[1].get_center() # 路径去往实际落点，纸签可移到反方向。
		var crosses_tag: bool = landing.y < bounds.position.y if top >= 8.0 else landing.y > bounds.end.y # 路径是否经过原纸签所在侧。
		if crosses_tag:
			var left: float = bounds.position.x - _tag.size.x - 12.0 # 纸签与源牌侧边的间隔。
			var right: float = bounds.end.x + 12.0 # 在另一侧使用相同间隔。
			var left_fits: bool = left >= 8.0 # 不让关闭扣落到视口外。
			var right_fits: bool = right + _tag.size.x <= size.x - 8.0 # 保持同样的右边距。
			if left_fits and (landing.x >= bounds.get_center().x or not right_fits):
				x = left
			elif right_fits:
				x = right
	var pos := Vector2(clampf(x, 8.0, maxf(8.0, size.x - _tag.size.x - 8.0)), clampf(y, 8.0, maxf(8.0, size.y - _tag.size.y - 8.0))) # 小窗口仍可关闭纸签。
	_target_pos=pos if not _laid_out else _target_pos.lerp(pos,1-exp(-dt*16))
	_laid_out=true
	var opacity: float = smoothstep(0.02, 0.29, _elapsed) # 只做一次短入场。
	_tag.pivot_offset = _tag.size * 0.5
	_tag.position = _target_pos + Vector2(0, -7.0 * (1.0 - opacity))
	_tag.modulate.a = opacity

func _draw() -> void:
	if _muted:
		return
	Prompt.draw(self, _rects, _elapsed, _drag, _trace_points)

func _ack() -> void:
	RiftTutorialProgress.finish(_profile,_step)
	_retire()

## 完成后名称立即让给下一节点，纸签自然退场；退出尾帧完全不可操作。
func _retire() -> void:
	if _retiring: return
	_retiring=true
	name="RiftTutorialCueTail%d"%get_instance_id()
	set_process(false)
	mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED
	var exit:=create_tween().set_parallel(true).set_ignore_time_scale(true)
	exit.tween_property(self,"modulate:a",0.0,.22).set_trans(Tween.TRANS_SINE)
	exit.tween_property(_tag,"position:y",_tag.position.y-10,.22).set_trans(Tween.TRANS_CUBIC)
	exit.tween_property(_tag,"rotation",.025,.22)
	exit.chain().tween_callback(_remove)

func _remove() -> void:
	hide()
	set_process(false)
	if get_parent()!=null: get_parent().remove_child(self)
	queue_free()
