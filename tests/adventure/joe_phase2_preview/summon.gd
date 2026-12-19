## Preview only: four genuine tier-IV native giants and original summon visuals.
## All nodes belong to an isolated acceptance battle; no persistent game state.
extends RefCounted
const NativeActor=preload("res://scripts/character/zombie_boss/joe/joe_summon_actor.gd")
const NativeFx=preload("res://scripts/character/zombie_boss/joe/summon_fx.gd")
const Timing=preload("res://scripts/character/zombie_boss/joe/joe_action_timing.gd")
const START:float=33.25
const TYPE=CharacterRegistry.ZombieType.Z024Gargantuar
const SCENE=preload("res://scenes/character/zombie/zombie_024_gargantuar.tscn")
var _fx:NativeFx
var _actors:Array[NativeActor]=[]
var _ctx:Dictionary
var _game:MainGameManager
var landed:int=0
var _sound:AudioStreamPlayer
var _begun:bool=false
var _finished:bool=false
func prepare(game:MainGameManager,root:Node2D,ctx:Dictionary)->bool:
	_game=game;_ctx=ctx
	var manager:ZombieManager=game.zombie_manager
	var points:PackedVector2Array=ctx.summon_points
	for path:String in AdventureZombieTierArtCatalog.resource_paths(int(TYPE),&"tier4"):
		if ResourceLoader.exists(path):load(path)
	for i:int in range(points.size()):
		var lane:int=manager.get_boss_lane_at_y(points[i].y)
		var state:NativeActor=NativeActor.new()
		var parameters:Dictionary={Zombie000Base.E_ZInitAttr.CharacterInitType:Character000Base.E_CharacterInitType.IsNorm,
			Zombie000Base.E_ZInitAttr.Lane:lane,Zombie000Base.E_ZInitAttr.CurrWave:-1,
			Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false}
		var actor:Zombie000Base=manager.create_norm_zombie(TYPE,manager.all_zombie_rows[lane],parameters,
			points[i],state.before_tree,AdventureZombieTierBinding.new(&"tier4"),SCENE)
		if actor==null or not state.freeze_ready(i):state.release();return false
		_actors.append(state);actor.hide()
		await root.get_tree().process_frame
	_fx=NativeFx.new();root.add_child(_fx);_fx.configure(ctx);_fx.hide()
	_sound=AudioStreamPlayer.new();_sound.bus=&"SFX";_sound.stream=load("res://assets/adventure/zombies/joe/summon.ogg");_sound.volume_db=-3.
	root.add_child(_sound)
	print("JOE_SUMMON_PREPARED count=",_actors.size()," tier=tier4 native_actors=true")
	return _actors.size()==4
func sample(t:float,bounds:Rect2)->void:
	var a:float=t-START
	if a<0. or _finished:return
	if not _begun:
		_begun=true;_sound.play();_fx.show()
	_ctx.bounds=bounds
	_fx.sample(a)
	var points:PackedVector2Array=_ctx.summon_points
	for i:int in range(_actors.size()):
		var age:float=a-Timing.summon_land_time(i)
		var state:NativeActor=_actors[i]
		state.sample(age,points[i],bounds.position.y)
		if age>=0. and not state.landed:
			state.land(points[i])
			if state.landed:
				landed+=1;print("JOE_SUMMON_LAND_PREVIEW lane=",i+1," tier=",state.actor.adventure_tier_id," time=",t)
	if a>=5.6:_finished=true;_fx.stop();_fx.hide()
func lights()->Array[Vector4]:
	return _fx.lights() if is_instance_valid(_fx) and not _finished else []
func cleanup()->void:
	for a:NativeActor in _actors:a.release()
	_actors.clear()

