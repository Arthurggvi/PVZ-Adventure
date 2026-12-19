## 按需打开的纯文本历史窗口，每页10局，不实例化任何历史卡牌。
extends AcceptDialog
class_name RiftHistoryPanel

## 当前档案仓库与分页游标。
var _repository: RiftRunRepository
var _page: int=0
## 每次换页只重建摘要文本。
var _body: VBoxContainer
var _previous: Button
var _next: Button

## [param repository] 绑定当前档案的仓库。
func setup(repository: RiftRunRepository) -> void:
	_repository=repository
	title="时空乱流 · 历史对局"
	get_ok_button().text="关闭"
	var column:=VBoxContainer.new() # 原生布局，仅一个滚动区。
	add_child(column)
	var scroll:=ScrollContainer.new() # 只承载当前页。
	scroll.custom_minimum_size=Vector2(300,300)
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_body=VBoxContainer.new()
	_body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)
	var navigation:=HBoxContainer.new() # 简单分页，不常驻其他页面。
	column.add_child(navigation)
	_previous=Button.new()
	_previous.text="上一页"
	_previous.pressed.connect(func():
		_page=maxi(0,_page-1)
		_refresh())
	navigation.add_child(_previous)
	_next=Button.new()
	_next.text="下一页"
	_next.pressed.connect(func():
		_page+=1
		_refresh())
	navigation.add_child(_next)
	_refresh()

## 只请求当前页，失败不展示过期档案。
func _refresh() -> void:
	for child: Node in _body.get_children(): # 先移除旧页。
		_body.remove_child(child)
		child.queue_free()
	var page: Dictionary=_repository.history_page(_page) # 有界纯数据。
	_previous.disabled=_page<=0 or page.is_empty()
	_next.disabled=page.is_empty() or (_page+1)*int(page.get("size",10))>=int(page.get("count",0))
	if page.is_empty():
		_line("历史账本不可读取，原存档保留。")
		return
	_line("今日已结算 %d局 · 累计原始分 %d · 下局效率 %.2f%%"%[int(page.daily_runs),int(page.daily_raw),float(page.efficiency)*100.0])
	_line("今日金币 %d / %d"%[int(page.daily_coins),int(page.daily_coin_cap)])
	_line("累计已结算耗时 "+RiftSettlementPanel.duration(int(page.total_ms))+" · 总对局 %d"%int(page.total_runs))
	_line("最近 %d局 · 第%d页"%[int(page.count),_page+1])
	if page.rows.is_empty():
		_line("暂无历史对局。")
	for row: Dictionary in page.rows: # 当前页10条轻量摘要。
		var stamp: String=Time.get_datetime_string_from_unix_time(int(row.ended_at)+int(page.day_offset),true)
		_line("%s · 第%d层 / 第%d房 · Boss %d\n耗时 %s    构筑 %.1f    成绩 %d    有效奖励分 %d"%[stamp,int(row.floor),int(row.room),int(row.bosses),RiftSettlementPanel.duration(int(row.elapsed_ms)),float(row.build_x2)/2.0,int(row.score),int(row.effective)])
		_body.add_child(HSeparator.new())

## [param message] 自动换行摘要。
func _line(message: String) -> void:
	var node:=Label.new() # 不加载卡面或关卡资源。
	node.text=message
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(node)
