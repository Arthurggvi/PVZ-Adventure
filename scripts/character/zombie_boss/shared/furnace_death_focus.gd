## While a sibling's registered death presentation is still alive, soften
## only the overlapping survivor's actual art. Never blur the whole screen.
extends RefCounted
var _host:ZB000Base
var _peer:WeakRef
var _p:Node2D
var _old:Color
var _materials:Array[ShaderMaterial]=[]
var _amount:float=0.
var _latched:bool=false
var _active:bool=false
func bind(host:ZB000Base,peer:ZB000Base,p:Node2D)->void:
	cleanup()
	_host=host;_peer=weakref(peer);_p=p;_old=p.modulate;_active=true
func _rect(b:ZB000Base,height:float)->Rect2:
	var foot:Vector2=b.global_position
	return Rect2(foot+Vector2(-height*.48,-height*1.07),Vector2(height*.96,height*1.09))
func advance(delta:float)->void:
	if not _active:return
	if not is_instance_valid(_host) or _host.is_death or not is_instance_valid(_p):
		cleanup();return
	var peer:ZB000Base=_peer.get_ref() as ZB000Base if _peer!=null else null
	var desired:float=0.
	if is_instance_valid(peer):
		var other:Node2D=peer.get("presentation") as Node2D
		var a:float=float(_p.get("body_height"))
		var b:float=float(other.get("body_height")) if is_instance_valid(other) else 310.
		# Both original figures share the same world canvas and real feet.
		if _rect(_host,a).intersection(_rect(peer,b)).get_area()>a*b*.04 and not _latched:
			_latched=true
			print("FURNACE_DEATH_FOCUS_BEGIN survivor=",_host.get_instance_id()," dying=",peer.get_instance_id())
		desired=1. if _latched else 0.
	_amount=move_toward(_amount,desired,delta*(5.5 if desired>0. else 4.0))
	_p.modulate=Color(_old.r,_old.g,_old.b,_old.a*lerpf(1.,.38,_amount))
	# During the wait each controller has stopped the survivor's old attack.
	# Joe's native body and limbs, or John's native idle mesh, receive blur.
	var body:Variant=_p.get("_body")
	var current:Array[ShaderMaterial]=[]
	if body is Node2D and body.has_method("lighting_materials"):current.assign(body.call("lighting_materials"))
	elif body is ShaderMaterial:current.append(body)
	for mat:ShaderMaterial in current:
		if not _materials.has(mat):_materials.append(mat)
		if is_instance_valid(mat):mat.set_shader_parameter("death_focus",_amount)
	if not is_instance_valid(peer) and _amount<=.001:
		if _latched:print("FURNACE_DEATH_FOCUS_END survivor=",_host.get_instance_id()," peer_exited=true")
		cleanup()
func cleanup()->void:
	for mat:ShaderMaterial in _materials:
		if is_instance_valid(mat):mat.set_shader_parameter("death_focus",0.)
	_materials.clear()
	if _active and is_instance_valid(_p):_p.modulate=_old
	_host=null;_peer=null;_p=null;_active=false;_amount=0.;_latched=false

