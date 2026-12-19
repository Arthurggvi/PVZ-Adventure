## 乱流开发工作台的唯一地图入口；未获批准的内容只能使用开发规则资源。
extends RefCounted
class_name RiftRunEntry

## 开发工作台场景与测试资源固定身份，正式版本不得复用为默认配置。
const SCENE: String = RiftModeAccess.SCENE
const RULES: String = RiftModeAccess.RULES
## 独立旧验证场景及不发奖的开发内容。
const DEV_SCENE: String="res://scenes/rift/development/rift_run_probe.tscn"
const DEV_RULES: String="res://resources/rift/development/run_themes_v1.tres"

## [param transition] 地图原有切场器；发行构建不开放入口。
static func open(transition: Node) -> bool:
	if not RiftModeAccess.available() or transition == null or not Global.save_service.is_current_profile_loaded():
		return false
	return transition.change_scene(SCENE, Callable(), RiftModeAccess.dependencies())

## [param repository] 当前档案事务；[param state] 已持久化选中的战斗房间；[param transition] 工作台切场器。
static func open_room(repository: RiftRunRepository, state: RiftRunState, transition: Node) -> bool:
	if state == null or not state.data.phase in [RiftRunState.ROOM, RiftRunState.BOSS] or not repository.is_bound():
		return false
	var saved: RiftRunState = repository.current() # 战斗必须从当前已提交版本启动。
	if saved == null or saved.data.run_id != state.data.run_id or int(saved.data.revision) != int(state.data.revision):
		return false
	state = saved
	if RiftEventJourney.pending_rewind(state):
		return false
	var room: Dictionary = state.room_definition() # 只使用已经冻结的房间。
	if not RiftRunRules.is_combat(str(room.get("kind", ""))) and room.get("kind") != "boss":
		return false
	var profile: RiftProgressionProfile=state.progression_profile(str(room.kind)) # 独立进度领域。
	var encounter: RiftEncounterDefinition=RiftRunEncounterPlan.compile(state,room,profile)
	if encounter==null:
		return false
	if not RiftRewardBundle.can_apply(state.rules.build_catalog,profile.loot_for(state.rules.build_catalog),profile.growth.victory_rewards,profile.books):
		return false # 不进入一个配置上必然无法结算的战斗。
	var build: RiftBuildState = RiftBuildCodec.decode(state.rules.build_catalog, state.build.to_dict()) # 战斗仅持有房间候选副本。
	if build == null:
		return false
	build.combat_seed = hash([int(state.data.seed), int(state.data.floor), int(state.data.room), "combat"])
	build.entry_sun = int(state.data.sun) # 开战冻结经济条件，不从全局档案读取。
	build.event_battle=RiftEventRunPerks.battle(state,room.kind=="boss")
	var return_path: String=DEV_SCENE if state.rules.development_only else RiftModeAccess.PLAY_SCENE # 战斗返回对应运行入口。
	if state.rules.settlement!=null:
		var bridge:=RiftRunBattleBridge.new(repository,state) # 本战场独占桥。
		return RiftEntry.open_battle(transition,build,encounter,int(room.stage),Callable(),return_path,bridge)
	var callback: Callable = _settle.bind(repository, str(state.data.run_id), int(state.data.revision)) # 绑定纯数据身份，不引用即将离场 UI。
	return RiftEntry.open_battle(transition, build, encounter, int(room.stage), callback, return_path)

## [param victory] 宿主确认的胜负；[param build] 战后构筑；[param repository] 与 [param run_id]、[param revision] 固定检查点。
static func _settle(victory: bool, build: Dictionary, affix_sun: int, classic_rewards: Dictionary, repository: RiftRunRepository, run_id: String, revision: int) -> bool:
	return repository.transact(run_id, revision, RiftRunFlow.settle_battle.bind(victory, build, affix_sun, classic_rewards)) != null
