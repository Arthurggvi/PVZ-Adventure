## Isolated native battle launcher. Only the source transition is replaced;
## RiftRunEntry, stage projection, native runtime and repository stay real.
extends RefCounted

class Transition extends Node:
	var battle: MainGameManager
	var failed: bool=false
	func change_scene(path: String,commit: Callable,_paths: PackedStringArray,_lead: float,_deps: bool) -> bool:
		var scene: PackedScene=load(path) as PackedScene
		if scene==null:
			failed=true
			return false
		if commit.is_valid():
			commit.call()
		battle=scene.instantiate() as MainGameManager
		if battle==null:
			failed=true
			return false
		get_tree().root.add_child(battle)
		get_tree().current_scene=battle
		return true

static func open(host: Node,repo: RiftRunRepository,state: RiftRunState) -> MainGameManager:
	var transition:=Transition.new()
	host.add_child(transition)
	if not RiftRunEntry.open_room(repo,state,transition):
		transition.queue_free()
		return null
	var battle: MainGameManager=transition.battle
	transition.queue_free()
	var deadline: int=Time.get_ticks_msec()+30000
	while is_instance_valid(battle) and Time.get_ticks_msec()<deadline:
		if battle.main_game_progress==MainGameManager.E_MainGameProgress.PREPARE:
			var runtime: RiftBattleRuntime=battle.get_node_or_null("RiftBattleRuntime") as RiftBattleRuntime
			if runtime==null:
				runtime=(Global.game_para.battle_policy as RiftBattlePolicy)._runtime
			if is_instance_valid(runtime) and runtime._prepared:
				return battle
		await host.get_tree().process_frame
	return null

static func runtime(battle: MainGameManager) -> RiftBattleRuntime:
	return (Global.game_para.battle_policy as RiftBattlePolicy)._runtime

static func close(host: Node,battle: MainGameManager) -> void:
	Engine.time_scale=1.0
	battle.process_mode=Node.PROCESS_MODE_DISABLED
	SoundManager.stop_music()
	TreePauseManager.end_tree_pause_clear_all_pause_factors()
	host.get_tree().current_scene=null
	battle.queue_free()
	for i: int in 12:
		await host.get_tree().process_frame
