## Instrument display extends the existing authority warning; no full-screen cards.
extends CanvasLayer
var display:Node2D
var font:Font
var q:Dictionary={}
var size:Vector2
func bind()->void:
	layer=55
	display=Node2D.new();add_child(display);display.draw.connect(_draw_warning)
	var f:=SystemFont.new();f.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","Segoe UI"])
	f.font_weight=650;font=f
func sample(s:Dictionary)->void:
	q=s;size=get_viewport().get_visible_rect().size;display.queue_redraw()
func _text(s:String,point:Vector2,n:int,col:Color)->void:
	var w:float=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,n).x
	display.draw_string(font,point-Vector2(w*.5,0.),s,HORIZONTAL_ALIGNMENT_LEFT,-1,n,col)
func _draw_warning()->void:
	if q.is_empty() or not q.final:return
	var t:float=q.t;var a:float=q.age
	var alpha:float=0.;var heading:String;var small:String
	if t>=q.command and t<q.compress_at-.4:
		alpha=smoothstep(q.command,q.command+.55,t)*(1.-smoothstep(q.compress_at-1.1,q.compress_at-.4,t))
		heading="能源限制已解除";small="TERMINAL OVERRIDE  /  POWER LIMIT REMOVED"
	elif t>=q.compress_at and t<q.launch-.72:
		alpha=smoothstep(q.compress_at,q.compress_at+.55,t)*(1.-smoothstep(q.launch-1.45,q.launch-.72,t))
		heading="约束系统失效";small="CONTAINMENT LOST"
	elif t>=q.launch+1.8 and a<-.90:
		alpha=smoothstep(q.launch+1.8,q.launch+2.25,t)*(1.-smoothstep(q.main-1.55,q.main-.90,t))
		heading="自毁能量已锁定";small="TERMINAL DISCHARGE  /  NO RETURN"
	elif a>4.0:
		alpha=smoothstep(4.0,4.6,a)*(1.-smoothstep(6.1,7.05,a))*.66
		heading="信号中断";small="CONNECTION LOST"
	if alpha<.001:return
	var pos:=Vector2(size.x*.5,size.y*.84)
	var sc:float=minf(size.x/1066.,size.y/600.)
	display.draw_set_transform(pos,0.,Vector2.ONE*sc)
	var w:float=lerpf(34.,420.,alpha)
	var tint:=Color(.98,.31,.25,alpha) if a<0. else Color(.69,.79,.89,alpha)
	for i:int in range(4):display.draw_rect(Rect2(-w*.5+i*9.,-38.+i*4.,w-i*18.,63.-i*8.),Color(.02,.012,.025,.09*alpha))
	for side:float in [-1.,1.]:
		display.draw_polyline(PackedVector2Array([Vector2(side*(w*.5-14.),-30.),Vector2(side*w*.5,-16.),Vector2(side*w*.5,13.),Vector2(side*(w*.5-14.),27.)]),tint,1.5,true)
	display.draw_line(Vector2(-w*.42,-30.),Vector2(w*.42,-30.),Color(tint,alpha*.66),1.1,true)
	_text(heading,Vector2(0.,-4.),26,tint)
	_text(small,Vector2(0.,17.),12,Color(.91,.85,.90,alpha*.78))
	display.draw_set_transform(Vector2.ZERO)
