## 用真实 ImageTexture 与 AtlasTexture 验证任务、预算和外部引用。
## 不替换游戏的 GPU 上传实现；像素读回只在测试中进行。
extends Node

const Work = preload("res://scripts/manager/zombie_manager/zombie_atlas_work.gd")
const BUDGET: int = 64 * 1024

func _ready() -> void:
	_run.call_deferred()

## 两张完全不同颜色和尺寸的原图；返回任务和实际交付的代理。
func _pair() -> Dictionary:
	var atlas := ZombieSpriteAtlas.new()
	var parts: Dictionary = {}
	var originals: Array[Texture2D] = []
	for index: int in 2:
		var image: Image = Image.create_empty(8 + index * 3, 9 + index, false, Image.FORMAT_RGBA8)
		image.fill(Color.RED if index == 0 else Color.BLUE)
		var texture := ImageTexture.create_from_image(image)
		originals.append(texture)
		parts[texture] = true
	atlas.prepare(parts)
	var proxies: Array[AtlasTexture] = []
	for source: Texture2D in originals:
		proxies.append(atlas.textures[source])
	return {"atlas": atlas, "proxies": proxies}

## 读取当前真实图集或原图中的有效区域及采样边缘。
func _pixels(proxies: Array[AtlasTexture], packed: bool = false) -> void:
	for index: int in proxies.size():
		var part: AtlasTexture = proxies[index]
		var source: Image = part.atlas.get_image()
		var color: Color = Color.RED if index == 0 else Color.BLUE
		assert(source.get_pixelv(Vector2i(part.region.position)) == color, "first pixel")
		assert(source.get_pixelv(Vector2i(part.region.end) - Vector2i.ONE) == color, "last pixel")
		assert(part.get_size() == Vector2(8 + index * 3, 9 + index), "size contract")
		if packed:
			assert(source.get_pixelv(Vector2i(part.region.position) - Vector2i.ONE) == color, "border")
			assert(part.filter_clip)

func _run() -> void:
	assert(DisplayServer.get_name() != "headless", "requires actual graphics")
	assert(OS.get_user_data_dir().contains("r2b-atlas-test"))
	Global.save_service.stop_autosave()
	_small_or_over_budget()
	_completed()
	_reserved_cancel()
	_partial_cancel()
	_queue_exit()
	print("R2B_ATLAS_LIFETIME_PASS completed, reserved_cancel, partial_cancel, duplicate, budget_reuse, queue_exit, pixels, invalid_job, over_budget")
	get_tree().quit(0)

## 真正完成图集后，消费者持有任一切片时预算不能提前归还。
func _completed() -> void:
	var work := Work.new(BUDGET)
	var pair: Dictionary = _pair()
	var atlas: ZombieSpriteAtlas = pair.atlas
	assert(work.enqueue("same", atlas))
	assert(not work.enqueue("duplicate_object", atlas))
	var other: Dictionary = _pair()
	assert(not work.enqueue("same", other.atlas))
	other.atlas.release_work()
	other.clear()
	work.advance(Time.get_ticks_usec() + 1000000)
	var receipt: Dictionary = work.usage()
	assert(receipt.pending == 0 and receipt.resident_bytes > 0 and receipt.reserved_bytes == 0)
	assert(atlas.textures.is_empty() and atlas.uploaded_texture() == null and atlas.bytes == 0)
	_pixels(pair.proxies, true)
	assert(pair.proxies[0].atlas == pair.proxies[1].atlas)
	work.set_budget(receipt.resident_bytes)
	assert(not work.can_pack())
	work.retire("same")
	assert(work.usage().charged_bytes == receipt.resident_bytes)
	# 一个死亡残片可能仍持有已交付切片；保留单独引用模拟这种消费者。
	var last: AtlasTexture = pair.proxies[0]
	pair.clear()
	assert(work.usage().resident_bytes == receipt.resident_bytes)
	last = null
	assert(work.usage().charged_bytes == 0 and work.can_pack())
	print("ATLAS_COMPLETE bytes=",receipt.resident_bytes," released=0")

## 分配工作图后额度被收紧：原始代理不变，不再上传，不虚增已用费用。
func _reserved_cancel() -> void:
	var work := Work.new(BUDGET)
	var pair: Dictionary = _pair()
	var atlas: ZombieSpriteAtlas = pair.atlas
	assert(work.enqueue("reserved", atlas))
	for step: int in 16:
		if atlas.bytes > 0:
			break
		assert(not atlas.advance(BUDGET))
	assert(atlas.bytes > 0 and atlas.uploaded_texture() == null)
	assert(work.usage().reserved_bytes == atlas.bytes)
	work.set_budget(0)
	work.advance(Time.get_ticks_usec() + 1000000)
	assert(work.usage().charged_bytes == 0 and work.usage().pending == 0)
	_pixels(pair.proxies)
	assert(pair.proxies[0].atlas != pair.proxies[1].atlas)

## 图集已上传、只完成一片绑定时撤销任务：两种代理皆有效，账本记录真实纹理。
func _partial_cancel() -> void:
	var work := Work.new(BUDGET)
	var pair: Dictionary = _pair()
	var atlas: ZombieSpriteAtlas = pair.atlas
	assert(work.enqueue("partial", atlas))
	for step: int in 16:
		if atlas.uploaded_texture() != null:
			break
		assert(not atlas.advance(BUDGET))
	assert(atlas.uploaded_texture() != null and atlas.bytes > 0)
	assert(work.usage().resident_bytes == atlas.bytes and work.usage().reserved_bytes == 0)
	assert(not atlas.advance(BUDGET)) # 只绑定第一片，不结束整个任务。
	var cost: int = atlas.bytes
	work.retire("partial")
	assert(work.usage().pending == 0 and work.usage().resident_bytes == cost)
	_pixels(pair.proxies)
	pair.clear()
	assert(work.usage().charged_bytes == 0)

## 未完成工作、多个待办和外部代理在离场时均可安全归还。
func _queue_exit() -> void:
	var work := Work.new(BUDGET)
	var first: Dictionary = _pair()
	var second: Dictionary = _pair()
	assert(work.enqueue("first", first.atlas) and work.enqueue("second", second.atlas))
	assert(not first.atlas.advance(BUDGET))
	work.dispose()
	assert(work.usage().pending == 0 and work.usage().charged_bytes == 0)
	assert(first.atlas.textures.is_empty() and second.atlas.textures.is_empty())
	_pixels(first.proxies)
	_pixels(second.proxies)

## 单片无需合图；不足最低 RGBA8 布局预算时保持原图，不占用额度。
func _small_or_over_budget() -> void:
	var work := Work.new(8)
	var one := ZombieSpriteAtlas.new()
	var image := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	var source := ImageTexture.create_from_image(image)
	one.prepare({source: true})
	assert(one.textures.is_empty() and not work.enqueue("single", one))
	var pair: Dictionary = _pair()
	assert(not work.enqueue("", pair.atlas))
	assert(not work.enqueue("null", null))
	assert(work.enqueue("too_big", pair.atlas))
	work.advance(Time.get_ticks_usec() + 1000000)
	assert(work.usage().charged_bytes == 0 and work.usage().pending == 0)
	_pixels(pair.proxies)
