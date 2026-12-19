## 一封信完成一次随机借用：无全角色预加载，候选逐个按原生 begin 协议接触并提交。
extends Control

## 原 Cut-in 后开始开封，单位实际秒。
const LEAD: float = 1.10
## 开封到原生借用接管的实际秒数。
const OPEN: float = 0.90
## 只有本次开信期间绘制纸张和封蜡。
const LetterArt = preload("res://scripts/adventure/skills/rainy_postman_letter_art.gd")
## 在世界动作帧播放对应短音。
const Cue = preload("res://scripts/adventure/skills/character_skill_world_cue.gd")
## 真实米露施放授权。
var _source: CharacterSkillContext
## 开封演出所属本场快照。
var _battle: RepeaterShotContext
## 本槽原生提交事务。
var _resolve: Callable
## 随机候选只保存角色及技能目录字典，不预载资源。
var _candidates: Array[Dictionary] = []
## 当前候选持有原生定义，直到延时接触结束。
var _skill: CharacterSkillDefinition
## 正在接触的原始技能及本场借用授权。
var _borrowed: CharacterSkillContext
## 当前调用是否已得到原生接触回调，可以区分同步和异步技能。
var _contacted: bool = false
## 同步或异步的原生接触是否已提交米露技能槽。
var _success: bool = false
## 原生 begin 执行期间先保留结果，让同步接触也能继续进入切入。
var _inside_begin: bool = false
## 依附于当前施放节点的纸面演出。
var _art: LetterArt
## 事务已结束；此后迟到的原生回调应直接退出。
var _done: bool = false

## 保存真实 [param source]、[param battle] 及 [param resolve]；只抽当前登记的其他角色。
func _init(source: CharacterSkillContext, battle: RepeaterShotContext, resolve: Callable) -> void:
	_source = source
	_battle = battle
	_resolve = resolve

## 完成原角色收幕，开封与揭晓逐步展开。
func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = PROCESS_MODE_PAUSABLE
	z_index = 8
	_art = load("res://scripts/adventure/skills/city_life/miro_letter.gd").new() if _source.outfit_id() == EquipmentCatalog.MIRO_ARTIST else LetterArt.new()
	add_child(_art)
	var timeline: Tween = create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_STOP) # 与原生幕布同一实际时钟。
	timeline.tween_interval(LEAD)
	timeline.tween_callback(func(): Cue.play(self, "miro_open_letter", -4.0))
	timeline.tween_method(_paint, 0.0, OPEN, OPEN)
	timeline.tween_callback(_reveal)

## [param elapsed] 为实际秒，只按固定的开信窗口推进纸张表现。
func _paint(elapsed: float) -> void:
	_art.paint(elapsed / OPEN)

## 角色均匀随机，角色内技能随机；只有不合法或实际失败时才尝试余下候选。
func _reveal() -> void:
	if not _source.is_active():
		_cancel()
		return
	var roles: Array = CharacterSkillRoster.CHARACTERS.keys() # 目录增长后自动包含新角色。
	roles.shuffle()
	var own_id: StringName = AdventureSession.character_skill_loadout_for(_source.game.game_para).character_id() # 不借用米露自身技能。
	for role: StringName in roles: # 按打散后的角色顺序逐个读取目录。
		if role == own_id or CharacterSkillRoster.CHARACTERS[role].get("hidden", false):
			continue
		var skills: Array[Dictionary] = CharacterSkillRoster.skills_for(role) # 只读元数据，未加载贴图。
		skills.resize(CharacterSkillRoster.active_count(role))
		skills.shuffle()
		for spec: Dictionary in skills: # 每个角色只保存打散的主动技能。
			if spec.effect != CharacterSkillRoster.Effect.POSTMAN_LETTER:
				_candidates.append({"role": role, "spec": spec})
	hide()
	_try_next()

## 仅在本次真实接触失败时再尝试，逐个释放无效资源引用。
func _try_next() -> void:
	if _done or not _source.is_active():
		_cancel()
		return
	while not _candidates.is_empty():
		var choice: Dictionary = _candidates.pop_front() # 每候选最多尝试一次。
		var role: StringName = choice.role # 不修改玩家装备或学习档案。
		_borrowed = CharacterSkillContext.borrowed_for(_source, role, choice.spec)
		if _borrowed == null:
			continue
		var original: CharacterSkillDefinition = CharacterSkillCatalog.original_for(role) # 只加载实际尝试的角色。
		_skill = CharacterSkillCatalog.active_definition(choice.spec, _borrowed.rank, original, 0.0)
		if _skill == null or not _skill.effect.can_execute(_borrowed):
			_skill = null
			continue
		var cost: int = _skill.effect.sun_cost(_borrowed.rank) # 保留技能本来的费用，不因借用免单。
		var slots: CardSlotBattle = _borrowed.sun_slots() if cost > 0 else null # 付费技能沿用战场原生阳光账户。
		if cost > 0 and (slots == null or not slots.can_pay_sun(cost)):
			_skill = null
			continue
		_contacted = false
		_success = false
		_inside_begin = true
		var accepted: bool = _skill.effect.begin(_borrowed, _on_contact) # 复用瞬发和接触帧两种实现。
		_inside_begin = false
		if _contacted and not _success:
			_skill = null
			continue
		if not accepted:
			_skill = null
			continue
		print("MIRO BORROWED ", role, " ", _skill.id, " rank=", _borrowed.rank)
		_source.game.character_skill_runtime.borrowed_cast_accepted.emit(_skill, _borrowed) # 正式切入展示被抽中角色。
		if _contacted and _success:
			_finish()
		return
	_cancel()

## [param operation] 由借用技能原生实现提供；只让米露的信函槽提交一次成功事件。
func _on_contact(operation: Callable) -> bool:
	if _done:
		return false
	_contacted = true
	_success = operation.is_valid() and _borrowed != null and _borrowed.is_active() and bool(_resolve.call(operation))
	if not _inside_begin:
		if _success:
			_finish()
		elif _source.is_active():
			_try_next.call_deferred() # 旧技能完成回调后再接纳下一候选。
		else:
			_cancel()
	return _success

## 场景或阶段结束时取消预约。[param _delta] 不参与开信计时，普通暂停由节点自身处理模式冻结。
func _process(_delta: float) -> void:
	_retire_if_inactive()

## 阶段无效时同步撤去信纸并释放未兑现的预约。
func _retire_if_inactive() -> void:
	if not _done and not _battle.is_active():
		hide()
		_cancel()

## 成功之后释放信件、候选和定义；原生效果节点仍按自己的时间轴完成。
func _finish() -> void:
	_done = true
	queue_free()

## 没有可施放对象或战斗失效时不消耗信函的冷却。
func _cancel() -> void:
	if _done:
		return
	_done = true
	if _resolve.is_valid():
		_resolve.call(Callable())
	queue_free()
