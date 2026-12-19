## 读原生大波提示的透明度、播放和暂停相位。字幕贴着卡槽下缘滑入，不遮挡中间种下的植物。
extends Control

## 本次预警所在的原始节点，原生波次时钟持续更新它的显隐与补间。
var source: TextureRect
## 跟着相机的水线底纹。
var banner: ShaderMaterial
## 已经过的预警秒数。
var seconds := 0.
## 与卡牌、菜单共用的珐琅图形。
const Enamel := preload("res://scripts/adventure/sunlit_stream/enamel.gd")

## 以 [param word] 为时间基准。在 [param last] 指示末波时使用短题和暖金色，水线倒影来自 [param grove]。
func install(word: TextureRect, last: bool, grove: Texture2D) -> void:
	source = word
	word.self_modulate.a = .0
	word.visibility_changed.connect(_sync)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var chinese := Global.localization.get_locale()=="zh_CN" # 直接运行采用玩家自己的语言。
	var line := "最 后 一 波" if last else "一大群僵尸即将来袭" # 控制原提示信息量。
	if not chinese:
		line = "Final wave" if last else "A huge wave of zombies is approaching!"
	size = Vector2(402. if last else (524. if chinese else 688.),91.)
	pivot_offset = size*.5
	position = Vector2(533.,143.)-pivot_offset
	var wash := ColorRect.new() # 拥有自身材质的水痕。
	wash.size = size
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner = ShaderMaterial.new()
	banner.shader = preload("res://shaders/adventure/sunlit_stream/tide.gdshader")
	banner.set_shader_parameter(&"extent",size.x)
	banner.set_shader_parameter(&"last",last)
	banner.set_shader_parameter(&"grove",grove)
	wash.material = banner
	add_child(wash)
	Enamel.make(self,Enamel.Kind.CREST)
	var glyph := Label.new() # 字与两侧水穗共同显示。
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph.add_theme_font_override("font",preload("res://assets/fonts/方正少儿_GBK.ttf"))
	glyph.add_theme_font_size_override("font_size",30 if last else (27 if chinese else 19))
	glyph.add_theme_color_override("font_color",Color("ffcc7e") if last else Color("fff3c6"))
	glyph.add_theme_color_override("font_outline_color",Color("063339"))
	glyph.add_theme_constant_override("outline_size",4)
	glyph.add_theme_color_override("font_shadow_color",Color("122626"))
	glyph.add_theme_constant_override("shadow_offset_y",2)
	glyph.text = line
	glyph.size = size
	add_child(glyph)
	_sync()

## 每次只在原提示出现时开始推进，不启动独立倒计时。
func _sync() -> void:
	seconds = .0
	modulate.a = .0
	visible = source.is_visible_in_tree()
	set_process(visible)

## [param delta] 与预警使用同一个游戏时间，快进、暂停和结束随原动画同步。
func _process(delta: float) -> void:
	seconds += delta
	var level := source.modulate.a # 不接管任何原生提示的时长。
	banner.set_shader_parameter(&"seconds",seconds)
	banner.set_shader_parameter(&"raised",smoothstep(0.,.83,level))
	modulate.a = level
	scale = Vector2.ONE*(1.+.083*clampf(source.scale.x-1.,0.,1.))
	position.y = 143.-pivot_offset.y-18.*(1.-level)
