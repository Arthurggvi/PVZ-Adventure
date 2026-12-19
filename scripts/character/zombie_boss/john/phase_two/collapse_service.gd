## Stage-owned continuation of the approved V9 collapse, without an actor or test host.
extends Node
const Director=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/collapse_director.gd")
const IMPACT:float=16.72
const EARTH_END:float=22.8
var game:MainGameManager
var furnace:Node
var cam:MainGameCamera
var t:float=0.
const SURGE_START:float=57.65
var _live:bool=false
## Final death holds the existing environmental clock during pending victory.
var death_lease:bool=false
var _bound:bool=false
var _round:int=-1
var _director:Director=Director.new()

func configure(battle:MainGameManager,initial_time:float=0.)->void:
	game=battle;furnace=game.get_node("FurnaceDirector");cam=game.get_node("Camera2D")
	t=initial_time;_round=game.curr_game_round
	_director.bind(self);_bound=true;set_process(false)
	if t>=IMPACT:
		# Restore the irreversible structure state without replaying old breaks or sounds.
		var age:float=t-IMPACT
		for row:Dictionary in _director.catalog.records:
			if age>=float(row.start):
				_director.started[row.id]=true
				_director.cuts[int(row.id)]=1.
			if age>=float(row.start)+float(row.hold):_director.detached[row.id]=true
		_director._next_shed=age+.7
		_director._late_quake=maxf(75.6,age+6.5)
		furnace.set("_target",1.)
		_director.advance(t,1.)
func advance(time:float,failure:float)->void:
	if not _bound:return
	t=time;_director.advance(t,failure)
func camera_impulse(zoom:Vector2)->Vector2:return _director.camera_impulse(zoom)
func align()->void:_director.align()
func on_structural_quake(direction:Vector2)->void:
	if _live and is_instance_valid(cam):
		cam.shake_once(Vector2(absf(direction.x)*3.8,absf(direction.y)*3.8)/cam.zoom,.62,6.2)
func continue_live()->void:
	if not _bound:return
	_live=true;set_process(true)
	if t>=SURGE_START:_director.enable_surge(t-IMPACT)
func _process(delta:float)->void:
	if not is_instance_valid(game) or game.is_queued_for_deletion() or game.curr_game_round!=_round:
		queue_free();return
	if not game.zombie_manager.is_game_running() and not death_lease:return
	t+=delta
	if t>=SURGE_START and not _director.surge:_director.enable_surge(t-IMPACT)
	_director.advance(t,1.);_director.align()
func report()->void:_director.report()
func _exit_tree()->void:
	if _bound:_director.cleanup();_bound=false
	game=null;furnace=null;cam=null

