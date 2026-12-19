## 正式战场租约：只借用现存对象，不创建战斗、角色、存档或伪造权限。
extends RefCounted
const Authority=preload("res://scripts/character/zombie_boss/joe/phase_two/authority.gd")
const Alarm=preload("res://scripts/character/zombie_boss/joe/phase_two/alarm_cadence.gd")
const Cam=preload("res://scripts/character/zombie_boss/joe/phase_two/camera.gd")
const Cine=preload("cinematic_camera.gd")
const Focus=preload("res://scripts/character/zombie_boss/shared/furnace_death_focus.gd")
const Outage=preload("terminal_outage.gd")
var camera:Cam=Cam.new()
var cinematic:Cine=Cine.new()
var focus:Focus=Focus.new()
var game:MainGameManager
var joe:ZB000Base
var authority:Authority
var body:Node2D
var furnace:Node
var board:Sprite2D
var owner:Node2D
var far:Node2D
var near:Node2D
var actual_cam:MainGameCamera
var points:=PackedVector2Array()
var disk:Texture2D
var clock_start:float
var final:bool
## 正式结算的终爆已经发生，接管持续至本阶段退出。
var terminal_burst:bool=false
## 区分当前终场与同一战斗节点的后续轮次。
var round_id:int
## 续战共用轮数与战场节点，以实际阶段 ID 区分新旧炉膛。
var phase_id:StringName
var active:bool=false
var camera_owned:bool=false
var warning:Node2D
var huds:Array[Dictionary]=[]
var hud_hidden:bool=false
var old_routes_released:bool=false
var row_bounds:Array[Vector3]=[]
## 靠近观察者的栈桥口，用于终场低机位与压力面的地表反射。
var bridge_mouth:Vector2
## 使用既有四个炉膛灯槽，只在主爆经过栈桥时置入一个移动反光源。
var bridge_lights:Array[Vector4]=[]
var lamps:Array[Vector4]=[]
var fronts:Array[Vector4]=[]
var data:Dictionary={}

func bind(host:ZB000Base,source:Node2D,lease:Node,p2:bool,defer_activation:bool=false)->bool:
	joe=host;game=Global.main_game;authority=lease as Authority
	final=p2
	if not is_instance_valid(game) or not game.is_ancestor_of(joe):return false
	round_id=game.curr_game_round
	phase_id=Outage.battle_phase_id(game)
	furnace=game.get_node_or_null("FurnaceDirector")
	board=game.get_node_or_null("CanvasLayerBG/BoardArt") as Sprite2D
	actual_cam=game.get_node_or_null("Camera2D") as MainGameCamera
	body=source.get("_body")
	if furnace==null or board==null or actual_cam==null or body==null:return false
	disk=furnace.call("john_disk_texture")
	if is_instance_valid(authority):
		clock_start=authority.t;points=authority.lighting.points
		warning=authority.hud.get("_warning") if is_instance_valid(authority.hud) else null
		lamps.assign(authority.lighting.lamps)
	for row:int in range(game.board.extent.x):
		var cells:Array[PlantCell]=game.board.row_cells(row)
		if cells.is_empty():return false
		var left:Vector2=cells[0].get_spawn_global_position()
		var right:Vector2=cells[-1].get_spawn_global_position()
		row_bounds.append(Vector3(left.x,right.x,left.y-35.))
		if not is_instance_valid(authority):
			points.append(Vector2(-78.,left.y-52.));points.append(Vector2(1178.,left.y-52.))
	fronts.resize(4);fronts.fill(Vector4.ZERO)
	owner=Node2D.new();owner.name="JoeDeathWorld";owner.z_as_relative=false
	var depth:int=0;var cursor:Node=body
	while is_instance_valid(cursor):
		if cursor is CanvasLayer:break
		if cursor is CanvasItem:
			depth+=cursor.z_index
			if not cursor.z_as_relative:break
		cursor=cursor.get_parent()
	owner.z_index=depth+3;game.add_child(owner);owner.global_transform=Transform2D.IDENTITY
	far=_layer(-7);near=_layer(9)
	active=true
	if not defer_activation:activate()
	return true

## 镜头、时间轴及兄弟遮挡租约只在完整导演准备成功后接管。
func activate()->void:
	if is_instance_valid(authority):clock_start=authority.t
	if final:
		var near_row:Vector3=row_bounds.back() # 最前一条实际可通行桥道的左右格心和灯轨高度。
		bridge_mouth=Vector2(lerpf(near_row.x,near_row.y,.17),near_row.z+35.)
		camera.bind(game);camera_owned=true
		cinematic.bind(camera,bridge_mouth)
	else:
		# 约翰的正式阶段控制器已有同一个死亡遮挡租约，不重复取得。
		for peer:ZB000Base in game.zombie_manager.get_living_bosses():
			if peer==joe or peer.get_script().get_global_name()!=&"ZB008John":continue
			if not peer.has_node("JohnPhaseTwo"):focus.bind(peer,joe,peer.get("presentation"))
	print("JOE_D3_WORLD final=",final," authority=",is_instance_valid(authority)," clock=",clock_start)

func _layer(index:int)->Node2D:
	var layer:=CanvasLayer.new();layer.layer=index;layer.follow_viewport_enabled=true;owner.add_child(layer)
	var root:=Node2D.new();layer.add_child(root);return root

func _hide_hud()->void:
	if hud_hidden:return
	hud_hidden=true
	for name:String in ["CanvasLayerCardSlot","CanvasLayerCardSlotFront","CanvasLayerUI"]:
		var h:CanvasLayer=game.get_node_or_null(name) as CanvasLayer
		if h!=null:
			huds.append({"node":h,"visible":h.visible});h.hide()

func _environment_final(q:Dictionary)->void:
	var t:float=q.t;var a:float=q.age;var time:float=clock_start+t
	# 旧路径渐出后只更新真实灯组，不再重算不可见的旧供能几何。
	if t<.62:authority.sample(time)
	else:authority.t=time;authority.lighting.sample(time,0.,[],false)
	var duty:float=Alarm.duty(Alarm.phase(time))
	var p:float=q.input;var fade:float=1.-smoothstep(.25,3.55,a)
	var alarm_cut:float=(1.-float(q.hush))*(1.-smoothstep(float(q.main)-.62,float(q.main)-.38,t))
	var rows:Vector4=authority.lighting.row_power
	lamps.assign(authority.lighting.lamps)
	for i:int in range(4):
		var extra:float=(.15+.65*duty)*p
		var cutoff:float=1.-smoothstep(.35+i*.19,1.30+i*.41,a)
		rows[i]=maxf(rows[i],extra)*alarm_cut*cutoff*(1.-float(q.column)*.62)
	for i:int in range(lamps.size()):lamps[i].z=rows[floori(float(i)/2.)]*2.15
	var em_disk:float=lerpf(authority.lighting.disk_power,.16,p*.7)
	em_disk*=1.-.80*float(q.hush)
	if terminal_burst or bool(q.get("terminal_end",false)):
		# 正式终场的电源在静默里耗尽，爆后桥面由四条移动波头和钢板反射照亮。
		em_disk*=1.-smoothstep(float(q.main)-.38,float(q.main)-.05,t)
		if a>=0.:terminal_burst=true
	else:
		# 中途召出的乔仍可演完全长版本，沿原余波把炉膛交还继续进行的战斗。
		em_disk=lerpf(em_disk,.41,smoothstep(.05,2.8,a))
	for row:int in range(4):
		var bounds:Vector3=row_bounds[row]
		var x:float=lerpf(bounds.x,bounds.y,smoothstep(float(q.command),float(q.launch)-.65,t))
		var hit:float=p*.75
		if q.launch_age>=0. and q.launch_age<1.3:hit+=float(q.jet)*1.35
		if a>=0.:
			x=lerpf(bounds.y,bounds.x,smoothstep(.22+row*.11,2.6+row*.17,a))
			hit=1.7*exp(-a*.85)*fade
		fronts[row]=Vector4(x,bounds.z,hit,hit*.85)
	data={"em_active":1.,"em_clock":time,"em_banks":authority.lighting.banks,"em_rows":rows,
		"em_disk_power":em_disk,"em_alarm":alarm_cut,"em_instability":p*.95,
		"em_lamps":lamps,"storm_fronts":fronts,"storm_active":maxf(p,fade*float(a>=0.))}
	authority.lighting.publish_fields(data)
	if not old_routes_released:
		if t<.62:
			authority.near.modulate.a=1.-smoothstep(.0,.62,t)
			authority.far.modulate.a=1.-smoothstep(.0,.62,t)
		else:
			old_routes_released=true
			authority.near.queue_free();authority.far.queue_free()
			authority.near=null;authority.far=null
	if is_instance_valid(authority.alarm_player):
		if t>=float(q.main)-.38 and authority.alarm_player.playing:authority.alarm_player.stop()
		elif authority.alarm_player.playing:authority.alarm_player.volume_db=-7.-20.*float(q.hush)-3.*float(q.column)
	if t>float(q.command):_hide_hud()
	if is_instance_valid(warning):
		warning.modulate.a=1.-smoothstep(float(q.command)-.55,float(q.command),t)
		warning.visible=t<float(q.command)

func environment(q:Dictionary,core:Vector2,lights:Array[Vector4],delta:float)->Dictionary:
	if final and is_instance_valid(authority):
		_environment_final(q)
	else:
		focus.advance(delta)
		# 中断接管的局部版不伪造全域权限；保留实际接管时的材质与报警相位。
		if is_instance_valid(authority):
			authority.near.hide();authority.far.hide()
			var mat:ShaderMaterial=authority.lighting.board.get("_composite")
			for key:String in ["em_active","em_clock","em_banks","em_rows","em_disk_power","em_alarm","em_instability","em_lamps","storm_fronts","storm_active"]:
				data[key]=mat.get_shader_parameter(key)
	var flare:float=clampf(float(q.jet)+float(q.stress)+float(q.burst),0.,1.) # 桥上高温反射只跟随冲击与回击。
	var tint:=Color(.34,.67,1.).lerp(Color(.84,.97,1.),flare) # 同一炉膛租约让蓝色放电短促提亮为青白。
	if final and float(q.age)>=-3.06:
		var age:float=q.age # 距主爆的秒数。
		var current:float=smoothstep(-3.06,-1.10,age) # 远端暗下时，钢板首先吃到冰蓝电光。
		var ignition:float=smoothstep(.025,.072,age)*(1.-smoothstep(.083,.18,age)) # 白炽仅留给破壳的两个强帧。
		tint=tint.lerp(Color(.20,.65,1.).lerp(Color(.88,.99,1.),ignition),current)
		var wave:float=smoothstep(-.005,.06,age)*(1.-smoothstep(.84,1.38,age)) # 压力面到达近桥后从钢板退去。
		if wave>.001:
			bridge_lights.assign(lights)
			if bridge_lights.size()>=4:bridge_lights.resize(3)
			var travel:float=smoothstep(0.,.82,age) # 桥上的反射由远端爆点逆向掠到相机脚下。
			var sole:Vector2=body.global_position # 反射起自乔实际站立的桥面。
			var patch:Vector2=sole.lerp(bridge_mouth,travel) # 照明由平台原材质、铆钉法线与遮挡结算。
			bridge_lights.append(Vector4(patch.x,patch.y-20.,lerpf(160.,220.,travel),wave*(1.85+ignition*1.15)))
			lights=bridge_lights
	furnace.call("set_skill_lights",owner.get_instance_id(),lights,clampf(float(q.pressure),0.,1.),tint)
	if camera_owned:
		cinematic.sample(q,core,body.anchors.head)
	return data

func lens()->Vector4:return cinematic.lens
## [param _complete] 记录导演自然结束与中断，两种顺序共用正式终爆触发的结算交接。
func restore(_complete:bool=false)->void:
	if not active:return
	active=false;focus.cleanup()
	if is_instance_valid(furnace) and is_instance_valid(owner):furnace.call("clear_skill_lights",owner.get_instance_id())
	if camera_owned:camera.cleanup()
	var retain_outage:bool=terminal_burst and is_instance_valid(authority) and is_instance_valid(game) and game==Global.main_game \
			and game.is_inside_tree() and game.get_tree().current_scene==game and not game.is_queued_for_deletion() \
			and game.curr_game_round==round_id and Outage.battle_phase_id(game)==phase_id \
			and is_instance_valid(furnace) and not furnace.is_queued_for_deletion() # 卡槽与炉膛一起移交给发出终爆的原阶段。
	var held_cards:Array[Dictionary]=[] # 只转交两层战斗卡槽；菜单和奖杯使用原场景的结算画布。
	for record:Dictionary in huds: # 演出进入时记录的层对象及其原可见性。
		if not is_instance_valid(record.node):continue
		if retain_outage and record.node.name in [&"CanvasLayerCardSlot",&"CanvasLayerCardSlotFront"]:
			held_cards.append(record)
		else:record.node.visible=record.visible
	huds.clear()
	if is_instance_valid(authority):
		authority.lighting.forget_actor(body)
		if retain_outage:
			var outage:Node=Outage.new() # 本场炉膛持有停电状态，独立于奖杯发出时的战斗阶段。
			furnace.add_child(outage);outage.bind(game,authority,phase_id,held_cards)
		else:authority.stop();authority.queue_free()
	authority=null
	if is_instance_valid(owner) and not owner.is_queued_for_deletion():owner.queue_free()
