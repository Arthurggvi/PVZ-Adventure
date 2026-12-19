## Isolated real-furnace stage. It enters the real phase-two authority once;
## thereafter the preview drives that same lease without combat/damage callbacks.
extends RefCounted
const Score=preload("../score.gd")
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const State=preload("res://tests/adventure/joe_death_reconstruction/stage/state.gd")
const Authority=preload("res://scripts/character/zombie_boss/joe/phase_two/authority.gd")
const Alarm=preload("res://scripts/character/zombie_boss/joe/phase_two/alarm_cadence.gd")
const Cam=preload("res://scripts/character/zombie_boss/joe/phase_two/camera.gd")
const Cine=preload("cinematic_camera.gd")
const Focus=preload("res://scripts/character/zombie_boss/shared/furnace_death_focus.gd")
var state:State=State.new()
var camera:Cam=Cam.new()
var cinematic:Cine=Cine.new()
var focus:Focus=Focus.new()
var game:MainGameManager
var joe:ZB000Base
var john:ZB000Base
var authority:Authority
var body:Node2D
var furnace:Node
var board:Sprite2D
var owner:Node2D
var far:Node2D
var near:Node2D
var camera_original:Dictionary={}
var actual_cam:MainGameCamera
var points:PackedVector2Array
var disk:Texture2D
var clock_start:float=43.17
var final:bool
var active:bool=false
var warning:Node2D
var hud_hidden:bool=false
var baseline_energy:float=.08
func bind(host:Node,p2:bool)->bool:
	final=p2
	game=await Stage.open(host,false,true,false)
	if not is_instance_valid(game):return false
	furnace=game.get_node("FurnaceDirector")
	board=game.get_node("CanvasLayerBG/BoardArt")
	disk=furnace.call("john_disk_texture")
	state.bind(game);state.arrange_review_actors()
	var mgr:ZombieManager=game.zombie_manager
	if not final:
		john=mgr.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
		assert(is_instance_valid(john))
		john.place_boss_at_spawn(mgr,john.get_default_boss_spawn_position(mgr,1))
		state.suspend_boss(john)
	joe=mgr.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	assert(is_instance_valid(joe))
	joe.place_boss_at_spawn(mgr,joe.get_default_boss_spawn_position(mgr,2))
	state.suspend_boss(joe);state.pause(mgr.get_node_or_null("FurnaceBossReinforcements"))
	await host.get_tree().create_timer(.8).timeout
	body=joe.get("presentation").get("_body")
	assert(is_instance_valid(body))
	if final:
		var phase:Node=joe.get_node("JoePhaseTwo")
		# Use the actual production restored-live entry (no 41-second replay).
		phase.call("_restore_live",clock_start)
		authority=phase.get("_authority")
		assert(is_instance_valid(authority) and bool(joe.get("phase_two_authority")))
		authority._live=false;authority.set_process(false)
		joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
		authority.sample(clock_start);authority.rig.apply_energy(clock_start)
		points=authority.lighting.points
		warning=authority.hud.get("_warning")
		baseline_energy=float(body.get("_body").get_shader_parameter("energy"))
		print("D2_LIVE_AUTHORITY clock=",authority.t," phase=",joe.boss_phase," actual_alarm=",authority.alarm_player.playing," power_points=",points.size())
	else:
		for row:int in range(game.board.extent.x):
			var y:float=game.board.row_cells(row)[0].get_spawn_global_position().y-52.
			points.append(Vector2(-78.,y));points.append(Vector2(1178.,y))
	state.freeze_actors();state.pause(joe)
	if is_instance_valid(john):state.pause(john)
	owner=Node2D.new();owner.name="JoeD2PresentationWorld";owner.z_as_relative=false
	var depth:int=0;var cursor:Node=body
	while is_instance_valid(cursor):
		if cursor is CanvasLayer:break
		if cursor is CanvasItem:
			depth+=cursor.z_index
			if not cursor.z_as_relative:break
		cursor=cursor.get_parent()
	owner.z_index=depth+3;game.add_child(owner);owner.global_transform=Transform2D.IDENTITY
	far=_layer(-7);near=_layer(9)
	actual_cam=game.get_node("Camera2D") as MainGameCamera
	camera_original={"position":actual_cam.global_position,"zoom":actual_cam.zoom,"rotation":actual_cam.rotation,"offset":actual_cam.offset}
	if final:camera.bind(game)
	cinematic.bind(camera,final,camera_original)
	active=true
	print("D2_STAGE_READY native_body=",body.get_instance_id()," world_depth=",depth," final=",final)
	return true
func _layer(index:int)->Node2D:
	var layer:=CanvasLayer.new();layer.layer=index;layer.follow_viewport_enabled=true;owner.add_child(layer)
	var root:=Node2D.new();layer.add_child(root);return root
func begin()->void:
	if not final and is_instance_valid(john):focus.bind(john,joe,john.get("presentation"))
func start_recording()->void:
	if final:authority.alarm_player.play(Alarm.phase(clock_start))
func lead(t:float)->void:
	body.sample(0.,clock_start+t+Score.LEAD)
	if final:
		authority.sample(clock_start+t+Score.LEAD);authority.rig.apply_energy(clock_start+t+Score.LEAD)
func environment(q:Dictionary,core:Vector2,lights:Array[Vector4])->Dictionary:
	var t:float=q.t;var a:float=q.age
	var data:Dictionary={}
	if final:
		var time:float=clock_start+Score.LEAD+t
		authority.sample(time)
		var cycle:float=Alarm.phase(time);var duty:float=Alarm.duty(cycle)
		# Retain original phase until terminal supply begins; no alarm restart.
		var p:float=q.input;var fade:float=1.-smoothstep(.25,3.55,a)
		var alarm_cut:float=(1.-float(q.hush))*(1.-smoothstep(float(q.main)-.62,float(q.main)-.38,t))
		var rows:Vector4=authority.lighting.row_power
		var lamps:Array[Vector4]=authority.lighting.lamps.duplicate()
		for i:int in range(4):
			var extra:float=(.15+.65*duty)*p
			var cutoff:float=1.-smoothstep(.35+i*.19,1.30+i*.41,a)
			rows[i]=maxf(rows[i],extra)*alarm_cut*cutoff*(1.-float(q.column)*.62)
		for i:int in range(lamps.size()):lamps[i].z=rows[floori(float(i)/2.)]*2.15
		var banks:Vector4=authority.lighting.banks
		# Banks already off from the original authority. Never raise them here.
		var em_disk:float=authority.lighting.disk_power
		em_disk=lerpf(em_disk,.16,p*.7)
		em_disk*=1.-.80*float(q.hush)
		em_disk=lerpf(em_disk,.41,smoothstep(.05,2.8,a))
		var fronts:Array[Vector4]=[];fronts.resize(4);fronts.fill(Vector4.ZERO)
		for row:int in range(4):
			var cells:Array[PlantCell]=game.board.row_cells(row)
			var x:float=lerpf(cells[0].get_spawn_global_position().x,cells[-1].get_spawn_global_position().x,smoothstep(float(q.command),float(q.launch)-.65,t))
			var hit:float=p*.75
			if q.launch_age>=0. and q.launch_age<1.3:hit+=float(q.jet)*1.35
			if a>=0.:
				x=lerpf(cells[-1].get_spawn_global_position().x,cells[0].get_spawn_global_position().x,smoothstep(.22+row*.11,2.6+row*.17,a))
				hit=1.7*exp(-a*.85)*fade
			fronts[row]=Vector4(x,cells[0].get_spawn_global_position().y-35.,hit,hit*.85)
		data={"em_active":1.,"em_clock":time,"em_banks":banks,"em_rows":rows,
			"em_disk_power":em_disk,"em_alarm":alarm_cut,"em_instability":p*.95,
			"em_lamps":lamps,"storm_fronts":fronts,"storm_active":maxf(p,fade*float(a>=0.))}
		for mat:ShaderMaterial in authority.lighting.materials:
			if is_instance_valid(mat):
				for key:String in data:mat.set_shader_parameter(key,data[key])
		authority.near.modulate.a=1.-smoothstep(.0,.62,t)
		authority.far.modulate.a=1.-smoothstep(.0,.62,t)
		if is_instance_valid(authority.alarm_player):
			if t>=float(q.main)-.38 and authority.alarm_player.playing:authority.alarm_player.stop()
			elif authority.alarm_player.playing:authority.alarm_player.volume_db=-7.-20.*float(q.hush)-3.*float(q.column)
		if t>float(q.command) and not hud_hidden:
			hud_hidden=true;state.hide_final_hud()
		if is_instance_valid(warning):
			warning.modulate.a=1.-smoothstep(float(q.command)-.55,float(q.command),t)
			warning.visible=t<float(q.command)
	else:
		if a<3.7:focus.advance(1./30.)
		else:focus.cleanup()
	# Same authoritative native receiver pool as both bosses' attacks.
	furnace.call("set_skill_lights",owner.get_instance_id(),lights,clampf(float(q.pressure),0.,1.),Color(.43,.72,1.))
	_camera(q,core)
	return data
func _camera(q:Dictionary,c:Vector2)->void:
	cinematic.sample(q,c,actual_cam)
func lens()->Vector4:return cinematic.lens
func restore()->void:
	if not active:return
	active=false;focus.cleanup()
	if is_instance_valid(furnace) and is_instance_valid(owner):furnace.call("clear_skill_lights",owner.get_instance_id())
	if final and is_instance_valid(authority):authority.stop()
	if final:camera.cleanup()
	elif is_instance_valid(actual_cam):actual_cam.offset=camera_original.offset
	state.restore()
	if is_instance_valid(owner):owner.queue_free()
