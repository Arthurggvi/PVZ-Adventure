## 战况读数嵌在战备带上。数字取真实账本，容量刻线只负责帮助扫读。
extends RiftBattleToken
class_name RiftBattleReadout

## 与背包、试炼册一致的数字字面。
const FACE := "res://assets/rift/ui/fonts/RiftSatchelSerif.otf"
## 细铜饰件在暗绿衬底上的实际颜色。
const BRASS := Color("cdb68b")
## 战斗仍可用的暖色生命印记。
const HEART_INK := Color("d7a18c")

## 合并权威快照，局部部署刷新不擦掉层数、用时或生命。
var _facts: Dictionary = {}
## 当页持有的数字字体。
var _numbers: Font
## 小刻线已显示的占用比例，数字不随它补间。
var _meter := 0.0
## 每个真实部署变化最多一个补间。
var _meter_motion: Tween

## 初次放置两枚嵌入式印记，其输入仍由全读数组接收。
func _ready() -> void:
	super()
	_numbers = load(FACE) as Font
	var capacity := RiftAssemblyGlyph.icon(self, "capacity", 21) # 同一图形用于背包容量。
	capacity.position = Vector2(13, 15)
	capacity.size = Vector2(21, 21)
	capacity.tint = BRASS
	var life := RiftAssemblyGlyph.icon(self, "heal", 17) # 简洁的心形表达余命。
	life.position = Vector2(107, 17)
	life.size = Vector2(17, 17)
	life.tint = HEART_INK

## [param facts] 本场快照。容量和生命实时更新，层数和用时仍可展开查看。
func update_facts(facts: Dictionary) -> void:
	var before: float = _ratio() # 只在真正用量或上限改变时滑动刻线。
	var first: bool = not _facts.has("limit") # 首帧不从虚构数值起跳。
	_facts.merge(facts, true)
	var after: float = _ratio() # 数字仍先更新为实际值。
	if first or not is_equal_approx(before, after):
		_slide_meter(after, first)
	var elapsed: int = int(_facts.get("elapsed_ms", 0)) / 1000 # 前台总用时。
	var body: String = "容量 %d / %d\n第 %d 层 · 剩余生命 %d\n用时 %02d:%02d\n待结算阳光 +%d" % [
		int(_facts.get("used", 0)), int(_facts.get("limit", 0)), int(_facts.get("floor", 0)),
		int(_facts.get("lives", 0)), elapsed / 60, elapsed % 60, int(_facts.get("sun", 0))]
	if bool(_facts.get("fighting", false)):
		body += "\n场上敌人 %d · 待出场记录 %d" % [int(_facts.get("alive_enemies", 0)), int(_facts.get("pending_enemies", 0))]
	configure({"uid": "battle_facts", "kind": "status", "draggable": false, "title": "战况", "body": body}, 0)

## 按当下权威容量投影填充长度，零容量保留空刻线。
func _ratio() -> float:
	var limit: int = int(_facts.get("limit", 0)) # 当前实际上限，允许为零。
	return clampf(float(_facts.get("used", 0)) / float(limit), 0.0, 1.0) if limit > 0 else 0.0

## [param value] 新的实际占用比例，[param immediate] 首次不执行插值。
func _slide_meter(value: float, immediate: bool) -> void:
	if _meter_motion != null and _meter_motion.is_valid():
		_meter_motion.kill()
	if immediate or not is_inside_tree():
		_fill(value)
		return
	_meter_motion = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_meter_motion.tween_method(_fill, _meter, value, 0.22)

## [param value] 仅改变读数下方的占用刻线。
func _fill(value: float) -> void:
	_meter = value
	queue_redraw()

## 读数对齐实际牌带，低调的分隔与凹进刻线避免背景吞字。
func _draw() -> void:
	var face: Font = _numbers if _numbers != null else get_theme_default_font() # 只在字体尚未就绪时退回主题。
	var used: int = int(_facts.get("used", 0)) # 当前已占用部署容量。
	var limit: int = int(_facts.get("limit", 0)) # 本阵容可使用的有效总量。
	var origin := Vector2(39, 33) # 容量读数的固定基线。
	var ink: Color = RiftBattleSkin.NEGATIVE if used > limit else RiftBattleSkin.LIGHT # 超出容量也保留真数。
	var main: String = str(used) # 优先观察已用量。
	var total: String = " / %d" % limit # 上限次一级，和分隔符共用字面。
	var full: float = face.get_string_size(main, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + face.get_string_size(total, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x # 优先容纳完整读数。
	var scale_for_count: float = minf(1.0, 60.0 / maxf(1.0, full)) # 两三位数挤在同一格时仍不越过刻线。
	var px_main: int = maxi(1, floori(22 * scale_for_count)) # 已使用容量字号。
	var px_total: int = maxi(1, floori(16 * scale_for_count)) # 上限字号，与主数字同基线。
	var main_width: float = face.get_string_size(main, HORIZONTAL_ALIGNMENT_LEFT, -1, px_main).x # 分隔符紧贴已用量。
	draw_string(face, origin, main, HORIZONTAL_ALIGNMENT_LEFT, -1, px_main, ink)
	draw_string(face, origin + Vector2(main_width, 0), total, HORIZONTAL_ALIGNMENT_LEFT, -1, px_total, Color("babca5"))
	draw_line(Vector2(101, 13), Vector2(101, 50), Color("#a89d7880"), 1.0, true)
	var lives: String = str(int(_facts.lives)) if _facts.has("lives") else "—" # 首帧未收到真实生命时仅留占位线。
	var lives_width: float = face.get_string_size(lives, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x # 多位数也保持在边界内。
	var life_px: int = maxi(1, floori(22.0 * minf(1.0, 21.0 / maxf(1.0, lives_width)))) # 保证不会碰到扣件。
	draw_string(face, Vector2(126, 33), lives, HORIZONTAL_ALIGNMENT_LEFT, -1, life_px, RiftBattleSkin.LIGHT)
	draw_line(Vector2(14, 46), Vector2(90, 46), Color("1a201a"), 3.8, true)
	draw_line(Vector2(14, 47), Vector2(90, 47), Color("#a0916e77"), 1.0, true)
	if _meter > 0.0:
		draw_line(Vector2(14, 45.5), Vector2(14 + 76.0 * _meter, 45.5), BRASS if used <= limit else ink, 2.5, true)
	if has_focus():
		draw_line(Vector2(12, 54), Vector2(size.x - 9, 54), Color(BRASS, 0.76), 1.0, true)
