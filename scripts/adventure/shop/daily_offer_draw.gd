## 按固定日期种子选择货品。时装和家具共用，抽取不改变全局随机状态。
extends RefCounted

## 从 [param pool] 中按 [param seed_key] 无放回取出至多 [param count] 个不同条目，保持原目录不变。
static func sample(pool: Array[String], count: int, seed_key: String) -> Array[String]:
	var remaining: Array[String] = pool.duplicate() # 保留目录顺序，使同个种子始终选择同一组。
	var rng := RandomNumberGenerator.new() # 独立的货架随机流。
	rng.seed = seed_key.sha256_text().left(15).hex_to_int()
	var result: Array[String] = [] # 展示顺序与实际抽取顺序一致。
	for _slot: int in mini(count, remaining.size()): # 一次划掉一个货品，禁止重复上架。
		result.append(remaining.pop_at(rng.randi_range(0, remaining.size() - 1)))
	return result
