## 按战斗行分层的短命命中表现批次。没有逐命中节点、计时器或单独材质；高密度只合并重叠星屑。
extends Node2D

const Art = preload("res://scripts/fx/magicshroom_fx_art.gd")
const Rules = preload("res://scripts/adventure/research/magicshroom_rules.gd")
## 原版魔术命中音色保持一致。
const HIT_SOUND: AudioStream = preload("res://assets/adventure/plants/magicshroom/audio/impact.ogg")
## 完整命中与派生牌命中的可见时长。
const DURATION: float = 0.48
const CHILD_DURATION: float = 0.34
## 单层有界记录；饱和时优先保留非派生牌的可读反馈。
const LIMIT: int = 40

## 一次真实命中快照，不持有目标、母弹或来源对象。
class ImpactMark extends RefCounted:
	var point: Vector2
	var suit: int
	var heading: float
	var child: bool
	var age: float = 0.0
	var seed: float
	var weight: float = 1.0

## 仅绑定真实战场与其棋盘/轮次/阶段，不保存伤害上下文。
var _game: MainGameManager
var _board: BoardRuntime
var _round: int
var _phase: StagePhaseDefinition
var _marks: Array[ImpactMark] = []
var _clock: float = 0.0
var _sound_clock: float = -1.0

## [param game] 为实际战局；命中回调内只冻结数据，延迟挂载绘制层。
static func emit_hit(game: MainGameManager, point: Vector2, heading: float, suit: int, child: bool, depth: int) -> void:
	if not is_instance_valid(game) or not point.is_finite() or not is_instance_valid(game.bullets):
		return
	if DisplayServer.get_name() == "headless":
		return # 无图形的逻辑测试不分配视觉记录。
	_publish.call_deferred(weakref(game),game.board,game.curr_game_round,
		AdventureSession.get_active_phase(game.game_para),point,heading,suit,child,depth)

## 在当前真实棋盘中提交一次命中。所有命中标记集中在同一个深度层。
static func _publish(reference: WeakRef, board: BoardRuntime, round_id: int,
		phase: StagePhaseDefinition, point: Vector2, heading: float, suit: int, child: bool, depth: int) -> void:
	var game := reference.get_ref() as MainGameManager
	if not is_instance_valid(game) or game.is_queued_for_deletion() or game != Global.main_game 			or game.board != board or game.curr_game_round != round_id or AdventureSession.get_active_phase(game.game_para) != phase 			or not is_instance_valid(game.bullets):
		return
	var key := StringName("MagicImpacts_%d"%depth)
	var layer = game.bullets.get_node_or_null(NodePath(key))
	if is_instance_valid(layer) and not layer._same_battle():
		game.bullets.remove_child(layer)
		layer.queue_free()
		layer = null
	if layer == null:
		layer = load("res://scripts/fx/magicshroom_impact_layer.gd").new()
		layer.name = key
		layer._game = game
		layer._board = board
		layer._round = round_id
		layer._phase = phase
		layer.z_as_relative = false
		layer.z_index = clampi(depth,-4096,4096)
		game.bullets.add_child(layer)
		layer.top_level = true
		layer.global_transform = Transform2D.IDENTITY
	layer._append(point,heading,suit,child)

## 先检查重叠派生命中。合并仅影响星屑绘制与声音，不修改任意实伤事件。
func _append(point: Vector2, heading: float, suit: int, child: bool) -> void:
	if child:
		for index: int in range(_marks.size()-1,maxi(-1,_marks.size()-9),-1):
			var existing: ImpactMark = _marks[index]
			if existing.child and existing.suit == suit and existing.age <= 0.065 and existing.point.distance_squared_to(point) < 20.0*20.0:
				existing.weight = minf(1.35,existing.weight+0.1)
				return
	if _marks.size() >= LIMIT:
		var victim: int = 0 # 只丢弃最旧的表现记录，非战斗实体。
		for index: int in _marks.size():
			if _marks[index].child:
				victim = index
				break
		_marks.remove_at(victim)
	var mark := ImpactMark.new()
	mark.point = point
	mark.heading = heading
	mark.suit = suit
	mark.child = child
	mark.seed = fposmod(point.x*0.073+point.y*0.041+_clock*2.3,TAU)
	_marks.append(mark)
	if _clock-_sound_clock >= 0.045:
		_sound_clock = _clock
		SoundManager.play_world_sfx(HIT_SOUND, self, point, -10.0 if child else -6.0, 0.68 if child else 0.94, &"magicshroom_hit")
	set_process(true)
	queue_redraw()

func _same_battle() -> bool:
	return is_instance_valid(_game) and not _game.is_queued_for_deletion() and _game == Global.main_game 		and _game.board == _board and _game.curr_game_round == _round and AdventureSession.get_active_phase(_game.game_para) == _phase

## 视觉寿命随战斗阶段暂停；下一阶段直接丢弃旧记录。
func _process(delta: float) -> void:
	if not _same_battle():
		queue_free()
		return
	if not BattlePhasePolicy.execution_open(_game):
		return
	_clock += delta
	var write: int = 0
	for mark: ImpactMark in _marks:
		mark.age += delta
		if mark.age < (CHILD_DURATION if mark.child else DURATION):
			_marks[write] = mark
			write += 1
	_marks.resize(write)
	queue_redraw()
	if _marks.is_empty():
		set_process(false)

## [param texture] 与 [param at] 使用真实世界接触坐标；角度及尺度纯表现。
func _sprite(texture: Texture2D, at: Vector2, size: Vector2, angle: float, color: Color) -> void:
	draw_set_transform(at,angle)
	draw_texture_rect(texture,Rect2(-size*0.5,size),false,color)

func _draw() -> void:
	var dense: bool = _marks.size() > 20
	for mark: ImpactMark in _marks:
		var duration: float = CHILD_DURATION if mark.child else DURATION
		var t: float = clampf(mark.age/duration,0.0,1.0)
		var hue: Color = Art.tint(mark.suit)
		var scale_factor: float = 0.73 if mark.child else 1.0
		var rise: float = 1.0-pow(1.0-minf(1.0,t*4.2),3.0)
		var fade: float = (1.0-smoothstep(0.22,1.0,t))*minf(1.0,0.4+t*10.0)
		var size: float = (32.0+27.0*rise)*scale_factor*mark.weight
		# 第一拍为紧致光芯，避免大块白色遮住血条与棋盘。
		var flash: float = exp(-mark.age*18.0)*0.38
		if flash > 0.025:
			_sprite(Art.haze(),mark.point,Vector2.ONE*(size*0.86),0.0,Art.fade(hue,flash))
		# 第二拍为可辨识的完整心形、四芒星、方片或银色刃光。
		var tilt: float = mark.heading+0.15*sin(mark.seed) if mark.suit == Rules.Suit.KNIFE else 0.10*sin(mark.seed)
		_sprite(Art.impact(mark.suit),mark.point,Vector2.ONE*size,tilt,Art.fade(Color.WHITE,fade))
		if not dense and not mark.child and t < 0.45:
			var streak: Vector2 = Vector2.from_angle(mark.heading)*8.0
			_sprite(Art.trail(),mark.point-streak,Vector2(42.0,13.0)*scale_factor,mark.heading,Art.fade(hue,0.34*(1.0-t/0.45)))
		# 第三拍为错落大小的细小星屑，不使用方形粒子或实心圆饼。
		var count: int = 2 if dense or mark.child else 4
		for index: int in count:
			var angle: float = mark.seed+float(index)*TAU/float(count)+0.27*t
			var direction: Vector2 = Vector2.from_angle(angle)
			var distance: float = (12.0+23.0*(1.0-pow(1.0-t,2.0)))*scale_factor
			var at: Vector2 = mark.point+direction*distance
			var star_size: float = (13.0 if index%2==0 else 8.0)*scale_factor*(1.0-0.55*t)
			_sprite(Art.spark(),at,Vector2.ONE*star_size,angle*0.45,Art.fade(hue,fade*0.78))
	draw_set_transform(Vector2.ZERO)
