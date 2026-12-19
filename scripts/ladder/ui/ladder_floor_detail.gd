## 单层情报只显示场地、指标和真实阵容，文字说明可单独展开。
extends Control

## 航海图的海青、暖金与线描符号。
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")
## 图鉴从已有卡面装配静态敌人，与实战节点解耦。
const PreviewArt = preload("res://scripts/adventure/ui/character_static_preview.gd")
## 敌人名字沿用同一份冒险图鉴。
const AlmanacData = preload("res://scripts/adventure/ui/almanac_data.gd")
## 独立首领小图使用和实战一致的铜色肖像。
const BossPortrait = preload("res://scripts/ui/boss_portrait.gd")
## 右栏内容在页面设计坐标上的起点。
const ORIGIN := Vector2(614, 151)
## 内容进出场的裁剪范围。
const EXTENT := Vector2(390, 278)
## 头像卡和阶级栏的总尺寸。
const CARD_SIZE := Vector2(88, 119)
## 卡片相邻原点的距离。
const CARD_PITCH := 100.5
## 头像卡顶部在当前快照中的位置。
const CARD_TOP := 138.0

## 新楼层的指标说明，平时只显示图标与数值。
var _captions: Array[Label] = []
## 可悬停查询的读数和真实阵容卡。
var _readouts: Array[Control] = []
## 头像批次较慢时先显示省略号，失败才显示文字。
var _enemy_notice: Label

## 根据 [param floor] 和已有 [param best] 建立快照，[param heading] 为场地衬线字，[param digits] 为数字字体。
func present(floor: LadderFloorDefinition, best: Dictionary, heading: Font, digits: Font, reward_points: int = -1) -> void:
	var best_ms := int(best.get("best_ms", 0)) # 持久化最快记录以毫秒计。
	var title_width := 248 if best_ms > 0 else int(EXTENT.x) # 有奖杯时为成绩留出右侧空间。
	var title := Chrome.label(self, Rect2(0, 0, title_width, 48),
		AdventureStageRegistry.display_name(floor.stage_number), 36, Chrome.CREAM, heading) # 层数已在左侧地标上。
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if best_ms > 0:
		_add_record(best_ms, str(best.get("grade", "")), digits)
	_add_metric(0, &"clock", Chrome.minutes(floor.limit_ms / 1000), Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "限时"), Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "开战后开始计时"), Chrome.MINT, digits)
	_add_metric(1, &"sun", str(floor.initial_sun), Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "初始阳光"), "", Chrome.GOLD, digits)
	_add_metric(2, &"gem", str(reward_points if reward_points >= 0 else floor.base_points), Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "通关积分"), Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "首通优先，复通递减；评级不影响积分"), Chrome.GOLD, digits)
	if floor.is_boss():
		_add_metric(3, &"boss", Chrome.minutes(int(LadderFloorDefinition.BOSS_DELAY_SECONDS)),
			Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "首领登场"), Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "开战后持续来敌"), Chrome.ALERT, digits, Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "登场·持续来敌"))
	else:
		var waves := Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "%d 波") % floor.waves # 旗标旁的数值对应旗数，展开才补充总波数。
		_add_metric(3, &"flag", str(floor.waves / 5), Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "旗数"), waves, Chrome.MINT, digits, waves)
	_enemy_notice = Chrome.label(self, Rect2(0, CARD_TOP, EXTENT.x, CARD_SIZE.y), "…", 22, Chrome.MUTE)
	_enemy_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enemy_notice.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_floor_detail.present", "正在读取阵容")
	_enemy_notice.modulate.a = 0.0
	var waiting := _enemy_notice.create_tween().set_ignore_time_scale(true) # 短批次完成时直接交付头像。
	waiting.tween_property(_enemy_notice, "modulate:a", 1.0, 0.14).set_delay(0.24)

## 首次教学直接定位当前快照的通关积分指标。
func reward_metric() -> Control:
	return _readouts[2] if _readouts.size() > 2 else null

## 在 [param index] 列放置 [param icon] 与 [param value]，[param caption] 和 [param hint] 提供辅助说明。
## [param color] 与 [param digits] 控制图标和字形，[param legend] 可在展开时展示补充规则。
func _add_metric(index: int, icon: StringName, value: String, caption: String, hint: String,
		color: Color, digits: Font, legend: String = "") -> void:
	var width := EXTENT.x / 4.0 # 四种读数等宽，层间位置保持一致。
	var metric := Control.new() # 整列都可查询图标含义。
	metric.mouse_filter = Control.MOUSE_FILTER_PASS
	metric.accessibility_name = "%s %s" % [caption, value]
	metric.accessibility_description = hint
	metric.tooltip_text = metric.accessibility_name if hint.is_empty() else "%s · %s" % [metric.accessibility_name, hint]
	Chrome.place(self, metric, Rect2(width * index, 63, width, 73))
	_readouts.append(metric)
	metric.draw.connect(func() -> void:
		Chrome.icon(metric, icon, Vector2(3, 9), 22, color))
	Chrome.label(metric, Rect2(32, 0, width - 32, 40), value, 23, Chrome.CREAM, digits)
	var description := Chrome.label(metric, Rect2(3, 38, width - 3, 22),
		caption if legend.is_empty() else legend, Global.mobile.font_size(14, 17, 19), Chrome.MUTE) # 预留图例空间，保持阵容位置稳定。
	description.hide()
	_captions.append(description)

## 仅在有历史记录时显示 [param best_ms] 和 [param grade]，按 [param digits] 排列分秒与评级。
func _add_record(best_ms: int, grade: String, digits: Font) -> void:
	var mark := Control.new() # 奖杯同一热区可查证这是本层最快记录。
	var time := "%s.%02d" % [Chrome.minutes(best_ms / 1000), (best_ms % 1000) / 10] # 截取百分秒。
	mark.mouse_filter = Control.MOUSE_FILTER_PASS
	mark.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_floor_detail._add_record", "最快成绩 %s") % time
	mark.accessibility_description = Global.localization.revision_text("ui.ladder.ladder_floor_detail._add_record", "%s 级") % grade if not grade.is_empty() else ""
	mark.tooltip_text = Global.localization.revision_text("ui.ladder.ladder_floor_detail._add_record", "最快成绩 %s %s") % [time, mark.accessibility_description]
	Chrome.place(self, mark, Rect2(265, 9, 125, 34))
	_readouts.append(mark)
	mark.draw.connect(func() -> void:
		Chrome.icon(mark, &"cup", Vector2(2, 7), 18, Chrome.GOLD))
	var result := Chrome.label(mark, Rect2(22, 0, 103, 32), "%s  %s" % [time, grade], 18, Chrome.GOLD, digits) # 与标题右侧齐平。
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

## [param show_labels] 控制是否补上简短图例。
func set_metric_labels_visible(show_labels: bool) -> void:
	for caption: Label in _captions: # 图例和数值分层，折叠时显隐独立。
		caption.visible = show_labels

## [param enabled] 控制情报区的悬停命中，避免旧快照遮挡新内容。
func set_content_input(enabled: bool) -> void:
	for readout: Control in _readouts: # 退场时尚存的卡片和指标均撤销命中。
		readout.mouse_filter = Control.MOUSE_FILTER_PASS if enabled else Control.MOUSE_FILTER_IGNORE

## 以 [param rows] 的真实敌人替换等待画面，未占用的卡座无需绘制。
func show_enemies(rows: Array[Dictionary]) -> void:
	_enemy_notice.hide()
	if rows.is_empty():
		_enemy_notice.text = Global.localization.revision_text("ui.ladder.ladder_floor_detail.show_enemies", "阵容暂不可用")
		_enemy_notice.accessibility_name = _enemy_notice.text
		_enemy_notice.modulate.a = 1.0
		_enemy_notice.show()
		return
	var start := (EXTENT.x - CARD_SIZE.x - (rows.size() - 1) * CARD_PITCH) * 0.5 # 一至四张始终以情报栏为中心。
	for index: int in rows.size(): # 肖像分批淡入，背景与开战位置保持稳定。
		var card := Panel.new() # 本层真实头像和等级共用一张卡。
		card.name = "Enemy%d" % (index + 1)
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		Chrome.place(self, card, Rect2(Vector2(start + CARD_PITCH * index, CARD_TOP + 4), CARD_SIZE))
		_readouts.append(card)
		_fill_card(card, rows[index])
		card.modulate.a = 0.0
		var motion := card.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_ignore_time_scale(true) # 小幅位移代替翻牌。
		motion.tween_property(card, "position:y", CARD_TOP, 0.18).set_delay(float(index) * 0.026)
		motion.tween_property(card, "modulate:a", 1.0, 0.18).set_delay(float(index) * 0.026)

## 将 [param row] 的肖像和阶级徽章填入 [param card]，并为悬停与读屏提供实际敌人名称。
func _fill_card(card: Panel, row: Dictionary) -> void:
	var species: int = row.species # 物种与首领编号由类别区分。
	var rank: int = row.rank # 卡面等阶与本层实际阵容一致。
	var boss: bool = row.boss # 首领用独立图章替代阶级星。
	var fill := Color("312a27") if boss else Color("263c39") # 雕刻感的暖棕和风化青绿。
	var edge := Color("805e4a") if boss else Chrome.STEEL # 与头像色块保持柔和分隔。
	card.add_theme_stylebox_override(&"panel", Chrome.flat(fill, edge, 7))
	var art := Control.new() # 卡窗把下半身裁到阶级条以上。
	art.clip_contents = true
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(card, art, Rect2(2, 2, 84, 91))
	var title := LadderDisplayText.boss_name(species, str(row.get("title", "僵王博士"))) if boss else AlmanacData.character_name("zombie", species) # 复用已注册身份。
	var ready_art := row.get("art") as Resource # 只有已准备的资源进入静态卡面。
	var drawn := false # 缺图时留出低调占位，真实名称仍可查询。
	if boss:
		drawn = _boss_portrait(art, species, ready_art)
	elif ready_art is PackedScene:
		drawn = PreviewArt.draw_thumbnail(art, "zombie", species, Rect2(1, 7, 82, 126), rank)
	if not drawn:
		var fallback := Chrome.label(art, Rect2(Vector2.ZERO, art.size), "…", 18, Chrome.MUTE) # 与首领徽章分开。
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.tooltip_text = "%s · %s" % [title, Global.localization.revision_text("ui.ladder.ladder_floor_detail._fill_card", "首领") if boss else Global.localization.revision_text("ui.ladder.ladder_floor_detail._fill_card", "%d 阶") % rank]
	card.accessibility_name = card.tooltip_text
	var footer := Panel.new() # 不透过头像的阶级条，保持星章清楚。
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_stylebox_override(&"panel", Chrome.flat(Chrome.INK, Color.TRANSPARENT, 4))
	Chrome.place(card, footer, Rect2(2, 93, 84, 24))
	if boss:
		footer.draw.connect(func() -> void: Chrome.icon(footer, &"boss", Vector2(33, 3), 18, Chrome.ALERT))
	else:
		footer.draw.connect(_draw_stars.bind(footer, rank))

## 在 [param art] 显示 [param species] 的 [param ready_art]，返回能否读到独立头像或静态模板。
func _boss_portrait(art: Control, species: int, ready_art: Resource) -> bool:
	if ready_art is Texture2D:
		var image := BossPortrait.new() # 天梯仅绘制当前卡片的静态肖像。
		Chrome.place(art, image, Rect2(2, 5, 80, 80))
		image.present(species, ready_art)
		return true
	if not ready_art is PackedScene:
		return false
	var reference := ResourceCardReference.create(ResourceCardReference.CardType.ZombieBoss, species) # 沿用已有静态机甲构图。
	var preview: Node2D = AllCards.create_static_preview(reference) # 不启动战场脚本。
	if preview == null:
		return false
	art.add_child(preview)
	preview.position = Vector2(42, 56)
	preview.scale = Vector2.ONE * 0.78
	return true

## 在 [param footer] 中居中绘制 [param rank] 颗等阶星。
func _draw_stars(footer: Control, rank: int) -> void:
	for index: int in rank: # 由中心向两端均分星章。
		var center := footer.size * 0.5 + Vector2((index - float(rank - 1) * 0.5) * 11, 0) # 当前星章中心。
		var vertices := PackedVector2Array() # 五角星外尖与内谷交替。
		for point: int in 10: # 每颗星由十个轮廓点组成。
			var radius := 4.8 if point % 2 == 0 else 2.1 # 外尖与内谷半径。
			vertices.append(center + Vector2.UP.rotated(point * TAU / 10.0) * radius)
		footer.draw_colored_polygon(vertices, Chrome.GOLD)
