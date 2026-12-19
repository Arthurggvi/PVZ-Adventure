## 正式末波在约翰的内爆帧接过原生炉眼、场灯和卡槽，原生奖杯及菜单独立于这些对象。
extends Node

## 持有此对象的本轮炉膛。
var furnace: Node
## 原生战局，用以区分复用场景的后续轮次。
var battle: MainGameManager
## 一场战斗多轮时只处理触发内爆的那轮。
var round_id: int
## 同节点、同轮数也可能在领奖后转入新冒险阶段。
var phase: StagePhaseDefinition
## 盘面辐射材质和桥面合成材质均有独立参数，仍使用各自原来的纹理。
var receivers: Array[ShaderMaterial] = []
## 临时隐藏的战斗牌栏及其原始可见性。
var cards: Dictionary = {}

## [param stage] 是接住本次内爆的炉膛导演。创建后停止周期喷发，最后几块甲片仍有余光可循。
func bind(stage: Node) -> void:
	furnace = stage
	battle = stage.get_parent() as MainGameManager
	round_id = battle.curr_game_round
	phase = AdventureSession.get_active_phase(battle.game_para)
	var board := battle.get_node("CanvasLayerBG/BoardArt") # 使用现存的盘面与反射光场。
	receivers.assign([board.get("_composite"), board.get("_disk_material")])
	furnace.terminal_outage = true
	process_mode = Node.PROCESS_MODE_ALWAYS

## [param age] 是相对内爆的秒数。先让钢板和桥后炉火降亮，再让原生炉眼在碎甲进入时彻底熄灭。
func cool(age: float) -> void:
	var cooling := .61*smoothstep(.10,.95,age)+.39*smoothstep(1.25,4.17,age) # 前段保留足以看清碎甲的边光。
	for surface: ShaderMaterial in receivers: # 原生盘和盘面合成都使用同一炉芯熄灭时钟。
		surface.set_shader_parameter(&"john_extinction", cooling)

## [param layer] 为战斗专用牌栏。[param was_visible] 是死亡镜头租用前的值，留给下一轮恢复。
func hold_cards(layer: CanvasLayer, was_visible: bool) -> void:
	cards[layer] = was_visible
	layer.hide()

## [param _delta] 为帧间隔。结算计时暂停仍会识别新场景或续关。
func _process(_delta: float) -> void:
	if not is_instance_valid(battle) or battle != Global.main_game or battle.is_queued_for_deletion() \
			or battle.curr_game_round != round_id or phase != AdventureSession.get_active_phase(battle.game_para):
		queue_free()

## 原场景离开或同节点换轮时恢复供电及卡槽的原始可见性。
func _exit_tree() -> void:
	for surface: ShaderMaterial in receivers: # 材质可随板面先离树。
		if is_instance_valid(surface):
			surface.set_shader_parameter(&"john_extinction", 0.)
	if is_instance_valid(furnace):
		furnace.terminal_outage = false
	for panel in cards: # 控件有可能已经随战斗场景退出。
		if is_instance_valid(panel):
			panel.visible = cards[panel]
	cards.clear()
