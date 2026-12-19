## Native combat adapter for the exact V9 cinematic cues, no visual interpolation of hit results.
extends RefCounted
const Context=preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
const Gravity=preload("res://scripts/character/zombie_boss/john/john_gravity_resolver.gd")
const Burn=preload("res://scripts/character/zombie_boss/john/john_field_burn.gd")
const Stellar=preload("res://scripts/character/zombie_boss/john/john_stellar_combat.gd")
var context:Context=Context.new()
var _used_cells:Dictionary={}
var _used_plants:Dictionary={}
var _impacted:Dictionary={}
var _stellar:Stellar=Stellar.new()
var _ground_impacted:bool=false
var _returned:bool=false
var _burned:bool=false
func begin(boss:ZB000Base)->bool:
	if not context.begin(boss):return false
	return true
func choose()->PlantCell:
	if not context.is_active():return null
	var cell:PlantCell=Gravity.choose(context,_used_cells,_used_plants)
	Gravity.reserve(cell,_used_cells,_used_plants)
	return cell
func move(cell:PlantCell)->void:Gravity.move(context,cell)
func strike(index:int,cell:PlantCell)->void:
	if _impacted.has(index) or not context.is_active():return
	_impacted[index]=true
	Gravity.impact(context,cell)
	if is_instance_valid(cell):print("JOHN_PHASE2_TRANSITION_STRIKE index=",index," cell=",cell.row_col)
func earthbreaker_impact(foot:Vector2)->void:
	if _ground_impacted or not context.is_active():return
	_ground_impacted=true
	Gravity.earthbreaker_impact(context,foot)
func earthbreaker()->void:
	if _burned:return
	_burned=true;Burn.apply(context,6.)
	print("JOHN_PHASE2_TRANSITION_BURN seconds=6")
func return_to_third()->Vector2:
	if not context.is_active():return Vector2.INF
	var boss:ZB000Base=context.boss
	var manager:ZombieManager=context.game.zombie_manager
	if manager.all_zombie_rows.size()<3:return boss.global_position
	var loc:Vector2=boss.get_default_boss_spawn_position(manager,2)
	if not loc.is_finite():return boss.global_position
	var dest:Vector2=manager.zombie_boss_root.to_global(loc)
	if is_finite(boss.boss_home_x):dest.x=boss.boss_home_x
	return dest
func return_home(destination:Vector2)->void:
	if _returned or not context.is_active() or not destination.is_finite():return
	_returned=true
	var boss:ZB000Base=context.boss
	boss.global_position=destination;boss.lane=2;boss.boss_target_lane=-1
	boss.boss_home_x=destination.x;boss.set_boss_depth(2);boss.signal_status_update.emit()
	print("JOHN_PHASE2_RETURN lane=",boss.lane," feet=",destination)
## Freeze the firing lane at release (after the four gravity relocations).
func sphere(index:int,center:Vector2,radius:float)->void:
	if not context.is_active():return
	if _stellar.branch_count()==0:_stellar.begin(context)
	_stellar.sweep(index,center,radius)
func report()->void:
	print("JOHN_PHASE2_TRANSITION_COMBAT strikes=",_impacted.size()," return_third=",_returned," fan_branches=",_stellar.branch_count()," unique_stellar_hits=",_stellar.hit_count)
func release()->void:
	_stellar.stop();context.release()
