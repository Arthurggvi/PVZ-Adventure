## Read native bullet signal bindings and resolved hits. Observation only.
extends RefCounted
var roots: Dictionary={}
var hits: Dictionary={}
var kinds: Dictionary={}
var effects: Dictionary={}
var marks: Dictionary={}
var payload_program: Dictionary={}
var _last_root: Dictionary={}
var _start: float=0.0
var freeze_frames: int=0
var resumed_frames: int=0
var missed_freeze: int=0
var max_zombies: int=0
var _rt: RiftBattleRuntime

func attach(rt: RiftBattleRuntime) -> void:
	_rt=rt
	rt._game.bullets.child_entered_tree.connect(_bullet)

func _bullet(node: Node) -> void:
	if not node is Bullet000NormBase:
		return
	var bullet: Bullet000NormBase=node
	var shot: Dictionary={}
	for link: Dictionary in bullet.combat_hit_resolved.get_connections():
		var bound: Array=(link.callable as Callable).get_bound_arguments()
		for value: Variant in bound:
			if value is Dictionary and value.has("ammo_uid") and value.has("source"):
				shot=value
				break
	if shot.is_empty():
		return
	var uid: String=str(shot.base_uid)
	if int(shot.source)==RiftShotEmitter.Source.ROOT:
		roots[uid]=int(roots.get(uid,0))+1
		var ammo: String=str(shot.ammo_uid)
		var by_ammo: Dictionary=kinds.get(ammo,{})
		var payload: String=str(shot.get("payload_id","?"))
		by_ammo[payload]=int(by_ammo.get(payload,0))+1
		kinds[ammo]=by_ammo
		for spec: Dictionary in shot.effects:
			effects[ammo+":"+str(spec.kind)]=true
		if float(shot.freeze)>0.0:
			marks[uid]=float(shot.freeze)
		payload_program[uid]=shot.get("program",{}).duplicate()
	bullet.combat_hit_resolved.connect(_hit.bind(uid,int(shot.source)))

func _hit(receipt: Dictionary,_point: Vector2,_contact: int,uid: String,source: int) -> void:
	if int(receipt.get("actual_loss",0))>0:
		var key: String=uid+":"+str(source)
		hits[key]=int(hits.get(key,0))+int(receipt.actual_loss)

func sample() -> void:
	if not is_instance_valid(_rt) or not _rt._is_fighting():
		return
	var manager: ZombieManager=_rt._game.zombie_manager
	max_zombies=maxi(max_zombies,manager.curr_zombie_num)
	var perk=_rt._effects._event_perks
	if perk!=null:
		for zombie: Zombie000Base in manager.all_zombies_1d:
			if not is_instance_valid(zombie) or zombie.is_death or zombie.is_hypno:
				continue
			if perk._remaining>0.0:
				if is_zero_approx(zombie.action_rate()):
					freeze_frames+=1
				elif zombie.can_receive_control_effects():
					missed_freeze+=1
			elif zombie.action_rate()>0.0:
				resumed_frames+=1

func report() -> Dictionary:
	return {"roots":roots,"hits":hits,"kinds":kinds,"effects":effects,"marks":marks,"program":payload_program,"freeze_frames":freeze_frames,"resumed_frames":resumed_frames,"missed_freeze":missed_freeze,"max_zombies":max_zombies}
