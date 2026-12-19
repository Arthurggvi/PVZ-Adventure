## Prepare registered Furnace Boss roots, entry/death assets and native summon appearance.
## Only battle-owned resources are kept; the Imp prototype never enters the tree.
extends Node

const Batch=preload("res://scripts/ui/transitions/resource_load_batch.gd")
const ShaderWarm=preload("res://scripts/adventure/john_furnace/furnace_shader_warm.gd")
const AppearanceWarm=preload("res://scripts/character/zombie_boss/shared/furnace_appearance_warmup.gd")
const JoeSummon=preload("res://scripts/character/zombie_boss/joe/joe_summon_combat.gd")
const SupportAssets=preload("res://scripts/character/zombie_boss/shared/furnace_boss_support_assets.gd")
const JohnAssets=preload("res://scripts/adventure/john_furnace/john_spawn_assets.gd")
const JoeDeathAssets=preload("res://scripts/character/zombie_boss/joe/death/prepared_assets.gd")
const JoeVolume=preload("res://scripts/character/zombie_boss/joe/death/spatial/renderer.gd")
const JoeScore=preload("res://scripts/character/zombie_boss/joe/death/score.gd")
const IMP=CharacterRegistry.ZombieType.Z025Imp
const GIANT=CharacterRegistry.ZombieType.Z024Gargantuar
const APPEARANCE_BUDGET_USEC:int=2000

var _batch:RefCounted
var _game:MainGameManager
var ready_to_reveal:bool=false
var _shader_warm:ShaderWarm
var _appearance_queue:Array[int]=[]
var _prototype:Zombie000Base
var _appearance:AppearanceWarm
var _species:int=-1
var _john_assets:JohnAssets
var _joe_death:JoeDeathAssets
var _joe_volume:JoeVolume
var _volume_warm_started:int=0
var _support_sources:Array[Resource]=[]

## Follow the actual encounter and summon tier, not a global zombie roster.
static func _imp_path()->String:
	return CharacterRegistry.ZombieInfo[IMP][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]

static func paths(phase:StagePhaseDefinition)->PackedStringArray:
	var result:=PackedStringArray()
	if phase==null:return result
	var joe_present:bool=false
	var john_present:bool=false
	for encounter:BossEncounterDefinition in phase.boss_encounters:
		if encounter==null or encounter.boss_type not in [CharacterRegistry.ZombieBossType.ZB008John,CharacterRegistry.ZombieBossType.ZB009Joe]:
			continue
		var path:String=CharacterRegistry.ZombieBossInfo[encounter.boss_type][CharacterRegistry.ZombieBossInfoAttribute.BossScenes]
		if not result.has(path):result.append(path)
		joe_present=joe_present or encounter.boss_type==CharacterRegistry.ZombieBossType.ZB009Joe
		john_present=john_present or encounter.boss_type==CharacterRegistry.ZombieBossType.ZB008John
	if joe_present:
		# 仅本场实际乔遭遇。固定死亡素材及脚本闭包在揭幕前加载并持有。
		result.append_array(JoeDeathAssets.paths())
		result.append(_imp_path())
		result.append_array(AdventureZombieTierArtCatalog.resource_paths(int(IMP),JoeSummon.TIER))
		result.append_array(JoeSummon.resource_paths(JoeSummon.TIER))
	if john_present:result.append_array(JohnAssets.paths())
	if john_present or joe_present:result.append_array(SupportAssets.resource_paths())
	return result

func begin(game:MainGameManager,phase:StagePhaseDefinition)->void:
	_game=game
	var requested:PackedStringArray=paths(phase)
	if requested.is_empty():
		queue_free();return
	if requested.has(_imp_path()):
		_appearance_queue.assign([IMP,GIANT]);_joe_death=JoeDeathAssets.new()
	if requested.has(JohnAssets.ROOT+"idle.res"):_john_assets=JohnAssets.new()
	_batch=Batch.new()
	if _batch.start(requested)!=OK:
		_batch=null;ready_to_reveal=true;queue_free()

func _process(_delta:float)->void:
	if _batch==null:return
	if not is_instance_valid(_game) or _game!=Global.main_game:
		_release_prepare();queue_free();return
	var scheduler:ZombieUpdateScheduler=_game.zombie_manager.periodic_updates # 资源接纳与外观准备共用同一战场账本。
	if _appearance!=null:
		var frame:int=Engine.get_process_frames()
		var granted:int=APPEARANCE_BUDGET_USEC
		if is_instance_valid(scheduler):
			granted=scheduler.frame_work.preparation_allowance(&"furnace_reveal",granted,frame)
		if granted<=0:return
		var started:int=Time.get_ticks_usec()
		var outcome:int=_appearance.advance(granted)
		if is_instance_valid(scheduler):
			scheduler.frame_work.charge(Time.get_ticks_usec()-started,true,frame)
		if outcome==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
		if outcome==ResourceLoader.THREAD_LOAD_LOADED:
			print("FURNACE_SUMMON_APPEARANCE_WARM species=",_species," ",JSON.stringify(_appearance.metrics))
		else:push_warning("Furnace summon appearance preparation failed; native fallback retained.")
		_release_prototype()
		if _appearance_queue.is_empty():_finish_batch()
		return
	if _species>=0:
		# A previous prototype has already retired. Create the next one on this frame.
		_prepare_next()
		return
	var status:int=_batch.poll(scheduler.frame_work if is_instance_valid(scheduler) else null,&"furnace_reveal_load") # 仅可等待的揭幕准备使用额度。
	if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
	if status!=ResourceLoader.THREAD_LOAD_LOADED:
		_release_prepare();ready_to_reveal=true;queue_free();return
	Global.character_registry.retain_prepared_battle(_game,_batch.resources)
	print("FURNACE_BOSS_ROOTS_WARM count=",_batch.resources.size())
	if _john_assets!=null:_john_assets.bind(_batch.resources)
	if _joe_death!=null:_joe_death.bind(_batch.resources)
	var support_paths:PackedStringArray=SupportAssets.resource_paths()
	for resource:Resource in _batch.resources:
		if resource!=null and support_paths.has(resource.resource_path):_support_sources.append(resource)
	_prepare_next()

func _prepare_next()->void:
	if _appearance_queue.is_empty():_finish_batch();return
	_species=_appearance_queue.pop_front()
	var path:String=CharacterRegistry.ZombieInfo[_species][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]
	var scene:PackedScene=_batch.get_resource(path) as PackedScene
	if scene!=null and scene.can_instantiate():
		var prototype:Node=scene.instantiate()
		_prototype=prototype as Zombie000Base
		if _prototype!=null:
			_prototype.curr_zombie_row_type=CharacterRegistry.ZombieRowType.Land
			_appearance=AppearanceWarm.new()
			_appearance.begin(_game.zombie_manager,_prototype,JoeSummon.TIER)
			return
		prototype.free()
	push_warning("Furnace summon prototype missing: "+str(_species))
	if _appearance_queue.is_empty():_finish_batch()

## John takes only the original resources, never an extra prepared actor.
func john_spawn_assets()->JohnAssets:return _john_assets

## 实际死亡时移交，结束或重开随本场释放；多个独立乔仍可走原批次回退。
func take_joe_death_assets()->JoeDeathAssets:
	var result:JoeDeathAssets=_joe_death
	_joe_death=null
	return result

## The only prepared volume belongs to this battle; transfer the actual node,
## materials and viewport without reallocating their rendering-server RIDs.
func take_joe_volume(parent:Node)->JoeVolume:
	if not is_instance_valid(_joe_volume):return null
	var result:JoeVolume=_joe_volume
	_joe_volume=null
	result.reparent(parent,false)
	return result

## Raw sources are handed to the first real support batch, not duplicated.
func take_support_sources()->Array[Resource]:
	var result:Array[Resource]=_support_sources
	_support_sources=[]
	return result

func _release_prototype()->void:
	if _appearance!=null:_appearance.stop();_appearance=null
	if is_instance_valid(_prototype):_prototype.free()
	_prototype=null

func _finish_batch()->void:
	_release_prepare()
	set_process(false)
	_shader_warm=ShaderWarm.new();add_child(_shader_warm)
	_shader_warm.finished.connect(_on_shaders_ready,CONNECT_ONE_SHOT)
	_shader_warm.begin(_joe_death.textures() if _joe_death!=null else [])

func _on_shaders_ready()->void:
	# Prime the actual two-depth target at production resolution, before the
	# existing reveal barrier. A generic 16x16 shader draw is not a target lease.
	if DisplayServer.get_name()=="headless" or _joe_death==null or not is_instance_valid(_game) or _game!=Global.main_game:
		ready_to_reveal=true;return
	var board:Sprite2D=_game.get_node_or_null("CanvasLayerBG/BoardArt") as Sprite2D
	var density:Texture2D=_joe_death.resources.get(JoeDeathAssets.ROOT+"field/density_atlas.png") as Texture2D
	if board==null or density==null:
		ready_to_reveal=true;return
	_joe_volume=JoeVolume.new();_joe_volume.name=&"PreparedJoeVolume";add_child(_joe_volume)
	var vp:Viewport=get_viewport()
	var centre:Vector2=vp.get_canvas_transform().affine_inverse()*(vp.get_visible_rect().size*.5)
	var low:bool=Global.config_service.optional_rendering_disabled
	_volume_warm_started=Time.get_ticks_usec()
	_joe_volume.bind(board,_game,centre,density,false,null,low,true)
	_joe_volume.sample(JoeScore.state(5.,false),centre,centre,Vector4(0.,0.,1.,0.))
	RenderingServer.frame_post_draw.connect(_on_joe_volume_drawn,CONNECT_ONE_SHOT)

func _on_joe_volume_drawn()->void:
	if is_instance_valid(_joe_volume):
		_joe_volume.finish_warm()
		print("JOE_VOLUME_WARM_DONE size=",_joe_volume.views[0].size," samples=",_joe_volume.ray_samples," wall_ms=",float(Time.get_ticks_usec()-_volume_warm_started)/1000.)
	ready_to_reveal=true

func _release_prepare()->void:
	_release_prototype()
	_appearance_queue.clear()
	if _batch!=null:_batch.cancel()
	_batch=null

func _exit_tree()->void:
	if RenderingServer.frame_post_draw.is_connected(_on_joe_volume_drawn):
		RenderingServer.frame_post_draw.disconnect(_on_joe_volume_drawn)
	_release_prepare()
