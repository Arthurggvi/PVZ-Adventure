## Retire only completed Joe presentation chapters, leaving the permanent
## authority lease, landed actors, audio tails and native combat untouched.
extends RefCounted
const NativeSummon=preload("res://scripts/character/zombie_boss/joe/joe_summon_combat.gd")
var _open_released:bool=false
var _storm_released:bool=false
var _summon_released:bool=false

func advance(h:Node)->void:
	var t:float=h.t
	var prepared:Dictionary=h.get("_ready")
	if t>=26.55 and not _open_released:
		# The rig has sampled the new command posture this frame.
		_open_released=true
		var command_paths:PackedStringArray=h.body.resource_paths(&"summon")
		for path:String in h.body.resource_paths(&"voltage"):
			if not command_paths.has(path):prepared.erase(path)
	if t>=33.50 and not _storm_released:
		# Last near/far plasma tail ends at 33.45; optical front and impact finish earlier.
		_storm_released=true
		for n:Node in [h._foreground,h._background,h.grid_optics]:
			if is_instance_valid(n):n.queue_free()
		h._foreground=null;h._background=null;h.grid_optics=null
		h.grid_far=null;h.grid_near=null;h.grid_impact=null
	if t>=38.85 and not _summon_released and h.summon._finished:
		# The original four giants are already registered and landed; only the
		# sky preparation's ownership and unused command art are returned.
		_summon_released=true
		if is_instance_valid(h.summon.driver):h.summon.driver.stop()
		for path:String in h.body.resource_paths(&"summon"):prepared.erase(path)
		for path:String in NativeSummon.resource_paths(NativeSummon.tier_for(h.game)):prepared.erase(path)
		print("JOE_AUTHORITY_CHAPTERS_RETIRED remaining=",prepared.size()," landed=",h.summon.landed)
