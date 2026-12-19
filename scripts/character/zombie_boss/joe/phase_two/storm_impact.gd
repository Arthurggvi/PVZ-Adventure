## Impact debris and atmospheric plasma. A separate bounded batch uses
## the actual contact event, pressure direction and perspective depth.
extends Node2D
const Batch=preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
const Bolt=preload("res://scripts/character/zombie_boss/joe/voltage_bolt.gd")
const G=preload("res://scripts/character/zombie_boss/joe/phase_two/storm_geometry.gd")
var grid:Node2D
var _batch:Batch=Batch.new()
var _bolt:Bolt=Bolt.new()
var _clock:float=0.
var _next_draw:float=0.
func bind(source:Node2D)->void:
	grid=source
	var m:=CanvasItemMaterial.new();m.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=m
func sample(t:float)->void:
	# Last contact: 26.85 + 10*.4 + 3*.083, plus its 1.72 s decay.
	if t<26.69 or t>32.819:
		hide();_next_draw=0.;return
	show()
	if t<_next_draw:return
	_clock=t;_next_draw=t+1./45.-.001;queue_redraw()
func _streak(p:Vector2,a:Vector3,b:Vector3,w:float,c:Color)->void:
	var start:Vector2=G.project(p,a);var end:Vector2=G.project(p,b)
	_batch.ribbon(start,end,w,w*.075,c)
func _contact(rec:Dictionary)->void:
	var age:float=_clock-float(rec.at)
	if age<-.16 or age>1.72:return
	var p:Vector2=rec.point
	var row:int=rec.row;var col:int=rec.index
	var seed:float=400.+row*37.+col*13.7
	if age<0.:
		var n:float=smoothstep(-.16,0.,age)
		_bolt.stroke(_batch,p+Vector2(37.,-14.),p+Vector2(-35.,-5.),n*.32,seed,_clock,.38,0.,false)
		return
	var peak:float=exp(-age*13.)
	var hot:float=exp(-age*5.0)
	var travel:float=1.-exp(-age*10.)
	# Broad light on the actual strike contact, followed by a sheared
	# asymmetrical pressure fan, never a flat disc/expanding ring.
	if age<.38:
		_bolt.halo(_batch,p+Vector2(0.,-26.),Vector2(172.,124.),Color(.34,.45,1.),peak*.87)
		_bolt.halo(_batch,p+Vector2(-7.,-9.),Vector2(98.,28.),Color(.85,.94,1.),peak*1.35)
		for i:int in range(12):
			var q:float=G.hashv(seed+float(i)*7.9)
			var z:float=lerpf(-90.,115.,G.hashv(seed+float(i)*12.7))
			var tip:=Vector3(-lerpf(68.,280.,q)*travel,lerpf(3.,78.,G.hashv(seed+float(i)*19.))*travel,z*travel)
			_streak(p,Vector3(0.,6.,z*.15),tip,lerpf(2.,9.,q)*hot,Color(.40,.62,1.,hot*.62))
			if i%2==0:_streak(p,Vector3(-12.,7.,z*.13),tip*.67,2.3*hot,Color(.96,.98,1.,hot*.85))
	if age<.95:
		for i:int in range(17):
			var q:float=G.hashv(seed+float(i)*32.4)
			var z:float=lerpf(-110.,150.,G.hashv(seed+float(i)*14.))
			var velocity:=Vector3(-lerpf(100.,480.,q),lerpf(45.,260.,G.hashv(seed+i*8.1)),z)
			var cur:Vector3=velocity*age+Vector3(0.,-210.*age*age,0.)
			var old:Vector3=cur-(velocity+Vector3(0.,-420.*age,0.))*.045
			var alpha:float=exp(-age*5.3)*(.48+.52*q)
			_streak(p,cur,old,1.6+q*2.3,Color(1.,.71+.23*q,.30+.30*q,alpha))
	# Metal retains residual ionized arcs at the real contact; no sharp pop.
	var residue:float=(1.-smoothstep(.08,1.72,age))*.53
	if residue>.008:
		_bolt.stroke(_batch,p+Vector2(29.,-4.),p+Vector2(-42.,-3.),residue,seed+3.,_clock,.42,.16,false)
		_bolt.stroke(_batch,p+Vector2(-8.,-8.),p+Vector2(3.,-56.),residue*.62,seed+7.,_clock,.30,.23,false)
func _draw()->void:
	_batch.clear()
	if not is_instance_valid(grid):return
	for rec:Dictionary in grid._records:_contact(rec)
	_batch.flush(self)

