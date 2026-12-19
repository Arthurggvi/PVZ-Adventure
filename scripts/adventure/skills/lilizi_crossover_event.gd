## 串台事件独占短时宿主。统一时钟、一次触发、实际战斗结算；不向普通角色或档案添加状态。
extends Node
const Actions = preload("res://scripts/adventure/skills/lilizi_crossover_actions.gd")
const Pose = preload("res://scripts/adventure/skills/lilizi_crossover_pose.gd")
const Surface = preload("res://scripts/adventure/skills/lilizi_crossover_surface.gd")
const Setup = preload("res://scripts/adventure/skills/lilizi_crossover_setup.gd")
const NativeAudio = preload("res://scripts/adventure/skills/lilizi_crossover_audio.gd")
const IDS: Array[StringName] = [&"tower", &"harming", &"blaster", &"tnt", &"ejected", &"pow", &"pokeball", &"pentagram"]
const DURATIONS: Dictionary = {&"tower":4.4,&"harming":4.2,&"blaster":3.2,&"tnt":5.5,&"ejected":4.9,&"pow":3.8,&"pokeball":4.6,&"pentagram":2.9}
var context: CharacterSkillContext
var kind: StringName
var rng: RandomNumberGenerator
var elapsed: float = 0.0
var duration: float
var affected: int = 0
var state: Dictionary = {}
var poses: Array[Pose] = []
var objects: Array[Dictionary] = []
var bursts: Array[Dictionary] = []
var beams: Array[Dictionary] = []
var area: Rect2
var _action: RefCounted
var _surface: CanvasLayer
var _native: Node
var _text_tick: int = -1
var _next: float = 0.0
var _step: int = 0
var _active: bool = true

func _init(source: CharacterSkillContext, id: StringName, random: RandomNumberGenerator) -> void:
	context=source
	kind=id
	rng=random
	duration=float(DURATIONS.get(kind,0.0))
	_action=Actions.new(context,rng,self)

func _ready() -> void:
	if not context.is_active() or duration<=0.0 or not IDS.has(kind):
		queue_free()
		return
	var cells: Array[PlantCell] = _action.cells()
	if cells.is_empty():
		queue_free()
		return
	area=BoardQueries.bounds(cells)
	if not Setup.prepare(self,cells):
		queue_free()
		return
	_native=NativeAudio.new(kind)
	add_child(_native)
	if not _native.complete(kind):
		push_warning("Crossover source audio incomplete: "+str(kind))
		queue_free()
		return
	_surface=Surface.new(self)
	add_child(_surface)
	if not _surface.complete():
		push_warning("Crossover source art incomplete: "+str(kind))
		queue_free()
		return
	match kind:
		&"tower": _native.cue("isaac_tower",-2.0)
		&"blaster": _native.cue("ut_charge",-4.0)

func _add_throw(at: Vector2, born: float, travel: float) -> void:
	objects.append({"p":at,"start":Vector2(area.position.x-70,area.position.y-45),"born":born,"due":born+travel,"done":false,"spin":rng.randf_range(3.0,5.0)})

func _process(delta: float) -> void:
	if not _active: return
	if not context.is_active():
		shutdown()
		queue_free()
		return
	elapsed+=delta
	match kind:
		&"tower": _tower(delta)
		&"tnt": _tnt_tick()
		&"harming", &"pokeball": _throw_events()
		&"blaster": _blaster()
		&"ejected": _eject()
		&"pow": _pow()
		&"pentagram": _pentagram()
	for i: int in range(bursts.size()-1,-1,-1):
		if elapsed-float(bursts[i].born)>1.1: bursts.remove_at(i)
	if is_instance_valid(_surface): _surface.refresh()
	if elapsed>=duration:
		shutdown()
		queue_free()

func _tower(delta: float) -> void:
	for item: Dictionary in objects:
		if item.done or elapsed<float(item.born): continue
		item.p=area.grow(-8.0).get_center() if not item.p.is_finite() else (item.p+item.v*delta).clamp(area.position,area.end)
		item.v*=exp(-delta*4.5)
		if elapsed<float(item.due): continue
		item.done=true
		var at: Vector2=item.p
		affected+=_action.bomb(at,98.0)
		_burst(at,&"bomb")
		_native.cue("isaac_explode"+str(rng.randi_range(0,1)),-6.5)
		_shake(4.5)
		for other: Dictionary in objects:
			if other.done or elapsed<float(other.born): continue
			var offset: Vector2=other.p-at
			if offset.length()<160.0:
				other.v+=offset.normalized()*maxf(0.0,420.0-offset.length()*2.0)
		if not context.is_active(): return

## 原版 TNT 实体以20Hz更新。4秒引信和爆点使用同一逻辑时钟。
func _tnt_tick() -> void:
	var item: Dictionary = objects[0]
	if item.done or elapsed<float(item.born): return
	if not bool(item.get("sounded",false)):
		item.sounded=true
		_native.cue("mc_tnt_fuse",-4.0)
	var ticks: int = mini(80,floori((elapsed-float(item.born))*20.0))
	while int(item.tick)<ticks:
		item.tick=int(item.tick)+1
		# 游戏原版速度单位为格/tick，此处用本棋盘的一格高度换算。
		item.vy=float(item.vy)-0.04
		item.height=float(item.height)+float(item.vy)*64.0
		var point: Vector2 = item.p
		point.x+=float(item.vx)*64.0
		item.p=point.clamp(area.position,area.end)
		item.vx=float(item.vx)*0.98
		item.vy=float(item.vy)*0.98
		if float(item.height)<0.0:
			item.height=0.0
			item.vy=-float(item.vy)*0.5
			item.vx=float(item.vx)*0.7
	if elapsed<float(item.due): return
	item.done=true
	var at: Vector2=item.p
	affected=_action.bomb(at,160.0,2200)
	_burst(at,&"tnt")
	_native.cue("mc_explode"+str(rng.randi_range(0,1)),-3.0)
	_shake(9.0)

func _throw_events() -> void:
	if kind==&"pokeball" and not objects.is_empty() and not objects[0].done:
		var target: Zombie000Base=state.target.get_ref() as Zombie000Base
		if CharacterSkillTargetQuery.is_valid_hostile(context,target,false):
			objects[0].p=_action.actor_point(target)
			state.at=objects[0].p
	for item: Dictionary in objects:
		if not bool(item.get("sounded",false)) and elapsed>=float(item.born):
			item.sounded=true
			if kind==&"harming": _native.cue("mc_throw",-5.0)
		if item.done or elapsed<float(item.due): continue
		item.done=true
		match kind:
			&"harming":
				affected+=_action.harming(item.p,105.0,_mc_death)
				_burst(item.p,&"potion")
				_native.cue("mc_shatter",-4.0)
			&"pokeball":
				var zombie: Zombie000Base=state.target.get_ref() as Zombie000Base
				if is_instance_valid(zombie):
					state.at=_action.actor_point(zombie)
					state.caught_pose=Pose.new(zombie,elapsed)
				state.captured=_action.begin_capture(zombie)
				_native.cue("poke_ball",-4.0)
				_burst(state.at,&"capture")
				_next=elapsed+2.48
	if kind==&"pokeball" and _next>0.0 and elapsed>=_next and _step==0:
		_step=1
		state.won=_action.finish_capture(bool(state.get("success",false)))
		state.resolved_at=elapsed
		affected=1 if state.won else 0
		_burst(state.at,&"capture")


func _mc_death(actor: Character000Base) -> void:
	if actor is Plant000Base and poses.size()<12:
		var pose:=Pose.new(actor,elapsed)
		poses.append(pose)
		_native.cue("mc_hurt",-8.0)

func _blaster() -> void:
	if elapsed<0.92 or _step>=5 or elapsed<0.92+_step*0.19: return
	if _step==0:
		_native.cue("ut_gigatalk",-6.0)
		_native.cue("ut_beam",-5.0)
		_shake(6.0)
	_step+=1
	var seen: Dictionary={}
	for line: Dictionary in beams: affected+=_action.beam(line.a,line.b,34.0,seen)
	if not seen.is_empty(): _native.cue("ut_hit",-13.0)

func _eject() -> void:
	if _step==0 and elapsed>=_next:
		_step=1
		state=_action.eject()
		affected=0 if state.is_empty() else 1
		if affected>0: _native.cue("among_eject",-3.0)
	if affected==0: return
	var n: int = clampi(int((elapsed-0.96)*24.0),0,str(state.name).length()+22)
	if n>_text_tick and n>0:
		_text_tick=n
		_native.cue("among_text",-10.0)

func _pow() -> void:
	if _step>0 or elapsed<0.92: return
	_step=1
	affected=_action.pow_hit()
	_burst(state.at,&"pow")
	_native.cue("mario_pow",-3.0)
	_shake(8.0)

func _pentagram() -> void:
	if _step>0 or elapsed<1.18: return
	_step=1
	affected=_action.erase()
	_native.cue("vs_pentagram",-4.0,2.0)
	_shake(4.0)

func _burst(at: Vector2, type: StringName) -> void:
	if bursts.size()>=12: bursts.pop_front()
	bursts.append({"p":at,"born":elapsed,"type":type,"seed":rng.randi_range(1,99999)})

func _shake(amount: float) -> void:
	var camera: MainGameCamera=get_viewport().get_camera_2d() as MainGameCamera
	if camera!=null: camera.shake_once(Vector2(amount,amount*0.65),0.21)

func shutdown() -> void:
	if not _active: return
	_active=false
	if _action!=null: _action.shutdown()
	set_process(false)

func _exit_tree() -> void:
	shutdown()
