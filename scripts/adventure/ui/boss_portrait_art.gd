## 首领静态肖像的路径、取景及识别色；只收录小图，按当前展示对象读取。
extends RefCounted

## 同一战斗物种的独立图鉴形态沿用首阅编号。
const ReadIndex = preload("res://scripts/adventure/ui/almanac_read_index.gd")
## 首领首阶段显示名只读身份资料；列表不应为名称实例化战斗场景。
const BATTLE_TITLES := {
	CharacterRegistry.ZombieBossType.ZB002BlackGeneral: "黑将军",
	CharacterRegistry.ZombieBossType.ZB003WhiteDuke: "白爵士",
	ReadIndex.CITY_HEART: "白爵士 · 都市之心",
	CharacterRegistry.ZombieBossType.ZB004MingLantern: "明灯",
	CharacterRegistry.ZombieBossType.ZB005Savior: "救主",
	CharacterRegistry.ZombieBossType.ZB006Cailleach: "妇人",
	CharacterRegistry.ZombieBossType.ZB007SkyDuke: "苍穹公爵",
	CharacterRegistry.ZombieBossType.ZB008John: "约翰",
	CharacterRegistry.ZombieBossType.ZB009Joe: "乔",
	CharacterRegistry.ZombieBossType.ZB010ChouXiaoli: "丑小狸",
	CharacterRegistry.ZombieBossType.ZB011TimeLord: "你你你好？？",
}

## 返回 [param type_id] 的首阶段原文身份；旧版未收录首领由调用者回退原生图鉴。
static func battle_title_for(type_id: int) -> String:
	return BATTLE_TITLES.get(type_id, "")

## 首领稳定编号对应原生图鉴缩略图。
const PATHS := {
	CharacterRegistry.ZombieBossType.ZB001Doctor: "res://assets/reanim/Zombie_bossdriver_face2.png",
	CharacterRegistry.ZombieBossType.ZB002BlackGeneral: "res://assets/adventure/zombies/black_general/portrait.png",
	CharacterRegistry.ZombieBossType.ZB003WhiteDuke: "res://assets/adventure/zombies/white_duke/portrait.png",
	ReadIndex.CITY_HEART: "res://assets/adventure/zombies/white_duke/metropolis/rain_face.png",
	CharacterRegistry.ZombieBossType.ZB004MingLantern: "res://assets/adventure/zombies/ming_lantern/portrait.png",
	CharacterRegistry.ZombieBossType.ZB005Savior: "res://assets/adventure/zombies/savior/portrait.res",
	CharacterRegistry.ZombieBossType.ZB006Cailleach: "res://assets/adventure/zombies/cailleach/portrait.res",
	CharacterRegistry.ZombieBossType.ZB007SkyDuke: "res://assets/adventure/zombies/sky_duke/portrait.webp",
	CharacterRegistry.ZombieBossType.ZB008John: "res://assets/adventure/zombies/john/portrait.webp",
	CharacterRegistry.ZombieBossType.ZB009Joe: "res://assets/adventure/zombies/joe/portrait.webp",
	CharacterRegistry.ZombieBossType.ZB010ChouXiaoli: "res://assets/adventure/carnival/rush/livemask.webp",
	CharacterRegistry.ZombieBossType.ZB011TimeLord: "res://assets/adventure/zombies/clock_tower/portrait.png",
}

## 独立头像的源像素取景。按原画对准脸部或眼睛，去掉多余的透明留边。
const REGIONS: Dictionary[int, Rect2] = {
	CharacterRegistry.ZombieBossType.ZB002BlackGeneral: Rect2(8, 8, 176, 176),
	CharacterRegistry.ZombieBossType.ZB003WhiteDuke: Rect2(8, 8, 176, 176),
	CharacterRegistry.ZombieBossType.ZB004MingLantern: Rect2(22, 4, 128, 128),
	CharacterRegistry.ZombieBossType.ZB005Savior: Rect2(8, 10, 112, 112),
	CharacterRegistry.ZombieBossType.ZB006Cailleach: Rect2(21, 9, 138, 138),
	CharacterRegistry.ZombieBossType.ZB007SkyDuke: Rect2(0, 0, 120, 120),
	CharacterRegistry.ZombieBossType.ZB008John: Rect2(25, 37, 142, 142),
	CharacterRegistry.ZombieBossType.ZB009Joe: Rect2(38, 0, 110, 110),
	CharacterRegistry.ZombieBossType.ZB010ChouXiaoli: Rect2(0, 0, 312, 312),
	CharacterRegistry.ZombieBossType.ZB011TimeLord: Rect2(0, 0, 512, 512),
}
## 肖像暗衬、战斗血条和阶段刻印的角色点色。
const ACCENTS: Dictionary[int, Color] = {
	CharacterRegistry.ZombieBossType.ZB001Doctor: Color("b6af65"),
	CharacterRegistry.ZombieBossType.ZB002BlackGeneral: Color("d3a05d"),
	CharacterRegistry.ZombieBossType.ZB003WhiteDuke: Color("84b8c4"),
	ReadIndex.CITY_HEART: Color("80dfff"),
	CharacterRegistry.ZombieBossType.ZB004MingLantern: Color("909fee"),
	CharacterRegistry.ZombieBossType.ZB005Savior: Color("c88da9"),
	CharacterRegistry.ZombieBossType.ZB006Cailleach: Color("a5cbd9"),
	CharacterRegistry.ZombieBossType.ZB007SkyDuke: Color("79a4e5"),
	CharacterRegistry.ZombieBossType.ZB008John: Color("d18fd4"),
	CharacterRegistry.ZombieBossType.ZB009Joe: Color("83bfbc"),
	CharacterRegistry.ZombieBossType.ZB010ChouXiaoli: Color("ee3b74"),
	CharacterRegistry.ZombieBossType.ZB011TimeLord: Color("e7c693"),
}
## 未登记角色仍沿用同一铜色饰边。
const DEFAULT_ACCENT := Color("cfaa73")

## 返回 [param type_id] 的静态头像路径。未登记时返回空串。
static func path_for(type_id: int) -> String:
	return PATHS.get(type_id, "")

## 只读取 [param type_id] 的独立小图。未登记时由调用者使用已有的场景头像或占位。
static func texture_for(type_id: int) -> Texture2D:
	var path: String = path_for(type_id) # 与预览的异步批次共用资源身份。
	return load(path) as Texture2D if not path.is_empty() else null

## 返回 [param type_id] 的界面点色；未登记名称或阶段变化不会改变角色识别色。
static func accent_for(type_id: int) -> Color:
	return ACCENTS.get(type_id, DEFAULT_ACCENT)

## 返回 [param texture] 的实际取景。只有 [param type_id] 对应的原图适用手工裁切。
static func region_for(type_id: int, texture: Texture2D) -> Rect2:
	var full := Rect2(Vector2.ZERO, texture.get_size()) # 新头像或替换素材默认完整显示。
	var crop: Rect2 = REGIONS.get(type_id, Rect2()) # 裁切尺寸按已登记原画的像素定义。
	if texture.resource_path == path_for(type_id) and crop.has_area() and full.encloses(crop):
		return crop
	return full
