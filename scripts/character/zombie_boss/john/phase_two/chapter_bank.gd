## Scene-scoped, chapter-sized resource lease for the approved John phase-II.
## Only the first chapter overlaps Joe's actual death; later data is prepared ahead
## of its cue on the existing asynchronous file/decode/texture upload pipeline.
extends RefCounted
const Preparation=preload("res://scripts/character/zombie_boss/john/john_action_preparation.gd")
const ROOT="res://assets/adventure/zombies/john/"
const AUDIO="res://assets/adventure/wonderland/battle/john_furnace/audio/"
const EARTH=["stand_mask.webp","plasma_noise.png","earthbreaker_pose.res","stand_shape.res","earthbreaker_lift_shape.res","earthbreaker_land_shape.res","earthbreaker.ogg"]
const GRAVITY=["stomp_stand.res","stomp_air.res","stomp_land.res","air.webp","land.webp","stomp.ogg"]
const STELLAR=["stellar.res","charge.webp","charge_mask.webp","stellar.ogg"]
var _early:Preparation
var _gravity:Preparation
var _stellar:Preparation
var gravity_ready:bool=false
var stellar_ready:bool=false
var _wait_chapter:String=""
var _failed:bool=false

func _paths(names:Array)->PackedStringArray:
	var result:=PackedStringArray()
	for n:String in names:result.append(ROOT+n)
	return result

func begin(idle:RefCounted)->Error:
	_early=Preparation.new()
	var paths:PackedStringArray=_paths(EARTH)
	for n:String in ["scrape.ogg","steel.ogg","backfire.ogg"]:paths.append(AUDIO+n)
	return _early.begin(&"idle",idle,paths)

func poll()->int:return _early.poll(&"john_phase_early")

func _poll_chapter(group:Preparation,label:String)->int:
	var status:int=group.poll(&"john_phase_gravity" if label=="gravity" else &"john_phase_stellar")
	if status==ResourceLoader.THREAD_LOAD_LOADED:
		print("JOHN_PHASE_BANK_READY chapter=",label," decoded_bytes=",group.timings.decoded_bytes," max_slice_ms=",group.timings.max_main_slice_ms)
	return status

## Gate the first frame of the next chapter, never jump over a combat or audio cue.
## Normally both batches complete many seconds before their use; slower devices
## may briefly hold the preceding pose rather than render an empty attack.
func advance(t:float,next:float,earth_end:float,star_entry:float)->int:
	if _failed:return ResourceLoader.THREAD_LOAD_FAILED
	if _gravity==null:
		_gravity=Preparation.new()
		if _gravity.begin(&"idle",_early,_paths(GRAVITY))!=OK:_failed=true;return ResourceLoader.THREAD_LOAD_FAILED
	if not gravity_ready:
		var status:int=_poll_chapter(_gravity,"gravity")
		if status==ResourceLoader.THREAD_LOAD_FAILED:_failed=true;return status
		gravity_ready=status==ResourceLoader.THREAD_LOAD_LOADED
	if t>=earth_end and _stellar==null:
		_stellar=Preparation.new()
		if _stellar.begin(&"idle",_early,_paths(STELLAR))!=OK:_failed=true;return ResourceLoader.THREAD_LOAD_FAILED
	if _stellar!=null and not stellar_ready:
		var status:int=_poll_chapter(_stellar,"stellar")
		if status==ResourceLoader.THREAD_LOAD_FAILED:_failed=true;return status
		stellar_ready=status==ResourceLoader.THREAD_LOAD_LOADED
	var missing:String="gravity" if next>=earth_end and not gravity_ready else ("stellar" if next>=star_entry and not stellar_ready else "")
	if not missing.is_empty():
		if _wait_chapter!=missing:print("JOHN_PHASE_BANK_WAIT chapter=",missing," time=",t)
		_wait_chapter=missing
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	_wait_chapter=""
	return ResourceLoader.THREAD_LOAD_LOADED

func resource(path:String)->Resource:
	if stellar_ready and _stellar.resources.has(path):return _stellar.resources[path]
	if gravity_ready and _gravity.resources.has(path):return _gravity.resources[path]
	return _early.resource(path) if _early!=null else null

func bytes(path:String)->PackedByteArray:
	if stellar_ready and _stellar.decoded.has(path):return _stellar.decoded[path]
	if gravity_ready and _gravity.decoded.has(path):return _gravity.decoded[path]
	return _early.bytes(path) if _early!=null else PackedByteArray()

func distance(path:String)->Texture2D:
	return _early.distance(path) if _early!=null else null

func release_files(names:Array)->void:
	for group:Preparation in [_early,_gravity,_stellar]:
		if group!=null:group.release_files(names)
	print("JOHN_PHASE_BANK_RELEASE files=",names," cpu_bytes=",decoded_bytes())

func decoded_bytes()->int:
	var result:int=0
	for group:Preparation in [_early,_gravity,_stellar]:
		if group!=null:
			for data:PackedByteArray in group.decoded.values():result+=data.size()
	return result

func stop()->void:
	for group:Preparation in [_stellar,_gravity,_early]:
		if group!=null:group.stop()
	_early=null;_gravity=null;_stellar=null;gravity_ready=false;stellar_ready=false
