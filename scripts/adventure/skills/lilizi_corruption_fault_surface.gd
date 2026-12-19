## 故障短动画：位置、复制、方向、清除和数值均由对应真实回执驱动。
extends Control
const INK:=Color("#161525")
const MINT:=Color("#91f3cf")
const ROSE:=Color("#ff77aa")
const IVORY:=Color("#edffed")
const GOLD:=Color("#f6cd7a")
const DURATION: float=1.96
var _r: RefCounted
var _elapsed: float=0.0
var _font: Font=ThemeDB.fallback_font

func _init(report: RefCounted) -> void:
	_r=report

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	if not _r.context.is_active(): get_parent().queue_free();return
	_elapsed+=delta
	if _elapsed>=DURATION: get_parent().queue_free();return
	queue_redraw()

func _world(at: Vector2) -> Vector2:
	return _r.context.game.get_canvas_transform()*at

func _text(value: String,at: Vector2,px: int,tint: Color,center: bool=true) -> void:
	if center: at.x-=_font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*0.5
	draw_string_outline(_font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,3,Color(INK,tint.a*0.94))
	draw_string(_font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)

func _draw() -> void:
	if not _r.context.is_active(): return
	var fade: float=smoothstep(0,0.13,_elapsed)*(1-smoothstep(1.54,DURATION,_elapsed))
	var error: bool=_r.fault in [1,5,8,9,10,13,18]
	var accent: Color=ROSE if error else MINT
	# 真实回执角标使用斜角片、短入场、逐字显示，不覆盖卡槽和中心战场。
	var scale_factor: float=clampf(size.x/1066.0,0.7,1.3)
	var caption: String=str(_r.name)
	var width: float=minf(size.x-28,maxf(205.0,_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+43.0))*scale_factor
	var pos:=Vector2(14,size.y-49-32*_r.slot)+(Vector2(-40,0)*(1.0-smoothstep(0,0.20,_elapsed)))
	var rect:=Rect2(pos,Vector2(width,27))
	var points:=PackedVector2Array([rect.position,Vector2(rect.end.x-11,pos.y),Vector2(rect.end.x,pos.y+11),rect.end,Vector2(pos.x+8,rect.end.y),Vector2(pos.x,pos.y+19)])
	draw_colored_polygon(points,Color(INK,0.9*fade))
	draw_rect(Rect2(pos,Vector2(3,27)),Color(accent,fade))
	var shown: String=caption.left(clampi(int(_elapsed*75),0,caption.length()))
	_text("> "+shown,pos+Vector2(10,18),17,Color(IVORY,fade),false)
	# 每类故障都有不同的场内语义，而不是所有事件播放同一RGB条。
	var index: int=0
	for mark: Dictionary in _r.marks:
		_mark(mark,index,fade)
		index+=1
	if _r.marks.is_empty() and _r.fault in [4,11,18]:
		# 无可见目标的真正全局设置只显示配置变更，不虚构战斗目标。
		var f: Rect2=(_r.context.game.get_canvas_transform()*BoardQueries.bounds(_r.context.board.cells())).intersection(Rect2(Vector2.ZERO,size))
		var u: float=clampf(_elapsed/0.78,0,1)
		var x: float=lerpf(f.position.x,f.end.x,u)
		draw_line(Vector2(x,f.position.y),Vector2(x,f.end.y),Color(accent,fade*(1-u)),2,true)

func _mark(mark: Dictionary,index: int,fade: float) -> void:
	var p: Vector2=mark.p if mark.screen else _world(mark.p)
	var age: float=maxf(0.0,_elapsed-float(index%5)*0.035)
	var u: float=clampf(age/0.82,0,1)
	var a: float=fade*(1.0-smoothstep(0.55,1.58,age))
	var mode: StringName=mark.mode
	if a<=0.001: return
	match mode:
		&"copy",&"revive",&"replace":
			_spawn(p,index,u,a,mode)
		&"erase":
			_erase(p,index,u,a)
		&"move",&"direction":
			var to: Vector2=mark.to if mark.screen else _world(mark.to)
			if to.is_finite(): _travel(p,to,u,a,mode)
		&"overflow",&"stack",&"friendly",&"address":
			_rule(p,index,u,a,mode,mark.label)
		&"asset",&"tiny",&"huge":
			_resource(p,index,u,a,mode)
		&"price":
			_text(mark.label,p+Vector2(0,-12-22*u),18,Color(GOLD,a))
			_frame(Rect2(p-Vector2(22,23),Vector2(44,46)),Color(GOLD,a),8.0)
		&"landing",&"burst":
			var age2: float=maxf(0.0,age-0.50) if mode==&"landing" else age
			if mode==&"landing" and age<0.50:
				var lift: float=sin(PI*clampf(age/0.5,0,1))*24.0
				_text("▲",p-Vector2(0,45+lift),18,Color(GOLD,a))
			else: _impact(p,age2,index,a)

func _frame(rect: Rect2,color: Color,w: float) -> void:
	for pair: Array in [[rect.position,Vector2.RIGHT,Vector2.DOWN],[Vector2(rect.end.x,rect.position.y),Vector2.LEFT,Vector2.DOWN],[rect.end,Vector2.LEFT,Vector2.UP],[Vector2(rect.position.x,rect.end.y),Vector2.RIGHT,Vector2.UP]]:
		draw_line(pair[0],pair[0]+pair[1]*w,color,1.5,true)
		draw_line(pair[0],pair[0]+pair[2]*w,color,1.5,true)

func _spawn(p: Vector2,index: int,u: float,a: float,mode: StringName) -> void:
	var color: Color=GOLD if mode==&"revive" else MINT
	var r:=Rect2(p-Vector2(28,61),Vector2(56,67))
	var scan: float=r.end.y-r.size.y*smoothstep(0,1,u)
	_frame(r,Color(color,a),10)
	draw_line(Vector2(r.position.x,scan),Vector2(r.end.x,scan),Color(color,a),2,true)
	for i: int in range(5):
		var q: Vector2=p+Vector2((i-2)*9,-10-44*u-float((i+index)%3)*5)
		draw_rect(Rect2(q,Vector2(5,3)),Color(color,a*(1-u)))
	_text("RESTORED" if mode==&"revive" else ("NEW ID" if mode==&"replace" else "+1"),p+Vector2(0,-67-6*u),12,Color(color,a))

func _erase(p: Vector2,index: int,u: float,a: float) -> void:
	_frame(Rect2(p-Vector2(30,64),Vector2(60,69)),Color(ROSE,a),9)
	for i: int in range(9):
		var direction: Vector2=Vector2.from_angle(i*2.39996+index)
		var at: Vector2=p-Vector2(0,26)+direction*(12+u*65)
		draw_rect(Rect2(at,Vector2(4+float(i%3)*3,2)),Color(ROSE,a*(1-u)))
	_text("404",p+Vector2(0,-33-15*u),20,Color(ROSE,a))

func _travel(p: Vector2,to: Vector2,u: float,a: float,mode: StringName) -> void:
	var axis: Vector2=(to-p).normalized()
	var head: Vector2=p.lerp(to,smoothstep(0,1,u))
	var mid: Vector2=p.lerp(head,0.5)-Vector2(0,18 if mode==&"move" else 0)
	draw_polyline(PackedVector2Array([p,mid,head]),Color(MINT,a*0.65),2,true)
	draw_colored_polygon(PackedVector2Array([head,head-axis*9+axis.orthogonal()*4,head-axis*9-axis.orthogonal()*4]),Color(IVORY,a))
	if mode==&"move":
		_frame(Rect2(p-Vector2(16,27),Vector2(32,33)),Color(ROSE,a*0.6),7)
		_frame(Rect2(to-Vector2(16,27),Vector2(32,33)),Color(MINT,a),7)

func _rule(p: Vector2,index: int,u: float,a: float,mode: StringName,label: String) -> void:
	var color: Color=ROSE if mode in [&"friendly",&"address"] else GOLD
	var at: Vector2=p-Vector2(0,44)
	_frame(Rect2(at-Vector2(19,15),Vector2(38,30)),Color(color,a),8)
	for i: int in range(3):
		var q: Vector2=at+Vector2(-14+i*14,-10-u*32)
		draw_polyline(PackedVector2Array([q+Vector2(-5,6),q,q+Vector2(5,6)]),Color(color,a*(1-u*0.7)),2,true)
	_text(label if label!="" else ("x20" if mode==&"overflow" else "!?"),at-Vector2(0,22+8*u),15,Color(color,a))

func _resource(p: Vector2,index: int,u: float,a: float,mode: StringName) -> void:
	var span: float=lerpf(45,18,u) if mode==&"tiny" else (lerpf(38,72,u) if mode==&"huge" else 40.0)
	var center: Vector2=p-Vector2(0,span*0.5)
	_frame(Rect2(center-Vector2.ONE*span*0.5,Vector2.ONE*span),Color(MINT,a),9)
	for i: int in range(5):
		var y: float=center.y-span*0.5+i*span/5.0
		var x: float=center.x+sin(index*3+i*2+u*12)*span*0.4
		draw_rect(Rect2(x-span*0.15,y,span*0.3,2),Color(ROSE,a*0.68*(1-u)))
	_text("0.25×" if mode==&"tiny" else ("2.7×" if mode==&"huge" else "NO ASSET"),center-Vector2(0,span*0.6),12,Color(IVORY,a))

func _impact(p: Vector2,age: float,index: int,a: float) -> void:
	var u: float=clampf(age/0.60,0,1)
	for i: int in range(7):
		var axis: Vector2=Vector2.from_angle(i*TAU/7.0+index)
		var head: Vector2=p+Vector2(axis.x,axis.y*0.45)*(8+u*66)
		draw_line(head-axis*14*(1-u),head,Color(GOLD,a*(1-u)),2,true)
