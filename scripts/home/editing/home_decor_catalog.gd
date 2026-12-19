## 家园软装目录，提供纯数据给存档、装修和修改器。
extends RefCounted
class_name HomeDecorCatalog

## 可新摆放的物件上限，兼容旧档已摆的三个场景身份。
const MAX_ADDITIONS := 80
## 新档只持有这两件物品。数量包括库存中和已摆放的件数。
const STARTER_OWNED := {"starter_carton_open": 1, "starter_carton_sealed": 1}
## 已有存档可能引用的场景身份，未保存过的旧物件不会造出摆放记录。
const LEGACY_SLOTS := {
	"desk_chair": &"starter_desk_chair", "carton_open": &"starter_carton_open", "carton_sealed": &"starter_carton_sealed",
}
## 左侧编辑抽屉的分类。
const CATEGORIES := {&"wall": "墙纸", &"floor": "地板", &"furniture": "家具", &"light": "灯具"}
## 由正式家具模型渲染的透明图集，抽屉和百货各自在打开后持有贴图。
const ART_PATH := "res://assets/home/ui/decor/furniture_catalog.png"
## 单格边长（像素）及列数，与离线渲染器一致。
const ART_CELL := 192
const ART_COLUMNS := 6
## 新增物件共用一张较紧凑的图集，不重采样原家具的缩略图。
const COLLECTION_ART_PATH := "res://assets/home/ui/decor/furniture_collection.png"
const COLLECTION_ART_CELL := 128
const COLLECTION_ART_COLUMNS := 10
## 由导出工具解析正式模型尺寸和陈列配置。
const Collection = preload("res://scripts/home/editing/home_collection_catalog.gd")
## 特殊家具按模型顺序另存一行缩略图，原有两张目录图集无需重新烘焙。
const Workshop = preload("res://scripts/home/editing/home_workshop_catalog.gd")
## 工作台预览只在查看货架或已购库存时加载。
const WORKSHOP_ART_PATH := "res://assets/home/ui/decor/furniture_workshop.png"

## 模型的稳定身份及米制包络；原有台面数据继续作为承托面索引零。
const BASE_ASSETS := {
	&"starter_carton_open": {"name": "半开纸箱", "category": &"furniture", "size": Vector2(.67, .51), "height": .66, "definition": "starter_carton_open"},
	&"starter_carton_sealed": {"name": "封口纸箱", "category": &"furniture", "size": Vector2(.50, .42), "height": .35, "definition": "starter_carton_sealed"},
	&"starter_desk_chair": {"name": "电脑椅", "category": &"furniture", "size": Vector2(.85, .94), "height": 1.26, "definition": "starter_chair"},
	&"lounge_sofa": {"name": "软包沙发", "category": &"furniture", "size": Vector2(2.01, 0.95), "height": 0.89},
	&"lounge_coffee_table": {"name": "橡木茶几", "category": &"furniture", "size": Vector2(0.99, 0.66), "height": 0.516},
	&"lounge_rug": {"name": "客厅织毯", "category": &"furniture", "size": Vector2(2.17, 1.73), "height": 0.025, "rug": true},
	&"kitchen_counter": {"name": "厨房料理台", "category": &"furniture", "size": Vector2(0.66, 2.68), "height": 1.114},
	&"kitchen_dining_table": {"name": "双人餐桌", "category": &"furniture", "size": Vector2(1.2, 0.88), "height": 0.827},
	&"kitchen_bench": {"name": "餐厅长凳", "category": &"furniture", "size": Vector2(1.06, 0.34), "height": 0.505},
	&"kitchen_spice_rack": {"name": "调味置物架", "category": &"furniture", "size": Vector2(0.78, 0.31), "height": 1.59},
	&"bedroom_bed": {"name": "双人床", "category": &"furniture", "size": Vector2(1.53, 2.09), "height": 1.012},
	&"bedroom_nightstand": {"name": "床头柜", "category": &"furniture", "size": Vector2(0.72, 0.74), "height": 0.568, "top_height": .568, "top": Rect2(-.26, -.22, .52, .44)},
	&"bedroom_rug": {"name": "床边织毯", "category": &"furniture", "size": Vector2(0.61, 1.48), "height": 0.021, "rug": true},
	&"bathroom_tub": {"name": "搪瓷浴缸", "category": &"furniture", "size": Vector2(0.7, 1.68), "height": 0.76},
	&"bathroom_vanity": {"name": "洗手台", "category": &"furniture", "size": Vector2(0.65, 0.76), "height": 1.681},
	&"bathroom_toilet": {"name": "陶瓷坐便器", "category": &"furniture", "size": Vector2(0.48, 0.82), "height": 0.77},
	&"attic_desk": {"name": "阁楼书桌", "category": &"furniture", "size": Vector2(1.33, 0.87), "height": 0.742, "top_height": .694, "top": Rect2(.16, -.25, .44, .48)},
	&"attic_stool": {"name": "圆木凳", "category": &"furniture", "size": Vector2(0.54, 0.54), "height": 0.415},
	&"attic_chest": {"name": "橡木储物箱", "category": &"furniture", "size": Vector2(1.27, 0.8), "height": 0.505, "top_height": .505, "top": Rect2(-.50, -.25, 1., .50)},
	&"attic_rug": {"name": "阁楼方毯", "category": &"furniture", "size": Vector2(1.11, 1.11), "height": 0.023, "rug": true},
	&"harbor_floor_lamp": {"name": "落地灯", "category": &"light", "size": Vector2(.56, .56), "height": 1.69, "definition": "floor_lamp"},
	&"bedroom_table_lamp": {"name": "床头台灯", "category": &"light", "size": Vector2(0.26, 0.26), "height": 0.529, "tabletop": true},
	&"attic_table_lamp": {"name": "书桌台灯", "category": &"light", "size": Vector2(0.18, 0.18), "height": 0.391, "tabletop": true},
	&"ceramic_flower_pot": {"name": "花盆", "category": &"furniture", "size": Vector2(.58, .58), "height": .40, "definition": "ceramic_flower_pot", "group": "特殊家具"},
}
## 原目录序列先于新增陈列，既有货牌与存档身份保持稳定。
static var ASSETS: Dictionary = BASE_ASSETS.merged(Collection.ASSETS).merged(Workshop.ASSETS)
## 两种饰面分类都永久拥有原有项，存档只记录购买的替换项。
const DEFAULT_FINISH := "original"
## 可替换饰面的稳定身份、预览色、原图集色调与固定金币售价，原有项恢复导入材质。
const FINISHES := {
	"wall": {
		"original": {"name": "原有墙面", "swatch": Color("#d8ccb4")},
		"sea_glass": {"name": "海盐青", "swatch": Color("#9fbba7"), "tint": Color("#a6cbb6"), "kind": 0, "price": 18_000},
		"warm_sand": {"name": "暖砂米", "swatch": Color("#d6b290"), "tint": Color("#edd0ad"), "kind": 0, "price": 18_000},
	},
	"floor": {
		"original": {"name": "原有地面", "swatch": Color("#c3a681")},
		"honey_oak": {"name": "蜜色橡木", "swatch": Color("#ae8056"), "tint": Color("#dcc3a1"), "kind": 1, "price": 24_000},
		"sea_tile": {"name": "灰青瓷砖", "swatch": Color("#8aa5a2"), "tint": Color("#9cc0bb"), "kind": 2, "price": 24_000},
	},
}

## [param owned] 是已验证的替换饰面库存，查询 [param category] 中的 [param style] 是否可用。
## 目录内的原有项一直可用，未知身份始终返回 false。
static func owns_finish(owned: Dictionary, category: String, style: String) -> bool:
	var styles: Dictionary = FINISHES.get(category, {}) # 分类和样式须同时属于目录。
	return styles.has(style) and (style == DEFAULT_FINISH or style in owned.get(category, []))

## 用 [param atlas] 取出目录顺序 [param index] 对应的一格正式家具缩略图。
static func thumbnail(atlas: Texture2D, index: int) -> Texture2D:
	if atlas == null or index < 0 or index >= ASSETS.size():
		return null
	var image := AtlasTexture.new() # 卡片共用整张图集，只持有各自的采样范围。
	image.atlas = atlas
	var workshop := index >= BASE_ASSETS.size() + Collection.ASSETS.size() # 工作台与原始目录均使用大格。
	var collected := not workshop and index >= BASE_ASSETS.size() # 扩展图集的序列从第一件新增模型开始。
	var ordinal := index - BASE_ASSETS.size() if collected else index # 同页的零基序号。
	if workshop:
		ordinal -= BASE_ASSETS.size() + Collection.ASSETS.size()
	var columns := COLLECTION_ART_COLUMNS if collected else ART_COLUMNS # 每页的固定列数。
	var cell := COLLECTION_ART_CELL if collected else ART_CELL # 单格边长，单位为像素。
	image.region = Rect2(Vector2(ordinal % columns, floori(float(ordinal) / columns)) * cell, Vector2.ONE * cell)
	image.filter_clip = true
	return image

## 根据目录 [param index] 选择当前缩略图所用的底图。
static func art_path(index: int) -> String:
	if index >= BASE_ASSETS.size() + Collection.ASSETS.size():
		return WORKSHOP_ART_PATH
	return COLLECTION_ART_PATH if index >= BASE_ASSETS.size() else ART_PATH

## [param asset] 是否为可领取的稳定家具身份。
static func is_catalog_item(asset: StringName) -> bool:
	return ASSETS.has(asset)

## [param asset] 是否为有独立开关的灯具。
static func is_light(asset: StringName) -> bool:
	return ASSETS.get(asset, {}).get("category") == &"light"

## [param asset] 的米制 XZ 包络。未知内容没有可摆放占地。
static func size_of(asset: StringName) -> Vector2:
	return ASSETS[asset].size if ASSETS.has(asset) else Vector2.ZERO

## 统计 [param records] 中分配的新摆件身份，旧版本保留的三个身份另计。
static func additions(records: Array) -> int:
	var count := 0 # 新分配的已摆物件数。
	for record: Dictionary in records: # 旧场景身份只在已升级的存档出现。
		if not LEGACY_SLOTS.has(record.id):
			count += 1
	return count

## 按资产身份统计 [param records] 的已摆数量，用于库存扣减。
static func placed_counts(records: Array) -> Dictionary:
	var counts := {} # 字符串键以便与存档库存直接索引。
	for record: Dictionary in records: # 仅统计通过存档或场景验证的记录。
		counts[record.asset] = int(counts.get(record.asset, 0)) + 1
	return counts
