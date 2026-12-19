## 同一战场的两Boss共享混音入口；只订阅真实动作生命周期，不另造技能时钟。
extends Node
class_name FurnaceBossAudio

## 只包含总线和效果资源，不包含任何音轨或全局资源缓存。
const Mix = preload("res://scripts/character/zombie_boss/shared/furnace_boss_mix.gd")
## 实测八个技能原始响度为 -22.3 至 -12.2 LUFS；各自校正至约 -18 LUFS，保留瞬态与动态。
const TRIMS: Dictionary = {&"joe": {&"boundary": 3.5, &"stellar": -2.0, &"summon": 0.0, &"voltage": -6.0}, &"john": {&"stomp": 0.0, &"stellar": 0.5, &"earthbreaker": -5.5, &"barrage": -5.5}}
## 每个所有者只有播放器弱引用、原设置、动作状态与信号租约。
var _owners: Dictionary = {}
## 本场景唯一总线租约。
var _mix: Mix = Mix.new()
## 无效所有者的可复用移除列表，避免修改正在遍历的字典。
var _expired: Array[int] = []
## 初始化失败或退出后，禁止再次写已经删除的总线。
var _configured: bool = false

## [param manager] 是本场登记器；[param boss]和[param presentation]只在其正常生命周期内借用。
static func install(manager: Node, boss: Node, presentation: Node) -> Node:
	if not is_instance_valid(manager) or not is_instance_valid(boss) or not is_instance_valid(presentation): return null
	if not presentation.has_method(&"get_boss_audio_players"): return null
	var service: FurnaceBossAudio = manager.get_node_or_null(^"FurnaceBossAudio") as FurnaceBossAudio # 同场只安装一次。
	if service != null and service.is_queued_for_deletion():
		manager.remove_child(service); service = null
	if service == null:
		service = FurnaceBossAudio.new(); service.name = &"FurnaceBossAudio"
		service.process_mode = Node.PROCESS_MODE_ALWAYS # 最后Boss离场后，即使战斗暂停也完成音量恢复。
		manager.add_child(service)
		var game: Node = manager # 沿当前管理器祖先寻找炉膛，不能借用另一场战斗。
		while game != null and not game is MainGameManager: game = game.get_parent()
		service._configured = service._mix.configure(service, game)
		if not service._configured: service.queue_free(); return null
	service.track(boss, presentation)
	return service

## 只借用[param boss]的现有[param presentation]播放器；重复登记不会重复连线或叠加增益。
func track(boss: Node, presentation: Node) -> void:
	var owner_id: int = boss.get_instance_id() # Node身份仅用于本场租约，不按角色种类合并。
	if _owners.has(owner_id) or not _configured: return
	var players: Dictionary = presentation.call(&"get_boss_audio_players") # 公开接口区分技能与机械待机。
	var entry: Dictionary = {"boss": weakref(boss), "presentation": weakref(presentation), "kind": players.get("kind", &""), "action": &"idle", "active": false, "trim_db": 0.0, "players": [], "links": []} # 本角色有限状态。
	for role: String in ["skill", "idle"]: # 待机只改路由，永不套用技能增益。
		for player: AudioStreamPlayer in players.get(role, []): # 当前角色的固定播放器，不搜索整棵树。
			if not is_instance_valid(player): continue
			entry.players.append({"player": weakref(player), "bus": player.bus, "volume_db": player.volume_db, "skill": role == "skill"})
			player.bus = _mix.boss_bus
	_owners[owner_id] = entry
	_link(presentation, &"action_started", _started.bind(owner_id), entry.links)
	for event: StringName in [&"action_finished", &"action_failed", &"action_cancelled"]: # 不支持取消信号的旧门面由idle兜底处理。
		_link(presentation, event, _ended.bind(owner_id), entry.links)
	_link(boss, &"signal_character_death", untrack.bind(owner_id), entry.links)
	_link(boss, &"tree_exiting", untrack.bind(owner_id), entry.links)

## [param source]有[param event]才连接[param callback]；[param links]保存可单独撤销的信号身份。
func _link(source: Node, event: StringName, callback: Callable, links: Array) -> void:
	if not source.has_signal(event): return
	source.connect(event, callback)
	links.append({"source": weakref(source), "event": event, "callback": callback})

## 只有实际开始的[param action]才让[param owner_id]参与压低普通战斗声。
func _started(action: StringName, owner_id: int) -> void:
	if not _owners.has(owner_id): return
	var entry: Dictionary = _owners[owner_id] # 两名Boss各自记录，不以后一招覆盖前一招。
	entry.active = true; entry.action = action
	entry.trim_db = float(TRIMS.get(entry.kind, {}).get(action, 0.0))
	_trim(entry)

## [param _action]完成、失败或取消后释放[param owner_id]的技能音量占用。
func _ended(_action: StringName, owner_id: int) -> void:
	if not _owners.has(owner_id): return
	var entry: Dictionary = _owners[owner_id] # 不把另一名仍在施法的Boss取消。
	entry.active = false; entry.action = &"idle"; entry.trim_db = 0.0
	_trim(entry)

## 只给[param entry]中技能播放器增加trim；待机维持登记时音量。
func _trim(entry: Dictionary) -> void:
	for lease: Dictionary in entry.players: # 固定一名角色的两到三个播放器。
		var player: AudioStreamPlayer = lease.player.get_ref() as AudioStreamPlayer # 已删除的播放器无需恢复。
		if is_instance_valid(player) and player.bus == _mix.boss_bus:
			player.volume_db = float(lease.volume_db) + (float(entry.trim_db) if lease.skill else 0.0)

## [param entry]的原技能流仍存在才保持取消兜底；音轨自然播完不清stream，故不会提前结束。
func _has_skill_stream(entry: Dictionary) -> bool:
	for lease: Dictionary in entry.players: # 最多一个完整技能音轨播放器。
		var player: AudioStreamPlayer = lease.player.get_ref() as AudioStreamPlayer # stop和同名重新准备会清空旧音轨。
		if lease.skill and is_instance_valid(player) and player.stream != null: return true
	return false

## [param delta]只推进音量包络；没有额外音轨采样、场景遍历或资源加载。
func _process(delta: float) -> void:
	if not _configured: return
	_expired.clear()
	var active: bool = false # 只要任一真实动作仍活跃，另一个完成不会解除压低。
	for owner_id: int in _owners: # 通常两名Boss；按本场实际登记数有界。
		var entry: Dictionary = _owners[owner_id] # 当前独立动作状态。
		var boss: Node = entry.boss.get_ref() as Node # 避免退出次序造成悬挂引用。
		var presentation: Node = entry.presentation.get_ref() as Node # 只读现有动作字段。
		if not is_instance_valid(boss) or not is_instance_valid(presentation) or boss.is_queued_for_deletion():
			_expired.append(owner_id); continue
		if entry.active and (StringName(presentation.get("action")) == &"idle" or not _has_skill_stream(entry)): _ended(&"idle", owner_id)
		active = active or bool(entry.active)
	for owner_id: int in _expired: untrack(owner_id) # 遍历结束再撤销信号和播放器租约。
	_mix.advance(delta, active, not _owners.is_empty())
	if _owners.is_empty() and _mix.can_release():
		_mix.stop(); _configured = false; queue_free()

## [param owner_id]离场时只撤回其播放器和信号，其余Boss音量保持连续。
func untrack(owner_id: int) -> void:
	if not _owners.has(owner_id): return
	var entry: Dictionary = _owners[owner_id] # 先取出再删除，防止退出信号重入。
	_owners.erase(owner_id)
	for link: Dictionary in entry.links: # 按原Callable身份断开本角色全部订阅。
		var source: Node = link.source.get_ref() as Node # 已释放的发信节点无需断线。
		if is_instance_valid(source) and source.is_connected(link.event, link.callback): source.disconnect(link.event, link.callback)
	for lease: Dictionary in entry.players: # 原播放器仍在时恢复原路由与原音量。
		var player: AudioStreamPlayer = lease.player.get_ref() as AudioStreamPlayer # 不停止播放器，动作生命周期自行决定停止。
		if is_instance_valid(player) and player.bus == _mix.boss_bus:
			player.volume_db = float(lease.volume_db)
			player.bus = lease.bus if AudioServer.get_bus_index(lease.bus) >= 0 else &"SFX"

## 返回有限的实机证据，包含真实动作、trim、原/现路由、采样峰值和各路压低恢复状态。
func audio_snapshot() -> Dictionary:
	var result: Dictionary = _mix.snapshot() # 只有观察器请求时复制少量标量。
	var owners: Array[Dictionary] = [] # 不把Node、播放器或资源带进JSON。
	var active: int = 0 # 当前真实施法人数。
	for owner_id: int in _owners: # 每位所有者分别报告，能验证同场互不覆盖。
		var entry: Dictionary = _owners[owner_id] # 已开始的动作与等待期分别统计。
		var presentation: Node = entry.presentation.get_ref() as Node # preparing期间action非idle但active仍为false。
		owners.append({"id": owner_id, "kind": entry.kind, "action": StringName(presentation.get("action")) if is_instance_valid(presentation) else &"released", "active": entry.active, "trim_db": entry.trim_db})
		if entry.active: active += 1
	result.owners = owners; result.active = active; result.trim = TRIMS.duplicate(true)
	result.releasing = _owners.is_empty()
	return result

## 切关直接撤销全部租约；删除顺序不同也不会保留外场效果或总线。
func _exit_tree() -> void:
	for owner_id: int in _owners.keys(): untrack(owner_id) # 退出只执行一次，允许取键快照安全移除。
	_mix.stop(); _configured = false
