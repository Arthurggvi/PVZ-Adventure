## 小型真实材质裂片；绝不把手臂或整张立绘切下来平移。
extends Node2D
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
var pieces:Array[Dictionary]=[]
var age:float=-1.
var fired:bool=false
func release(anchors:Dictionary)->void:
	if fired:return
	fired=true
	for i:int in range(24):
		var q:float=Depth.rand(i*17.9+11.)
		var r:float=Depth.rand(i*43.7+8.)
		var origin_point:Vector2=anchors.chest
		if i>=16:origin_point=anchors.right_shoulder if i%2==0 else anchors.left_shoulder
		var angle:float=Depth.rand(i*22.71+3.)*TAU
		var v:=Vector3(cos(angle)*(80.+q*155.),sin(angle)*(70.+q*125.)-20.,(r-.5)*140.)
		var width:float=2.5+q*7.
		var height:float=width*(.65+r*.65)
		# 原生玻璃窗和金属边角的尺寸，极小而不夸大分离。
		var poly:PackedVector3Array=PackedVector3Array([Vector3(-width*.55,-height*.40,0.),Vector3(width*.43,-height*.62,0.),
			Vector3(width*.64,height*.10,0.),Vector3(-width*.24,height*.68,0.)])
		pieces.append({"origin":origin_point,"velocity":v,"poly":poly,"q":q,"r":r,"life":.48+r*.95,"delay":r*.06,"glass":i<16})
	print("JOE_REBUILD_MATERIAL_FRACTURE count=",pieces.size()," full_limbs_detached=false")
func sample(t:float)->void:
	age=t;queue_redraw()
func _project(v:Vector3)->Vector2:
	return Vector2(v.x,v.y)*clampf(1.+v.z/530.,.50,1.6)
func _draw()->void:
	if age<0.:return
	for rec:Dictionary in pieces:
		var a:float=age-float(rec.delay)
		if a<0. or a>float(rec.life):continue
		var q:float=rec.q;var r:float=rec.r
		var v:Vector3=rec.velocity
		var centre:Vector3=v*a+Vector3(0.,190.,0.)*a*a
		var o:Vector2=Vector2(rec.origin)+_project(centre)
		var basis:=Basis.from_euler(Vector3(a*(4.+q*9.),a*(3.+r*10.),a*(q-.5)*9.))
		var points:=PackedVector2Array()
		for vertex:Vector3 in rec.poly:points.append(o+_project(basis*vertex))
		var aout:float=1.-smoothstep(.5*float(rec.life),float(rec.life),a)
		var light:float=clampf(absf(basis.z.dot(Vector3(-.35,-.4,.84))),.12,1.)
		var col:=Color(.27+.36*light,.32+.45*light,.35+.52*light,aout)
		if bool(rec.glass):col=Color(.12+.38*light,.32+.52*light,.46+.49*light,aout*.88)
		draw_colored_polygon(points,col)
		draw_line(points[0],points[1],Color(.88,.98,1.,aout*light*.84),.7,true)
		draw_line(points[2],points[3],Color(.045,.065,.075,aout*.84),.65,true)
