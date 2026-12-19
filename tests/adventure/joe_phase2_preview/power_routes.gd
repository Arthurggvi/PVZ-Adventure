## Shared native electric stroke batch. Every route originates at an actual
## fixture or bridge switch and converges on the current body anchors.
extends Node2D
const Batch=preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
const Bolt=preload("res://scripts/character/zombie_boss/joe/voltage_bolt.gd")
var _g:Batch=Batch.new()
var _bolt:Bolt=Bolt.new()
var _points:PackedVector2Array
var _anchors:Dictionary={}
var _rows:Vector4=Vector4.ZERO
var _clock:float=0.
var _current:float=0.
var _command:float=0.
var _overload:float=0.
var _far:bool=false
var _board:Sprite2D
func bind(board:Sprite2D,points:PackedVector2Array,far:bool=false)->void:
	_points=points;_far=far;_board=board
	if far:
		var m:=ShaderMaterial.new();m.shader=preload("res://tests/adventure/joe_phase2_preview/route_mask.gdshader")
		m.set_shader_parameter("platform_tex",board.get("platform_texture"))
		material=m
	else:
		var m:=CanvasItemMaterial.new();m.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=m
func sample(t:float,anchors:Dictionary,rows:Vector4)->void:
	_clock=t;_anchors=anchors;_rows=rows
	_command=smoothstep(5.1,6.1,t)*(1.-smoothstep(8.15,8.5,t))
	_current=smoothstep(15.2,17.0,t)*(1.-smoothstep(19.8,20.8,t))
	_overload=smoothstep(18.2,20.2,t)
	queue_redraw()
func _route(a:Vector2,b:Vector2,index:int,gain:float,flow:float)->void:
	if gain<.008:return
	var y:float=a.y-42. if index%2==0 else a.y+26.
	var side:float=1. if a.x<b.x else -1.
	var c:=Vector2(a.x+side*110.,y)
	var d:=Vector2(b.x-side*170.,b.y-95.+float(index%4)*48.)
	# The head and tail move on the same real bent path, not a straight
	# arbitrary full-screen lightning overlay.
	var head:float=clampf(flow,0.,1.)
	var tail:float=maxf(0.,head-.33)
	var prior:Vector2=a.bezier_interpolate(c,d,b,tail)
	for k:int in range(1,9):
		var u:float=lerpf(tail,head,float(k)/8.)
		var p:Vector2=a.bezier_interpolate(c,d,b,u)
		var f:float=float(k)/8.
		var color:=Color(.22,.60,1.,gain*f*.18)
		_g.ribbon(prior,p,12.*f+2.,12.*f+2.,color)
		_g.ribbon(prior,p,3.6*f+1.,3.6*f+1.,Color(.58,.84,1.,gain*f*.67))
		_g.ribbon(prior,p,.8*f+.4,.8*f+.4,Color(.97,.99,1.,gain*f*.90))
		prior=p
	_bolt.halo(_g,prior,Vector2(26.,18.),Color(.28,.68,1.),gain*.65)
	if head>.92:
		_bolt.stroke(_g,prior,b,gain*.80,float(index)*7.1,_clock,.75)
func _draw()->void:
	_g.clear()
	if _anchors.is_empty():return
	var t:float=_clock;var chest:Vector2=_anchors.chest
	if _command>.01:
		# Command propagation: from Joe to the switchgear, sequentially
		# arming the actual world fixtures.
		for i:int in range(_points.size()):
			if (i%2==0)!=_far:continue
			var f:float=smoothstep(5.18+i*.24,5.85+i*.24,t)
			var gain:float=_command*(.55+.45*sin(f*PI))
			_route(_anchors.right_hand,_points[i],i,gain,f)
			if f>.9:_bolt.halo(_g,_points[i],Vector2(29.,20.),Color(.95,.35,.09),gain*.70)
	if _current>.01 or _overload>.01:
		for i:int in range(_points.size()):
			if (i%2==0)!=_far:continue
			var phase:float=fposmod(t*.79+float(i)*.237,1.)
			var persistent:float=.32+.68*pow(.5+.5*sin(t*1.36+float(i)*2.13),5.)
			var strength:float=maxf(_current*.92,_overload*persistent*.52)
			var gate:float=smoothstep(0.,.10,phase)*(1.-smoothstep(.90,1.,phase))
			_route(_points[i],chest,i,strength*gate,phase)
			# Two intense bursts are fed by the real chest/forearm sinks.
			if _current>.45 and i%3==0 and phase>.50:
				_bolt.stroke(_g,_points[i],chest,_current*.54,float(i)+35.,t,.94)
	if not _far and _overload>.01:
		var glow:float=_overload*(.65+.35*sin(t*9.7))
		_bolt.halo(_g,chest,Vector2(108.,96.),Color(.20,.57,1.),glow*.68)
		_bolt.halo(_g,chest,Vector2(21.,26.),Color(.88,.97,1.),glow*.80)
		var head:Vector2=_anchors.head
		for i:int in range(3):
			var a:Vector2=chest+Vector2(-30.+float(i)*23.,-32.+sin(t*5.+i)*22.)
			var b:Vector2=head+Vector2(-19.+float(i)*19.,15.)
			_bolt.stroke(_g,a,b,glow*.50,float(i)*21.+51.,t,.39)
		for side:String in ["left","right"]:
			if not bool(_anchors.get(side+"_active",false)):continue
			var hand:Vector2=_anchors[side+"_hand"]
			var elbow:Vector2=_anchors[side+"_elbow"]
			_bolt.stroke(_g,chest,elbow,glow*.48,23.+float(side=="right"),t,.56)
			_bolt.stroke(_g,elbow,hand,glow*.72,25.+float(side=="right"),t,.66)
	_g.flush(self)

