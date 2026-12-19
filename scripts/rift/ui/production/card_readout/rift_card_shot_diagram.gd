## 只读的弹道示意。画线对应基座的弹道，点亮真实槽位以说明取弹方式。
extends Control

## 图示的最大播放时间，单位为真实秒；停好后只留轨迹和槽位。
const SECONDS: float = 2.1
## 与装配台同一套圆点的设计像素；圆点之间留给当前取弹的光环。
const SLOT_EDGE: int = 12
## 预览进度，只由一次性时间轴驱动。
var _phase: float = 0.0
## 基座的弹道、槽位顺序及可选发射策略。
var _firing: Dictionary
## 根据深色桌面或暖纸详情选择对比度。
var _ink: Color
## 画板及轮廓的底色。
var _plate: StyleBoxFlat
## 实际取弹槽的轻描边，与发射路径保持视觉分隔。
var _rail: StyleBoxFlat
## 复用装配台真实的实心与空心弹槽标记。
var _pips: RiftAssemblyGlyph
## 连续攻击组的真实取槽样本；空槽也参与选择。
var _samples: Array[PackedInt32Array] = []

## [param firing] 当前卡的真实发射形态，[param paper] 是否使用深墨浅纸配色。
func setup(firing: Dictionary, paper: bool) -> void:
	_firing = firing
	_ink = _semantic_ink("control",paper)
	_plate = RiftAssemblyTheme.flat(Color("#62482510") if paper else Color("#101711aa"),
		Color("#745d3840") if paper else Color("#b0bb8c47"),5)
	_rail = RiftAssemblyTheme.flat(Color(_ink,.08),Color(_ink,.26),8)
	custom_minimum_size = Vector2(246,84)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var count: int = int(firing.get("slots",0)) # 目录未取得的基座没有实例弹槽。
	var installed: Array = firing.get("installed",[]) # 空字符串代表这一槽尚无弹药。
	var loaded: int=0
	for uid: String in installed:
		if not uid.is_empty():
			loaded+=1
	var rules: Dictionary=firing.get("magazine",{})
	var plan: Dictionary=RiftAffixCatalog.Magazine.selection(rules,installed,int(firing.get("emissions",1)))
	if plan.is_empty():
		_samples=RiftAmmoSelector.preview_groups(str(firing.get("strategy","")),count,int(firing.get("emissions",1)),maxi(3,count))
	elif not plan.physical.is_empty():
		for index: int in 3:
			_samples.append(PackedInt32Array(plan.physical))
	_header(count,loaded,paper)
	if count>0:
		_pips = RiftAssemblyGlyph.marks(self,"slot",count,0,firing.get("colors",[]),SLOT_EDGE)
		_pips.size = _pips.custom_minimum_size
		resized.connect(_align_pips)
		_align_pips()
	var preview: Tween = create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS) # 每次检视只演示一次。
	preview.tween_method(_seek,0.0,1.0,SECONDS).set_delay(.15)

## [param phase] 0 至 1 的真实时间进度。
func _seek(phase: float) -> void:
	_phase = phase
	queue_redraw()

## [param count] 实际弹槽总数，[param loaded] 实装数，[param paper] 标签配色。演示停止后仍可读出结论。
func _header(count: int,loaded: int,paper: bool) -> void:
	var type: String = str(_firing.topology) # 首选多路、追踪或回旋。
	var path: String = str({"lanes":"多路","tracking":"追踪","returning":"回旋"}.get(type,"抛射" if _firing.path=="lob" else "直射")) # 和示意方向对应的短标签。
	var caption := HBoxContainer.new() # 弹道及取弹结论始终处在同一位置。
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	caption.offset_left = 13
	caption.offset_right = -13
	caption.offset_top = 7
	caption.add_theme_constant_override("separation",7)
	var sight: RiftAssemblyGlyph = RiftAssemblyGlyph.icon(caption,"control",19) # 与装配页的准星对应。
	sight.tint = _ink
	var title: Label = RiftUiStyle.label(caption,path,17,_ink) # 左侧结论在任意播放阶段可见。
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	if count>0:
		var status: String = "弹槽 %d/%d"%[loaded,count] # 实装总数与下方圆点对应。
		RiftUiStyle.label(caption,status,16,Color("695945") if paper else RiftAssemblyTheme.MUTED).autowrap_mode = TextServer.AUTOWRAP_OFF
		if count>1:
			var arrow: RiftAssemblyGlyph = RiftAssemblyGlyph.icon(caption,"link",18) # 策略沿用装配台的交叉箭头。
			arrow.tint = _semantic_ink("link",paper)
			var mode: String=RiftAffixCatalog.Magazine.mode_label(_firing.get("magazine",{}))
			RiftUiStyle.label(caption,mode if not mode.is_empty() else RiftFireStrategy.label(str(_firing.strategy)),16,arrow.tint).autowrap_mode = TextServer.AUTOWRAP_OFF

## 槽位标记与路径保持同一条水平基线。
func _align_pips() -> void:
	_pips.position = Vector2(14,size.y*.70-_pips.size.y*.5)

## [param key] 装配图标的语义色，[param paper] 暖纸上使用同色系的深墨。
func _semantic_ink(key: String,paper: bool) -> Color:
	var tone: Color = RiftAssemblyTheme.color(key) # 颜色与原装配页绑定。
	return tone.darkened(.48) if paper else tone

## 只有当前可见的图示才绘制，不依赖战斗资源、计时或子弹实体。
func _draw() -> void:
	if _firing.is_empty():
		return
	draw_style_box(_plate,Rect2(Vector2.ZERO,size))
	var count: int = int(_firing.get("slots",0)) # 图鉴中不显示猜测的槽位。
	var slot_span: float = 0.0 if count==0 else _pips.size.x+15.0 # 给实际槽位保留一列。
	var from := Vector2(14+slot_span,size.y*.70) # 弹道起点在左侧弹槽列之后。
	var span: float = maxf(24,size.x-from.x-24) # 保证末端的箭头和纸边之间有余量。
	_draw_slots(count,from.y)
	var lane_steps: Array = [-1,0,1] if _firing.topology=="lanes" else [0] # 只有真实多路线才分出可见轨迹。
	for lane: int in lane_steps:
		var points := PackedVector2Array() # 同一轨迹同时用于静态提示和移动光点。
		for index: int in 25:
			points.append(_point(float(index)/24.0,lane,from,span))
		draw_polyline(points,Color(_ink,.55),1.35,true)
		var tip: float = .46 if _firing.topology=="returning" else 1.0 # 回旋的右侧箭头指示去程。
		var end: Vector2 = _point(tip,lane,from,span) # 箭头贴在曲线切线上。
		var tangent: Vector2 = (end-_point(tip-.03,lane,from,span)).normalized() # 决定箭头朝向。
		draw_line(end,end-tangent.rotated(.43)*7,_ink,1.55,true)
		draw_line(end,end-tangent.rotated(-.43)*7,_ink,1.55,true)
		# 实例只点亮真实所取槽位；静态曲线仍解释基座弹道，不假造离手。
		if count==0 and _phase>0.0 and _phase<1.0:
			_draw_tracer(lane,from,span)
	draw_line(from-Vector2(0,4),from+Vector2(0,4),_ink,1.4,true)

## [param lane] 相对行号，[param from] 起点，[param span] 横向范围。光点尾迹沿同一条静态曲线。
func _draw_tracer(lane: int,from: Vector2,span: float) -> void:
	var phase: float = smoothstep(.0,.88,_phase) # 接近末端时减速并淡出。
	var opacity: float = smoothstep(0.0,.1,_phase)*(1.0-smoothstep(.76,1.0,_phase)) # 先发亮再收息。
	var tail: float = maxf(0.0,phase-.14) # 尾迹只占一小段路径。
	for index: int in 6: # 渐亮的六段抗锯齿线跟随实际曲率。
		var fraction: float = float(index)/6.0 # 尾部为零，头部最亮。
		var at: Vector2 = _point(lerpf(tail,phase,fraction),lane,from,span) # 当前光段起点。
		var next: Vector2 = _point(lerpf(tail,phase,float(index+1)/6.0),lane,from,span) # 下一段起点与当前终点重合。
		draw_line(at,next,Color(_ink,opacity*lerpf(.02,.88,fraction)),2.4,true)
	var lit: Vector2 = _point(phase,lane,from,span) # 弹头位置。
	draw_circle(lit,7.5,Color(_ink,.17*opacity),true,-1.0,true)
	draw_circle(lit,3.1,Color(_ink.lerp(RiftAssemblyTheme.GOLD,.36),opacity),true,-1.0,true)

## [param progress] 轨迹参数，[param lane] 目标行相对中心，[param from] 起点，[param span] 横向范围。
func _point(progress: float,lane: int,from: Vector2,span: float) -> Vector2:
	if _firing.topology=="returning":
		return from+Vector2(span*sin(PI*progress),11*sin(TAU*progress))
	var rise: float = float(lane)*16*progress # 多路展开，不增加索敌范围的数值承诺。
	if _firing.path=="lob":
		rise -= 22*sin(PI*progress)
	elif _firing.topology=="tracking":
		rise -= 15*smoothstep(.16,.94,progress)
	return from+Vector2(span*progress,rise)

## [param count] 实例拥有的槽位数，[param center_y] 插槽和轨迹的公共基线。
func _draw_slots(count: int,center_y: float) -> void:
	if count==0:
		return
	draw_style_box(_rail,Rect2(9,center_y-10,_pips.size.x+7,20))
	if _phase<=.03 or _phase>=.98 or _samples.is_empty():
		return
	# 逐逻辑发射位展示取槽，包括空槽；同组并发只会反复点亮同一槽。
	if _firing.get("magazine",{}).has("mag_full"):
		for index: int in _samples[0]:
			var active := Vector2(_pips.position.x+SLOT_EDGE*.5+index*(SLOT_EDGE+3),center_y)
			draw_circle(active,6.4,Color(_ink,.86),false,1.25,true)
		return
	var emissions: int=_samples[0].size()
	var index: int=mini(_samples.size()*emissions-1,floori(_phase*_samples.size()*emissions))
	var group: int=floori(float(index)/emissions)
	var slot: int=_samples[group][index%emissions]
	var at := Vector2(_pips.position.x+SLOT_EDGE*.5+slot*(SLOT_EDGE+3),center_y)
	draw_circle(at,6.4,Color(_ink,.86),false,1.25,true)
