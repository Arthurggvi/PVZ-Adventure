## 离线外观目录只保存元数据及来源摘要，不持有任何角色/动画/纹理。
extends RefCounted

const ROOT := "res://resources/adventure/baked_zombie_appearance/"
const MANIFEST := ROOT + "manifest.json"
const EXPORT_STAMP := ROOT + "verified_export.json"
const SCHEMA := 1
## 编译仅覆盖经过实物对照的高频原生物种。
const SPECIES: Array[int] = [1,2,3,5,6,7,8,23,1001]
const TIERS: Array[StringName] = [&"base",&"veteran",&"elite",&"tier4",&"tier5"]
## 仅元数据/哈希；不保留 Resource。运行中的编辑器素材变更需重启游戏。
static var _manifest: Dictionary = {}
static var _initialized := false
static var _verified: Dictionary = {}
static var _hashes: Dictionary = {}
static var _exported: Dictionary = {}

## [param species] 是权威注册表编号，[param tier] 是真实等阶，空等阶等价原版一阶美术。
static func key(species: int, tier: StringName) -> String:
	return "%d_%s" % [species, &"base" if tier == &"" else tier]

## 仅允许固定相对名称；目录条目必须与注册场景相符。
static func entry(species: int, tier: StringName, scene: String) -> Dictionary:
	if not SPECIES.has(species) or (tier != &"" and not TIERS.has(tier)):
		return {}
	_initialize()
	var identity: String = key(species,tier)
	var row: Variant = _manifest.get("entries",{}).get(identity)
	if not row is Dictionary or row.get("scene") != scene or row.get("path") != ROOT + identity + ".res" or not _valid_row(row):
		return {}
	if not _verified.has(identity):
		_verified[identity] = _verify(identity,row)
	return row if _verified[identity] else {}

## 在首次实际使用时验证来源。编辑器使用源文件；导出版本必须有编辑器预检生成的许可。
static func _verify(identity: String, row: Dictionary) -> bool:
	if not ResourceLoader.exists(row.path):
		return false
	if OS.has_feature("template"):
		return _exported.get(identity,"") == row.get("sha256","") and not str(row.get("sha256","")).is_empty()
	return verify_sources(row, _manifest.get("sources",{}), _hashes)

## 编辑器预检共用同一纯文件校验；每个源实际读取一次，不能靠路径存在证明新鲜度。
static func verify_sources(row: Dictionary, sources: Dictionary, hashes: Dictionary) -> bool:
	if not _valid_row(row):
		return false
	# 先验证体积较小的共享脚本。只有两组输入和产物都完全一致，才允许使用烘焙结果。
	for scripts_first: bool in [true, false]:
		for path: Variant in row.inputs: # 目录中先列动画；脚本变化时可避免无用的动画和图像散列。
			if not path is String:
				return false
			if path.ends_with(".gd") != scripts_first:
				continue
			if not sources.has(path) or not path.begins_with("res://") or not FileAccess.file_exists(path):
				return false
			if not hashes.has(path):
				hashes[path] = FileAccess.get_sha256(path)
			if hashes[path] != sources[path] or str(hashes[path]).is_empty():
				return false
	var artifact: String = row.get("path","")
	if not artifact.begins_with(ROOT) or not FileAccess.file_exists(artifact):
		return false
	return FileAccess.get_sha256(artifact) == row.get("sha256","")

static func _valid_row(row: Dictionary) -> bool:
	return row.get("inputs") is Array and not row.inputs.is_empty() \
		and row.get("path") is String and row.path.begins_with(ROOT) \
		and row.get("sha256") is String and row.sha256.length() == 64 \
		and (row.get("bytes") is float or row.get("bytes") is int) and row.bytes > 0 and row.bytes <= 32 * 1024 * 1024 \
		and row.bytes == floor(row.bytes) and row.get("tier") is String and row.get("scene") is String

static func read_manifest() -> Dictionary:
	var parser := JSON.new()
	if not FileAccess.file_exists(MANIFEST) or parser.parse(FileAccess.get_file_as_string(MANIFEST)) != OK:
		return {}
	var data: Variant = parser.data
	if not data is Dictionary or data.get("schema") != SCHEMA or not data.get("entries") is Dictionary or not data.get("sources") is Dictionary:
		return {}
	# Resource binary serialization and the source import recipe are tied to the engine version.
	return data if data.get("engine") == str(Engine.get_version_info().string) else {}

static func _initialize() -> void:
	if _initialized:
		return
	_initialized = true
	_manifest = read_manifest()
	if OS.has_feature("template") and FileAccess.file_exists(EXPORT_STAMP):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(EXPORT_STAMP))
		if data is Dictionary and data.get("schema") == SCHEMA and data.get("engine") == str(Engine.get_version_info().string) and data.get("entries") is Dictionary:
			_exported = data.entries
