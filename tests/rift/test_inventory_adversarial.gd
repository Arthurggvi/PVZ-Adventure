## 独立对抗入口：生产交易与实际 UI；失败即非零退出。
extends Node
const Commerce=preload("res://tests/rift/inventory_adversarial_transactions.gd")
const ViewCases=preload("res://tests/rift/inventory_adversarial_views.gd")
var passed: int=0
var failed: int=0
func check(ok: bool,label: String)->bool:
	if ok: passed+=1
	else:
		failed+=1
		printerr("ADVERSARIAL FAIL ",label)
	return ok
func _ready()->void:
	_run.call_deferred()
func _run()->void:
	if not OS.get_user_data_dir().contains("pvz-rift-inventory-adversarial"):
		get_tree().quit(2)
		return
	var rules: RiftRunRules=load(RiftModeAccess.RULES)
	var state: RiftRunState=Commerce.run(self,rules)
	if check(state!=null,"transaction fixture ready"):
		await ViewCases.run(self,state)
	print("RIFT_INVENTORY_ADVERSARIAL_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
