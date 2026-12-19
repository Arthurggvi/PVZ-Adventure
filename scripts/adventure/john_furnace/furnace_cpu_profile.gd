## 仅由 --profile-furnace 创建的场景内CPU仪表；固定容量，热循环不输出日志或读回纹理。
extends Node
## 单项计时的有界样本数；超限后使用确定性蓄水池，计数/总时长/最大值始终完整。
const SAMPLE_CAP: int = 8192
## 每底图的后续调用只留较小样本池，避免alpha测试量改变内存上限。
const TEXTURE_SAMPLE_CAP: int = 256
## 单场最多跟踪的底图身份数量，超限单列而不冒充首次缓存命中。
const TEXTURE_CAP: int = 256
## 时间线只保留前8192个处理帧；每行九个64位整数。
const FRAME_CAP: int = 8192
## 固定列数：帧号、renderer微秒、更新位、scan、color、ember、alpha首次/后续微秒、alpha次数。
const FRAME_WIDTH: int = 9
## 不同CPU阶段的累计分布，均为微秒。
var _sections: Dictionary = {}
## 既有固定管线的配置快照，只含数值，不保留渲染节点。
var _pipeline: Dictionary = {}
## 实际更新帧按绘制前缀分类；容量不等于每次提交量。
var _deposit_updates: Dictionary = {"base_frames": 0, "full_frames": 0, "submitted_instances": 0}
## 底图RID到首次观察和后续耗时，不保留纹理引用。
var _textures: Dictionary = {}
## 固定容量帧序列，避免逐帧Dictionary分配。
var _timeline: PackedInt64Array = PackedInt64Array()
## 仪表出生时的引擎处理帧号。
var _first_frame: int = 0
## 已占用的时间线行数。
var _rows: int = 0
## 被时间线容量截断的记录次数；累计分布仍继续采样。
var _timeline_overflow: int = 0
## 底图身份池超限的透明判断调用数。
var _texture_overflow: int = 0
## 是否已由验收报告取走数据，避免退出时重复输出。
var _exported: bool = false
## 仪表内部记录成本，不含调用端Time采样与动态方法分发。
var _probe_us: int = 0
## 仪表内部记录次数。
var _probe_calls: int = 0
## 单次仪表内部记录的最高耗时。
var _probe_max_us: int = 0

## 只在本场启用时分配固定容量；不启用_process。
func _ready() -> void:
	_first_frame = Engine.get_process_frames()
	_timeline.resize(FRAME_CAP * FRAME_WIDTH)
	_timeline.fill(0)

## [param pool]/[param samples]/[param base_count]为原始实例设置；[param target_bytes]仅指颜色目标预算。
func configure_pipeline(pool: int, samples: int, base_count: int, target_bytes: int) -> void:
	_pipeline = {"deposit_instance_capacity": pool * samples * 2, "deposit_base_instances": base_count * samples * 2, "deposit_vertex_capacity": pool * samples * 8, "optical_viewports_per_update": 3, "color_target_bytes": target_bytes, "deposit_policy": "fixed_full_pool" if "--furnace-full-pool" in OS.get_cmdline_user_args() else "omit_zero_density_extras"}

## 返回一项独立统计的初始值，不共享可变样本数组。
func _empty() -> Dictionary:
	return {"count": 0, "sum": 0, "max": 0, "values": [], "seed": 1949107}

## [param bucket] 为有界统计；[param usec] 为被测调用微秒；[param cap] 控制样本池容量。
func _sample(bucket: Dictionary, usec: int, cap: int = SAMPLE_CAP) -> void:
	var count: int = int(bucket.count) + 1 # 累计调用数不随样本容量截断。
	bucket.count = count; bucket.sum = int(bucket.sum) + usec; bucket.max = maxi(int(bucket.max), usec)
	var values: Array = bucket["values"] # 普通Array按引用修改，避免Packed数组写时复制。
	if values.size() < cap:
		values.append(usec)
	else:
		bucket.seed = (int(bucket.seed) * 1664525 + 1013904223) & 2147483647
		var slot: int = int(bucket.seed) % count # 确定性蓄水池位置，不使用战斗随机数。
		if slot < cap: values[slot] = usec

## [param column] 和 [param usec] 写入当前帧；[param flags]为光场1/扫描2/颜色4/余烬8/初始化16。
func _mark(column: int, usec: int, flags: int) -> void:
	var frame: int = Engine.get_process_frames() # 与验收墙钟表使用同一帧身份。
	var row: int = frame - _first_frame # 不依赖视觉动作时钟或固定帧率。
	if row < 0 or row >= FRAME_CAP:
		_timeline_overflow += 1
		return
	var offset: int = row * FRAME_WIDTH # 当前固定行首。
	_timeline[offset] = frame; _timeline[offset + 2] |= flags
	if column >= 0: _timeline[offset + column] += usec
	_rows = maxi(_rows, row + 1)

## [param section_name] 为阶段；[param usec] 为调用耗时；[param flags]/[param column]只补充关联时间线。
func record(section_name: StringName, usec: int, flags: int = 0, column: int = -1) -> void:
	var started: int = Time.get_ticks_usec() # 记录仪表本身的有界额外成本。
	if not _sections.has(section_name): _sections[section_name] = _empty()
	_sample(_sections[section_name], maxi(usec, 0))
	_mark(column, usec, flags)
	_probe(Time.get_ticks_usec() - started)

## [param usec]为CPU耗时；[param updated]区分三RT更新；[param instances]为实际绘制前缀数量。
func renderer(usec: int, updated: bool, instances: int = 0) -> void:
	if updated:
		var started: int = Time.get_ticks_usec() # 单列新增实例计数的仪表成本。
		var key: String = "base_frames" if instances < int(_pipeline.deposit_instance_capacity) else "full_frames" # 仅统计实际调度的光学帧。
		_deposit_updates[key] = int(_deposit_updates[key]) + 1
		_deposit_updates.submitted_instances = int(_deposit_updates.submitted_instances) + instances
		_probe(Time.get_ticks_usec() - started)
	record(&"renderer_update" if updated else &"renderer_reuse", usec, 1 if updated else 0, 1)

## [param texture]只读取身份/尺寸；[param usec]仅包含原is_pixel_opaque调用，不替换像素判断。
func alpha(texture: Texture2D, usec: int) -> void:
	var started: int = Time.get_ticks_usec() # 纹理元信息解析不混入被测alpha调用本身。
	if texture == null: return
	var identity: int = texture.get_rid().get_id() # AtlasTexture转发底图RID，打包换底图会产生新身份。
	var first: bool = not _textures.has(identity) # 首次“观察”，不声称引擎缓存一定为空。
	if first and _textures.size() >= TEXTURE_CAP:
		_texture_overflow += 1; _probe(Time.get_ticks_usec() - started)
		return
	if first:
		var base: Texture2D = texture # 仅首次展开代理，以便报告真实底图而非裁片尺寸。
		for _depth: int in range(8): # 限制嵌套层数，绝不调用get_image。
			if not base is AtlasTexture or (base as AtlasTexture).atlas == null: break
			base = (base as AtlasTexture).atlas
		_textures[identity] = {"rid": identity, "type": base.get_class(), "path": base.resource_path, "size": [base.get_width(), base.get_height()], "first_observed_us": usec, "repeat": _empty()}
	else:
		_sample(_textures[identity].repeat, usec, TEXTURE_SAMPLE_CAP)
	var key: StringName = &"alpha_first_observed" if first else &"alpha_repeat" # 首次底图观察与缓存后续分开统计。
	if not _sections.has(key): _sections[key] = _empty()
	_sample(_sections[key], usec)
	_mark(6 if first else 7, usec, 0); _mark(8, 1, 0)
	_probe(Time.get_ticks_usec() - started)

## [param usec]仅累计仪表内部记录成本，无递归计时。
func _probe(usec: int) -> void:
	_probe_calls += 1; _probe_us += usec; _probe_max_us = maxi(_probe_max_us, usec)

## [param values]为有序样本；[param fraction]使用nearest-rank分位数，返回微秒。
func _percentile(values: Array, fraction: float) -> float:
	return float(values[clampi(ceili(float(values.size()) * fraction) - 1, 0, values.size() - 1)])

## [param bucket]生成独立分布，完整max/mean与有界样本分位数明确区分。
func _summary(bucket: Dictionary) -> Dictionary:
	var values: Array = bucket["values"].duplicate() # 只在报告边界排序，不改变采样池。
	values.sort()
	var count: int = int(bucket.count) # 完整计数，可能大于样本池。
	var size: int = values.size() # 实际参与分位数的样本数。
	var median: Variant = null # 无样本不能报告零成本。
	if size > 0: median = (float(values[floori(float(size - 1) * 0.5)]) + float(values[floori(float(size) * 0.5)])) * 0.5
	return {"count": count, "sample_count": size, "quantiles": "exact" if count == size else "deterministic_reservoir", "median_us": median, "p95_us": _percentile(values, 0.95) if size > 0 else null, "p99_us": _percentile(values, 0.99) if size > 0 else null, "max_us": bucket.max if count > 0 else null, "mean_us": float(bucket.sum) / float(count) if count > 0 else null, "total_us": bucket.sum}

## [param timeline]决定是否包含固定容量帧表；报告没有对象/纹理强引用。
func _report(timeline: bool) -> Dictionary:
	var sections: Dictionary = {} # 按阶段分别统计，禁止把包含关系的耗时直接累加。
	for key: StringName in _sections: sections[String(key)] = _summary(_sections[key]) # CPU阶段与alpha子调用。
	var textures: Array[Dictionary] = [] # 每个实际底图的首次与后续成本。
	for identity: int in _textures: # 身份池最多256项。
		var data: Dictionary = _textures[identity] # 仅输出稳定值，不导出原样本池。
		textures.append({"rid": identity, "type": data.type, "path": data.path, "size": data["size"], "first_observed_us": data.first_observed_us, "repeat": _summary(data.repeat)})
	var result: Dictionary = {"enabled": true, "units": "microseconds", "sections": sections, "alpha_textures": textures, "alpha_first_semantics": "first_observed_base_texture_rid_not_proven_cache_miss", "texture_overflow_calls": _texture_overflow, "sample_cap": SAMPLE_CAP, "probe": {"scope": "helper_internal_only", "calls": _probe_calls, "total_us": _probe_us, "max_us": _probe_max_us}, "frame_flags": {"optical_update": 1, "actor_scan": 2, "actor_color": 4, "ember_step": 8, "ember_init": 16}, "timeline_overflow_records": _timeline_overflow} # 有界报告及测量边界。
	result["pipeline"] = _pipeline.duplicate()
	result["deposit_updates"] = _deposit_updates.duplicate()
	if timeline:
		result["frame_columns"] = ["process_frame", "renderer_us", "update_mask", "actor_scan_us", "actor_color_us", "ember_step_us", "alpha_first_us", "alpha_repeat_us", "alpha_calls"]
		result["frame_width"] = FRAME_WIDTH; result["frame_rows"] = _rows
		result["frame_values"] = _timeline.slice(0, _rows * FRAME_WIDTH)
	return result

## 验收保存前主动取走本场统计，避免仅依赖退出时日志；无逐帧文件写入。
func export_report() -> Dictionary:
	_exported = true
	return _report(true)

## 非验收调用也只在退出时输出一次有界摘要，自动随场景释放。
func _exit_tree() -> void:
	if not _exported: print("FURNACE_CPU_PROFILE ", JSON.stringify(_report(false)))
