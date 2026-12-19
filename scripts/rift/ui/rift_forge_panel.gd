## 铁匠开发面板。付费候选必须先接受或保留；UI不直接改变卡牌或扣款。
extends RiftCommercePanel
class_name RiftForgePanel

## 加工目标及材料选择。
var _target: OptionButton
var _material: OptionButton
var _book: OptionButton
var _donor_book: OptionButton
var _affix: OptionButton
## 操作身份到按钮、显示名。
var _buttons: Dictionary={}
const CAPTIONS: Dictionary={"upgrade":"直接升星","fusion":"融合升星（消耗副卡）","enchant":"安装／覆盖附魔","extract":"提取词条为书","upgrade_book":"提升背包书品质","upgrade_affix":"提升已装词条品质","reroll":"付费洗炼同稀有度候选"}

## [param source] 当前已提交铁匠状态。
func setup(source: RiftRunState) -> void:
	state=source
	var ledger: Dictionary=state.data.commerce
	var limits: Vector2i=state.rules.commerce.forge_limits(int(state.data.floor))
	label("加工 %d/%d · 升星 %d/%d · 洗炼 %d/%d"%[int(ledger.used),limits.x,int(ledger.stars),limits.y,int(ledger.rerolls),state.rules.commerce.reroll_count])
	if not ledger.pending.is_empty():
		var pending: Dictionary=ledger.pending
		label("已付费洗炼：%s → %s"%[book_label(pending.before),book_label(pending.after)])
		label(str(state.rules.build_catalog.affix_catalog.definition_for(pending.after.id).description))
		action_button("接受新词条","accept_reroll",func(): return {})
		action_button("保留原词条（费用不返还）","keep_affix",func(): return {})
		return
	_target=selector("主卡／附魔目标","")
	cards(_target)
	_material=selector("融合副卡（同品种、不高于主卡星级）","")
	cards(_material,true)
	_book=selector("安装／升级的背包书",-1)
	books(_book)
	_donor_book=selector("可选升级材料书（同身份、同品质）",-1)
	books(_donor_book)
	_affix=selector("已有词条（未选择表示新增安装）",-1)
	_target.item_selected.connect(_refresh_affixes)
	for id: String in CAPTIONS:
		_buttons[id]=action_button(str(CAPTIONS[id]),id,_args)
	for node: OptionButton in [_material,_book,_donor_book,_affix]:
		node.item_selected.connect(_refresh_quotes)
	_refresh_affixes(0)

## [param _index] 主卡改变，重建真实词条槽选择。
func _refresh_affixes(_index: int) -> void:
	_affix.clear()
	add_choice(_affix,"未选择／新增",-1)
	var card: Dictionary=state.build.inventory.card(str(value(_target)))
	for index: int in card.get("affixes",[]).size():
		add_choice(_affix,book_label(card.affixes[index]),index)
	_affix.select(0)
	_refresh_quotes(0)

## 唯一选择快照；不接受界面传入价格。
func _args() -> Dictionary:
	return {"target":value(_target),"material":value(_material),"book":value(_book),"donor_book":value(_donor_book),"affix":value(_affix)}

## [param _index] 目标变化后重新获取纯计划；不可操作不扣款。
func _refresh_quotes(_index: int) -> void:
	var args: Dictionary=_args()
	for id: String in _buttons:
		var button: Button=_buttons[id]
		var plan: Dictionary=RiftForgePlan.quote(state,id,args)
		button.disabled=plan.is_empty() or int(state.data.sun)<int(plan.get("cost",0))
		button.text=str(CAPTIONS[id])+" · "+("不可用" if plan.is_empty() else "%d阳光"%int(plan.cost))
