## 丑小狸的台下原画机。银幕与本体取同一格，换片和道具在同一足底坐标中曝光。
extends "res://scripts/adventure/carnival/performer.gd"

## 跳台、杂技和台下戏的摄影表。
const Marks := preload("res://scripts/character/zombie_boss/carnival/marks.gd")
## 当前帧的等身高（舞台像素），与本帧实际收腿后的高度分开。
var stature := 0.0
## 机位跟踪用的眼心，角色局部原画像素。
var eyes := Vector2.ZERO
## 画面左手的掌心，原画像素。
var palm := Vector2.ZERO
## 画面右手的掌心，原画像素。
var glove := Vector2.ZERO
## 表情与音素供延迟摄影机记录，休止使用原画或闭唇。
var mood := 0
## 当前音素，0 闭合。
var sound := 0
## 重音允许保留原画中的大开口。
var stressed := false
## 台下独有的原画随本体和重播镜头释放。
var reels := take_sheets(Marks.REELS)

## [param key] 先查台下动作，否则沿用台上动作。静帧也可随镜头改变 [param height]。
func body(key: StringName, height: float) -> void:
	stature = height
	if Marks.PEGS.has(key):
		var mark: Array = Marks.PEGS[key] # 棋盘出镜还须标记两边的手。
		fit(key,height,mark,reels[mark[0]])
		eyes = mark[7]
		palm = mark[8]
		glove = mark[9]
	else:
		super(key,height)
		var lip: Vector4 = Drawings.POSES[key][4] # 无握点的主持动作只取近似视线。
		eyes = offset + Vector2(lip.x,lip.y-0.035*height/unit) if lip.z>0.0 else Vector2(0,-0.81*height/unit)
		palm = Vector2(-0.23,-0.49)*height/unit
		glove = Vector2(0.23,-0.49)*height/unit

## 同一拍的 [param vowel]、[param expression]、[param accent] 连同表情记录给两侧摄影机。
func speak(vowel: int, expression: int, accent := false) -> void:
	sound = vowel
	mood = expression
	stressed = accent
	super(vowel,expression,accent)

## 拍摄 [param key]，靴底落在 [param feet]，等身高 [param height]。
## [param turn] 是弧度，[param shape] 是动作设计的挤压量。
func expose(key: StringName, feet: Vector2, height: float, turn := 0.0, shape := Vector2.ONE) -> void:
	body(key,height)
	position = feet
	rotation = turn
	scale = shape*unit
