## Bounded real flight samples. No cloned actors, physics nodes or fake target trajectories.
extends Node2D

const HISTORY: int = 4
const MAX_TRACKED: int = 1024
const MAX_GHOSTS_PER_LANE: int = 384
const RELEASE_FADE: float = 0.20

class Sample:
	var pose: Transform2D
	var texture: Texture2D
	var bounds: Rect2
	var region: Rect2
	var tint: Color

class Track:
	var bullet: WeakRef
	var sprite: WeakRef
	var lane: int
	var samples: Array[Sample] = []

## 单行仅持有实际可见历史前缀；构建与已发布记录分离，保留原透明绘制顺序。
class LaneCanvas extends Node2D:
	## 已发布的可见轨迹，最后一条可能只绘制部分历史。
	var records: Array[Track] = []
	## 待发布的前缀及其采样数；构建完毕后复用数组。
	var staged: Array[Track] = []
	## 当前前缀累计历史样本数，最后一条允许跨过原可见上限。
	var staged_count: int = 0

	## [param track] 按原登记顺序加入，只跳过必然超出原绘制上限的轨迹。
	func stage(track: Track) -> void:
		if staged_count < MAX_GHOSTS_PER_LANE:
			staged.append(track)
			staged_count += track.samples.size()

	## [param force_redraw] 在进入冻结时保证已更新的姿态被重新绘制。
	func publish(force_redraw: bool) -> void:
		var changed: bool = records != staged # 可见轨迹顺序变化才失效。
		if changed:
			var previous: Array[Track] = records # 交换数组，回收旧前缀引用。
			records = staged
			staged = previous
		staged.clear()
		staged_count = 0
		if changed or force_redraw:
			queue_redraw()
	func _draw() -> void:
		var count: int = 0
		for track: Track in records:
			var size: int = track.samples.size()
			for i: int in range(size):
				if count >= MAX_GHOSTS_PER_LANE:
					return
				var s: Sample = track.samples[i]
				var strength: float = 0.11 + 0.42 * float(i + 1) / float(size)
				draw_set_transform_matrix(s.pose)
				draw_texture_rect_region(s.texture, s.bounds, s.region, Color(s.tint.r, s.tint.g, s.tint.b, strength))
				count += 1
		draw_set_transform_matrix(Transform2D.IDENTITY)

var _tracks: Dictionary[int, Track] = {}
var _lanes: Dictionary[int, LaneCanvas] = {}
var _pool: RefCounted
var _frozen: bool = true
var _fade: float = 0.0
var _dirty: bool = false

func configure(pool: RefCounted) -> void:
	_pool = pool
	top_level = true
	global_transform = Transform2D.IDENTITY
	z_as_relative = false

func register(bullet: Bullet000NormBase) -> void:
	var identity: int = bullet.get_instance_id()
	if _tracks.has(identity) or _tracks.size() >= MAX_TRACKED:
		return
	var sprite: Sprite2D = _find_sprite(bullet.body)
	if sprite == null:
		return
	var track := Track.new()
	track.bullet = weakref(bullet)
	track.sprite = weakref(sprite)
	track.lane = bullet.lane
	_tracks[identity] = track
	bullet.tree_exiting.connect(_on_track_exit.bind(identity), CONNECT_ONE_SHOT)
	_capture(track)
	if _frozen:
		_dirty = true

## 冻结期间只接收离场通知，不反复遍历静止弹体。
func _on_track_exit(identity: int) -> void:
	_recheck_track.call_deferred(identity)

func _recheck_track(identity: int) -> void:
	var track: Track = _tracks.get(identity)
	if track == null:
		return
	var bullet := track.bullet.get_ref() as Bullet000NormBase
	if is_instance_valid(bullet) and bullet.is_inside_tree() and not bullet.is_queued_for_deletion() and is_instance_valid(Global.main_game) and Global.main_game.is_ancestor_of(bullet):
		bullet.tree_exiting.connect(_on_track_exit.bind(identity), CONNECT_ONE_SHOT)
		return
	_tracks.erase(identity)
	_dirty = true

func _find_sprite(node: Node) -> Sprite2D:
	if node is Sprite2D and node.texture != null and node.visible:
		return node
	for child: Node in node.get_children():
		var sprite: Sprite2D = _find_sprite(child)
		if sprite != null:
			return sprite
	return null

func _capture(track: Track) -> void:
	var sprite := track.sprite.get_ref() as Sprite2D
	if not is_instance_valid(sprite) or sprite.texture == null:
		return
	var pose: Transform2D = sprite.global_transform
	if sprite.flip_h:
		pose.x *= -1
	if sprite.flip_v:
		pose.y *= -1
	# 未位移的弹体不再分配采样；飞行时复用每条历史最旧的样本。
	if not track.samples.is_empty() and pose.is_equal_approx(track.samples.back().pose):
		return
	var sample: Sample = track.samples.pop_front() if track.samples.size() >= HISTORY else Sample.new()
	sample.pose = pose
	sample.texture = sprite.texture
	sample.bounds = sprite.get_rect()
	sample.region = sprite.region_rect if sprite.region_enabled else Rect2(Vector2.ZERO, sprite.texture.get_size())
	if sprite.hframes > 1 or sprite.vframes > 1:
		var step_size: Vector2 = sample.region.size / Vector2(sprite.hframes, sprite.vframes)
		sample.region = Rect2(sample.region.position + Vector2(sprite.frame_coords) * step_size, step_size)
	sample.tint = sprite.modulate * sprite.self_modulate
	track.samples.append(sample)

func set_frozen(value: bool) -> void:
	if _frozen == value:
		return
	_frozen = value
	if value:
		for track: Track in _tracks.values():
			_capture(track)
		_fade = 0.0
		_dirty = false
		_refresh(1.0, true)
	else:
		_fade = RELEASE_FADE

func advance(dt: float) -> void:
	if _frozen:
		if _dirty:
			_dirty = false
			_refresh(1.0)
		return
	if _fade > 0.0:
		_fade = maxf(0.0, _fade - dt)
		if _fade == 0.0:
			# 淡出结束立即停止全部透明残影绘制，释放画布中的历史引用。
			for canvas: LaneCanvas in _lanes.values():
				canvas.hide()
				canvas.records.clear()
				canvas.queue_redraw()
		elif _dirty:
			_refresh(_fade / RELEASE_FADE)
		else:
			_set_opacity(_fade / RELEASE_FADE)
		_dirty = false
		return
	for track: Track in _tracks.values():
		var bullet := track.bullet.get_ref() as Bullet000NormBase
		if is_instance_valid(bullet) and not bullet.is_queued_for_deletion() and not bullet.phase_suspended:
			track.lane = bullet.lane
			_capture(track)

func _set_opacity(opacity: float) -> void:
	for canvas: LaneCanvas in _lanes.values():
		canvas.self_modulate.a = opacity

## [param opacity] 为原相位淡出比例；[param force_redraw] 表示冻结入口的样本可能原地更新。
func _refresh(opacity: float, force_redraw: bool = false) -> void:
	for identity: int in _tracks: # 只读取登记顺序，避免生成全量值数组。
		var track: Track = _tracks[identity] # 冻结/淡出期间样本保持不变。
		if track.samples.is_empty():
			continue
		var canvas: LaneCanvas = _lanes.get(track.lane)
		if canvas == null:
			canvas = LaneCanvas.new()
			canvas.z_as_relative = false
			canvas.z_index = track.lane * 50 + 44
			canvas.material = _pool.exposure
			add_child(canvas)
			_lanes[track.lane] = canvas
		canvas.stage(track)
	_set_opacity(opacity)
	for canvas: LaneCanvas in _lanes.values():
		canvas.publish(force_redraw)
		canvas.visible = not canvas.records.is_empty() and opacity > 0.0
