## 管理关卡轮次、普通波次进度和屏幕底部的僵王血条。
extends Control
class_name LevelInfo

## 单个僵王的倍率，新铭牌沿用原血条 46.24 界面像素的高度上限。
const SINGLE_BAR_SCALE := 0.68
## 多个僵王沿用原血条 39.44 界面像素的高度上限，空间不足时继续收缩。
const MULTI_BAR_SCALE := 0.58
## 血条与视口边缘或轮次标签的水平间距，单位为界面像素。
const SIDE_MARGIN := 8.0
## 血条与视口底边的距离，单位为界面像素。
const BOTTOM_MARGIN := 5.0
## 相邻血条之间的最大间距，单位为界面像素。
const BAR_GAP := 8.0

## 独立僵王与共用一条血条的遭遇都使用此场景。
@export var boss_bar_scene: PackedScene

## 多轮关卡的轮次标签，显示时为其留出独立空间。
@onready var round_label: Label = $RoundLabel
## 原波次进度条的容器，保留子进度条各自的显隐状态。
@onready var wave_progress_root: Control = $WaveProgressRoot

## 按登记顺序保存实例或遭遇的血条，淡出期间继续占用原有位置。
var _boss_bars: Dictionary[StringName, BossHpProgressBar] = {}


## 视口尺寸变化时重新分配血条宽度，等待锚定的轮次标签更新位置。
func _ready() -> void:
	if Global.mobile.enabled and round_label.label_settings:
		round_label.label_settings = round_label.label_settings.duplicate() # 只改本场实例。
		round_label.label_settings.font_size = Global.mobile.font_size(15, 17, 21)
	get_viewport().size_changed.connect(_layout_boss_bars, CONNECT_DEFERRED)
	round_label.resized.connect(_layout_boss_bars, CONNECT_DEFERRED)
	round_label.visibility_changed.connect(_layout_boss_bars, CONNECT_DEFERRED)


## [param bank] 携带收取目标一起移动。进度条与铭牌沿用 HUD 画布，不随战场镜头平移。
func fit_mobile(bank: CoinBankLabel) -> void:
	var safe: Rect2 = Global.mobile.safe_rect() # 逻辑画面之外的系统栏已经由固定画幅吸收。
	var factor := clampf(1.12 * Global.mobile.ui_scale, 1.05, 1.22) # 保留旗杆抬升距离与右侧技能列。
	wave_progress_root.scale = Vector2.ONE * factor
	global_position = (safe.end - Vector2(225, 41 * factor)).floor()
	bank.global_position = Vector2(safe.end.x - 12 - bank.size.x, global_position.y - 10 - bank.size.y)
	_layout_boss_bars()


## [param curr_round] 当前关卡轮次；更新文字并显示轮次标签。
func set_round(curr_round: int) -> void:
	round_label.text = Global.localization.text("battle.hud.round", "当前为第%d轮") % curr_round
	round_label.visible = true


## [param bosses] 按登记顺序排列的存活僵王快照。[br]
## [param keep_depleted] Boss 击杀判胜时，血条耗尽并淡出，波次进度继续隐藏。[br]
## [param restore_wave] 仍在普通波次战斗时，最后一只僵王离场后恢复波次容器。[br]
## [param boss_types] 由管理器登记的实例与类型对应关系，只供 HUD 读取取景与角色色。
func refresh_boss_progress(bosses: Array[ZB000Base], keep_depleted: bool, restore_wave: bool,
		boss_types: Dictionary[int, CharacterRegistry.ZombieBossType] = {}) -> void:
	# 按登记顺序为本次快照整理各血条的存活成员。
	var members_by_bar: Dictionary[StringName, Array] = {}
	for boss: ZB000Base in bosses: # 独立实例也作为单成员记录。
		if not is_instance_valid(boss) or not boss.is_node_ready() or boss.is_death \
			or not boss.is_inside_tree() or boss.is_queued_for_deletion():
			continue
		if not is_instance_valid(boss.hp_component) or boss.hp_component.max_hp <= 0:
			continue
		var group_id: int = boss.boss_encounter_group_id() # 0 表示独立血条。
		# 实例 ID 与分组编号使用不同前缀，避免同一数值对应同一条血条。
		var bar_key := StringName(
			"instance:%d" % boss.get_instance_id() if group_id == 0 else "group:%d" % group_id)
		if not members_by_bar.has(bar_key):
			var new_members: Array[ZB000Base] = [] # 先建立类型化的成员列表供绑定使用。
			members_by_bar[bar_key] = new_members
		members_by_bar[bar_key].append(boss)

	for bar_key: StringName in members_by_bar: # 同遭遇的成员变动继续使用原血条。
		var bar: BossHpProgressBar = _boss_bars.get(bar_key) # 保留原布局项和补间。
		if bar == null:
			bar = boss_bar_scene.instantiate() as BossHpProgressBar
			add_child(bar)
			bar.signal_fade_finished.connect(_remove_boss_bar.bind(bar_key))
			_boss_bars[bar_key] = bar
		var members: Array[ZB000Base] = members_by_bar.get(bar_key) # 当前占用此血条的类型化成员列表。
		var type_id: int = boss_types.get(members[0].get_instance_id(), 0) # 共享遭遇使用首个登记成员的肖像身份。
		bar.bind_bosses(members, type_id)

	# 这条血条没有存活成员时启动淡出，淡出结束再腾出位置。
	for bar_key: StringName in _boss_bars: # 字典包括尚未淡出完的血条。
		if not members_by_bar.has(bar_key):
			_boss_bars[bar_key].fade_out(keep_depleted)

	wave_progress_root.visible = members_by_bar.is_empty() and restore_wave and not keep_depleted
	_layout_boss_bars()


## [param bar_key] 已完成淡出的实例或遭遇的键；释放该血条，再用剩余血条重排。
func _remove_boss_bar(bar_key: StringName) -> void:
	_boss_bars[bar_key].queue_free()
	_boss_bars.erase(bar_key)
	_layout_boss_bars()


## 将血条限制在底部单行。优先居中，空间不足时向左延伸并等比收缩。
func _layout_boss_bars() -> void:
	# 包含淡出中的血条，避免在退场动画结束前覆盖其位置。
	var count: int = _boss_bars.size()
	if count == 0:
		return
	# 使用 CanvasLayer 中的逻辑视口尺寸，不受战场镜头移动影响。
	var area: Rect2 = Global.mobile.safe_rect() if Global.mobile.enabled else get_viewport_rect()
	var left_edge := area.position.x + SIDE_MARGIN # 避开横屏左侧镜头孔和导航栏。
	# 为普通波次进度预留右侧空间，轮次文字显示时再把边界向左收。
	var right_edge: float = global_position.x - SIDE_MARGIN
	if round_label.visible:
		right_edge = minf(right_edge, round_label.get_global_rect().position.x - SIDE_MARGIN)
	# 在极窄的视口下优先保证整行仍有可用空间。
	var available_width: float = maxf(right_edge - left_edge, 1.0)
	# 数量极多时同步缩小间距，把大部分宽度留给血条本身。
	var gap: float = minf(BAR_GAP, available_width / (count * 8.0))
	# 多只僵王时将装饰占用的高度压低，避免叠到上方战场。
	var max_scale: float = SINGLE_BAR_SCALE if count == 1 else MULTI_BAR_SCALE
	# 所有血条使用同一倍率，保证最后一条也在可用宽度内。
	var bar_scale: float = minf(max_scale,
		(available_width - gap * (count - 1)) / (BossHpProgressBar.DISPLAY_SIZE.x * count))
	# 铭牌与肖像一起等比缩放，尺寸使用界面像素。
	var bar_size: Vector2 = BossHpProgressBar.DISPLAY_SIZE * bar_scale
	# 血条和间距的总宽，用来保持底部居中。
	var row_width: float = bar_size.x * count + gap * (count - 1)
	# 第一条的左上角，后续按实际血条宽度向右递增。
	var slot: Vector2 = Vector2(
		clampf(area.get_center().x - row_width * 0.5, left_edge, maxf(left_edge, right_edge - row_width)),
		area.end.y - BOTTOM_MARGIN - bar_size.y)
	# 字典保留插入顺序，现有 Boss 的相对位置不会随生成和死亡变化。
	for bar: BossHpProgressBar in _boss_bars.values():
		bar.scale = Vector2.ONE * bar_scale
		bar.global_position = slot
		bar.refresh_pointer()
		slot.x += bar_size.x + gap
