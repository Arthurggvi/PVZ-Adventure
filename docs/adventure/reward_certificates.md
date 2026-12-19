# 官方限定奖励签发与导入

开发者签名确认这一次授予声明。持有者身份依赖档案 UID 和维护者独立核对的申请记录。复制同一合法身份和证书仍然可用。挑战声明按记录的规则和证据审核，无法证明没有隐藏试跑或之后的辅助操作。

## 发行前配置

公开实现位于 `scripts/adventure/player/reward_certificate.gd`。在 `reward_trust.gd` 的 `PUBLIC_KEYS` 中按稳定的 `key_id` 登记 RSA-3072 的 SPKI 公钥 PEM（`BEGIN PUBLIC KEY`），每次改公钥或撤销表递增 `REVISION`。当前目录为空，客户端拒绝所有新签名奖励；本次没有生成或部署发行身份。新增编号须在相应装备定义的 `edition_inscriptions` 登记。撤销某个证书时将其 ID 列入 `REVOKED_IDS`；旧的离线客户端要更新后才获知撤销。

私钥与维护者唯一的 SQLite 签发登记均放在工程、Git 工作树和发行包以外。独立备份私钥与登记，限制其文件权限。签发端按证书 ID 及（奖励定义、发行编号）分别去重；不同登记库之间不会自动协调。登记保留申请的私有归属引用与实际签名包，请勿发布整个登记或玩家材料。

## v1 声明与文件格式

签发命令的 `--claim` 接受有界 UTF-8 JSON 对象，拒绝重复字段。待签名字段严格按下表顺序编码。领域前缀是 ASCII `PVZA-REWARD-v1` 后加一个零字节。整数为四字节无符号大端，字符串为四字节大端 UTF-8 字节长度及字符串的 UTF-8 字节。编码结果取 SHA-256，再使用 Godot `Crypto.sign(HASH_SHA256, digest, key)`。验签用相同摘要和 `Crypto.verify`。

| 字段 | 允许值 |
| --- | --- |
| certificate_schema | JSON 整数 1 |
| certificate_id | 维护者独立分配的 32 个小写十六进制字符，永不复用 |
| key_id | 登记公钥的标识 |
| profile_uid | 已确认归属的档案 UID，64 个小写十六进制字符 |
| reward_definition_id | 正式目录中具有发行编号的装备定义标识 |
| edition_uid | 已登记的正整数发行号，上限 2147483647 |
| grant_basis | manual、historical 或 challenge_review |
| ruleset_id / ruleset_digest | 挑战审核填写规则标识及规则文件 SHA-256，其他类型使用两个空字符串 |
| challenge_id | 挑战审核的申请标识，其他类型使用空字符串 |
| evidence_digest | 实际审核材料文件或材料清单的 SHA-256，所有类型必填 |
| issued_at_utc | 签发者提供的 UTC 秒，格式 YYYY-MM-DDTHH:MM:SSZ，1970 年起 |
| claim_scope | 对应三种授予依据分别为 developer_award、historical_grant、reviewed_challenge_result |

标识符长度为 1 至 64，允许英文字母、数字、下划线、点和连字符；摘要统一为 64 位小写十六进制。外层文件为两个字段 `payload`、`signature` 组成的紧凑 JSON，键排序、无 BOM、无换行或尾随空格。签名是 384 个字节的标准 base64 编码。相同字段的重复写法、未知字段、非规范数值、超出 4096 字节的文件以及错误签名都不能安装。存档保存证书包的完整规范字符串，验证投影不入档。

## 维护者命令

在已导入资源的 Godot 工程中，使用 Python 3.9+、Windows 或 Linux。下面的尖括号代表实际参数。

```text
python tools/issue_valhalla_badge.py <godot> issue --claim <声明.json> --evidence <材料> --private-key <外置私钥> --registry <私有登记.sqlite> --recipient-record <已核实申请引用> --approve-issue --output <新证书包>
python tools/issue_valhalla_badge.py <godot> verify <证书包>
python tools/issue_valhalla_badge.py <godot> import <证书包> <来源目录/GlobalSaveGame.json> <尚不存在的输出目录>
python tools/issue_valhalla_badge.py <godot> export <私有登记.sqlite> <certificate_id> <尚不存在的证书包路径>
```

挑战审核的签发命令还须指定 `--rules <规则文件>`。维护者先核对收件人、材料与声明，然后显式授权；工具按实际文件计算规则与证据摘要。私钥只在专用 Godot 进程中载入。签发结果通过当前发行公钥校验后，先提交私有登记，再交付证书包；若输出失败，使用 export 取回同一份原包。verify 只需要已发布的验证器和内置公钥，不读来源档案。

import 用正式读取协议解析指定源档，核验 UID、签名和发行编号，将证书与装备作为同一提交写入全新目录。已持有同一发行号的历史实例可保留装备 UID 并补签。重复导入完全相同的原包不会增加实例；证书 ID 或编号冲突拒绝写入。保存失败回滚到导入前的装备和授权状态。正式客户端也可通过 `PlayerTransaction.import_reward_certificate(expected, certificate)` 对当前已载入档案执行同一事务。

## 历史兼容

旧存档中原已持有且与历史发放记录匹配的实例保留效果，显示“历史授予”。默认不按自报 UID 补发；维护者可在 ProfileEquipmentBinding 的 _PENDING_DELIVERIES 中显式批准已经核实的历史发行号（当前仅英灵殿徽章 0002）。登录事务按历史归属补发缺失实例或恢复同号未签名实例，已有实例不重复创建，不覆盖签名声明，不自动装配。此类补发依旧显示历史授予，并不提供密码学身份认证；同一合法 UID 的离线复制档案无法区分。旧记录不会自动标成签名认证。人工审核后可使用 historical 声明补签。缺失、错误或已撤销的证书只停止对应编号的装备资格，其他成长继续使用。
