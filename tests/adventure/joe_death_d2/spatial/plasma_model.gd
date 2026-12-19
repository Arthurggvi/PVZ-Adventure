## Emissive solids have a physical length, width, depth, and velocity.
## The vertical event is a violent axial discharge, not a flowing liquid.
extends RefCounted
const Builder=preload("mesh_builder.gd")
var body_mesh:Builder=Builder.new()
var halo_mesh:Builder=Builder.new()
var random_seed:int=31102
var jets:Array[Dictionary]=[]
var pressure_point:Vector2

func _init()->void:
	var rng:=RandomNumberGenerator.new();rng.seed=random_seed
	# Large directions are individually authored; the secondary jets have
	# independent momentum and depth but share the same source event.
	var axes:Array[Vector3]=[
		Vector3(-1.,.05,.17),Vector3(-.84,.51,-.19),Vector3(-.81,-.54,.23),
		Vector3(-.38,.94,.12),Vector3(-.23,-.97,-.18),
		Vector3(.52,.64,-.38),Vector3(.41,-.75,.31),Vector3(-.58,.19,.86)]
	for i:int in range(axes.size()):
		jets.append({"axis":axes[i].normalized(),"speed":rng.randf_range(1850.,2930.),
			"radius":rng.randf_range(63.,105.),"delay":rng.randf_range(0.,.043),"seed":float(i)*11.71,"major":true})
	for i:int in range(18):
		var th:float=float(i)*2.399963+rng.randf_range(-.16,.16)
		var ax:=Vector3(cos(th)-.23,sin(th)*.74,rng.randf_range(-.75,.75)).normalized()
		jets.append({"axis":ax,"speed":rng.randf_range(1450.,2850.),"radius":rng.randf_range(11.,31.),
			"delay":rng.randf_range(.025,.13),"seed":rng.randf_range(40.,260.),"major":false})

func _v(p:Vector2)->Vector3:return Vector3(p.x,-p.y,0.)

func _pillar(q:Dictionary,core:Vector2,age:float)->void:
	var t:float=q.t
	var local:float=1. if q.final else .60
	var power:float=clampf(float(q.column),0.,1.)*(1.-float(q.hush))
	if age>=0.:
		power=exp(-age*4.8)*(1.-smoothstep(.13,.43,age)) if q.final else 0.
	if power<.007:return
	var o:Vector3=_v(core)
	# A beam reaches its extent faster than its lateral structure expands.
	var born:float=6.12 if q.final else 4.40
	var growth:float=smoothstep(born,born+.19,t)
	var height:float=lerpf(145.,1490.,growth)*local
	for j:int in range(3):
		var k:float=float(j-1)
		var formation:float=smoothstep(born+j*.055,born+.15+j*.055,t)
		if age>=0.:formation=1.
		var energy:float=power*formation
		if energy<.009:continue
		var path:=PackedVector3Array()
		var inner:=PackedFloat32Array()
		var outer:=PackedFloat32Array()
		var corona:=PackedFloat32Array()
		for i:int in range(34):
			var u:float=float(i)/33.
			var y:float=(u-.5)*height*2.
			var dist:float=absf(y)/maxf(1.,height)
			# Columns have directional axes, not bending water-hose centerlines.
			var flare:float=.78+.22*smoothstep(0.,.28,dist)
			var x:float=k*92.*local+k*y*.044
			var z:float=(k*47.+sin(float(j)*2.2)*32.)*local+y*.017*k
			x+=sin(y*.004+t*1.9+j*3.)*4.8
			var stress:float=.78+.22*sin(y*.014-t*8.3+j*5.2)
			var w:float=(33.+float(j==1)*13.)*local*sqrt(energy)*flare*stress
			path.append(o+Vector3(x,y,z))
			inner.append(maxf(.25,w*.60));outer.append(maxf(.4,w*1.32));corona.append(maxf(.6,w*2.35))
		body_mesh.tube(path,inner,j*17.3,.98,energy,.05,t,.34,14)
		body_mesh.tube(path,outer,j*23.6,.74,energy,.53,t,.57,18)
		halo_mesh.tube(path,corona,j*8.8,.72,energy,.50,t,.38,14)
	# Cold material is entrained in the axial discharge. Model several
	# short torn three-dimensional ribbons, not screen-space black strokes.
	for i:int in range(4):
		var path:=PackedVector3Array()
		var widths:=PackedFloat32Array()
		var phase:float=t*1.18+i*1.77
		var y0:float=lerpf(-520.,390.,float(i)/3.)*local
		for j:int in range(21):
			var u:float=float(j)/20.
			var a:float=phase+u*3.05
			var r:float=(115.+22.*sin(u*4.7+i))*local
			var y:float=y0+(u-.5)*430.*local+sin(a*.9)*88.*local
			path.append(o+Vector3(cos(a)*r,y,sin(a)*r*.85))
			widths.append(maxf(.2,13.*local*pow(maxf(.001,sin(u*PI)),.62)*(1.+.35*sin(u*19.+i))))
		body_mesh.tube(path,widths,i*3.6,.28,power,.95,t,.40,7)

func _blast(q:Dictionary,source:Vector2)->void:
	var a:float=q.age
	if a<0. or a>3.3:return
	var t:float=q.t
	var local:float=1. if q.final else .60
	var o:Vector3=_v(source)
	var wave:float=(90.+730.*(1.-exp(-a*2.9))+120.*a)*local
	pressure_point=source+Vector2(-wave*.85,0.)
	for record:Dictionary in jets:
		var age:float=a-float(record.delay)
		if age<.0 or age>2.15:continue
		var major:bool=record.major
		var power:float=(1.-exp(-age*100.))*exp(-age*(2.20 if major else 3.4))*(1.-smoothstep(1.10,2.15,age))
		if power<.009:continue
		var axis:Vector3=record.axis
		var speed:float=float(record.speed)*local
		var seed:float=record.seed
		var head:float=22.+speed*(1.-exp(-age*2.8))/2.8+110.*age*local
		var length:float=(50.+speed*.235*(1.-exp(-age*10.)))*exp(-age*.84)
		var tail:float=maxf(0.,head-length)
		var path:=PackedVector3Array()
		var hot:=PackedFloat32Array()
		var shell:=PackedFloat32Array()
		var halo:=PackedFloat32Array()
		var width:float=float(record.radius)*local*(.44+.56*(1.-exp(-age*13.)))*exp(-age*.84)
		for i:int in range(18 if major else 9):
			var u:float=float(i)/float((17 if major else 8))
			var distance:float=lerpf(tail,head,u)
			var side:Vector3=axis.cross(Vector3.UP).normalized()
			if side.length_squared()<.01:side=Vector3.RIGHT
			var shear:float=sin(seed+u*5.1)*distance*.038*minf(1.,age*3.)
			var p:Vector3=o+axis*distance+side*shear+Vector3(-age*74.*local,-age*age*45.*local,0.)
			path.append(p)
			# Broad compressed shoulders, narrowed root and a tearing leading tip.
			var profile:float=pow(maxf(.001,sin(PI*u)),.48)*(.44+.80*u)
			profile*=.76+.24*sin(u*15.+seed)
			var r:float=maxf(.18,width*profile)
			hot.append(r*.43);shell.append(r);halo.append(r*1.62)
		body_mesh.tube(path,hot,seed,.98,power,.04,t,.38,12)
		if major:body_mesh.tube(path,shell,seed+5.,.73,power,.53,t,.74,16)
		halo_mesh.tube(path,halo,seed+9.,.68,power,.50,t,.43,12)
	# Expanding pressure sheet: actual curved shell in 3D, not a screen disc.
	# Its near/far surfaces reveal the large blast at oblique camera angles.
	var pressure:float=smoothstep(.05,.16,a)*exp(-a*1.7)*(1.-smoothstep(1.6,2.5,a))
	if pressure>.01:
		for lane:int in range(5):
			var path:=PackedVector3Array()
			var rads:=PackedFloat32Array()
			var theta:float=float(lane)*.79-1.58
			for j:int in range(29):
				var u:float=float(j)/28.
				var th:float=lerpf(-1.43,1.43,u)
				var radius:float=wave*(.92+.08*sin(th*5.+lane))
				var v:=Vector3(-cos(th)*radius,sin(th)*radius*.71*cos(theta),sin(th)*radius*.71*sin(theta))
				path.append(o+v+Vector3(-a*105.*local,0.,0.))
				rads.append(maxf(.2,(13.+26.*sin(u*PI))*local*pressure))
			halo_mesh.tube(path,rads,80.+lane*17.,.42,pressure,.75,t,.29,8)
func generate(q:Dictionary,core:Vector2,source:Vector2)->Array:
	body_mesh.clear();halo_mesh.clear();pressure_point=source
	_pillar(q,core,float(q.age));_blast(q,source)
	return [body_mesh.build(),halo_mesh.build()]
