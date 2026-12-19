## 魔术舞台事件：保留唯一落帽揭幕时钟，纯纹理演出与战斗召唤凭据分离。
extends Node2D

const Art = preload("res://scripts/fx/magicshroom_fx_art.gd")
enum Style { DEAD, HAT, LAUGH, VANISH }
## 已冻结战局、实际格距、原始脚点和一次性揭幕回调。
var _shot: RepeaterShotContext
var _style: int
var _pitch: Vector2
var _at: Vector2
var _reveal: Callable
var _age: float = 0.0
## 严格保持原定的0.65秒落地召唤及1.45秒生命周期。
const REVEAL_SECONDS: float = 0.65
const TOTAL_SECONDS: float = 1.45

## [param shot] 已冻结来源；[param at] 为实际敌人脚点；[param reveal] 只在落地时消费。
static func spawn(shot: RepeaterShotContext, at: Vector2, lane: int, style: int,
		reveal: Callable = Callable()) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var stage = load("res://scripts/fx/magicshroom_stage_effect.gd").new()
	stage._shot = shot
	stage._style = style
	stage._pitch = shot.pitch_at(at,lane)
	stage._at = at
	stage._reveal = reveal
	shot.game.bombs.add_child(stage)
	stage.global_position = at
	stage.z_index = lane*50+48
	stage.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

## 保持原来的阶段、一次性兑现与过期逻辑，视觉演出绝不加速或延迟召唤。
func _physics_process(delta: float) -> void:
	if _shot == null or not _shot.is_active():
		queue_free()
		return
	if not BattlePhasePolicy.execution_open(_shot.game):
		return
	_age += delta
	if _age >= REVEAL_SECONDS and _reveal.is_valid():
		var action: Callable = _reveal
		_reveal = Callable()
		action.call()
	if _age >= TOTAL_SECONDS:
		queue_free()
		return
	queue_redraw()

## [param texture] 在局部舞台坐标绘制烘焙材质；不修改实际碰撞或生成位置。
func _sprite(texture: Texture2D, at: Vector2, size: Vector2, angle: float, color: Color) -> void:
	draw_set_transform(at,angle)
	draw_texture_rect(texture,Rect2(-size*0.5,size),false,color)

func _draw() -> void:
	var unit: float = clampf(_pitch.x/75.0,0.55,2.0)
	var land: float = clampf(_age/REVEAL_SECONDS,0.0,1.0)
	var hue: Color = Color("#e4c2ff") if _style == Style.HAT else (Color("#ec98b3") if _style == Style.DEAD else Color("#ffd693"))
	if _style == Style.HAT and _age < 1.08:
		var fall: float = land*land*(0.62+0.38*land)
		var height: float = _pitch.y*1.85*(1.0-fall)
		var reveal: float = smoothstep(REVEAL_SECONDS+0.06,1.08,_age)
		var pulse: float = exp(-absf(_age-REVEAL_SECONDS)*19.0)
		# 影子和落点仪式双环跟随真实脚点，不随空中的帽子漂移。
		_sprite(Art.haze(),Vector2(0,4.0*unit),Vector2(88,26)*unit,0.0,Art.fade(Color("#21102d"),0.28+0.19*land))
		_sprite(Art.ring(),Vector2(0,0),Vector2(105,32)*unit*(0.74+0.26*land),0.0,Art.fade(hue,(0.40+0.36*pulse)*(1.0-reveal)))
		var bounce: float = sin(maxf(0.0,_age-REVEAL_SECONDS)*24.0)*exp(-maxf(0.0,_age-REVEAL_SECONDS)*12.0)
		var hat_size := Vector2(144,144)*unit*Vector2(1.0+0.09*pulse,1.0-0.08*pulse)
		var crown: Vector2 = Vector2(0,-height-hat_size.y*0.37-7.0*unit*bounce)
		if land < 0.98:
			_sprite(Art.trail(),crown+Vector2(0,-hat_size.y*0.32),Vector2(66,19)*unit,-PI/2.0,Art.fade(hue,0.28*land))
		_sprite(Art.hat(),crown,hat_size,0.10*sin((1.0-land)*PI),Art.fade(Color.WHITE,1.0-reveal))
	var begin: float = REVEAL_SECONDS if _style == Style.HAT else 0.0
	var t: float = clampf((_age-begin)/0.79,0.0,1.0)
	if _age < begin or t >= 1.0:
		draw_set_transform(Vector2.ZERO)
		return
	var ease: float = 1.0-pow(1.0-t,3.0)
	var opacity: float = (1.0-smoothstep(0.30,1.0,t))*minf(1.0,0.34+10.0*t)
	var center := Vector2(0,-_pitch.y*0.40)
	# 地面魔术环与体积柔光先亮，随后以折射雕刻星芒揭幕。
	var ring_size: Vector2 = Vector2(78,34)*unit*(0.55+ease*1.18)
	_sprite(Art.ring(),Vector2(0,0),ring_size,0.0,Art.fade(hue,opacity*0.72))
	_sprite(Art.haze(),center,Vector2.ONE*(96.0*unit*(0.5+ease)),0.0,Art.fade(hue,0.28*opacity))
	var suit: int = _style_suit()
	var glyph_size: float = (42.0+55.0*ease)*unit
	_sprite(Art.impact(suit),center,Vector2.ONE*glyph_size,-0.09*sin(t*TAU),Art.fade(Color.WHITE,opacity*0.85))
	# 雕刻细星点在明亮爆点后向外疏散，前后大小差异明确。
	for index: int in 9:
		var angle: float = TAU*float(index)/9.0+0.38+0.22*t
		var vector: Vector2 = Vector2.from_angle(angle)
		var radius: Vector2 = Vector2(_pitch.x*0.95,_pitch.y*0.68)*(0.22+0.90*ease)
		var point: Vector2 = center+vector*radius+Vector2(0,-15*unit*t)
		var star: float = (16.0 if index%3==0 else 9.0)*unit*(1.0-0.55*t)
		_sprite(Art.spark(),point,Vector2.ONE*star,angle*0.25,Art.fade(hue,opacity*0.88))
	draw_set_transform(Vector2.ZERO)

## 三种戏法保留各自辨识色：死尸冷紫黑桃、帽子紫金星芒、转换暖金方片。
func _style_suit() -> int:
	if _style in [Style.DEAD, Style.VANISH]:
		return 4
	return 0 if _style == Style.HAT else 3
