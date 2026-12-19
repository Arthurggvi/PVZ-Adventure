## 随客户端发行的公钥目录；只在载入或导入证书时使用。
extends RefCounted

## 发行者在审核后登记 RSA-3072 公钥 PEM，以稳定 key_id 索引；没有登记时拒绝所有新签发。
const PUBLIC_KEYS: Dictionary = {}
## 已撤销的证书 ID；撤销随应用更新送达，离线旧版本仍使用自己的目录。
const REVOKED_IDS: Array[String] = []
## 修改公钥或撤销表时递增，用于标识本次验证所依据的目录。
const REVISION: int = 1

## 返回 [param key_id] 对应的只读公钥；只接受目录中的公钥文本。
static func public_key(key_id: String) -> CryptoKey:
	var pem: String = PUBLIC_KEYS.get(key_id, "") # 奖励包不能提供或替换可信材料。
	if not pem.begins_with("-----BEGIN PUBLIC KEY-----"):
		return null
	var key := CryptoKey.new() # 不跨档案缓存引擎资源。
	return key if key.load_from_string(pem, true) == OK and key.is_public_only() else null
