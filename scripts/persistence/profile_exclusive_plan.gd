## 主线程事务候选接口。prepare 仅返回纯值存档及业务结果；publish 只能在正式晋升之后调用。
extends RefCounted

## 写入前由唯一提交票据提供，供必须绑定父档原字节的候选使用，不改变既有四字段上下文。
var parent_digest: String = ""

func prepare(_context: Dictionary) -> Dictionary:
	return {"result": {"ok": false, "message": "未实现候选事务。"}}

func publish() -> bool:
	return false
