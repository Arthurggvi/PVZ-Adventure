## Preview-only material leases. Original materials remain the actual native
## objects, so receiver registration, disk history and skill lights stay valid.
extends RefCounted
const ROOT="res://tests/adventure/joe_phase2_preview/"
const Alarm=preload(ROOT+"alarm_cadence.gd")
const COMPOSITE=preload(ROOT+"composite.gdshader")
const DISK=preload(ROOT+"disk.gdshader")
const ACTOR=preload(ROOT+"actor.gdshader")
const BODY=preload(ROOT+"joe_body.gdshader")
const LIMB=preload(ROOT+"joe_limb.gdshader")
var game:MainGameManager
var furnace:Node
var board:Sprite2D
var materials:Array[ShaderMaterial]=[]
var leases:Array[Dictionary]=[]
var lamps:Array[Vector4]=[]
var points:PackedVector2Array=PackedVector2Array()
var banks:Vector4=Vector4.ONE
var row_power:Vector4=Vector4.ZERO
var disk_power:float=1.
var alarm:float=0.
var unstable:float=0.
var strength:float=0.
var alarm_phase:float=0.
var _last:float=-1.
var _last_event:float=0.
func _lease(mat:ShaderMaterial,shader:Shader)->void:
	if mat==null or materials.has(mat):return
	var old:Shader=mat.shader
	var params:Dictionary={}
	for u:Dictionary in old.get_shader_uniform_list():
		var n:String=u.name;var v:Variant=mat.get_shader_parameter(n)
		if v!=null:params[n]=v
	mat.shader=shader
	for n:String in params:mat.set_shader_parameter(n,params[n])
	materials.append(mat);leases.append({"mat":mat,"old":old})
func bind(battle:MainGameManager,body:Node2D)->void:
	game=battle;furnace=game.get_node("FurnaceDirector");board=game.get_node("CanvasLayerBG/BoardArt")
	_lease(board.get("_composite"),COMPOSITE)
	_lease(board.get("_disk_material"),DISK)
	for mat:ShaderMaterial in furnace.get("_actors").get("_materials"):_lease(mat,ACTOR)
	var ms:Array[ShaderMaterial]=body.lighting_materials()
	_lease(ms[0],BODY);_lease(ms[1],LIMB)
	# The two sidewall lamp banks align with the four real bridge levels.
	for row:int in range(game.board.extent.x):
		var cells:Array[PlantCell]=game.board.row_cells(row)
		var y:float=cells[0].get_spawn_global_position().y-52.
		for side:int in range(2):
			var x:float=-78. if side==0 else 1178.
			points.append(Vector2(x,y));lamps.append(Vector4(x,y,0.,1. if side==0 else -1.))
	assert(lamps.size()==8)
	print("JOE_EMERGENCY_BIND receivers=",materials.size()," world_lamps=",points)
func add_giant_material(mat:ShaderMaterial)->void:_lease(mat,LIMB)
func _switch(t:float,at:float)->float:
	var a:float=t-at
	var power:float=1.-smoothstep(0.,.16,a)
	# A physical contactor opens, briefly restrikes, then loses power.
	power+=.32*exp(-pow((a-.22)/.045,2.))
	return clampf(power,0.,1.)
func sample(t:float,attack_flash:float=0.,fronts:Array[Dictionary]=[])->void:
	strength=smoothstep(5.,5.6,t)
	banks=Vector4(_switch(t,8.35),_switch(t,8.87),_switch(t,9.40),_switch(t,10.02))
	var stop:float=1.-smoothstep(9.95,10.42,t)
	alarm=smoothstep(11.22,12.18,t)
	alarm_phase=Alarm.phase(t)
	# Every horn call and every lamp cycle is identical in spacing. Only the
	# initial start-up remains staggered, and spatial sweep of each lamp remains.
	var duty:float=Alarm.duty(alarm_phase)
	unstable=alarm*(.72+.28*duty)
	disk_power=stop+alarm*(.075+.96*duty)+attack_flash*.24*alarm
	for row:int in range(4):
		var born:float=smoothstep(Alarm.START+float(row)*.19,Alarm.START+float(row)*.19+.17,t)
		row_power[row]=born*(.055+.945*duty)
		for side:int in range(2):
			var i:int=row*2+side
			var point:Vector2=points[i]
			lamps[i]=Vector4(point.x,point.y,row_power[row]*1.95,1. if side==0 else -1.)
	var storm:Array[Vector4]=[]
	storm.resize(4);storm.fill(Vector4.ZERO)
	for r:Dictionary in fronts:
		var p:Vector2=r.point
		storm[int(r.row)]=Vector4(p.x,p.y-21.,r.power,r.hit)
	# Existing periodic disk eruptions must not countermand the authority
	# during the outage. The native field continues updating and rotating.
	if t>=8.0:
		furnace.set("_event_at",float(furnace.get("_elapsed"))+120.)
		furnace.set("_hit",true)
	for mat:ShaderMaterial in materials:
		if not is_instance_valid(mat):continue
		mat.set_shader_parameter("em_active",strength)
		mat.set_shader_parameter("em_clock",t)
		mat.set_shader_parameter("em_banks",banks)
		mat.set_shader_parameter("em_rows",row_power)
		mat.set_shader_parameter("em_disk_power",disk_power)
		mat.set_shader_parameter("em_alarm",alarm)
		mat.set_shader_parameter("em_instability",unstable)
		mat.set_shader_parameter("em_lamps",lamps)
		mat.set_shader_parameter("storm_fronts",storm)
		mat.set_shader_parameter("storm_active",0. if fronts.is_empty() else 1.)
	# The real chamber loop loses the normal drive tone in the blackout.
	var native:Node=furnace.get("_audio")
	if t>=8.0 and is_instance_valid(native):
		var bed:AudioStreamPlayer=native.get("_bed")
		var shear:AudioStreamPlayer=native.get("_shear")
		if is_instance_valid(bed):bed.volume_db=minf(bed.volume_db,lerpf(-24.,-6.,maxf(disk_power*.60,alarm*.65)))
		if is_instance_valid(shear):shear.volume_db=minf(shear.volume_db,-16.)
	if _last<10.5 and t>=10.5:print("JOE_BLACKOUT_PROOF banks=",banks," disk=",disk_power," alarm=",alarm)
	if _last<12.30 and t>=12.30:print("JOE_EMERGENCY_POWER_PROOF lamps=",lamps," disk=",disk_power)
	_last=t
func cleanup()->void:
	for lease:Dictionary in leases:
		var mat:ShaderMaterial=lease.mat
		if not is_instance_valid(mat):continue
		var old:Shader=lease.old;var params:Dictionary={}
		for u:Dictionary in old.get_shader_uniform_list():
			var n:String=u.name;var v:Variant=mat.get_shader_parameter(n)
			if v!=null:params[n]=v
		mat.shader=old
		for n:String in params:mat.set_shader_parameter(n,params[n])
	leases.clear();materials.clear()

