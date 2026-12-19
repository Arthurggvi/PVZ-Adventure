## 雨中舞拥有一次真实卡牌加速，并依据同一计时绘制雨光和卡槽邮印。
extends Control

## 与原 Cut-in 的收幕对齐，使用实际秒。
const LEAD: float = 1.13
## 无屏幕采样的远近雨帘、水面与天光。
const VEIL: Shader = preload("res://shaders/adventure/miro_rain_veil.gdshader")
## 前景水迹、邮戳及实际卡槽装饰。
const DanceArt = preload("res://scripts/adventure/skills/rainy_postman_dance_art.gd")
## 在世界动作帧播放对应短音。
const Cue = preload("res://scripts/adventure/skills/character_skill_world_cue.gd")
## 雨光参数在本场单独更新。
var _rain_material: ShaderMaterial
## 卡槽水印与雨幕使用同一真实效果时钟。
var _art: DanceArt
## 真实施放身份，带技能等级和装配校验。
var _context: CharacterSkillContext
## 仅保存本战斗阶段的持续加速身份。
var _battle: RepeaterShotContext
## 外部原生提交回调，冷却从加速真正开始时结算。
var _resolve: Callable
## 依技能等级冻结的持续游戏秒数。
var _duration: float
## 与常驻被动叠加的额外恢复速度比例。
var _bonus: float
## 已经过的有效游戏秒计数。
var _age: float = 0.0
## 是否已经兑现加速。
var _started: bool = false

## 保存 [param context]、[param battle] 和 [param resolve]，按 [param duration]、[param bonus] 启动。
func _init(context: CharacterSkillContext, battle: RepeaterShotContext, resolve: Callable, duration: float, bonus: float) -> void:
	_context = context
	_battle = battle
	_resolve = resolve
	_duration = duration
	_bonus = bonus

## 与原 HUD 同一画布，透明层不捕捉触摸或鼠标。
func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = PROCESS_MODE_PAUSABLE
	z_index = 6
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var lead: Tween = create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_STOP) # 实际秒只供收幕。
	lead.tween_interval(LEAD)
	lead.finished.connect(_start)

## 在收幕时通过原技能运行时提交，失败立即清除。
func _start() -> void:
	if not _context.is_active() or not bool(_resolve.call(_activate)):
		queue_free()

## 注册当前唯一加速来源，后续卡牌自身推进冷却。
func _activate() -> bool:
	var runtime: CharacterSkillRuntime = _battle.game.character_skill_runtime # 卡槽不持有第二套计时器。
	if not runtime.set_card_recovery_boost(get_instance_id(), _battle, _bonus):
		return false
	_started = true
	var reduced: bool = Global.config_service.optional_rendering_disabled # 裁剪近镜装饰并保留真实的卡牌反馈。
	var painter := _context.outfit_id() == EquipmentCatalog.MIRO_ARTIST # 本次施法的水彩变体。
	_rain_material = ShaderMaterial.new()
	_rain_material.shader = load("res://shaders/adventure/city_life_pigment.gdshader") if painter else VEIL
	_rain_material.set_shader_parameter(&"fine_rain", not reduced)
	var veil := ColorRect.new() # 雨幕先于邮戳绘制，单独合成且放行鼠标。
	veil.mouse_filter = MOUSE_FILTER_IGNORE
	veil.color = Color(1.0, 1.0, 1.0, 0.02) # 雨光由片元输出决定，材质退回默认绘制时也保留棋盘可见。
	veil.material = _rain_material
	add_child(veil)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var art: Script = load("res://scripts/adventure/skills/city_life/miro_dance.gd") if painter else DanceArt # 两种画材读取相同的卡槽与减效选项。
	_art = art.new(_battle.game.card_slot_root, reduced)
	add_child(_art)
	Cue.play(self, "miro_rain_cards", -4.0)
	return true

## 结算或继续挑战时立即撤下雨幕，普通暂停只冻结雨幕和正式增益。
func _retire_if_inactive() -> bool:
	if _battle.is_active():
		return false
	hide()
	if not _started and _resolve.is_valid() and not is_queued_for_deletion():
		_resolve.call(Callable())
	queue_free()
	return true

## [param delta] 使用正常战斗时间；暂停不计入4～12秒。
func _process(delta: float) -> void:
	if _retire_if_inactive():
		return
	if not _started:
		return
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	var remaining: float = _duration - _age # 退雨和明示时长均按真实加速的剩余秒。
	var retreat: float = 1.0 - smoothstep(0.0, 0.64, remaining) # 雨光先在地面散开，再从头顶消失。
	_rain_material.set_shader_parameter(&"seconds", _age)
	_rain_material.set_shader_parameter(&"strength", smoothstep(0.0, 0.24, _age) * smoothstep(0.0, 0.47, remaining))
	_rain_material.set_shader_parameter(&"retreat", retreat)
	_art.paint(_age, _duration)

## 场景退出、到期均只撤销自己的增益。
func _exit_tree() -> void:
	if is_instance_valid(_battle.game) and is_instance_valid(_battle.game.character_skill_runtime):
		_battle.game.character_skill_runtime.clear_card_recovery_boost(get_instance_id())
