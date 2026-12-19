## 仅供编辑器直开的压轴彩排。沿用完整剧院、Boss 遭遇与胜负出口，不须存档、钥匙或专用刷怪器。
extends "res://scripts/adventure/carnival_battle.gd"

## 空档案也能补种的八张原生卡，种植和冷却使用战场自身的规则。
const CARDS := [2,52,8,38,4,3,21,5]
## 五行共用的开场站位，给空中飞人、秋千和大炮留下可搬动的目标和空格。
const COLUMNS := [2,8,1,9,11,4]
## 战斗时按 Page Down 提前打到半血或退场。只对独立彩排生效，继续走真实受击和过场。
@export var rehearsal_shortcut := true
## 仅在本实例已取得独占预览副本后接管开场。
var _rehearsing := false

## 复用普通预览的场景生命周期。只将深夜遭遇的独立副本改成无自然波次的终末开场。
func set_game_para() -> void:
	super()
	if preview_stage==null or not AdventureSession.is_stage_preview or not AdventureSession.owns_battle(game_para):
		return
	var night := AdventureStageCatalog.find_phase(AdventureSession.active_stage,StagePhaseDefinition.Kind.NIGHTMARE) # 已解析的美术、乐曲和压轴配置。
	if night==null or night.boss_encounters.size()!=1:
		return
	var solo := night.duplicate(true) as StagePhaseDefinition # 全部修改仅在这次试演里有效。
	solo.kind = StagePhaseDefinition.Kind.TERMINAL
	solo.wave_profile = null
	solo.events.clear()
	var role := night.boss_encounters[0].duplicate(true) as BossEncounterDefinition # 保留本体生命、技能和击败要求。
	role.timing = BossEncounterDefinition.Timing.PHASE_START
	role.wave = 0
	role.natural_waves = BossEncounterDefinition.NaturalWaves.CONTINUE
	solo.boss_encounters.assign([role])
	AdventureSession._activate_phase(solo)
	AdventureBattleEnvironmentAdapter.project_phase(game_para,solo)
	game_para.start_sun = 3500
	game_para.prechosen_cards.clear()
	for species: int in CARDS: # 游客预览只装入场内引用。
		game_para.prechosen_cards.append(ResourceCardReference.create(ResourceCardReference.CardType.Plant,species))
	_rehearsing = true

## 揭幕后再交给正式的阶段启动信号，免得切场动画盖住钢琴弱起。
func main_game_start() -> void:
	var room := phase_presentation as Director # 同一套导播接手片头、红场和谢幕。
	if _rehearsing and not room.opened:
		main_game_progress = E_MainGameProgress.PREPARE
		var entry := get_node_or_null(^"SceneTransition") # 预览重开也等待原生转场。
		if entry!=null and entry.busy:
			await entry.revealed
		if not is_inside_tree() or is_queued_for_deletion():
			return
		for row: int in 5: # 彩排借用普通战场安装好的五条道。
			for col: int in COLUMNS.size(): # 按列复用原生植物工厂。
				board.cell_at(Vector2i(row,col)).create_plant(COLUMNS[col],false,false)
		room.open_rehearsal()
	super()

## [param event] 仅在独立预览的交战段响应一次按键。半血等待争吵结束，转场或暂停时不接受下一次。
func _unhandled_key_input(event: InputEvent) -> void:
	if not rehearsal_shortcut or not _rehearsing or not event is InputEventKey or event.keycode!=KEY_PAGEDOWN:
		super(event)
		return
	if not event.pressed or event.echo or get_tree().paused or not AdventureSession.is_stage_preview:
		return
	var room := phase_presentation as Director # 导播交还战场后才可提前叫场。
	if not is_instance_valid(room.finale) or room.film.active or room.closed or main_game_progress!=E_MainGameProgress.MAIN_GAME:
		return
	var actor: ZB000Base = room.finale.lead # 不修改存档或直接写血量。
	if not is_instance_valid(actor) or actor.is_death or actor.on_air or actor.tripped:
		return
	var health := actor.hp_component # 争吵与砸麦已有易伤，抵消倍率后再给一次真实伤害。
	var target := 0 if actor.furious else floori(health.max_hp*0.5) # 过半先等节目单落地。
	var amount := ceili((health.curr_hp-target)/maxf(health.incoming_damage_factor,0.01)) # 向上取整，保证命中阈值。
	if amount>0:
		get_viewport().set_input_as_handled()
		actor.be_attacked_bullet(amount,BulletRegistry.AttackMode.Real)
