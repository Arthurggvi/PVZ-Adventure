## 指南使用实物印版与语义章节标记，纹理由当前可见书页持有。
extends RefCounted

## 现役乱流纹理的根目录。
const ROOT := "res://assets/rift/ui/"
## 基座示意卡的普通印面；升星前后的版式和稀有度一致。
const CARD_FACE := ROOT + "commerce/v3/handheld/cotton_face.webp"
## 图解里的实物身份对应现役素材；房间照片只代表房间。
const EXTRA := {
	"zombie":"res://assets/reanim/Zombie_head.png",
	"coin":"res://assets/adventure/ui/player/icons/coin_badge.png",
	"growth_agent":"res://assets/adventure/ui/items/consumables/growth_agent_lv1.png",
	"town":"res://assets/adventure/main_menu/v6/background/coastal_yard.png",
	"theme_camp":ROOT+"theme_photos/stage_2.webp",
	"theme_grave":ROOT+"theme_photos/stage_4.webp",
	"theme_snow":ROOT+"theme_photos/stage_103.webp",
	"rarity_epic":ROOT+"commerce/v3/handheld/violet_face.webp",
}
const PROPS := {
	"combat": "route/front_combat.webp",
	"elite": "route/front_elite.webp",
	"shop": "route/front_shop.webp",
	"blacksmith": "route/front_blacksmith.webp",
	"event": "route/front_event.webp",
	"boss": "route/back_elite.webp",
	"victory": "route/front_combat.webp",
	"defeat": "route/back_combat.webp",
	"book": "commerce/v3/handheld/cotton_cover.webp",
	"card_back": "commerce/v3/handheld/cotton_back.webp",
	"socket": "assembly_recess.webp",
	"rift": "launch/card.webp",
}
## 章节使用乱流现有的卡牌线描图标，与房间插画保持各自用途。
const CHAPTER_MARKS := ["damage", "link", "speed", "economy", "fire", "control", "defense", "special"]
## 未选中章节的深墨。
const INDEX_INK := Color("544732")
## 选中项与正文共用绿墨。
const ACTIVE_INK := Color("294637")

## 返回 [param key] 对应的正式实物或高分辨率基座立绘，缺图时沿用卡牌门面。
static func texture(key: String) -> Texture2D:
	if EXTRA.has(key):
		return load(str(EXTRA[key])) as Texture2D
	if key.begins_with("base_"):
		var portrait_path: String = ROOT + "portraits/" + key + ".webp" # 优先选择能放大阅读的立绘。
		if ResourceLoader.exists(portrait_path, "Texture2D"):
			return load(portrait_path) as Texture2D
	if PROPS.has(key):
		return load(ROOT + str(PROPS[key])) as Texture2D
	return RiftUiArt.texture(key)

## 用同一列图标和左对齐标题排版 [param tabs]；[param ribbon] 存在时保留其滑动选中态。
static func style_index(tabs: Array[Button], ribbon: Panel = null) -> void:
	var normal: StyleBoxFlat = _index_box(Color.TRANSPARENT, Color.TRANSPARENT) # 纸纹始终可见。
	var hover: StyleBoxFlat = _index_box(Color("c9ba90"), Color.TRANSPARENT) # 手柄和鼠标可辨的轻压反馈。
	var focus: StyleBoxFlat = _index_box(Color.TRANSPARENT, Color("6c7953")) # 键盘焦点区别于当前章节。
	if is_instance_valid(ribbon):
		ribbon.add_theme_stylebox_override("panel", _index_box(Color("bbb995"), Color("858767")))
	for index: int in tabs.size(): # 保持现有章节顺序和按钮热区。
		var tab: Button = tabs[index] # 目录已绑定正式导航操作。
		tab.icon = null
		tab.text = str(RiftTutorialLessons.CHAPTERS[index][0])
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.add_theme_stylebox_override("normal", normal)
		tab.add_theme_stylebox_override("hover", hover)
		tab.add_theme_stylebox_override("pressed", hover)
		tab.add_theme_stylebox_override("focus", focus)
		tab.add_theme_color_override("font_hover_color", ACTIVE_INK)
		tab.add_theme_color_override("font_focus_color", ACTIVE_INK)
		tab.add_theme_color_override("font_pressed_color", ACTIVE_INK)
		var glyph: RiftAssemblyGlyph = RiftAssemblyGlyph.icon(tab, CHAPTER_MARKS[index], 28) # 保留同尺寸的游戏内墨迹。
		glyph.name = "ChapterMark"
		glyph.position = Vector2(20, 13)
		glyph.size = Vector2(28, 28)

## 在 [param tabs] 中标出 [param selected]。没有书签节点时，[param use_ribbon] 为 false 并使用按钮底色。
static func select_chapter(tabs: Array[Button], selected: int, use_ribbon: bool = false) -> void:
	var normal: StyleBoxFlat = _index_box(Color.TRANSPARENT, Color.TRANSPARENT) # 无滑动书签版本的非选中底色。
	var active: StyleBoxFlat = _index_box(Color("bbb995"), Color("858767")) # 固定的当前章节纸签。
	for index: int in tabs.size(): # 同步章节文字与章标的颜色。
		var tab: Button = tabs[index] # 已排版的现有按钮。
		var ink: Color = ACTIVE_INK if index == selected else INDEX_INK # 保留足够的阅读对比度。
		tab.add_theme_color_override("font_color", ink)
		if not use_ribbon:
			tab.add_theme_stylebox_override("normal", active if index == selected else normal)
		var glyph: RiftAssemblyGlyph = tab.get_node("ChapterMark") as RiftAssemblyGlyph # 与标题同色的固定章标。
		glyph.tint = ink
		glyph.queue_redraw()

## [param paper] 纸签填色，[param edge] 轮廓色。各状态保持相同的文字留白。
static func _index_box(paper: Color, edge: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = RiftAssemblyTheme.flat(paper, edge, 5) # 复用乱流桌面的触控样式。
	style.content_margin_left = 68
	style.content_margin_right = 12
	return style
