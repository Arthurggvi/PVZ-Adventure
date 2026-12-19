## The 44 native cue locations remain the contract. Each row is a moving
## electrical avalanche, with one massive leader/backstroke per cell.
extends Node2D
const Geometry=preload("res://scripts/character/zombie_boss/joe/phase_two/storm_geometry.gd")
const ROOT="res://scripts/character/zombie_boss/joe/phase_two/"
const START:float=26.85
const STEP:float=.40
const ROW_DELAY:float=.083
var grid:Node2D
var _geom:Geometry=Geometry.new()
var _rear:bool=false
var _mat:ShaderMaterial
var _t:float=0.
var _next_draw:float=0.
func bind(source:Node2D,board:Sprite2D,rear:bool)->void:
	grid=source;_rear=rear
	_mat=ShaderMaterial.new();_mat.shader=preload(ROOT+"storm_plasma.gdshader")
	_mat.set_shader_parameter("rear",rear)
	_mat.set_shader_parameter("platform_tex",board.get("platform_texture"))
	material=_mat
func sample(t:float)->void:
	if t<START-.95 or t>START+6.6:
		hide();_next_draw=0.;return
	show();_mat.set_shader_parameter("clock",t)
	if t<_next_draw:return
	_t=t;_next_draw=t+1./45.-.001;queue_redraw()
func _pulse(age:float)->float:
	if age<0.:return .14*smoothstep(-.18,-.015,age)
	return exp(-age*10.)*.85+.32*exp(-pow((age-.085)/.040,2.))
func _front(rec:Dictionary)->void:
	var p:Vector2=rec.point;var u:float=rec.u
	var row:int=rec.row;var power:float=rec.power
	var id:float=130.+row*29.
	var z:float=100. if _rear else -40.
	var y:float=72. if _rear else 35.
	var front:=Vector3(-12.,24.,z)
	# The live arc extends across the previous three cells. Energy flows from
	# the right terminal toward the leader; its path is continuous between hits.
	var back:Vector2=grid._point(row,maxf(-.90,u-2.85))
	var delta:Vector2=back-p
	var origin:=Vector3(delta.x+20.,y+35.,z+65.)
	var mid:=Vector3(delta.x*.48+26.,y+78.,z+21.)
	var gain:float=power*(.48+.28*float(rec.hit))
	if not _rear:
		_geom.channel(p,origin,mid,23.,gain*.68,id,_t,.20)
		_geom.channel(p,mid,front,35.,gain*.78,id+2.,_t,.25)
		_geom.channel(p,front,Vector3(-31.,5.,-22.),18.,gain*.76,id+5.,_t,.80)
	else:
		_geom.channel(p,origin+Vector3(15.,-100.,45.),Vector3(15.,-70.,z),27.,gain*.90,id+6.,_t,.15)
		_geom.channel(p,Vector3(15.,-70.,z),Vector3(0.,12.,z),22.,gain*.65,id+9.,_t,.42)
func _strike(rec:Dictionary)->void:
	var age:float=_t-float(rec.at)
	if age<-.18 or age>.52:return
	var p:Vector2=rec.point;var row:int=rec.row;var col:int=rec.index
	var seed:float=400.+row*37.+col*13.7
	var peak:float=_pulse(age)
	var root:=Vector3(0.,0.,-18.)
	var above:=Vector3(64.,190.+float(row)*8.,105.)
	var elbow:=Vector3(-30.,93.,39.)
	var pre:bool=age<0.
	var fraction:float=smoothstep(-.18,0.,age) if pre else 1.
	# Three-dimensional leader is launched from above the far rail, touches
	# the actual cell, then the high-current return stroke traverses it upward.
	if _rear:
		_geom.channel(p,above+Vector3(72.,74.,125.),elbow,33.,peak*.78,seed+5.,_t,.15,fraction,false)
		_geom.channel(p,elbow,root,20.,peak*.56,seed+6.,_t,.38,fraction,false)
		return
	var width:float=(12.+56.*peak)*(1. if not pre else .30)
	_geom.channel(p,above,elbow,width,peak*.94,seed,_t,.28,fraction,not pre)
	_geom.channel(p,elbow,root,width*1.15,peak,seed+2.,_t,.69,fraction,not pre)
	if pre:return
	# Thick secondary channel diverges in depth, not parallel flat white lines.
	var branch:=Vector3(-87.,123.,-42.)
	_geom.channel(p,above,branch,width*.52,peak*.72,seed+11.,_t,.15)
	_geom.channel(p,branch,root,width*.75,peak*.86,seed+12.,_t,.35)
	for i:int in range(6):
		var q:float=Geometry.hashv(seed+float(i)*21.1)
		var start:=above.lerp(root,.18+q*.65)
		var end:Vector3=start+Vector3((q-.5)*132.,-38.-q*45.,-30.+q*78.)
		_geom.channel(p,start,end,6.+peak*13.,peak*.62,seed+40.+float(i)*4.1,_t,.40)
	# Transmit the discharge into the rail in perspective: fan moves left,
	# ground height remains near zero and independent Z gives depth.
	var ground:float=peak*(1.-smoothstep(.18,.42,age))
	for i:int in range(5):
		var q:float=Geometry.hashv(seed+87.+float(i)*19.)
		var span:float=(95.+q*150.)*(.22+.78*smoothstep(0.,.21,age))
		var tip:=Vector3(-span,4.+q*12.,-56.+q*132.)
		_geom.channel(p,root,tip,8.+peak*17.,ground*.78,seed+80.+float(i),_t,.75)
func _draw()->void:
	_geom.clear()
	if not is_instance_valid(grid) or _t<START-.95 or _t>START+6.6:return
	for rec:Dictionary in grid.fronts:_front(rec)
	for rec:Dictionary in grid._records:_strike(rec)
	_geom.flush(self)

