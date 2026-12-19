## 最后一张底片。真人退场后，摔坏的相机也能独立完成最后一次曝光和出片。
extends Node2D

## 摔到地面的那一帧才触发现场抢镜。
signal clicked
## 相机、闪光、竖版遗像与空相框。
var _props := load("res://assets/adventure/carnival/rush/negative.webp") as Texture2D
## 入镜、跌坐、摆姿势、收工。
var _actor := load("res://assets/adventure/carnival/rush/paparazzo.webp") as Texture2D
## 快门与灯丝。
const SNAP := preload("res://assets/adventure/carnival/rush/silver_salt.ogg")
## 相机碰地和相纸滑出的声音。
const PRINT := preload("res://assets/adventure/carnival/rush/last_print.ogg")
## 刚好够他看见镜头，把笑容收拾好。
const IMPACT := .405
## 道具时间，与宿主生命、冰冻和移动脱钩。
var _age := 0.0
## 相机的初始位置，随当时他有没有举起相机而变。
var _start := Vector2.ZERO
## 相机在地上翻面，最后才吐出一张相片。
var _box: Sprite2D
## 遗照单独举到脸前，不占用上方文字区。
var _portrait: Sprite2D
## 独立的倒地动画，不延误击杀统计。
var _sitter: Sprite2D

## [param actor] 交出当前拍摄机位。[param ready_to_shoot] 为真时相机从较高处掉下。
func drop(actor: Zombie000Base, ready_to_shoot: bool) -> void:
	var game: MainGameManager = Global.main_game # 结算已经接管时不要重启一轮摄影。
	if not is_instance_valid(game) or game._round_end_claimed or not game.is_ancestor_of(actor):
		free()
		return
	game.zombie_manager.add_child(self)
	global_transform = actor.global_transform
	z_as_relative = false
	z_index = 237
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_start = Vector2(-31,-89) if ready_to_shoot else Vector2(-26,-57)
	_sitter = _cell(_actor,12,4,140)
	_sitter.offset = Vector2(0,-136)
	_box = _cell(_props,0,1,52)
	_box.position = _start
	_portrait = _cell(_props,2,1,92)
	_portrait.hide()

## 在实体层挂一格 [param sheet]，由 [param frame_id] 和 [param rows] 规定切片，[param size] 是占用的像素宽。
func _cell(sheet: Texture2D, frame_id: int, rows: int, size: float) -> Sprite2D:
	var sprite := Sprite2D.new() # 基础大小取同一张图集的列距。
	sprite.texture = sheet
	sprite.hframes = 4
	sprite.vframes = rows
	sprite.frame = frame_id
	sprite.scale = Vector2.ONE*(4.0*size/sheet.get_width())
	add_child(sprite)
	return sprite

## [param delta] 按战斗时钟推进。最后两帧先认出镜头，摆好姿势，再倒下。
func _process(delta: float) -> void:
	var before := _age # 倍速跨过曝光点也只响一次快门。
	_age += delta
	var u := minf(1.0,_age/IMPACT) # 按同一时间曲线掷出相机和身体。
	_sitter.frame = 12 if _age<.132 else (13 if _age<.294 else (14 if _age<.672 else 15))
	_sitter.position = Vector2(11*smoothstep(.1,.32,_age),-15*sin(PI*minf(_age/.238,1.0)))
	if _sitter.frame==15:
		_sitter.position = Vector2(21,3)
	_box.position = _start.lerp(Vector2(-57,-17),u)+Vector2.UP*109*u*(1-u)
	_box.rotation = -.09-TAU*u
	if _age<IMPACT:
		return
	if before<IMPACT:
		clicked.emit()
		SoundManager.play_world_sfx(PRINT,self,global_position,-7.0,1.0,&"last_print",true,2)
		SoundManager.play_world_sfx(SNAP,self,global_position,-6.0,.92,&"portrait",true,2)
	var t := _age-IMPACT # 先看见闪光，随后相纸冲到脸前。
	_box.frame = 1 if t<.139 else 0
	_box.rotation = -.2 if t<.139 else -1.03
	_box.position.y -= 7*sin(PI*minf(1,t/.18))
	var lift := minf(1.0,t/.43) # 黑框停留一拍。
	_portrait.visible = t>.094
	_portrait.position = Vector2(-58,-27).lerp(Vector2(-8,-103),1.0-pow(1-lift,3))
	_portrait.rotation = -.117+.5*pow(1-lift,2)
	_portrait.scale = Vector2.ONE*(.072+.28*smoothstep(.20,.92,lift)+.043*sin(PI*lift))
	_portrait.modulate = Color.WHITE*(1.0+2.9*(1.0-smoothstep(.29,.86,lift)))
	_portrait.modulate.a = 1
	modulate.a = 1.0-smoothstep(.72,1.114,t)
	if t>1.114:
		queue_free()
