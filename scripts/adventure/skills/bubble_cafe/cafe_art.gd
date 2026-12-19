## 泡泡的咖啡厅演出。技能名、效果、等级曲线和原来的标题字形全部取自本体。
extends RefCounted

## 原透明立绘只留给切入的玻璃气泡取样，横版场景由角色页单独加载。
const PORTRAIT := preload("res://assets/adventure/ui/player/portraits/bubble_cafe_waiter.png")
## 三列两行，最后一枚是玻璃海茶室的贝壳船锚标记。
const BADGES := preload("res://assets/adventure/ui/player/skill_previews/bubble_cafe.webp")
## 仅稳定技能标识决定取景，避免锁住部分技能后图标错位。
const SLOTS := {
	&"glass_sea_diver_tidal_shock": Vector2i(0, 0),
	&"bubble_pressure_pulse": Vector2i(1, 0),
	&"bubble_dive_supplies": Vector2i(2, 0),
	&"bubble_reserve_tank": Vector2i(0, 1),
	&"bubble_tidal_echo": Vector2i(1, 1),
}
## 茶浪、茶匙和瓷壶各自在切入金边上保留一抹识别色。
const ACCENTS := [Color("ffb34f"), Color("5cf0cf"), Color("ff7942")]
## 右侧人物画层的提壶、斟茶与收壶动作，沿用公共切入时间轴。
const POUR_ANIMATION := preload("res://scripts/adventure/skills/bubble_cafe/pour.gd")
## 玻璃海茶室仅在原切入斜幕内显现。
const SALON := preload("res://assets/adventure/environment_fx/bubble_cafe/salon.webp")
## 沿用原版速度线、双边和进退方向的茶室幕布。
const CURTAIN := preload("res://shaders/adventure/bubble_cafe/salon.gdshader")
## 同款标题字形的琥珀镀色。
const GLAZE := preload("res://shaders/adventure/bubble_cafe/glaze.gdshader")
## 瓷盖轻触和斟茶的声音，随公用切入一起暂停、打断。
const POUR := preload("res://assets/adventure/environment_fx/bubble_cafe/pour.wav")

## 读取 [param id] 对应的图标，不复制整张图集。
static func icon_for(id: StringName) -> AtlasTexture:
	var icon := AtlasTexture.new() # 预留四周的透明边缘，防止缩放采到相邻图框。
	icon.atlas = BADGES
	icon.region = Rect2(Vector2(SLOTS[id]) * 256.0 + Vector2.ONE * 10.0, Vector2.ONE * 236.0)
	icon.filter_clip = true
	return icon

## 返回 [param source] 的时装演出副本，不改写共享技能或其效果资源。
static func dress(source: CharacterSkillDefinition) -> CharacterSkillDefinition:
	var result := source.duplicate() as CharacterSkillDefinition # 战斗和界面各自持有只读美术引用。
	result.icon = icon_for(source.id)
	result.cut_in_portrait = PORTRAIT
	result.cut_in_accent = ACCENTS[SLOTS[source.id].x]
	result.cut_in_animation = POUR_ANIMATION
	result.cut_in_foreground = GLAZE
	if CURTAIN.get_default_texture_parameter(&"salon") == null:
		CURTAIN.set_default_texture_parameter(&"salon", SALON)
		CURTAIN.set_default_texture_parameter(&"badges", BADGES)
	result.cut_in_backdrop = CURTAIN
	result.cut_in_sound = POUR
	return result
