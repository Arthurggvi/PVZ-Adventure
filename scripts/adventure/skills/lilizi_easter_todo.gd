## 真实胜利后出现的假Boss：错误窗口实体化、分件程序运动、血条失控并瓦解。
## 不注册战斗对象，不影响奖杯、奖励、暂停或实际结算。
extends CanvasLayer
class Surface extends Control:
	const INK:=Color("#171a28")
	const IVORY:=Color("#fff5d9")
	const MINT:=Color("#99f4ca")
	const ROSE:=Color("#ff739f")
	const GOLD:=Color("#f5c86d")
	const DURATION: float=2.75
	var elapsed: float=0.0
	var font: Font=ThemeDB.fallback_font
	var _stage: int=0
	func _ready() -> void:
		mouse_filter=Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		SoundManager.play_other_SFX(&"gravestone_rumble")
	func _process(delta: float) -> void:
		elapsed+=delta
		if _stage==0 and elapsed>=0.58:
			_stage=1
			SoundManager.play_other_SFX(&"buzzer")
		elif _stage==1 and elapsed>=1.80:
			_stage=2
			SoundManager.play_other_SFX(&"shovel")
		if elapsed>=DURATION: get_parent().queue_free();return
		queue_redraw()
	func _text(value: String,at: Vector2,px: int,tint: Color,center: bool=true) -> void:
		if center: at.x-=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*0.5
		draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)
	func _draw() -> void:
		var t: float=elapsed
		var alpha: float=smoothstep(0,0.17,t)*(1.0-smoothstep(2.39,DURATION,t))
		var fit: float=minf(size.x/1066.0,size.y/600.0)
		if fit<=0: return
		draw_set_transform((size-Vector2(1066,600)*fit)*0.5,0,Vector2.ONE*fit)
		draw_rect(Rect2(0,105,1066,385),Color(0.055,0.045,0.095,alpha*0.28))
		var at:=Vector2(680,330-150*(1.0-smoothstep(0.05,0.58,t))+sin(t*8.0)*4.0)
		_health(t,alpha)
		if t<1.80:
			_monster(at,t,alpha)
		else:
			var u: float=clampf((t-1.80)/0.80,0,1)
			for i: int in range(24):
				var x: float=float(i%6-2)*34
				var y: float=float(i/6-1)*25
				var axis: Vector2=Vector2(x,y).normalized()
				var point: Vector2=at+Vector2(x,y)+axis*u*120+Vector2(0,u*u*56)
				var color: Color=[INK,IVORY,MINT,ROSE][i%4]
				draw_set_transform((size-Vector2(1066,600)*fit)*0.5+point*fit,(i%5-2)*u,Vector2.ONE*fit)
				draw_rect(Rect2(-15,-10,30,20),Color(color,alpha*(1-u)))
				draw_set_transform((size-Vector2(1066,600)*fit)*0.5,0,Vector2.ONE*fit)
			_text("Task deleted successfully.",Vector2(680,428),20,Color(MINT,alpha*smoothstep(1.85,2.14,t)))
		draw_set_transform(Vector2.ZERO)
	func _health(t: float,a: float) -> void:
		var x: float=533.0
		var p:=Vector2(x-196,104)
		var u: float=smoothstep(0.12,0.55,t)
		var bar:=Rect2(Vector2(x-195*u,132),Vector2(390*u,12))
		draw_rect(Rect2(bar.position-Vector2(4,4),bar.size+Vector2(8,8)),Color(INK,0.92*a))
		draw_rect(bar,Color(0.30,0.09,0.14,a))
		var tick: int=floori(t*12.0)
		var fraction: float=0 if t>=1.8 else (0.84 if t<0.58 else clampf(0.54+sin(tick*2.17)*0.66,0,1))
		draw_rect(Rect2(bar.position,Vector2(bar.size.x*fraction,bar.size.y)),Color(ROSE,a))
		for i: int in range(1,10): draw_line(bar.position+Vector2(bar.size.x*i/10.0,0),bar.position+Vector2(bar.size.x*i/10.0,12),Color(INK,a*0.60),1)
		_text("TODO.EXE",Vector2(x,119),19,Color(IVORY,a))
		_text(["HP: NaN","HP: -1","HP: INF","HP: ???"][tick%4] if t<1.8 else "HP: null",p+Vector2(386,57),12,Color(ROSE,a),false)
	func _monster(at: Vector2,t: float,a: float) -> void:
		var bounce: float=sin(PI*clampf((t-0.32)/0.28,0,1))*0.13
		# 三张错误窗口叠合成躯干，括号手臂由关节摆动驱动。
		var pulse: float=0.04*sin(t*12.0)+bounce
		var left: Vector2=at+Vector2(-104,7+sin(t*7)*17)
		var right: Vector2=at+Vector2(104,-5-sin(t*7)*17)
		for side: Vector2 in [left,right]:
			var joint: Vector2=at.lerp(side,0.55)+Vector2(0,-22)
			draw_polyline(PackedVector2Array([at,joint,side]),Color(INK,a*0.92),10,true)
			draw_polyline(PackedVector2Array([at,joint,side]),Color(MINT,a*0.83),2,true)
			draw_rect(Rect2(side-Vector2(13,13),Vector2(26,26)),Color(INK,a))
			draw_rect(Rect2(side-Vector2(13,13),Vector2(26,26)),Color(ROSE,a),false,2)
			_text("!" if side==left else "?",side+Vector2(0,7),21,Color(IVORY,a))
		var base:=Rect2(at-Vector2(76,66)*(1.0+pulse),Vector2(152,132)*(1.0+pulse))
		for i: int in range(2,-1,-1):
			var r:=Rect2(base.position+Vector2(i*11,-i*9),base.size)
			draw_rect(r,Color(INK,a))
			draw_rect(r,Color(MINT if i==0 else ROSE,a*0.84),false,2)
			draw_rect(Rect2(r.position,Vector2(r.size.x,20)),Color("#34414d",a))
			if i>0: continue
			_text("UNRESOLVED TASK",r.position+Vector2(8,14),11,Color(IVORY,a),false)
			_text("TODO",r.get_center()+Vector2(0,19),39,Color(GOLD,a))
			var eye_y: float=r.position.y+38
			for x: float in [r.get_center().x-26,r.get_center().x+26]:
				draw_rect(Rect2(x-6,eye_y,12,8),Color(ROSE,a))
			for j: int in range(5):
				var x: float=r.position.x+12+j*25
				draw_rect(Rect2(x,r.end.y-18,15,3),Color(MINT,a*(0.35+0.5*float((floori(t*14)+j)%2))))
		if t>1.36:
			var crack: float=smoothstep(1.36,1.8,t)
			draw_polyline(PackedVector2Array([at-Vector2(18,66),at+Vector2(0,-30),at-Vector2(12,0),at+Vector2(23,36),at+Vector2(20,65)]),Color(ROSE,a*crack),3,true)
			_text("ERROR: task not found",at+Vector2(0,93),15,Color(ROSE,a*crack))
func _ready() -> void:
	layer=72
	process_mode=Node.PROCESS_MODE_ALWAYS
	add_child(Surface.new())
