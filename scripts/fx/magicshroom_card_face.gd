## 半透明雕刻牌与飞刀：真实弹体Body的纯视觉子树。共享烘焙纹理，轻微翻转不影响碰撞。
extends Node2D

const Rules = preload("res://scripts/adventure/research/magicshroom_rules.gd")
const Art = preload("res://scripts/fx/magicshroom_fx_art.gd")
## 牌面大小包含透明光缘；实体仍保留原生30×20碰撞框。
const FACE_WIDTH: float = 43.0
## 低频纹理翻面与连续视觉角度；子牌保留可辨识花色。
var _suit: int = Rules.Suit.PLAIN
var _orbiting: bool = false
var _age: float = 0.0
var _phase: float = 0.0
var _back: bool = false
var _face: Sprite2D
var _trail: Sprite2D

## [param value] 为冻结的真实花色，[param orbiting] 表示分裂牌。
func configure(value: int, orbiting: bool = false) -> void:
	_suit = value
	_orbiting = orbiting

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_phase = float(get_instance_id()%97)*0.064 # 只用于错开美术相位，不消费战斗随机数。
	_trail = Sprite2D.new()
	_trail.texture = Art.trail()
	_trail.position = Vector2(-22.0,0.0)
	_trail.scale = Vector2(49.0/256.0,13.0/128.0)
	_trail.modulate = Art.fade(Art.tint(_suit),0.50 if not _orbiting else 0.20)
	add_child(_trail)
	_face = Sprite2D.new()
	_face.texture = Art.card(_suit)
	add_child(_face)
	_face.scale = Vector2.ONE * (FACE_WIDTH/256.0)
	if _suit == Rules.Suit.KNIFE:
		_face.scale *= 1.10
		_trail.scale.x *= 1.3
		set_process(false) # 飞刀靠原生方向，不需要扑克牌翻面动画。

## [param delta] 为继承战场暂停的表现时钟；只写两个精灵的局部变换。
func _process(delta: float) -> void:
	_age += delta
	var angle: float = _age*(2.7 if _orbiting else 7.0)+_phase
	var flip: float = cos(angle)
	var width: float = FACE_WIDTH/256.0
	# 折射面在翻转处收窄，主花色显示优先；背面只在完整飞行时出现。
	var showing_back: bool = not _orbiting and flip < -0.74
	if showing_back != _back:
		_back = showing_back
		_face.texture = Art.card(_suit,_back)
	_face.scale = Vector2(width,width*(0.48+0.52*absf(flip)))
	_face.rotation = sin(angle)*0.15
	_trail.modulate.a = (0.34+0.12*absf(flip)) if not _orbiting else 0.16
