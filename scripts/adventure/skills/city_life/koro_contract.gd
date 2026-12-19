## 时间契约的额外生命。沿用卡槽的真实可借状态、扣额、已借冷却读数和偿还记录。
extends "res://scripts/adventure/skills/clockmaker_contract_art.gd"

## 只根据源组件的回执绘制，不拦截原生按钮。
const Game := preload("res://scripts/adventure/skills/city_life/arcade.gd")
## 提示音和暖色光。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")

## [param card] 已种植并扣额。复用父类的飞行序号，一笔事务只响一次。
func stamped(card: Card) -> void:
	super(card)
	Fx.sound(self, "coin", -8.0, 1.0 + 0.1 * (SEAL_COUNT - _left))

## 只高亮能借的 [param rect]，保留价格、卡面和按钮状态。
func _draw_eligible(rect: Rect2) -> void:
	var pulse := 0.72 + 0.23 * cos(_age * 4.3 + rect.position.x * 0.02) # 卡缘的扫描脉动。
	Game.corners(self, rect, 15, 4.6, Color(Game.DARK, pulse))
	Game.corners(self, rect.grow(-1.0), 13, 2.6, Color(Game.MINT, pulse))
	var p := Vector2(rect.position.x + rect.size.x * fposmod(_age * 0.65, 1.0), rect.position.y + 2) # 提示不越过卡片上沿。
	Game.star(self, p, 5.5, Color(Game.MOON, pulse))

## 实卡 [param rect] 的底边用 [param balance] 显示未偿还的冷却，不覆盖阳光价格。
func _draw_repaying(rect: Rect2, balance: float) -> void:
	var mark := Vector2(rect.end.x - 8, rect.position.y + 9) # 用过的卡是一格空心。
	draw_rect(Rect2(mark - Vector2(9, 8), Vector2(18, 16)), Color(Game.DARK, 0.93))
	Game.heart(self, mark, 7, 1.0, false)
	var band := Rect2(rect.position.x + 1, rect.end.y - 5, rect.size.x - 2, 4.5) # 仍需等待的冷却长度。
	draw_rect(band, Game.DARK)
	draw_rect(Rect2(band.position + Vector2.ONE, Vector2((band.size.x - 2) * balance, 2.5)), Game.LIFE)

## 位于 [param anchor] 的掌机槽，在本次真实用量从三变为零时依次空掉。
func _draw_receipt(anchor: Vector2) -> void:
	var open := smoothstep(0.45, 1.06, _age) # 保持卡槽周围可操作。
	var close := smoothstep(0.1, CLOSE_TIME, _age - _closed_at) if _closed_at >= 0.0 else 0.0 # 等最后一张真卡恢复。
	var alpha := open * (1.0 - close) # 撤下时随原节点释放。
	if alpha < 0.01:
		return
	var start := anchor - Vector2(0, 8.0 * (1.0 - alpha)) # 展开后与飞行原点完全重合。
	var panel := Rect2(start, RECEIPT) # 沿用原装扮的票据占用范围。
	draw_rect(panel.grow(-1), Color(Game.DARK, alpha * 0.97))
	draw_rect(Rect2(start + Vector2(5, 0), Vector2(RECEIPT.x - 10, 2)), Color(Game.SKY, 0.72 * alpha))
	Game.corners(self, panel, 7.0, 2.4, Color(Game.MINT, alpha))
	for i: int in SEAL_COUNT: # 取用顺序和父类的序号相同。
		var live := i >= SEAL_COUNT - _left # 空心保留原先位置。
		var p := start + _seal_point(i) # 扣除前的亮心。
		var beat := sin(_age * 4.8 - i * 0.8) * 0.85 if live else 0.0 # 未用时才跳动。
		if live:
			Fx.glow(self, p, Vector2(39, 33), Color(Game.LIFE, 0.48 * alpha))
		Game.heart(self, p, 10.8 + beat, alpha, live)
	var enter := Fx.gate(_age, 0.66, 0.99, 1.51, 1.98) # 小猫只在获得次数时跃上卡盒。
	if enter > 0.01:
		var u := smoothstep(0.66, 1.95, _age) # 快速跳到屏幕边缘后消散。
		Game.cat(self, start + Vector2(39 + 127 * u, 56 - 49 * sin(PI * u)), 2.55, _age, enter)

## 将票据 [param anchor] 中的 [param stamp] 飞到 [param rect] 对应的实卡，再缩回该卡的偿还角标。
func _draw_stamp(stamp: Stamp, anchor: Vector2, rect: Rect2) -> void:
	var age := _age - stamp.born # 只响应成功的透支事件。
	var a := anchor + _seal_point(stamp.slot) # 飞出的那一格恰好空掉。
	var b := rect.get_center() # 使用后短暂亮起。
	var end := Vector2(rect.end.x - 8, rect.position.y + 9) # 右上方暗印。
	var u := smoothstep(0.0, 0.32, age) # 先弹起接触。
	var v := smoothstep(0.40, STAMP_TIME, age) # 再收回。
	var p := a.lerp(b, u).lerp(end, v) + Vector2(0, -sin(PI * u) * 29) # 真实卡片始终可点。
	var alpha := 1.0 - v # 不留第二格余量。
	Fx.glow(self, p, Vector2(111, 78), Color(Game.LIFE, alpha * 0.74))
	Game.heart(self, p, lerpf(11.0, 18.0, u) - 10.0 * v, alpha)
	if u < 1.0:
		return
	var ring := smoothstep(0.30, 0.72, age) # 消耗时沿卡边溅开方形星屑。
	for i: int in 8: # 短暂提示没有额外按钮。
		var ray := Vector2.from_angle(i * TAU / 8.0) # 各自离开卡中心。
		Game.star(self, b + ray * (13 + 27 * ring), 6.0 * (1.0 - ring), Color(Game.COIN if i % 2 else Game.MOON, 1.0 - ring))
