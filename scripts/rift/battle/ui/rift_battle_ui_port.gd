## 正式与验证视图共用的单场操作接口。账本和原生部署事务仍由运行时持有。
extends RefCounted
class_name RiftBattleUiPort

## 当前场景与当前构筑。视口指针坐标与 CanvasItem 的含画布变换一致。
var game: MainGameManager
var build: RiftBuildState
## 本次场景宿主；关闭接口时解除所有引用。
var _host: RiftBattleRuntime
## 原生战斗暂停菜单与确认对话框，直接跟随本场节点的实际可见性。
var _menu: Control
var _dialog: Control
## 正式仓库每次成功事务仅解码一次，逐秒显示只读取原前台时钟。
var _revision: int = -1
var _run_facts: Dictionary = {}
## 待命本体与后续入场的备战快照，仅在首次读取时计算。
var _enemy_rows: Array[Dictionary] = []
var _rows_loaded: bool = false # 空情报也是本场已经解析的有效结果。

## 输入事务只提交账本。按身份合并同帧回执，待输入分发结束再改变场景树。
## 回执只持有值，不保留触点、源牌、战斗节点或原生几何计划。
var _deploy_receipts: Dictionary[String,Dictionary] = {}
var _deploy_flush_pending: bool = false

## [param host] 是已注入本场构筑的运行时。
func _init(host: RiftBattleRuntime) -> void:
	_host = host
	game = host._game
	build = host._build
	_menu = game.get_node_or_null("%BattlePauseMenu") as Control
	_dialog = game.get_node_or_null("%Dialog") as Control

## 原生模态的游戏输入边界；正式 HUD 可据此清理手势或让位。
func modal_open() -> bool:
	return TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.Menu) or (is_instance_valid(_menu) and _menu.is_visible_in_tree()) or (is_instance_valid(_dialog) and _dialog.is_visible_in_tree())

## 开战后且尚未结算。
func fighting() -> bool:
	return is_instance_valid(_host) and not _host._finished and _host._is_fighting()

## 当前场景已交付战果或拒绝遭遇。
func finished() -> bool:
	return not is_instance_valid(_host) or _host._finished

## [param screen] 是视口逻辑坐标；先逆相机再走棋盘原生多边形拾取。
func cell_at(screen: Vector2) -> PlantCell:
	if not is_instance_valid(game) or game.board == null or not screen.is_finite():
		return null
	return game.board.pick_cell(game.get_canvas_transform().affine_inverse() * screen)

## [param id] 稳定棋盘身份；不假设行数、格宽或缩放。
func cell_center(id: StringName) -> Vector2:
	var cell: PlantCell = game.board.cell_by_id(id) if is_instance_valid(game) and game.board != null else null
	return cell.get_global_transform_with_canvas() * (cell.size * 0.5) if is_instance_valid(cell) else Vector2.INF

## [param screen] 拾取真实在场身份；备战标记使用永久阵容，死亡株不拦截旧格。
func plant_uid_at(screen: Vector2) -> String:
	var cell: PlantCell = cell_at(screen) # 允许选择地块内的真实植物脚点。
	if finished():
		return ""
	if not fighting():
		if cell == null:
			return ""
		var identity: Variant = build.formation().find_key(cell.cell_id) # 备战只从阵容账本查询一次。
		return str(identity) if identity != null else ""
	var program: RiftAffixProgram = _host._effects.program
	var occupant: String = "" # 冠部命中优先，脚点格作可触控的后备目标。
	for uid: String in program.plants:
		var plant: Plant000Base = program.living(uid) # 包含临时体，死亡实体不会误占原格。
		if plant != null:
			if RiftBattleUiInspect.hits(plant, screen):
				return uid
			if cell != null and plant.plant_cell == cell:
				occupant = uid
	return occupant

## 返回备战预告使用的完整固定阵容，已在场的待命单位从原生实例读取。
func enemy_preview_rows() -> Array[Dictionary]:
	if finished() or fighting() or not _host._prepared:
		return []
	if not _rows_loaded:
		_enemy_rows = RiftBattleUiInspect.preview_rows(_host)
		_rows_loaded = true
	return _enemy_rows.duplicate(true)

## 当前是否可以实际变更弹药、槽位或持有者。
func can_edit_loadout() -> bool:
	return is_instance_valid(_host) and _host.accepts_assembly()

## [param screen] 下当前存活的敌对本体，含原生 Boss。
func enemy_at(screen: Vector2) -> Node:
	return RiftBattleUiInspect.enemy_at(game, screen) if not finished() else null

## [param enemy] 的实例资料，仅在调用时组装显示文本。
func enemy_info(enemy: Node) -> Dictionary:
	if finished() or not is_instance_valid(enemy) or not is_instance_valid(_host._effects):
		return {}
	return RiftBattleUiInspect.enemy_info(enemy, _host._effects.enemy, build.catalog.enemy_affixes)

## [param uid] 可为未部署、已阵亡的永久卡或只读临时体。
func target_state(uid: String) -> Dictionary:
	if not is_instance_valid(_host) or not is_instance_valid(_host._effects):
		return {}
	var program: RiftAffixProgram = _host._effects.program
	var temporary: bool = program.loadouts.is_temporary(uid)
	if not temporary and not build.inventory.has_card(uid, "base"):
		return {}
	var plant: Plant000Base = program.living(uid) # 永久账本与本场活体独立查询。
	var cell: StringName = plant.plant_cell.cell_id if plant != null and is_instance_valid(plant.plant_cell) else build.cell_for(uid)
	var state: Dictionary = {"alive":plant != null, "deployed":not cell.is_empty() or temporary, "temporary":temporary, "cell":cell}
	if plant != null and is_instance_valid(plant.hp_component):
		state["hp"] = plant.hp_component.curr_hp # 仅有活体时提供真实生命读数。
		state["max_hp"] = plant.hp_component.max_hp
	if not temporary and fighting():
		state["effective_affixes"] = program.records(uid) # 含吞噬、死亡转交等本场实际继承。
	if temporary:
		state["capacity"] = program.loadouts.cost(uid)
		state["definition"] = program.loadouts.snapshot(uid)
		state["equipped"] = program.loadouts.equipped(uid)
		state["slots"] = program.loadouts.sockets(uid)
	return state

## [param uid] 在 [param cell] 的候选与当前/预测容量，绝不保留预留或触发登记。
func preview_placement(uid: String, cell: PlantCell) -> Dictionary:
	var used: int = build.used_capacity() if build != null else 0
	var limit: int = build.effective_capacity() if build != null else 0
	if not _can_place(uid, cell):
		return {"allowed":false, "used":used, "after":used, "limit":limit}
	var projected: Dictionary = build.preview_deploy(uid, cell.cell_id, fighting())
	if projected.allowed:
		projected.allowed = _host._deployment.quote(uid, cell) != null
	return projected

## [param uid] 请求放在 [param cell]；同格不撤回，如需回收须显式请求。
func deploy(uid: String, cell: PlantCell) -> bool:
	if not _can_place(uid, cell):
		return false
	var previous: StringName = build.cell_for(uid) # 冻结真实提交前落点。
	if fighting():
		if not _host._deployment.cast_ash(uid, cell):
			return false
	else:
		if _host._deployment.quote(uid, cell) == null or not build.try_deploy(uid, cell.cell_id):
			return false
	_committed(uid, previous, cell.cell_id)
	return true

## [param uid] 只允许在备战时回收到卡栏。
func recall(uid: String) -> bool:
	if not can_edit_loadout():
		return false
	var previous: StringName = build.cell_for(uid)
	if previous.is_empty() or not build.try_deploy(uid, &""):
		return false
	_committed(uid, previous, &"")
	return true

## [param uid]、[param cell] 必须同场，常驻株不能战中移位，一次性灰烬不重复投放。
func _can_place(uid: String, cell: PlantCell) -> bool:
	if not is_instance_valid(_host) or not _host.accepts_input() or not is_instance_valid(cell) or cell.board != game.board:
		return false
	if cell.row_col.y < 0 or cell.row_col.y >= 5 or game.board.cell_by_id(cell.cell_id) != cell or build.cell_for(uid) == cell.cell_id:
		return false
	return build.inventory.has_card(uid, "base") and (not fighting() or (bool(build.base_definition(uid).get("ash", false)) and build.cell_for(uid).is_empty()))

## [param uid]、[param previous]、[param current] 是已确认差异。仅同步确认手持状态，不改动控件生命周期。
func _committed(uid: String, previous: StringName, current: StringName) -> void:
	var panel: RiftBattleView = _host._panel
	var in_combat: bool = fighting()
	var receipt: Dictionary = _deploy_receipts.get(uid, {"previous":previous,"origin":panel.card_anchor(uid) if previous.is_empty() and not in_combat else Vector2.INF})
	receipt["current"] = current
	receipt["fighting"] = in_combat
	_deploy_receipts[uid] = receipt
	panel.deployment_accepted()
	if not _deploy_flush_pending:
		_deploy_flush_pending = true
		_flush_deployments.call_deferred()

## 单一呈现边界：先移走已完成的回执，再使用最新账本投影。
## 跨阶段、离场及同帧重复变更均不能复活旧预览或删除新的手持控件。
func _flush_deployments() -> void:
	_deploy_flush_pending = false
	var batch: Dictionary[String,Dictionary] = _deploy_receipts
	_deploy_receipts = {}
	if not is_instance_valid(_host) or _host._finished or not is_instance_valid(_host._panel) or _host.is_queued_for_deletion() or not _host.is_inside_tree():
		return
	var panel: RiftBattleView = _host._panel
	var in_combat: bool = fighting()
	var message: String = ""
	for uid: String in batch:
		var receipt: Dictionary = batch[uid]
		var current: StringName = receipt.current
		if receipt.fighting != in_combat or build.cell_for(uid) != current:
			continue
		if not in_combat and _host._preview != null:
			_host._preview.update(uid, true, receipt.origin)
		message = "灰烬已部署" if in_combat else ("已撤回" if current.is_empty() else "部署已更新")
	if message.is_empty():
		return
	# 卡列、快装及容量仅统一刷新一次，再消费具体的教学/脉冲反馈。
	panel.refresh(message, in_combat)
	for uid: String in batch:
		var receipt: Dictionary = batch[uid]
		if receipt.fighting == in_combat and build.cell_for(uid) == receipt.current:
			panel.deployment_feedback(uid, receipt.previous, receipt.current, true)
	RiftUiFeedback.cue(panel, "deploy")

## 当前数字均来自已存在的原生存活登记、出场调度器与本场收益账本。
func snapshot() -> Dictionary:
	if not is_instance_valid(_host):
		return {}
	var report: Dictionary = {"fighting":fighting(), "finished":finished(), "used":build.used_capacity(), "limit":build.effective_capacity(),
		"sun":_host._effects.program.earned_sun if is_instance_valid(_host._effects) else 0,
		"alive_enemies":game.zombie_manager.curr_zombie_num, "pending_enemies":_host._director.pending_count() if _host._director != null else 0}

	var bridge: RiftRunBattleBridge = _host._bridge # 旧验证面板可无正式进度。
	if bridge != null and _host._panel is RiftBattleHud:
		if _revision != bridge._revision:
			_revision = bridge._revision
			_run_facts.clear()
			var run: RiftRunState = bridge._repository.current() # 仅成功保存新版本后重取。
			if run != null and run.data.run_id == bridge._id:
				_run_facts = {"floor":int(run.data.floor), "lives":int(run.data.lives), "elapsed_ms":int(run.data.statistics.elapsed_ms)}
		report.merge(_run_facts)
		if report.has("elapsed_ms") and is_instance_valid(bridge._clock):
			report.elapsed_ms += bridge._clock.elapsed()
	return report

## 战场退出后解除引用，迟到的输入请求自动失效。
func close() -> void:
	_deploy_receipts.clear()
	_deploy_flush_pending = false
	_enemy_rows.clear()
	_host = null
	_menu = null
	_dialog = null
	game = null
	build = null
