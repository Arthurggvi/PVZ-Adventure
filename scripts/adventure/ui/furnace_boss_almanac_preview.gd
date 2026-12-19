## 图鉴专用视觉桥：只运行正式表现控制器，不创建 Boss 战斗根或伤害执行器。
extends Node
const Data=preload("res://scripts/adventure/ui/furnace_boss_almanac_data.gd")
const Overload=preload("res://scripts/character/zombie_boss/john/phase_two/overload_body.gdshader")
const Echoes=preload("res://scripts/character/zombie_boss/john/phase_two/temporal_echoes.gd")
const JoeRig=preload("res://scripts/character/zombie_boss/joe/phase_two/command_rig.gd")
const TELEPORT_AT:float=8.8
const RETURN_AT:float=13.35
var _visual:Node2D
var _world:Node2D
var _home:Vector2
var _type:int
var _phase:int
var _clock:float=0.0
var _next_echo:float=0.0
var _echoes:Echoes=Echoes.new()
var _joe_rig:JoeRig=JoeRig.new()

## 世界比例保留原画；只在缩小的图鉴舞台上布置纯视觉目标。
func bind(visual:Node2D,world:Node2D,type_id:int,phase:int)->void:
	_visual=visual;_world=world;_type=type_id;_phase=phase;_home=visual.position
	process_priority=120
	if _type==Data.JOE:
		var feet:Vector2=visual.global_position
		var ctx:RefCounted=visual.context_for_action()
		ctx.preview_layout={
			"rows":PackedFloat32Array([feet.y-100.,feet.y-40.,feet.y+20.,feet.y+70.]),
			"summon_points":PackedVector2Array([feet+Vector2(-260,-100),feet+Vector2(-150,-40),feet+Vector2(-280,20),feet+Vector2(-170,70)]),
			"targets":PackedVector2Array([feet+Vector2(-140,-185),feet+Vector2(-270,-130),feet+Vector2(-190,-45),feet+Vector2(-320,-170),feet+Vector2(-330,-80)]),
			"barrier_x":feet.x-150.}
		_joe_rig.bind(visual.get("_body"),{})
	elif _phase==2:
		visual._body.shader=Overload
		visual._body.set_shader_parameter("overload",1.0)

func play(clips:Array[StringName])->void:
	stop()
	if clips.is_empty():return
	if clips[0]==&"entrance":_visual.play_entrance()
	else:_visual.play_action(clips[0])

## 仅释放本图鉴持有的当前动作及影子；待机本体继续正常播放。
func stop()->void:
	_echoes.clear();_next_echo=_clock
	if not is_instance_valid(_visual) or not _visual.is_inside_tree():return
	_visual.position=_home
	_visual.stop()

func _process(delta:float)->void:
	if not is_instance_valid(_visual):return
	_clock+=delta
	if _type==Data.JOHN:
		# 实战瞬移在纯表现之外结算；图鉴只移动视觉节点，不创建目标实体。
		var action:StringName=_visual.action
		var t:float=_visual.elapsed
		_visual.position=_home+Vector2(-135.,12.) if action==&"stomp" and t>=TELEPORT_AT and t<RETURN_AT else _home
		if _phase==2:
			_visual._body.set_shader_parameter("overload",1.)
			_visual._body.set_shader_parameter("overload_clock",_clock)
			if _clock>=_next_echo:
				_next_echo=_clock+3.
				_echoes.capture(_world,_visual,_clock)
			_echoes.advance(_clock)
	elif _phase==2:
		_joe_rig.apply_energy(41.+_clock)

func _exit_tree()->void:
	_echoes.clear()
