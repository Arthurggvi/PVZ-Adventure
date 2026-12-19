## 全关卡共用的技能演出，只消费已提交的技能资源，不参与施放和计时。
extends Control

## 覆盖战斗特效，保留全局切场遮幕的上层优先级。
const CANVAS_LAYER: int = 91
## 斜幕与速度线共用材质，每场战斗只在首次施放时创建实例。
const BACKDROP_SHADER := preload("res://shaders/adventure/character_skill_cut_in.gdshader")
## 默认战场画布尺寸；宽高变化时立绘与标题一起等比缩放。
const DESIGN_SIZE := Vector2(1066.0, 600.0)
## 演出总长度，单位为实际秒。
const DURATION: float = 1.23
## 主幕保持完全展开直到该时间，随后启动技能的退场方式。
const EXIT_START: float = 0.89
## 原人物立绘的构图范围，在斜幕上下保留完整轮廓。
const PORTRAIT_RECT := Rect2(569.0, 32.0, 411.0, 530.0)
## 技能标题的构图范围，位于速度线较稀疏的幕心。
const TITLE_RECT := Rect2(107.0, 230.0, 401.0, 142.0)
## 纹章绕立绘上半部展开，在标题与画面边缘留有空间。
const EMBLEM_CENTER := Vector2(789.0, 280.0)
## 有专用幕布的演出提前移交给局部战场光影，留出落点蓄力的几帧。
const CUSTOM_EXIT_START: float = 0.78

## 当前演出的唯一时间轴，隐藏时没有逐帧更新。
var _timeline: Tween
## 每帧只更新切入边界、压暗和横向线条位移。
var _material: ShaderMaterial
## 只替换人物画层的逐帧动作，其他图层和时间轴仍由公共切入持有。
var _animation: Node2D
## 本次可选的前景着色器实例，立绘与标题共用时间参数。
var _foreground: ShaderMaterial
## 可选的背光纹章，使用与立绘相同的等比构图。
var _emblem: TextureRect
## 本次专用幕布与纹章使用的基色。
var _accent: Color
## 人物全身立绘。
var _portrait: TextureRect
## 原创技能标题字图。
var _title: TextureRect
## 旧资源缺少字图时，显示可读的实际技能名称。
var _name_fallback: Label
## 当前技能是否沿刀口裂开幕布。
var _blade_exit: bool = false
## 本局共用的起手音，暂停、结算或切换演出时停止。
var _cue: AudioStreamPlayer

## 建立全屏幕布与前景内容，所有层均放行输入。
func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_material = ShaderMaterial.new()
	_material.shader = BACKDROP_SHADER
	var backdrop := ColorRect.new() # 单层着色器同时绘制压暗、幕布和速度线。
	backdrop.material = _material
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_emblem = _add_image()
	_emblem.hide()
	_portrait = _add_image()
	_title = _add_image()
	_name_fallback = Label.new()
	_name_fallback.mouse_filter = MOUSE_FILTER_IGNORE
	_name_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_fallback.clip_text = true
	_name_fallback.add_theme_color_override("font_color", Color("eafaff"))
	_name_fallback.add_theme_color_override("font_outline_color", Color("102347"))
	_name_fallback.add_theme_constant_override("outline_size", 9)
	add_child(_name_fallback)
	_cue = AudioStreamPlayer.new()
	_cue.bus = SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.UI)
	_cue.volume_db = -4.0
	add_child(_cue)
	TreePauseManager.pause_factors_changed.connect(_on_pause_changed)
	Global.config_service.skill_cut_in_changed.connect(_on_setting_changed)
	hide()

## 创建保持纹理原比例的前景图层，尺寸完全由演出布局决定。
func _add_image() -> TextureRect:
	var picture := TextureRect.new() # 立绘和字图共用无输入的透明图层。
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(picture)
	return picture

## 播放 [param skill] 的立绘、技能名和切入转场；重复施放直接替换当前镜头。
func play(skill: CharacterSkillDefinition) -> void:
	stop()
	var backdrop: Shader = skill.cut_in_backdrop if skill.cut_in_backdrop != null else BACKDROP_SHADER # 有主题幕布时只切换材质的着色器。
	if _material.shader != backdrop:
		_material.shader = backdrop
	_emblem.texture = skill.cut_in_emblem
	_emblem.visible = _emblem.texture != null
	_portrait.texture = skill.cut_in_portrait if skill.cut_in_portrait != null else skill.icon
	if skill.cut_in_animation != null:
		_portrait.texture = null
		_animation = skill.cut_in_animation.new(skill)
		_portrait.add_child(_animation)
	_title.texture = skill.cut_in_title
	_title.visible = _title.texture != null
	_title.accessibility_name = skill.display_name
	_set_foreground(skill.cut_in_foreground)
	_name_fallback.visible = not _title.visible
	_name_fallback.text = skill.display_name
	_blade_exit = skill.cut_in_blade_exit
	_accent = skill.cut_in_accent
	_material.set_shader_parameter(&"accent", _accent)
	_render_frame(0.0)
	show()
	if skill.cut_in_sound != null:
		_cue.stream = skill.cut_in_sound
		_cue.play()
	_timeline = create_tween().set_ignore_time_scale(true)
	_timeline.tween_method(_render_frame, 0.0, DURATION, DURATION)
	_timeline.finished.connect(_finish)

## 把 [param shader] 同时应用到立绘和专用字图；空值还原普通前景。
func _set_foreground(shader: Shader) -> void:
	if shader == null:
		_foreground = null
	elif _foreground == null or _foreground.shader != shader:
		_foreground = ShaderMaterial.new()
		_foreground.shader = shader
	_portrait.material = _foreground
	_title.material = _foreground

## 取消残留画面；暂停、结算和下一次施放共用同一入口。
func stop() -> void:
	if _timeline != null:
		_timeline.kill()
	_cue.stop()
	_finish()

## 自然退场或打断时隐藏绘制，让下次施放从完整入场开始。
func _finish() -> void:
	_timeline = null
	if _animation != null:
		_animation.hide()
		_animation.queue_free()
		_animation = null
	hide()

## 运行期间关闭时立即清除正在播放的幕布与专属音效。
func _on_setting_changed(disabled: bool) -> void:
	if disabled:
		stop()

## 暂停立即让出战场画面，恢复战斗时不继续上一次切入。
func _on_pause_changed() -> void:
	if (visible or _cue.playing) and get_tree().paused:
		stop()

## [param elapsed] 为实际秒数；立绘、标题与运动线独立错峰进场，退场统一还原战场。
func _render_frame(elapsed: float) -> void:
	var custom: bool = _material.shader != BACKDROP_SHADER and _animation == null # 连续动作与普通立绘按同一节拍退场。
	var exit_start: float = CUSTOM_EXIT_START if custom else EXIT_START # 普通技能仍沿用默认节奏。
	var open: float = smoothstep(0.0, 0.31, elapsed) # 先揭幕再让立绘停稳。
	var close: float = smoothstep(exit_start, 1.15 if custom else DURATION, elapsed) # 收幕平滑加速并在最后一帧完全透明。
	var portrait_entry: float = ease(clampf((elapsed - 0.025) / 0.37, 0.0, 1.0), 0.24) # 立绘先冲入再强减速。
	var title_entry: float = ease(clampf((elapsed - 0.085) / 0.30, 0.0, 1.0), 0.26) # 标题稍晚从反方向进入。
	var drift: float = smoothstep(0.29, exit_start, elapsed) # 停留期间保留很轻的滑动。
	var line_travel: float = 1.15 * (1.0 - exp(-elapsed * 8.0)) + elapsed * 0.52 \
		+ pow(maxf(0.0, elapsed - exit_start) * 2.94, 2.1) # 两端掠过更快，中间保持可读。
	_material.set_shader_parameter(&"leading_edge", lerpf(1.36, -0.36, open))
	_material.set_shader_parameter(&"trailing_edge", 1.36 if _blade_exit else lerpf(1.36, -0.36, close))
	_material.set_shader_parameter(&"blade_exit", close if _blade_exit else 0.0)
	_material.set_shader_parameter(&"dim", open * (1.0 - close) * 0.65)
	_material.set_shader_parameter(&"travel", line_travel)
	if _foreground != null:
		_foreground.set_shader_parameter(&"elapsed", elapsed)
	var fit: float = minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y) # 横竖余量均保留人物比例。
	var origin: Vector2 = (size - DESIGN_SIZE * fit) * 0.5 # 以等比构图中心对齐当前视口。
	if _emblem.visible:
		_render_emblem(elapsed, close, origin, fit)
	var portrait_slide: float = lerpf(340.0, 0.0, portrait_entry) - drift * 12.0 + close * 288.0 # 从右掠入并甩出。
	var title_slide: float = lerpf(-290.0, 0.0, title_entry) + drift * 11.0 - close * 312.0 # 对向进出形成交叉动势。
	var blade_offset: float = close if _blade_exit else 0.0 # 刀口上下两半各自沿退场方向散开。
	var portrait_alpha: float = smoothstep(0.035, 0.21, elapsed) * (1.0 - close) # 人物轮廓先于主幕收净。
	var title_alpha: float = smoothstep(0.085, 0.235, elapsed) * (1.0 - close) # 等幕布有足够对比度才显字。
	var title: Control = _title if _title.visible else _name_fallback # 两种标题走相同坐标和动线。
	_portrait.position = origin + (PORTRAIT_RECT.position + Vector2(portrait_slide, -drift * 4.0 - blade_offset * 112.0)) * fit
	_portrait.size = PORTRAIT_RECT.size * fit
	if _animation is CanvasGroup:
		# 分层角色先合成后淡出，防止领口透过脸、袖子透过手掌。
		_portrait.modulate.a = 1.0
		_animation.self_modulate.a = portrait_alpha
	else:
		_portrait.modulate.a = portrait_alpha
	if _animation != null:
		_animation.render_frame(elapsed, _portrait.size)
	title.position = origin + (TITLE_RECT.position + Vector2(title_slide, blade_offset * 88.0)) * fit
	title.size = TITLE_RECT.size * fit
	title.pivot_offset = TITLE_RECT.size * fit * 0.5
	title.scale = Vector2(1.0 + blade_offset * 0.18, 1.0 - blade_offset * 0.66)
	title.modulate.a = title_alpha
	if _name_fallback.visible:
		var font_size: int = maxi(1, roundi(fit * 75.0)) # 未绘制专用字图时仍维持标题层级。
		if _name_fallback.get_theme_font_size("font_size") != font_size:
			_name_fallback.add_theme_font_size_override("font_size", font_size)

## 在 [param origin] 缩放 [param fit] 的画幅里，按 [param elapsed] 错峰展开背光纹章。
## [param close] 让纹章与立绘共同撤出，并在幕布之后完全隐去。
func _render_emblem(elapsed: float, close: float, origin: Vector2, fit: float) -> void:
	var rise: float = smoothstep(0.035, 0.43, elapsed) # 立绘先被描亮，纹章再于肩侧张开。
	var spread: float = lerpf(284.0, 544.0, rise) + close * 72.0 # 收幕变成一次向外释光。
	var center: Vector2 = EMBLEM_CENTER + Vector2((1.0 - rise) * 98.0 + close * 181.0, (1.0 - rise) * 12.0) # 稳定时落在立绘背后。
	var tint: Color = _accent.lerp(Color.WHITE, 0.52) # 用淡色保留线条细节。
	_emblem.size = Vector2.ONE * spread * fit
	_emblem.position = origin + center * fit - _emblem.size * 0.5
	_emblem.pivot_offset = _emblem.size * 0.5
	_emblem.rotation = lerpf(-0.29, 0.05, rise) + 0.09 * elapsed - close * 0.22
	_emblem.modulate = Color(tint, rise * 0.82 * (1.0 - close))
