## Battle-owned V4 emergency power lease. The cinematic hands over this
## exact same field, alarm phase, and warning display to native combat.
extends Node

## 主线熔炉数值表；非主线保持原生技能。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")
const ROOT="res://scripts/character/zombie_boss/joe/phase_two/"
const Lighting=preload(ROOT+"lighting.gd")
const Hud=preload(ROOT+"hud.gd")
const Routes=preload(ROOT+"power_routes.gd")
const Alarm=preload(ROOT+"alarm_cadence.gd")
const Rig=preload(ROOT+"command_rig.gd")
const Hit=preload("res://scripts/character/zombie_boss/joe/joe_voltage_hit.gd")
const HANDOVER:float=41.
var game:MainGameManager
var boss:ZB000Base
var p:Node2D
var body:Node2D
var furnace:Node
var lighting:Lighting=Lighting.new()
var hud:Hud
var far:Routes
var near:Routes
var rig:Rig=Rig.new()
var world:Node2D
var rear_world:Node2D
var alarm_player:AudioStreamPlayer
var disk:Texture2D
var t:float=0.
var _live:bool=false
var _bound:bool=false
var _binding:bool=false
var _round:int=-1
var _next_drain:float=HANDOVER+1.
var drain_total:int=0
var drain_ticks:int=0
var _restored:bool=false
func _layer(depth:int)->Node2D:
	var layer:=CanvasLayer.new();layer.layer=depth;layer.follow_viewport_enabled=true;add_child(layer)
	var n:=Node2D.new();layer.add_child(n);return n
func setup(host:ZB000Base,presentation:Node2D)->void:
	boss=host;p=presentation;body=p.get("_body")
	game=Global.main_game;furnace=game.get_node("FurnaceDirector");_round=game.curr_game_round
	world=_layer(7);rear_world=_layer(-8)
	disk=furnace.call("john_disk_texture")
	process_priority=140;set_process(false)
## Prepare the same six receiver leases over natural frames. No partial field is
## published and the original body remains in its idle/grief pose.
func bind_step(prepared:Dictionary,alarm_stream:AudioStream,initial:float=0.)->bool:
	if _bound:return true
	if not _binding:
		t=initial;rig.bind(body,prepared)
		lighting.begin_bind(game,body);_binding=true
		return false
	if not lighting.bind_next():return false
	var board:Sprite2D=lighting.board
	far=Routes.new();rear_world.add_child(far);far.bind(board,lighting.points,true)
	near=Routes.new();world.add_child(near);near.bind(board,lighting.points,false)
	hud=Hud.new();add_child(hud);hud.bind(game)
	alarm_player=AudioStreamPlayer.new();alarm_player.bus=furnace.call("boss_environment_audio_bus")
	alarm_player.stream=alarm_stream;alarm_player.volume_db=-2.;add_child(alarm_player)
	_bound=true;_binding=false
	if initial>=Alarm.START:alarm_player.play(Alarm.phase(initial))
	return true

## Readback restore and stand-alone previews preserve the established synchronous contract.
func bind(prepared:Dictionary,alarm_stream:AudioStream,initial:float=0.)->void:
	while not bind_step(prepared,alarm_stream,initial):pass

## [param time] 为接管时钟；返回胸核辉光和熔炉受光共用的瞬时供电强度。
static func core_power(time:float)->float:
	return smoothstep(15.5,18.8,time)*(.45+.55*pow(.5+.5*sin(time*4.5),2.))

## 返回 [param time] 的胸核与接地光源；横扫及召唤结束后才在乔脚下的钢桥增加反照。
func core_lights(time:float)->Array[Vector4]:
	var core:Vector2=body.anchors.chest # 胸核与本体受力一起平移。
	var power:float=core_power(time) # 与供电光雾一致的脉冲强度。
	var ground:float=smoothstep(38.90,40.0,time)*smoothstep(.56,.97,power) # 接管收势到正式战斗间连续接入。
	var sources:Array[Vector4]=[Vector4(core.x,core.y,200.,power*1.5)] # 原胸核光占据第一个槽。
	if ground>.002:
		var foot:Vector2=body.anchors.feet # 在电弧从鞋底横扫的方向反照桥面金属。
		sources.append(Vector4(foot.x-42.,foot.y-10.,138.,ground*1.2))
	return sources

func sample(time:float,flash:float=0.,fronts:Array[Dictionary]=[])->void:
	t=time
	if not _bound:return
	lighting.sample(t,flash,fronts)
	var anchors:Dictionary=body.anchors # 前后景共用同一帧实际关节锚点。
	var power:float=core_power(t) # 电离辉光与栈桥反照使用同一拍。
	far.sample(t,anchors,lighting.row_power,power)
	near.sample(t,anchors,lighting.row_power,power)
	hud.sample(t,lighting.alarm,lighting.alarm_phase)
func begin_alarm(time:float)->void:
	if is_instance_valid(alarm_player) and not alarm_player.playing:alarm_player.play(Alarm.phase(time))
func continue_live(time:float)->void:
	t=time;_live=true
	_next_drain=t+1.
	# Active motion resources are now owned by the native action preparation.
	rig.prepared.clear()
	set_process(true)
func _valid()->bool:
	return is_instance_valid(boss) and not boss.is_death and not boss.is_queued_for_deletion() \
		and is_instance_valid(game) and game==Global.main_game and game.curr_game_round==_round \
		and not game.is_queued_for_deletion() and game.zombie_manager.is_game_running()
func _process(delta:float)->void:
	if not _live:return
	if not _valid():
		stop();queue_free();return
	t+=delta
	rig.apply_energy(t);sample(t)
	while t>=_next_drain:
		_next_drain+=1.;drain_ticks+=1
		var amount:int=Hit.drain(game,MainlineBalance.PASSIVE_DRAIN if MainlineBalance.active(game) else 25);drain_total+=amount
		print("JOE_PHASE2_PASSIVE_DRAIN tick=",drain_ticks," amount=",amount)
	# Persistent input energy is a separate light owner from native skill cues.
	furnace.call("set_skill_lights",get_instance_id(),core_lights(t),0.,Color(.38,.74,1.))
## 权限仍归本场；停止阳光消耗及原生循环，不撤销当前警报/材质。
func suspend_for_death()->void:
	_live=false;set_process(false)
	rig.prepared.clear()
	if is_instance_valid(furnace):furnace.call("clear_skill_lights",get_instance_id())

func stop()->void:
	_live=false;set_process(false)
	if not _bound and not _binding:return
	var published:bool=_bound
	_bound=false;_binding=false
	if is_instance_valid(alarm_player):alarm_player.stop();alarm_player.stream=null
	if is_instance_valid(furnace):
		furnace.call("clear_skill_lights",get_instance_id())
		if published:furnace.set("_event_at",float(furnace.get("_elapsed"))+3.6);furnace.set("_hit",false)
	if is_instance_valid(hud):hud.restore()
	lighting.cleanup()
	for child:Node in get_children():
		if child is CanvasLayer:child.hide()
func _exit_tree()->void:stop()

