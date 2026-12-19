## Warning projection driven by the authority cues, not static text cards.
## Thin traces open, the title resolves inside the same field, and the
## catastrophic alert retracts continuously into a compact status readout.
extends Node2D
const RED:=Color(1.,.19,.14)
const PALE:=Color(1.,.76,.62)
const AMBER:=Color(1.,.65,.30)
var _font:Font
var _clock:float=0.
var _cycle:float=0.
var _size:Vector2
var _last_stage:int=-1
## 文本与字号都是固定目录；仅缓存原字体度量，保留每帧揭示、位置和颜色。
var _extents:Dictionary={}
func bind()->void:
	var font:=SystemFont.new()
	font.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","Segoe UI"])
	font.font_weight=700;_font=font
func sample(t:float,cycle:float,size:Vector2)->void:
	_clock=t;_cycle=cycle;_size=size
	queue_redraw()
func _ease(a:float,b:float,x:float)->float:
	var u:float=clampf((x-a)/(b-a),0.,1.)
	return u*u*u*(u*(6.*u-15.)+10.)
func _line(a:Vector2,b:Vector2,c:Color,w:float=1.2)->void:
	draw_line(a,b,c,w,true)
func _text(s:String,at:Vector2,n:int,c:Color,amount:float=1.,centered:bool=true)->void:
	if c.a<.005 or amount<.001:return
	var key:Vector2i=Vector2i(s.hash(),n) # 固定文本和字号；键中同时核对原字符串。
	var bucket:Dictionary=_extents.get(key,{})
	var extent:Vector2
	if bucket.has(s):extent=bucket[s]
	else:
		extent=_font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,n)
		bucket[s]=extent;_extents[key]=bucket
	var p:Vector2=at-Vector2(extent.x*.5 if centered else 0.,0.)
	var shown:String=s.substr(0,clampi(ceili(s.length()*amount),0,s.length()))
	draw_string(_font,p+Vector2(1.4,2.),shown,HORIZONTAL_ALIGNMENT_LEFT,-1,n,Color(.015,.003,.005,c.a*.90))
	draw_string(_font,p,shown,HORIZONTAL_ALIGNMENT_LEFT,-1,n,c)
func _shade(w:float,h:float,a:float)->void:
	# Feathered shadow with transparent corners; no black rectangular title card.
	for i:int in range(4):
		var f:float=float(i)/4.
		var r:=Rect2(-w*.5+f*31.,-h*.5+f*12.,w-62.*f,h-24.*f)
		draw_rect(r,Color(.015,.004,.007,a*.095*(1.-f*.32)))
func _chevrons(w:float,h:float,c:Color,a:float)->void:
	var x:float=w*.5;var y:float=h*.5
	for side:float in [-1.,1.]:
		var tip:=Vector2(side*x,0.)
		_line(tip+Vector2(0.,-y*.69),tip+Vector2(0.,-y*.23),Color(c,a*.82),2.)
		_line(tip+Vector2(0.,y*.23),tip+Vector2(0.,y*.69),Color(c,a*.82),2.)
		_line(tip+Vector2(-side*21.,-y*.90),tip+Vector2(0.,-y*.69),Color(c,a*.82),2.)
		_line(tip+Vector2(-side*21.,y*.90),tip+Vector2(0.,y*.69),Color(c,a*.82),2.)
		for i:int in range(3):
			var p:=Vector2(side*(x-7.-float(i)*8.),-y*.84)
			_line(p,p+Vector2(-side*6.,8.),Color(c,a*.52),1.2)
func _network(t:float)->void:
	# Three commands occupy the same instrument footprint. Old text
	# retires through a descending opacity/retract curve before the next.
	var entries:Array[Dictionary]=[
		{"start":5.30,"end":6.64,"title":"中央控制权限","sub":"CONTROL NETWORK / OVERRIDE REQUEST","color":PALE},
		{"start":6.64,"end":8.12,"title":"最高权限已接管","sub":"AUTHORITY ACCEPTED   •   04 / 04","color":AMBER},
		{"start":8.12,"end":10.43,"title":"安全联锁已禁用","sub":"SAFETY INTERLOCKS OFFLINE","color":RED}]
	for row:Dictionary in entries:
		var a:float=row.start;var b:float=row.end
		if t<a or t>b+.12:continue
		var enter:float=_ease(a,a+.42,t)
		var exit:float=1.-_ease(b-.23,b+.12,t)
		var alpha:float=enter*exit
		var c:Color=row.color
		var pos:=Vector2(_size.x*.50,_size.y*.842+10.*(1.-enter)-8.*(1.-exit))
		var scale:float=minf(_size.x/1066.,_size.y/600.)
		draw_set_transform(pos,0.,Vector2.ONE*scale)
		var width:float=lerpf(24.,520.,enter)*lerpf(.24,1.,exit)
		_shade(width,72.,alpha*.85)
		_chevrons(width,64.,c,alpha)
		_line(Vector2(-width*.5+27.,-34.),Vector2(width*.5-27.,-34.),Color(c,alpha*.55),1.1)
		var scan:float=lerpf(-width*.5,width*.5,enter)
		_line(Vector2(-width*.5,-34.),Vector2(scan,-34.),Color(c,alpha),2.4)
		var reveal:float=_ease(a+.08,a+.55,t)
		_text(row.title,Vector2(0.,-2.),31,Color(c,alpha),reveal)
		_text(row.sub,Vector2(0.,21.),13,Color(PALE,alpha*.77),_ease(a+.15,a+.63,t))
		draw_set_transform(Vector2.ZERO)
func _status(t:float,scale:float,alpha:float)->void:
	var events:Array[Dictionary]=[
		{"start":10.65,"end":16.0,"text":"引力约束失效  /  紧急疏散"},
		{"start":16.0,"end":20.8,"text":"全域能源重新定向  →  乔"},
		{"start":20.8,"end":26.7,"text":"反应堆保护旁路  /  已解除"},
		{"start":26.7,"end":33.0,"text":"高压输电回路  /  武器化"},
		{"start":33.0,"end":39.5,"text":"最终调度  /  四路支援通道"},
		{"start":39.5,"end":1000.,"text":"自毁协议执行中  /  无法撤销"}]
	for r:Dictionary in events:
		var a:float=r.start;var b:float=r.end
		if t<a or t>b+.12:continue
		var en:float=_ease(a,a+.38,t)
		var ex:float=1.-_ease(b-.18,b+.12,t)
		_text(r.text,Vector2(0.,48.+(1.-en)*5.-(1.-ex)*5.),15,Color(PALE,alpha*en*ex*.90),en)
func _draw()->void:
	if _font==null:return
	var t:float=_clock
	if t<10.55:_network(t)
	if t<10.42:return
	var age:float=t-10.42
	var enter:float=_ease(0.,.74,age)
	var shrink:float=_ease(12.48,14.05,t)
	var pulse:float=maxf(.26,.5+.5*sin(_cycle*TAU/1.40))
	var flash:float=exp(-pow((age-.22)/.13,2.))
	var alpha:float=enter*(.85+.15*pulse)
	var ratio:float=minf(_size.x/1066.,_size.y/600.)
	var pos:Vector2=Vector2(_size.x*.50,_size.y*.46).lerp(Vector2(_size.x*.24,_size.y-34.*ratio),shrink)
	# The alarm itself contracts and travels; no abrupt size/font swap.
	var sc:float=ratio*lerpf(1.03,.48,shrink)
	var jitter:float=(1.-enter)*sin(t*47.)*2.2
	draw_set_transform(pos+Vector2(jitter,0.),0.,Vector2.ONE*sc)
	var width:float=lerpf(30.,630.,enter)
	var height:float=126.
	_shade(width,height,alpha*(.85-.30*shrink))
	_chevrons(width,height,RED,alpha)
	# An electromechanical scan bar writes across the alarm, with a small
	# negative-space gap at the centre of the title.
	var x:float=width*.5
	var edge:float=maxf(0.,x-25.)
	var bright:Color=Color(1.,.30+.35*flash,.18+.18*flash,alpha)
	_line(Vector2(-edge,-58.),Vector2(edge,-58.),Color(RED,alpha*.45),1.2)
	_line(Vector2(-edge,58.),Vector2(edge,58.),Color(RED,alpha*.35),1.2)
	var sweep:float=_ease(.07,.62,age)
	_line(Vector2(-edge,-58.),Vector2(lerpf(-edge,edge,sweep),-58.),bright,2.6)
	var icon:=Vector2(-238.,-5.)
	if enter>.38:
		var k:float=alpha*_ease(.20,.47,age)
		var tri:=PackedVector2Array([icon+Vector2(0.,-24.),icon+Vector2(-23.,15.),icon+Vector2(23.,15.)])
		draw_polyline(PackedVector2Array([tri[0],tri[1],tri[2],tri[0]]),Color(RED,k),2.3,true)
		_line(icon+Vector2(0.,-12.),icon+Vector2(0.,3.),Color(PALE,k),3.)
		_line(icon+Vector2(0.,8.),icon+Vector2(0.,10.),Color(PALE,k),3.)
	var title_alpha:float=alpha*_ease(.13,.64,age)
	_text("反应堆失控",Vector2(12.,5.),54,Color(1.,.25+.15*flash,.19,title_alpha),_ease(.12,.63,age))
	_text("REACTOR FAILURE  //  SELF-DESTRUCT",Vector2(0.,27.),14,Color(PALE,alpha*.84),_ease(.35,.91,age))
	_status(t,sc,alpha)
	draw_set_transform(Vector2.ZERO)
	# A short display-edge warning during the catastrophic announcement.
	# Thin dashes are spatially separate from the scene's red illumination.
	var rim:float=alpha*(1.-shrink)*(.55+.45*pulse)
	for side:float in [-1.,1.]:
		var x0:float=9. if side<0. else _size.x-9.
		var y0:float=_size.y*.25;var y1:float=_size.y*.74
		_line(Vector2(x0,y0),Vector2(x0,y1),Color(RED,rim*.58),2.)
		for i:int in range(7):
			var y:float=y0+float(i)*18.
			_line(Vector2(x0,y),Vector2(x0+side*-8.,y+6.),Color(RED,rim*.46),1.8)

