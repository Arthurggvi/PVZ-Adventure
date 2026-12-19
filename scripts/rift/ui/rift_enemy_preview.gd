## 备战只读敌军落点与词条预览，使用真实出场投影，不实例化僵尸。
extends Node2D
class_name RiftEnemyPreview

## 中文名称复用原冒险图鉴。
const AlmanacData=preload("res://scripts/adventure/ui/almanac_data.gd")
## 共享出场投影与棋盘。
var _plans: Array[Dictionary]=[]
var _game: MainGameManager

## [param parent] 备战宿主；[param game] 战场；[param encounter] 固定阵容；[param catalog] 词条；[param panel] 操作区。
static func attach(parent: Node,game: MainGameManager,encounter: RiftEncounterDefinition,catalog: RiftEnemyAffixCatalog,panel: RiftBattleView) -> void:
	var view:=RiftEnemyPreview.new() # 一个共享画布。
	view.name="EnemyPreview"
	parent.add_child(view)
	panel.set_enemy_preview(view.setup(game,encounter,catalog,not panel is RiftBattleHud))

## [param parent] 单场宿主；开战后撤销静态展示。
static func hide_for(parent: Node) -> void:
	var view: Node=parent.get_node_or_null("EnemyPreview")
	if is_instance_valid(view):
		view.queue_free()

## [param game] 战场；[param encounter] 已预检遭遇；[param catalog] 固定词条目录。
func setup(game: MainGameManager,encounter: RiftEncounterDefinition,catalog: RiftEnemyAffixCatalog,verbose: bool=true) -> String:
	_game=game
	z_index=100
	var report: Dictionary=encounter.threat # 已冻结账单，不另做一次评分。
	var lines:=PackedStringArray(["预计普通敌军威胁：%d分%s"%[int(report.total),"（不含Boss）" if encounter.boss!=null else ""],
		"%.0f秒出场窗口峰值：%d分 / %d只"%[float(report.window),int(report.peak_window_score),int(report.peak_window_entries)],
		"编号与棋盘标记对应；红框为落点的殉爆范围示意，实际爆心随死亡位置变化。"])
	if not verbose:
		lines=PackedStringArray(["本场敌军 %d 批；编号对应棋盘入场标记。"%encounter.enemies.size()])
	if verbose and encounter.baseline_budget>0:
		lines.append("本房参考预算（试炼前）：%d分"%encounter.baseline_budget)
	if encounter.boss!=null and encounter.boss.max_health_override>0:
		lines.append("Boss生命：%d · 技能援军参考%d分（非召唤上限）"%[encounter.boss.resolve_max_health(1),encounter.boss_aid_reference])
	if int(report.open_ended_count)>0:
		lines.append("持续召唤：预估账单不是实际召唤上限。")
	if int(report.unreserved_count)>0:
		lines.append("有%d项持续召唤未声明额外预估。"%int(report.unreserved_count))
	for index: int in encounter.enemies.size():
		var entry: Dictionary=encounter.enemies[index]
		var score: Dictionary=report.rows[index]
		var plan: Dictionary=RiftEnemySpawnPlan.project(game,entry,catalog) # 与实际出场同源。
		if plan.is_empty():
			continue
		plan["index"]=index+1
		if not bool(score.uncertain_position):
			_plans.append(plan) # 特殊原生入场落点不确定时不伪造标记。
		var title: String=AlmanacData.character_name("zombie",int(entry.species))
		var location: String="原生特殊入场，落点待确认" if bool(score.uncertain_position) else "%d行%d列"%[int(plan.lane)+1,int(plan.column)+1]
		lines.append("\n%02d  %s · %s · %.1f秒 · %s"%[index+1,title,str(entry.get("tier","base")),float(entry.time),location])
		if not str(score.armor_form).is_empty():
			lines.append("防具形态："+str({"bare":"裸头","cone":"路障","bucket":"铁桶"}.get(score.armor_form)))
		if verbose:
			lines.append("威胁%d = 本体%d + 内生召唤%d + 词条%d + 组合%d + 额外援军%d"%[int(score.total),int(score.host),int(score.prepaid),int(score.affix),int(score.synergy),int(score.extra)])
		var names: Dictionary={} # 机制身份映射权威名称，不复制说明。
		for spec: Dictionary in catalog.definitions.values():
			names[spec.effect]=spec.name
			if score.affix_items.has(spec.effect):
				if entry.get("trial_rules",{}).has(spec.effect):
					lines.append("%s +%d分：实际合成参数 %s"%[spec.name,int(score.affix_items[spec.effect]),str(score.rules[spec.effect])])
				else:
					lines.append("%s +%d分：%s"%[spec.name,int(score.affix_items[spec.effect]),spec.description])
		for label: String in entry.get("trial_names",[]):
			lines.append("试炼："+label)
		for pair: Dictionary in score.premiums if verbose else []: # 只在验证模式展示组合账单。
			lines.append("%s＋%s：额外%d分"%[names[pair.a],names[pair.b],int(pair.score)])
		var damage: int=int(score.trial_damage) # 与实际出生同一试炼条件。
		if damage>0:
			plan.rules["death_blast"]=int(plan.rules.get("death_blast",0))+damage
			lines.append("试炼爆破：额外%d伤害"%damage)
	queue_redraw()
	return "\n".join(lines)

## 只绘制实际落点、闪现轨迹与初始危险区域。
func _draw() -> void:
	if not is_instance_valid(_game):
		return
	var font: Font=ThemeDB.fallback_font
	for plan: Dictionary in _plans:
		var at: Vector2=to_local(plan.point)
		if plan.rules.has("death_blast"):
			var profile: CombatExplosionProfile=AdventureZombieTierExplosionGeometry.at_point(_game,plan.point,int(plan.lane),1)
			var shape: RectangleShape2D=profile.shape as RectangleShape2D
			if shape!=null:
				var rect:=Rect2(to_local(Vector2(plan.point)+profile.hit_offset)-shape.size*0.5,shape.size)
				draw_rect(rect,Color(1.0,0.24,0.16,0.08))
				draw_rect(rect,Color(1.0,0.28,0.22,0.72),false,2.0)
		if plan.rules.has("entry_shift"):
			var origin: Vector2=to_local(plan.origin)
			draw_line(origin,at,Color(0.9,0.6,1.0,0.9),3.0,true)
			draw_arc(origin,9.0,0.0,TAU,24,Color(0.9,0.6,1.0),2.0,true)
		var mark: Color=Color(0.95,0.6,0.22,0.9) if not plan.names.is_empty() else Color(0.8,0.8,0.8,0.8)
		draw_circle(at,10.0,Color(0.08,0.06,0.06,0.8))
		draw_arc(at,10.0,0.0,TAU,24,mark,2.0,true)
		draw_string(font,at+Vector2(-8.0,5.0),"%02d"%int(plan.index),HORIZONTAL_ALIGNMENT_LEFT,-1.0,13,mark)
