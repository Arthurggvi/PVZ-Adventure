## 按原生受击形状拾取敌军；名称、等阶、出生形态与词条读取命中实例。
extends RefCounted
class_name RiftBattleUiInspect

## 角色中文图鉴的权威名称。
const AlmanacData = preload("res://scripts/adventure/ui/almanac_data.gd")

## [param game] 的原生敌人登记，[param screen] 为视口逻辑坐标。
static func enemy_at(game: MainGameManager, screen: Vector2) -> Node:
	var picked: Character000Base = null # 重叠时保留前景实例。
	for row: Array in game.zombie_manager.all_zombies_2d:
		for zombie: Zombie000Base in row:
			if RiftEnemyArea.alive(zombie) and hits(zombie, screen) and (picked == null or zombie.is_greater_than(picked)):
				picked = zombie
	for boss: ZB000Base in game.zombie_manager.get_living_bosses():
		if hits(boss, screen) and (picked == null or boss.is_greater_than(picked)):
			picked = boss
	return picked

## [param actor] 已登记实体，[param screen] 按受击区局部坐标检验，兼容相机、缩放及翻转。
static func hits(actor: Character000Base, screen: Vector2) -> bool:
	if not is_instance_valid(actor.hurt_box_component) or not actor.is_visible_in_tree():
		return false
	var waiting: bool = actor.has_meta(RiftEnemyStandby.WAITING) # 禁用处理时仍可用本体受击几何只读拾取。
	var area: Area2D = actor.hurt_box_component.hurt_box_real # 只取本体形状，排除前伸攻击探针。
	if not is_instance_valid(area):
		return false
	for index: int in area.get_child_count():
		var child: Node = area.get_child(index)
		if child is CollisionPolygon2D and (waiting or not child.disabled):
			if Geometry2D.is_point_in_polygon(child.get_global_transform_with_canvas().affine_inverse() * screen, child.polygon):
				return true
		if child is CollisionShape2D and (waiting or not child.disabled) and child.shape != null:
			var point: Vector2 = child.get_global_transform_with_canvas().affine_inverse() * screen
			if _inside(child.shape, point):
				return true
	return false

## [param shape] 来自实例受击形状，[param point] 已转入该形状的局部坐标。
static func _inside(shape: Shape2D, point: Vector2) -> bool:
	if shape is CircleShape2D:
		return point.length_squared() <= shape.radius * shape.radius
	if shape is CapsuleShape2D:
		var half_line: float = maxf(0.0, shape.height * 0.5 - shape.radius)
		return point.distance_squared_to(Vector2(0, clampf(point.y, -half_line, half_line))) <= shape.radius * shape.radius
	if shape is ConvexPolygonShape2D:
		return Geometry2D.is_point_in_polygon(point, shape.points)
	return shape.get_rect().has_point(point)

## [param enemy] 命中实例，[param runtime] 已生效机制，[param catalog] 固定显示名称与说明。
static func enemy_info(enemy: Node, runtime: RiftEnemyAffixRuntime, catalog: RiftEnemyAffixCatalog) -> Dictionary:
	if enemy is ZB000Base:
		var boss: ZB000Base = enemy
		return {} if boss.is_death else {"title":boss.get_boss_display_name(), "body":"阶段 %d · 生命 %d / %d" % [boss.boss_phase, boss.hp_component.curr_hp, boss.hp_component.max_hp]}
	var zombie: Zombie000Base = enemy as Zombie000Base
	if not RiftEnemyArea.alive(zombie):
		return {}
	var traits: RiftEnemyAffixActor = runtime._actors.get(zombie.get_instance_id()) # 执行器持有真实实例对应的冻结参数。
	var lines: PackedStringArray = PackedStringArray()
	var tier: String = AdventureZombieTierCatalog.display_name(zombie.adventure_tier_id)
	if not tier.is_empty():
		lines.append(tier)
	var form: String = RiftEnemySpawnPlan.actual_form(zombie) # 火箭防具和冰壳状态由实际个体读取。
	if not form.is_empty():
		lines.append(str({"bare":"裸头", "cone":"路障", "bucket":"铁桶", "ice":"冰壳"}.get(form, form)))
	lines.append("生命 %d / %d" % [zombie.hp_component.curr_hp, zombie.hp_component.max_hp])
	if traits != null:
		for spec: Dictionary in catalog.definitions.values():
			var key: String = str(spec.effect)
			if traits.rules.has(key):
				var amount: float = float(traits.rules[key])
				var effect: String = str(spec.description) if is_equal_approx(amount, float(spec.value)) else _actual_effect(key, amount)
				lines.append("%s · %s" % [spec.name, effect])
		for label: String in traits.names:
			if label.begins_with("试炼") and not lines.has(label):
				lines.append(label)
	else:
		lines.append("无遭遇词条")
	return {"title":AlmanacData.character_name("zombie", int(zombie.zombie_type)), "body":"\n".join(lines)}

## [param key] 源于实际执行器，[param amount] 是试炼合成后的最终值。原固定参数沿用目录说明。
static func _actual_effect(key: String, amount: float) -> String:
	match key:
		"command_rate": return "两格内其他友军行动速度 ×%s" % str(amount)
		"entry_immunity": return "登场后免伤 %s 秒" % str(amount)
		"death_spawn": return "死亡时在原处生成 %d 只一阶普通僵尸" % int(amount)
		"regen_fraction": return "每秒恢复 %s%% 最大生命" % str(amount * 100.0)
		"death_heal": return "死亡时为两格内友军恢复 %s%% 最大生命" % str(amount * 100.0)
		"death_bite": return "每有友军阵亡，啃咬伤害累计 +%s%%" % str(amount * 100.0)
		"entry_shift": return "入场时向植物方向移动 %d 格" % int(amount)
		"entry_freeze": return "登场时冻结周围 3×3 区域植物 %s 秒" % str(amount)
		"area_reduction": return "范围及溅射伤害降低 %s%%" % str(amount * 100.0)
		"hit_barrier": return "前 %d 次有效伤害各降至 1 点" % int(amount)
		"suppress_rate": return "一格内植物攻击行动速度 ×%s" % str(amount)
		"legion_reduction": return "两格内每名其他友军提供 %s%% 减伤，最多 60%%" % str(amount * 100.0)
		"death_blast": return "死亡时对 3×3 区域植物造成 %d 点伤害" % int(amount)
	return "本场生效参数 %s" % str(amount)

## [param host] 已通过棋盘预检的正式遭遇。返回导演的固定批次及已在场待命的原生本体。
static func preview_rows(host: RiftBattleRuntime) -> Array[Dictionary]:
	var rows: Array[Dictionary] = [] # 同一落点的多次到达保留独立 UID 和时间。
	var director: RiftEncounterDirector = host._director # 使用实际出场顺序和待命登记。
	var encounter: RiftEncounterDefinition = host._encounter # 冻结账单与导演批次按同一序号对应。
	var game: MainGameManager = host._game # 读取同一棋盘和原生出生行。
	var catalog: RiftEnemyAffixCatalog = host._build.catalog.enemy_affixes # 合法的实际敌词条。
	var threat_catalog: RiftEnemyThreatCatalog = host._build.catalog.enemy_threat # 预告直接使用冻结压力，采用同一目录的普通种作比较基准。
	var reference: int = maxi(1, threat_catalog.reference_score(1, "base", "")) # 一阶无词条普通僵尸。
	for index: int in director._queue.size(): # 保持导演的真实出场顺序。
		var standby_ref: WeakRef = director.prepared_reference(index) # 预置记录由同一个原生本体接替。
		var actor: Zombie000Base = standby_ref.get_ref() as Zombie000Base if standby_ref != null else null # 待命本体可能已离场。
		if standby_ref != null and not RiftEnemyArea.alive(actor):
			continue
		var waiting: bool = actor != null # 待命与未来入场分组展示。
		var entry: Dictionary = director._queue[index] # 与实战消耗同一批记录。
		var score: Dictionary = encounter.threat.rows[index] # 包含最终试炼机制。
		var species: int = int(actor.zombie_type) if waiting else int(entry.species) # 已生成时以本体物种为准。
		var station: bool = species == 40 and bool(entry.get("fixed_lane", false)) # 定点运输舰的已知停靠点。
		var known: bool = waiting or not bool(score.uncertain_position) or station # 固定行的冰链和炮台仍有定位未定的原生入场演出。
		var lane: int = actor.lane if waiting else int(entry.lane) # 与本体或调度记录相同的攻防行。
		var column: int = -1 # 只对已知脚点标注列，场外可超出逻辑末列。
		var point: Vector2 = Vector2.INF # 落点未定时不在棋盘绘制。
		if waiting:
			point = actor.global_position
			var cell: PlantCell = game.board.nearest_cell(point, lane) # 待命本体已落到本行真实格上。
			column = cell.row_col.y if cell != null else -1
		elif known:
			var plan: Dictionary = RiftEnemySpawnPlan.project(game, entry, catalog) # 后续脚点复用真实出生投影。
			point = _spawn_foot(game, lane, plan.point)
			column = int(plan.column)
			if station:
				var cells: Array[PlantCell] = game.board.row_cells(lane) # 投影中的实际停靠末格。
				column = cells.back().row_col.y
		var tier: StringName = actor.adventure_tier_id if waiting else StringName(entry.get("tier", "base")) # 与真实实例的等阶一致。
		var title: String = AlmanacData.character_name("zombie", species) # 图鉴的真实物种名称。
		var at_time: float = float(entry.time) # 自开战起的有效游戏秒。
		var location: String # 与展开的批次详情共用同一位置描述。
		if waiting:
			location = "第 %d 路，第 %d 列" % [lane + 1, column + 1] if column >= 0 else "第 %d 路" % (lane + 1)
		elif known and column >= game.board.extent.y:
			location = "第 %d 路 · 右侧场外入场" % (lane + 1)
		elif known:
			location = "%s · 第 %d 路，第 %d 列" % ["空降停靠" if station else "入场脚点", lane + 1, column + 1]
		else:
			location = "第 %d 路 · 特殊入场，列位未定" % (lane + 1) if bool(score.fixed_lane) else "原生特殊入场，位置未定"
		var lines: PackedStringArray = PackedStringArray([AdventureZombieTierCatalog.display_name(tier)])
		if waiting:
			lines.append("已在场待命")
		else:
			lines.append("开战时原生登场" if at_time == 0.0 else "开战后 %s 秒入场" % String.num(at_time, 3).trim_suffix(".000"))
		lines.append(location)
		var form: String = RiftEnemySpawnPlan.actual_form(actor) if waiting else str(entry.get("armor_form", "")) # 读取真实或已冻结的防具形态。
		if not form.is_empty():
			lines.append(str({"bare":"裸头","cone":"路障","bucket":"铁桶","ice":"冰壳"}.get(form, form)))
		var affixes: Array[Dictionary] = [] # 名称、固定参数与试炼合成后的实际数值。
		for id: String in catalog.definitions:
			var spec: Dictionary = catalog.definitions[id] # 敌词条资源无玩家品质等级。
			var key: String = str(spec.effect) # 读取评分时已与出生规则合成的同机制值。
			if not score.rules.has(key):
				continue
			var amount: float = float(score.rules[key]) # 当前实际参数。
			var description: String = str(spec.description) if is_equal_approx(amount, float(spec.value)) else _actual_effect(key, amount)
			affixes.append({"id":id,"name":str(spec.name),"effect":key,"value":amount,"description":description})
			lines.append("%s · %s" % [spec.name, description])
		var trial_names: PackedStringArray = PackedStringArray(entry.get("trial_names", [])) # 已生效的主题试炼。
		for label: String in trial_names:
			lines.append("试炼 · " + label)
		if int(score.trial_damage) > 0:
			lines.append("试炼爆破附加 %d 伤害" % int(score.trial_damage))
		if affixes.is_empty() and trial_names.is_empty():
			lines.append("无遭遇词条")
		var variant: Dictionary = threat_catalog.variant_for(threat_catalog.definition(species), form) # 使用冻结后的实际护甲形态。
		rows.append({"uid":"%s:%d" % [encounter.encounter_id, index], "index":index, "species":species,
			"preview_species":species, "card_type":ResourceCardReference.CardType.Zombie, "armor_form":form, "tier":tier,
			"name":title, "title":title, "body":"\n".join(lines), "time":at_time, "lane":lane,
			"column":column if known else -1, "lane_known":known or bool(score.fixed_lane), "position_known":known, "point":point,
			"station":station, "waiting":waiting, "location":location, "affixes":affixes, "trial_names":trial_names, "trial_damage":int(score.trial_damage),
			"forecast_threat":int(score.total), "forecast_reference":reference, "forecast_window":float(encounter.threat.window),
			"forecast_roles":_forecast_roles(score, variant), "forecast_notes":_forecast_notes(score)})
	if encounter.boss != null:
		rows.append(_boss_row(host))
	return rows


## [param score] 冻结的实际生效机制，[param spec] 与原生形态相符的物种定义。
## 只给明显影响布阵的理由配语义图案，第一枚用于场边。
static func _forecast_roles(score: Dictionary, spec: Dictionary) -> PackedStringArray:
	var tags: PackedStringArray = [] # 突入、召援、防护等互不依赖颜色。
	var rules: Dictionary = score.rules # 与本场实际出生共用同一参数。
	if bool(score.uncertain_position) or int(score.lane_radius) > 0 or rules.has("entry_shift") or rules.has("entry_freeze"):
		tags.append("control")
	if bool(score.open_ended) or int(score.prepaid) > 0 or int(score.extra) > 0 or rules.has("death_spawn"):
		tags.append("link")
	if rules.has("death_blast"):
		tags.append("fire")
	if int(spec.get("armor_basis", 0)) > 0 or rules.has("entry_immunity") or rules.has("hit_barrier") or rules.has("body_cap") or rules.has("area_reduction") or rules.has("legion_reduction"):
		tags.append("defense")
	if rules.has("regen_fraction") or rules.has("death_heal"):
		tags.append("heal")
	if rules.has("entry_haste") or rules.has("first_bite"):
		tags.append("damage")
	return tags

## [param score] 当前组的冻结账单。身体原生机制补充到主动详查。
static func _forecast_notes(score: Dictionary) -> PackedStringArray:
	var notes: PackedStringArray = [] # 这些说明不会常驻在棋盘上。
	if int(score.lane_radius) > 0:
		notes.append("波及相邻 %d 路" % int(score.lane_radius))
	if bool(score.open_ended) or int(score.prepaid) > 0 or int(score.extra) > 0:
		notes.append("可召出援军")
	return notes
## [param game] 原生场景，[param lane] 已冻结行，[param point] 与导演同源的横坐标。坡地换算与原生 ready_norm 一致。
static func _spawn_foot(game: MainGameManager, lane: int, point: Vector2) -> Vector2:
	var row: ZombieRow = game.zombie_manager.all_zombie_rows[lane] # create_skill_zombie 保留行的原生基线。
	var foot: Vector2 = Vector2(point.x, row.zombie_create_position.global_position.y)
	if is_instance_valid(game.main_game_slope):
		foot += row.global_transform.basis_xform(Vector2(0, game.main_game_slope.get_all_slope_y(point.x)))
	return foot

## [param host] 已冻结 Boss 遭遇。原生登场活动与后续技能援军没有可预知的逻辑格。
static func _boss_row(host: RiftBattleRuntime) -> Dictionary:
	var boss: BossEncounterDefinition = host._encounter.boss # 使用专属 Boss 注册身份和已冻结生命。
	var title: String = str(CharacterRegistry.ZombieBossType.find_key(boss.boss_type)) # 旧验证场无房间名称时保留真实枚举。
	if host._bridge != null:
		var run: RiftRunState = host._bridge._repository.current() # 仅在首次构造 Boss 备战资料时读取当前房间。
		if run != null and str(run.data.run_id) == host._bridge._id:
			title = str(run.room_definition().get("label", title))
	var lines: PackedStringArray = PackedStringArray(["守关者 · 开战时触发原生登场，位置未定"])
	if boss.max_health_override > 0:
		lines.append("最大生命 %d" % boss.resolve_max_health(1))
	return {"uid":"%s:boss" % host._encounter.encounter_id, "index":-1, "species":int(boss.boss_type),
		"preview_species":int(boss.boss_type), "card_type":ResourceCardReference.CardType.ZombieBoss,
		"armor_form":"", "tier":"", "time":0.0, "lane":-1, "column":-1, "point":Vector2.INF,
		"lane_known":false, "position_known":false, "station":false, "waiting":false, "name":title, "title":title,
		"body":"\n".join(lines), "affixes":[], "trial_names":PackedStringArray(), "trial_damage":0}
