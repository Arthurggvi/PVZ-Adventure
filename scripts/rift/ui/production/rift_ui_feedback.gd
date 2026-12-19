## 乱流场景局部的动效及声音反馈。仅消费真实交互/结算，不修改Run。
extends Node
class_name RiftUiFeedback

const NODE_NAME: String="RiftUiFeedback"
const SOUND_ROOT: String="res://assets/rift/ui/sfx/"
const DURATIONS: Dictionary={"tap":0.08,"page":0.14,"card":0.16,"socket":0.20,"coin":0.24,"forge":0.30,"book":0.24,"growth":0.32,"trial":0.26,"victory":0.58,"defeat":0.55,"error":0.18,"deploy":0.14,"launch_touch":0.12,"launch_tension":0.80,"launch_release":0.23,"launch_tear":0.30,"launch_extract":0.85,"launch_air":0.70}
var _voice: AudioStreamPlayer
var _last: String=""
var _last_ms: int=-1000

## 场景拥有唯一反馈播放器；不跨场景持有声音资源。
static func attach(host: Node) -> RiftUiFeedback:
	var existing:=host.get_node_or_null(NODE_NAME) as RiftUiFeedback
	if existing!=null:
		return existing
	var fx:=RiftUiFeedback.new()
	fx.name=NODE_NAME
	fx.process_mode=Node.PROCESS_MODE_ALWAYS
	host.add_child(fx)
	fx._voice=AudioStreamPlayer.new()
	fx._voice.bus=&"SFX"
	fx._voice.volume_db=-5.0
	fx.add_child(fx._voice)
	fx._voice.finished.connect(func(): fx._voice.stream=null)
	return fx

## 从当前可见控件向上寻找局部服务；无宿主（无头单测等）不发声。
static func find_for(node: Node) -> RiftUiFeedback:
	var cursor: Node=node
	while is_instance_valid(cursor):
		var fx:=cursor.get_node_or_null(NODE_NAME) as RiftUiFeedback
		if fx!=null:
			return fx
		cursor=cursor.get_parent()
	return null

## 真实业务成功音覆盖普通点击音；防止连续操作产生叠音或高频嘈杂。
static func cue(node: Node,key: String) -> void:
	var fx:=find_for(node)
	if fx!=null:
		fx._play(key)

## Stop only this scene-local voice; never change the global audio bus.
func stop_active() -> void:
	if is_instance_valid(_voice):
		_voice.stop()
		_voice.stream=null

func _play(key: String) -> void:
	if not DURATIONS.has(key) or not is_instance_valid(_voice):
		return
	var now: int=Time.get_ticks_msec()
	if key==_last and now-_last_ms<65:
		return
	var path: String=SOUND_ROOT+key+".ogg"
	if not ResourceLoader.exists(path,"AudioStream"):
		return
	var stream:=load(path) as AudioStream
	if stream==null:
		return
	_voice.stop()
	_voice.stream=stream
	_voice.play()
	_last=key
	_last_ms=now

## 节点级一次性 Tween：替换先前动画、无_process、脱树自动销毁。
static func _tween(target: Control,key: String) -> Tween:
	var old: Variant=target.get_meta(key,null) if target.has_meta(key) else null
	if old is Tween and old.is_valid():
		old.kill()
	var tween:=target.create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	target.set_meta(key,tween)
	return tween

## 普通页、分页和交易选择页统一短淡入；不遮挡或延迟真实点击。
static func reveal(target: Control,duration: float=0.15) -> void:
	if not target.is_inside_tree():
		return
	target.modulate.a=0.68
	_tween(target,"rift_reveal").tween_property(target,"modulate:a",1.0,duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## 控件外观与实际输入分离；只改变自身颜色和卡面内层的垂直偏移。
static func bind_button(button: Button,visual: Control=null,click: String="tap") -> void:
	button.mouse_entered.connect(func(): _button_state(button,visual,1.045,-3.0,0.10))
	button.mouse_exited.connect(func(): _button_state(button,visual,1.0,0.0,0.12))
	button.button_down.connect(func(): _button_state(button,visual,0.88,2.0,0.055))
	button.button_up.connect(func(): _button_state(button,visual,1.0,0.0,0.10))
	button.pressed.connect(func(): cue(button,click))

static func _button_state(button: Button,visual: Control,value: float,lift: float,seconds: float) -> void:
	if button.disabled or not button.is_inside_tree():
		return
	var tween:=_tween(button,"rift_button_motion").set_parallel(true)
	tween.tween_property(button,"self_modulate",Color(value,value,value,1.0),seconds)
	if is_instance_valid(visual):
		var inset: float=float(visual.get_meta("rift_base_top",0.0))
		tween.tween_property(visual,"offset_top",inset+lift,seconds)
		tween.tween_property(visual,"offset_bottom",inset+lift,seconds)

## 只翻入当前真实路线卡的内容层；布局与点击热区固定。
static func route_card(visual: Control,index: int) -> void:
	if not visual.is_inside_tree():
		return
	visual.modulate.a=0.35
	visual.scale.x=0.82
	visual.pivot_offset=visual.size*0.5
	var tween:=_tween(visual,"rift_route_reveal").set_parallel(true)
	tween.tween_property(visual,"scale:x",1.0,0.18).set_delay(minf(index*0.035,0.09)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(visual,"modulate:a",1.0,0.15).set_delay(minf(index*0.035,0.09))

## 装配/部署的真实结果脉冲；不重复创建遮罩或粒子。
static func pulse(target: Control,positive: bool=true) -> void:
	if not target.is_inside_tree():
		return
	target.modulate=Color(1.16,1.11,0.86) if positive else Color(1.0,0.72,0.66)
	_tween(target,"rift_pulse").tween_property(target,"modulate",Color.WHITE,0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## [param command] 已提交玩家操作身份；失败只能走 error。
static func transaction_cue(command: String) -> String:
	match command:
		"equip": return "socket"
		"buy","sell_card","sell_book","refresh","order": return "coin"
		"upgrade","fusion","extract","reroll","accept_reroll","keep_affix": return "forge"
		"enchant","upgrade_book","upgrade_affix","pick_book": return "book"
		"level","pick_star": return "growth"
		"trial": return "trial"
		"select","theme","leave","continue","create","restart": return "card"
	return "page"
