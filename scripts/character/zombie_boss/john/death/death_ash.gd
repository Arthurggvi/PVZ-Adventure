## Fine ash is emitted from the actual non-armour pixels of the frozen native pose.
## One batched canvas draw; no new frame atlas, no debris rigid bodies.
extends Node2D
const Catalog=preload("res://scripts/character/zombie_boss/john/death/armor_catalog.gd")
const AshShader=preload("res://scripts/character/zombie_boss/john/death/death_ash_particles.gdshader")
const Motion=preload("res://scripts/character/zombie_boss/john/death/capture_motion.gd")
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
var _board:Sprite2D
var _shader:ShaderMaterial
var _seeds:Array[Dictionary]=[]
var _age:float=0.
var _p2:bool=false
var _finished:bool=false
var _live:bool=false
static func rand(s:float)->float:return fposmod(sin(s*127.1+311.7)*43758.5453,1.)
static func ash_ease(x:float)->float:
	var u:float=clampf(x,0.,1.)
	return u*u*u*(u*(6.*u-15.)+10.)
func setup(pose:Node2D,board:Sprite2D,disk:Texture2D,p2:bool,impact:PackedVector2Array=PackedVector2Array())->void:
	_board=board;_p2=p2
	_shader=ShaderMaterial.new();_shader.shader=AshShader;material=_shader
	_shader.set_shader_parameter("platform_tex",board.get("platform_texture"))
	_shader.set_shader_parameter("disk_tex",disk)
	var core:Vector2=board.to_local(pose.core if impact.is_empty() else pose.to_global(pose.mesh.anchor_from(impact,Vector2(.48,.59),Vector2.ZERO)))
	# Budget is fixed, and lower on mobile. All seeds derive from the real silhouette.
	var low:bool=OS.has_feature("mobile") or Global.config_service.optional_rendering_disabled
	for i:int in range(Catalog.ASH_SEEDS.size()):
		if low and i%4==3:continue
		var row:Array=Catalog.ASH_SEEDS[i]
		var uv:=Vector2(float(row[0]),float(row[1]))
		var origin:Vector2=board.to_local(pose.to_global(pose.mesh.anchor(uv) if impact.is_empty() else pose.mesh.anchor_from(impact,uv,Vector2.ZERO)))
		var seed:float=float(row[3]);var kind:int=int(row[4])
		var dir:Vector2=(origin-core).normalized()
		var toward:Vector2=(Depth.HOLE-origin).normalized()
		var velocity:Vector2=(dir*lerpf(80.,250.,rand(seed))+Vector2(-80.,-36.)+toward*35.)*(1.16 if p2 else 1.)
		if kind==2:velocity*=1.40
		var birth:float=.05+.83*float(row[2])+lerpf(-.035,.055,rand(seed+1.))
		var life:float=lerpf(2.45,3.70,rand(seed+2.)) if kind==0 else lerpf(2.10,3.45,rand(seed+2.))
		var size:float=lerpf(12.,36.,rand(seed+3.)) if kind==0 else (lerpf(1.2,3.4,rand(seed+3.)) if kind==1 else lerpf(3.,7.,rand(seed+3.)))
		_seeds.append({"origin":origin,"velocity":velocity,"birth":birth,"life":life,"kind":kind,"seed":seed,"size":size,"gate":Motion.gate_for(origin)})
	_live=true
	print("JOHN_DEATH_ASH_READY particles=",_seeds.size()," source_mask=true batched=true")
func advance(age:float)->void:
	if _finished:return
	_age=age
	if _age>4.56:
		_finished=true;hide();print("JOHN_DEATH_ASH_CONSUMED particles=",_seeds.size());return
	var inv:Transform2D=_board.global_transform.affine_inverse()
	_shader.set_shader_parameter("board_x",inv.x);_shader.set_shader_parameter("board_y",inv.y)
	_shader.set_shader_parameter("board_origin",inv.origin);_shader.set_shader_parameter("clock",age)
	queue_redraw()
func _position(r:Dictionary,t:float)->Vector2:
	var a:float=clampf(t,0.,float(r.life))
	var u:float=a/float(r.life)
	var start:Vector2=r.origin;var v:Vector2=r.velocity
	var free:Vector2=start+v*((1.-exp(-2.9*a))/2.9)+Vector2(-15.*a,-31.*a+22.*a*a)
	# Aerodynamic ash bends into a coherent stream toward a real gap.
	# A longer visible near-side approach; the final plunge is much faster.
	var gate:Vector2=r.gate
	var lead:float=clampf(u/.82,0.,1.)
	var captured:float=pow(lead,2.25)
	var lateral:Vector2=(gate-start).orthogonal().normalized()
	var arc:Vector2=lateral*sin(PI*lead)*(26.+rand(float(r.seed)+9.)*55.)
	var path:Vector2=start.lerp(gate,captured)+arc
	var blend:float=ash_ease((u-.10)/.58)
	var result:Vector2=free.lerp(path,blend)
	if u>.82:
		var k:float=(u-.82)/.18
		var entry_velocity:Vector2=(gate-start)*(2.25/.82)-lateral*PI*(26.+rand(float(r.seed)+9.)*55.)/.82
		# Hermite continuation has the exact preceding path velocity.
		var h00:float=2.*k*k*k-3.*k*k+1.
		var h10:float=k*k*k-2.*k*k+k
		var h01:float=-2.*k*k*k+3.*k*k
		var h11:float=k*k*k-k*k
		result=gate*h00+entry_velocity*.18*h10+Depth.HOLE*h01+(Depth.HOLE-gate)*.85*h11
	var wind:=Vector2(sin(a*5.+float(r.seed))*.8,cos(a*3.1+float(r.seed)))*sin(PI*u)*5.
	return result+wind*(1.-smoothstep(.73,.80,u))
func _draw()->void:
	if not _live or _finished:return
	var verts:=PackedVector2Array();var uvs:=PackedVector2Array()
	var colors:=PackedColorArray();var ids:=PackedInt32Array()
	for r:Dictionary in _seeds:
		var a:float=_age-float(r.birth);var life:float=r.life
		if a<0. or a>=life:continue
		var u:float=a/life;var kind:int=r.kind;var seed:float=r.seed
		var pos:Vector2=_position(r,a)
		var direction:Vector2=(_position(r,minf(a+.012,life))-_position(r,maxf(0.,a-.012))).normalized()
		if direction.length_squared()<.01:direction=(Depth.HOLE-pos).normalized()
		if direction.length_squared()<.01:direction=Vector2.LEFT
		var normal:Vector2=direction.orthogonal()
		var depth:float=.14*smoothstep(0.,.76,u)+4.05*ash_ease((u-.77)/.23)
		var scale:float=Depth.perspective(depth)
		var size:float=float(r.size)*scale
		var fade:float=smoothstep(0.,.12,a)*(1.-smoothstep(.88,1.,u))
		var length:float=size*(1.4+3.5*pow(u,1.8)) if kind==0 else size*(1.7+8.*u*u)
		var width:float=size*(.88-.28*u) if kind==0 else size*.50
		var col:Color
		if kind==0:
			# The grey mass reads as ash against the orange furnace; only the
			# illuminated rim is purple. Small fragments are hot and metallic.
			col=Color(.25+.14*rand(seed+10.),.23+.11*rand(seed+10.),.29+.16*rand(seed+10.),fade*(.52 if _p2 else .46))
		elif kind==1:col=Color(.62,.52,.50,fade*.78)
		else:col=Color(1.,.43+.22*rand(seed+4.),.70,fade*.93)
		var i:int=verts.size()
		var x:float=floor(depth*16.)*2.;var y:float=float(kind)*2.
		verts.append_array(PackedVector2Array([pos+direction*length+normal*width,pos+direction*length-normal*width,pos-direction*length-normal*width,pos-direction*length+normal*width]))
		uvs.append_array(PackedVector2Array([Vector2(x,y),Vector2(x,y+.9999),Vector2(x+.9999,y+.9999),Vector2(x+.9999,y)]))
		colors.append_array(PackedColorArray([col,col,col,col]))
		ids.append_array(PackedInt32Array([i,i+1,i+2,i,i+2,i+3]))
	if not ids.is_empty():RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),ids,verts,colors,uvs,PackedInt32Array(),PackedFloat32Array())

