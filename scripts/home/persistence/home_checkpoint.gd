## 家园独立存档协议。扩建、库存、种植、工作台与摆放使用可校验的 JSON 值。
extends RefCounted
class_name HomeCheckpoint

## 自第三版起家具具有独立库存及台面承载关系。
const STOCK_VERSION := 3
## 自第四版起存储已购买房间与当前施工。
const EXPANSION_VERSION := 4
## 自第五版起通过已摆花盆身份存储作物，并保存独立种子库存。
const PLANTING_VERSION := 5
## 自第六版起为每株作物记录上次成功浇水的时刻。
const WATERING_VERSION := 6
## 自第七版起保存墙纸与地板的永久购买权。
const FINISH_OWNERSHIP_VERSION := 7
## 第八版使用 5cm 整数格点及稳定承托面编号。
const PLACEMENT_VERSION := 8
## 独立家园版本，旧档整数坐标按精确倍率迁移。
const GEOMETRY_VERSION := 9
## 第十版引入空间与撤销协议。
const SPACE_VERSION := 10
## 第十一版按家具实例记录已投入且尚未领取的批次。
const WORKSHOP_VERSION := 11
## 第十二版记录一次性购买的家园靶场，不占用房间或家具格。
const RANGE_VERSION := 12
## 当前独立家园版本。
const VERSION := RANGE_VERSION
## 工时和允许的产物由工作台规则统一决定。
const Workshop = preload("res://scripts/home/persistence/home_workshop.gd")
## 空间协议迁移与持久旧布局保护。
const PlacementMigration = preload("res://scripts/home/persistence/home_placement_migration.gd")
## 保留首版种植锚点数量。
const INITIAL_PLOTS := 4
## 第二版开放购买的目录件，其余旧物件使用场景保留的身份。
const V2_CATALOG := [&"starter_carton_sealed", &"harbor_floor_lamp"]
## 采收日使用可按字符串排序的规范公历日期。
const Calendar := preload("res://scripts/time/calendar_date.gd")

## [param now] 为已提交统一逻辑时间的 UTC 秒。初始饰面仅含隐式的两项原有选项。
static func create(now: int) -> Dictionary:
	if now <= 0:
		return {}
	return {"version": VERSION, "created_at": now, "plots": {}, "seeds": {}, "furniture": [], "resident_id": "", "next_uid": 1,
			"finishes": {}, "finish_owned": {}, "owned": HomeDecorCatalog.STARTER_OWNED.duplicate(), "unlocked": [],
			"construction": {}, "market": {}, "dark_lamps": {}, "legacy_placement": {}, "work_orders": {}, "range_unlocked": false}

## [param raw] 为 JSON 纯数据。旧档保留主动摆放的位置，损坏或未知版本返回空字典。
static func decode(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.is_empty() or not _integer_between(raw.get("version"), 1, VERSION) \
			or not _positive_integer(raw.get("created_at")) or not _positive_integer(raw.get("next_uid")):
		return {}
	var version := int(raw.version) # JSON 载入后版本号可能为浮点数。
	if not raw.get("furniture") is Array or not raw.get("resident_id") is String:
		return {}
	if not raw.resident_id.is_empty() or (version == 1 and not raw.furniture.is_empty()):
		return {}
	if version < PLANTING_VERSION and (not raw.get("plots") is Array or not raw.plots.is_empty()):
		return {}
	var finishes: Variant = raw.get("finishes", {}) if version == 1 else raw.get("finishes") # 第一版未保存饰面。
	if not finishes is Dictionary or (version == 1 and not finishes.is_empty()) or not _valid_finishes(finishes):
		return {}
	if raw.furniture.size() > HomeDecorCatalog.MAX_ADDITIONS + HomeDecorCatalog.LEGACY_SLOTS.size():
		return {}
	var normalized: Dictionary = raw.duplicate(true) # 保持快照与主档隔离。
	var opened: Variant = raw.get("range_unlocked", false) if version < RANGE_VERSION else raw.get("range_unlocked") # 旧档从未购买。
	if not opened is bool or (version < RANGE_VERSION and opened):
		return {}
	normalized["range_unlocked"] = opened
	normalized.version = VERSION
	normalized.created_at = int(raw.created_at)
	normalized.next_uid = int(raw.next_uid)
	normalized["finishes"] = finishes.duplicate(true)
	if not _normalize_finish_ownership(normalized, version):
		return {}
	var seen := {} # 每个已摆身份唯一，并记录资产供作物绑定校验。
	for record: Variant in normalized.furniture: # 转为独立的稳定格点记录。
		if not _normalize_record(record, normalized.next_uid, version) or seen.has(record.id):
			return {}
		seen[record.id] = record.asset
	var dark_lamps: Variant = normalized.get("dark_lamps", {}) # 旧档维持灯具原有通电状态。
	if not dark_lamps is Dictionary or not _valid_dark_lamps(dark_lamps, seen):
		return {}
	normalized["dark_lamps"] = dark_lamps
	if HomeDecorCatalog.additions(normalized.furniture) > HomeDecorCatalog.MAX_ADDITIONS:
		return {}
	var owned: Variant = normalized.get("owned") if version >= STOCK_VERSION else _restore_legacy_stock(normalized.furniture) # 库存含已摆件。
	if not owned is Dictionary or not _valid_stock(owned, normalized.furniture):
		return {}
	normalized["owned"] = owned
	var sales: Variant = normalized.get("market", {}) # 缺失字段的旧档从未在家具百货成交。
	if not HomeMarket.valid_sales(sales):
		return {}
	normalized["market"] = sales
	if not _normalize_orders(normalized, version, seen):
		return {}
	if not _normalize_expansion(normalized, version) or not _normalize_planting(normalized, version, seen):
		return {}
	if not PlacementMigration.normalize(normalized, version):
		return {}
	return normalized

## [param snapshot] 中每笔制作必须绑定 [param placed] 内仍在场的工作台，旧 [param version] 没有制作进度。
static func _normalize_orders(snapshot: Dictionary, version: int, placed: Dictionary) -> bool:
	var orders: Variant = snapshot.get("work_orders", {}) if version < WORKSHOP_VERSION else snapshot.get("work_orders") # 旧档仅允许空字典。
	if not orders is Dictionary or (version < WORKSHOP_VERSION and not orders.is_empty()) or orders.size() > placed.size():
		return false
	for id: Variant in orders: # 家具移动和转向保留身份，收起或替换机器不能遗留制作记录。
		var job: Variant = orders[id] # 不存可被缩短的结束时间，工时由配方推导。
		if not id is String or not job is Dictionary or job.size() != 2 or not job.get("output") is String \
				or not Workshop.valid_output(StringName(placed.get(id, "")), job.output) \
				or not _integer_between(job.get("started_at"), snapshot.created_at, PlantCardInstance.MAX_JSON_INTEGER - Workshop.duration_for(job.output)):
			return false
		job.started_at = int(job.started_at)
	snapshot["work_orders"] = orders
	return true

## [param dark_lamps] 只登记关灯的实例。[param placed] 将实际摆件身份映射到对应资产。
static func _valid_dark_lamps(dark_lamps: Dictionary, placed: Dictionary) -> bool:
	for id: Variant in dark_lamps: # 普通家具、尚未摆放的灯和无效状态都不能写入。
		if not id is String or not dark_lamps[id] is bool or not dark_lamps[id] \
				or not HomeDecorCatalog.is_light(StringName(placed.get(id, ""))):
			return false
	return true

## 校验 [param record] 的家具记录。[param next_uid] 必须大于已分配身份，[param version] 控制旧档迁移。
static func _normalize_record(record: Variant, next_uid: int, version: int) -> bool:
	if not record is Dictionary or not record.get("id") is String or not record.get("asset") is String \
			or not record.get("room") is String or not HomeStarterLayout.ROOM_NAMES.has(StringName(record.room)):
		return false
	var asset := StringName(record.asset) # 玩家只能摆放属于目录的资源。
	if not HomeDecorCatalog.is_catalog_item(asset):
		return false
	if HomeDecorCatalog.LEGACY_SLOTS.has(record.id):
		if HomeDecorCatalog.LEGACY_SLOTS[record.id] != asset:
			return false
	else:
		var suffix: String = record.id.trim_prefix("piece_") # 新家具采用单调增长的格式。
		if not suffix.is_valid_int() or (version < STOCK_VERSION and asset not in V2_CATALOG):
			return false
		var uid := suffix.to_int() # 拼回格式，拒绝重复表示或非法前缀。
		if uid <= 0 or uid >= next_uid or record.id != "piece_%d" % uid:
			return false
	var support: Variant = record.get("support", "") if version >= STOCK_VERSION else "" # 空串表示在地面摆放。
	if not support is String:
		return false
	var legacy_grid := version < PLACEMENT_VERSION # V1-V7 使用 25cm。
	var fine_surface: bool = not support.is_empty() and version >= GEOMETRY_VERSION # V9 承托物使用 1cm。
	var limit := 30 if legacy_grid else (750 if fine_surface else 150) # 仍为同一 7.5 米持久边界。
	if not _integer_between(record.get("grid_x"), -limit, limit) or not _integer_between(record.get("grid_z"), -limit, limit) \
			or not _integer_between(record.get("turns"), 0, 3):
		return false
	var scale := HomeStarterLayout.GRID_SCALE if legacy_grid else 1 # 25cm -> 5cm。
	if not support.is_empty() and version < GEOMETRY_VERSION:
		scale *= HomeStarterLayout.SURFACE_GRID_SCALE # 5cm -> 1cm；原位无损。
	record.grid_x = int(record.grid_x) * scale
	record.grid_z = int(record.grid_z) * scale
	record.turns = int(record.turns)
	record["support"] = support
	var surface: Variant = 0 if legacy_grid else record.get("surface", 0) # 旧档单台面索引为零。
	if not _integer_between(surface, 0, 32) or (support.is_empty() and int(surface) != 0):
		return false
	record["surface"] = int(surface)
	if legacy_grid and HomeDecorLayout.Mount.kind(asset) == &"wall":
		var point := Vector2(record.grid_x, record.grid_z) * HomeStarterLayout.GRID # 旧法向吸附不改变实际安装位置。
		var wall_grid := (HomeDecorLayout.Mount.grid_wall_point(StringName(record.room), point, asset, record.turns) / HomeStarterLayout.GRID).round()
		record.grid_x = int(wall_grid.x)
		record.grid_z = int(wall_grid.y)
	return true

## 把 [param records] 的已保存旧物件保留为资产。旧场景的两只纸箱由新档份额覆盖。
static func _restore_legacy_stock(records: Array) -> Dictionary:
	var owned := HomeDecorCatalog.STARTER_OWNED.duplicate() # 包含已摆的原配纸箱。
	for record: Dictionary in records: # 旧玩家主动摆放的新物件仍各保留一份。
		if record.id in ["carton_open", "carton_sealed"]:
			continue
		owned[record.asset] = int(owned.get(record.asset, 0)) + 1
	return owned

## [param owned] 中的数量必须覆盖 [param records] 中的摆放，禁止存入未知资产和无效数量。
static func _valid_stock(owned: Dictionary, records: Array) -> bool:
	for id: Variant in owned: # 正式存档字典使用 JSON 字符串键。
		if not id is String or not HomeDecorCatalog.is_catalog_item(StringName(id)) or not _positive_integer(owned[id]):
			return false
		owned[id] = int(owned[id])
	var placed := HomeDecorCatalog.placed_counts(records) # 摆放不会凭空生成库存份额。
	for id: String in placed: # 每件地面或台面家具都要占用库存。
		if int(owned.get(id, 0)) < int(placed[id]):
			return false
	return true

## 核对 [param snapshot] 的开放区域及唯一施工。按 [param version] 保留旧档实际使用的房间。
static func _normalize_expansion(snapshot: Dictionary, version: int) -> bool:
	var used := {} # 有存档布置的房间不会在迁移中失去访问权限。
	for record: Dictionary in snapshot.furniture: # 台面承载件与台灯均记录房间。
		used[record.room] = true
		if HomeDecorLayout.Mount.kind(StringName(record.asset)) == &"stairs":
			used["attic"] = true
	for id: String in snapshot.finishes: # 即使没有家具，已装修的房间也视为使用过。
		used[id] = true
	if version < EXPANSION_VERSION:
		var inherited: Array[String] = [] # 旧档的空白扩建区进入新规则。
		for area: StringName in HomeExpansion.AREAS: # 按导航顺序记录，便于直接查看存档。
			var id := String(area) # 持久键为普通字符串。
			if used.has(id):
				inherited.append(id)
		snapshot["unlocked"] = inherited
		snapshot["construction"] = {}
		return true
	var unlocked: Variant = snapshot.get("unlocked") # 客厅不需要出现在已购区域。
	var job: Variant = snapshot.get("construction") # 单一字段表达一次只能施工一处。
	if not unlocked is Array or unlocked.size() > HomeExpansion.AREAS.size() or not job is Dictionary:
		return false
	var seen := {} # 拒绝重复购买身份与未知房间。
	for id: Variant in unlocked: # 只有扩建区域才能记录为购买结果。
		if not id is String or StringName(id) not in HomeExpansion.AREAS or seen.has(id):
			return false
		seen[id] = true
	used.erase(String(HomeStarterLayout.LIVING_ID))
	for id: String in used: # 家具与饰面无法绕过解锁要求。
		if not seen.has(id):
			return false
	if job.is_empty():
		return true
	if job.size() != 2 or not job.get("room") is String or StringName(job.room) not in HomeExpansion.AREAS \
			or seen.has(job.room) or not _integer_between(job.get("started_at"), snapshot.created_at,
					PlantCardInstance.MAX_JSON_INTEGER - HomeExpansion.DURATION):
		return false
	job.started_at = int(job.started_at)
	return true

## 从 [param version] 迁移 [param snapshot]；种苗只能绑定 [param placed_assets] 中现存的已摆花盆。
static func _normalize_planting(snapshot: Dictionary, version: int, placed_assets: Dictionary) -> bool:
	if version < PLANTING_VERSION:
		snapshot["plots"] = {}
		snapshot["seeds"] = {}
		return true
	var plots: Variant = snapshot.get("plots") # 空花盆不占作物字典的条目。
	var seeds: Variant = snapshot.get("seeds") # 种子只在播种前或回收后计入库存。
	if not plots is Dictionary or not seeds is Dictionary:
		return false
	for id: Variant in plots: # 每株作物只能属于同身份的一个实物花盆。
		if (not id is String or placed_assets.get(id) != String(HomePlantingRules.POT_ASSET)
				or not _normalize_plot(plots[id], snapshot.created_at, version)):
			return false
	# 只迁移旧档的规范种子键，按品质合并已有库存，保留原有数量上限。
	for species: int in PlantCardInstance.RETIRED_SPECIES: # 已下架物种对应同类普通植物。
		for quality: int in range(1, HomePlantingRules.QUALITY_NAMES.size() + 1): # 各档品质互不转换。
			var old_key := HomePlantingRules.seed_key(species, quality) # 旧种子库存键。
			if not seeds.has(old_key):
				continue
			var target := HomePlantingRules.seed_key(PlantCardInstance.RETIRED_SPECIES[species], quality) # 合并后的库存键。
			if not _positive_integer(seeds[old_key]) or (seeds.has(target) and not _positive_integer(seeds[target])):
				return false
			var total := int(seeds.get(target, 0)) + int(seeds[old_key]) # 两份已校验的数量相加不会超出 64 位整数。
			if total > PlantCardInstance.MAX_JSON_INTEGER:
				return false
			seeds[target] = total
			seeds.erase(old_key)
	for key: Variant in seeds: # 同种同品质使用规范键，正整数数量才能参与播种。
		if HomePlantingRules.seed_identity(key) == Vector2i.ZERO or not _positive_integer(seeds[key]):
			return false
		seeds[key] = int(seeds[key])
	return true

## 校验 [param plot] 的物种、品质、成长及采收信息。[param created_at] 限定最早的播种 UTC 秒。
## [param version] 缺少浇水记录时迁移为零，保留既有成熟时间和采收日。
static func _normalize_plot(plot: Variant, created_at: int, version: int) -> bool:
	if plot is Dictionary and PlantCardInstance.is_positive_integer(plot.get("plant")):
		var species := int(plot.plant) # 已播种的旧物种沿用已有的品质和生长时间。
		plot.plant = PlantCardInstance.RETIRED_SPECIES.get(species, species)
	var tracks_watering := version >= WATERING_VERSION # 旧版作物只有原种植和采收字段。
	if (not plot is Dictionary or plot.size() != (6 if tracks_watering else 5)
			or not PlantCardInstance.is_plant_type(plot.get("plant"))
			or not HomePlantingRules.valid_quality(plot.get("quality"))
			or not _integer_between(plot.get("planted_at"), created_at, PlantCardInstance.MAX_JSON_INTEGER - 3)
			or not _integer_between(plot.get("ready_at"), int(plot.planted_at) + 3, PlantCardInstance.MAX_JSON_INTEGER)):
		return false
	var last_watered: Variant = plot.get("last_watered_at") if tracks_watering else 0 # 严格校验 JSON 数字后再转为整数。
	if not _integer_between(last_watered, 0, int(plot.ready_at)):
		return false
	var watered_at := int(last_watered) # 0 为从未浇水，正值为实际操作时间。
	var first_water_delay := 0 if HomePlantingRules.is_opening_crop(plot) else HomePlantingRules.DROUGHT_INTERVAL_SECONDS # 教程普通豌豆允许播种当刻浇水。
	if watered_at > 0 and watered_at < int(plot.planted_at) + first_water_delay:
		return false
	var last_day: Variant = plot.get("last_harvest_day") # 仅金盏花保留最近一次成功采收的日期。
	if not Calendar.valid_day(last_day) or (not last_day.is_empty() and (
			int(plot.plant) != HomePlantingRules.MARIGOLD or last_day < GameTimeService.date_at(int(plot.ready_at)))):
		return false
	plot.plant = int(plot.plant)
	plot.quality = int(plot.quality)
	plot.planted_at = int(plot.planted_at)
	plot.ready_at = int(plot.ready_at)
	plot["last_watered_at"] = watered_at
	return true

## [param rooms] 只接受已知房间及两种饰面的正式配置。
static func _valid_finishes(rooms: Dictionary) -> bool:
	for room: Variant in rooms: # 房间使用存档字符串身份。
		if not room is String or not HomeStarterLayout.ROOM_NAMES.has(StringName(room)) or not rooms[room] is Dictionary:
			return false
		var finishes: Dictionary = rooms[room] # 房间未指定的类别采用原饰面。
		for kind: Variant in finishes: # 只允许配置内的墙面和地面饰面。
			if not kind is String or not HomeDecorCatalog.FINISHES.has(kind) or not finishes[kind] is String:
				return false
			if not HomeDecorCatalog.FINISHES[kind].has(finishes[kind]):
				return false
	return true

## 校验 [param snapshot] 的永久饰面库存及房间引用。仅在 [param version] 较旧时保留已铺用的替换项。
static func _normalize_finish_ownership(snapshot: Dictionary, version: int) -> bool:
	var legacy := version < FINISH_OWNERSHIP_VERSION # 旧档没有单独记录饰面购买权。
	var owned: Variant = {} if legacy else snapshot.get("finish_owned") # 限定 JSON 字符串分类及样式数组。
	if not owned is Dictionary:
		return false
	for category: Variant in owned: # 分类与已购买样式必须来自同一目录。
		if not category is String or not HomeDecorCatalog.FINISHES.has(category) or not owned[category] is Array:
			return false
		var styles: Dictionary = HomeDecorCatalog.FINISHES[category] # 不同分类各自验证唯一性。
		var seen := {} # 原有项由目录自动提供，不写入购买记录。
		for style: Variant in owned[category]:
			if not style is String or style == HomeDecorCatalog.DEFAULT_FINISH or not styles.has(style) or seen.has(style):
				return false
			seen[style] = true
	for room_finishes: Dictionary in snapshot.finishes.values(): # 房间结构已通过 _valid_finishes。
		for category: String in room_finishes: # 一个房间最多引用一个墙纸和一个地板。
			var style: String = room_finishes[category] # 全屋共用的饰面可在任意开放房间应用。
			if HomeDecorCatalog.owns_finish(owned, category, style):
				continue
			if not legacy:
				return false
			var purchased: Array = owned.get_or_add(category, []) # 重复铺用的同款只增加一次购买权。
			purchased.append(style)
	snapshot["finish_owned"] = owned
	return true

## [param value] 可来自 JSON 数字。[param low]、[param high] 是整数边界并包含端点。
static func _integer_between(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= low and value <= high and value == floor(value)

## [param value] 为可精确表示的 JSON 正整数。
static func _positive_integer(value: Variant) -> bool:
	return _integer_between(value, 1, PlantCardInstance.MAX_JSON_INTEGER)
