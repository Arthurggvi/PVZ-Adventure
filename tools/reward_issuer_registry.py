"""维护者的私有签发登记。只存证书、归属申请引用和必要摘要。"""

import hashlib
import json
from pathlib import Path
import sqlite3


def _external(path: Path, project: Path) -> Path:
    """解析 path 的真实位置，禁止把签发材料或登记写入 project 或其他 Git 工作树。"""
    actual = path.resolve()  # 跟随符号链接后检查实际归属。
    if actual.is_relative_to(project) or any((part / ".git").exists() for part in actual.parents):
        raise ValueError("私钥和签发登记必须存放在源码工作树之外")
    return actual


def _unique(pairs):
    """将 pairs 恢复为对象，拒绝出现相同名称的两个声明字段。"""
    result = {}  # 每个名字只能进入声明一次。
    for name, value in pairs:  # 保留原始键值以便类型校验。
        if name in result:
            raise ValueError("审核声明含重复字段")
        result[name] = value
    return result


def _digest(path: Path) -> str:
    """按原字节流计算 path 的 SHA-256，不记录审核材料内容。"""
    digest = hashlib.sha256()  # 支持大体积录像和规则材料，不整文件读入内存。
    with path.open("rb") as stream:  # 只读维护者指定的材料。
        for block in iter(lambda: stream.read(1024 * 1024), b""):  # 每次最多 1 MiB。
            digest.update(block)
    return digest.hexdigest()


def _publish(path: Path, wire: bytes):
    """将 wire 完整写入全新 path；出现短写或 I/O 错误时释放不完整输出。"""
    with path.open("xb") as stream:  # 永不覆盖维护者已有文件。
        try:
            if stream.write(wire) != len(wire):
                raise OSError("证书包写入不完整")
            stream.flush()
        except OSError:
            stream.close()
            path.unlink(missing_ok=True)
            raise


def issue(args, project: Path, scratch: Path, invoke):
    """检查 args 的证据与显式审核，在 scratch 签发，由 invoke 启动 project 的正式验证器。"""
    if not args.approve_issue or args.output.exists() or not args.recipient_record.strip() or len(args.recipient_record) > 256:
        raise ValueError("需要人工授权、有效归属记录引用和全新证书输出路径")
    registry = _external(args.registry, project)  # 维护者固定使用同一私有登记库。
    private_key = _external(args.private_key, project)  # Python 仅检查路径；不读取密钥内容。
    if not private_key.is_file():
        raise ValueError("找不到外置签发私钥")
    with args.claim.open("rb") as stream:  # 有界读取防止将任意档案作为声明解析。
        source = stream.read(4097)  # 多取一个字节区分刚好达到上限和超限。
    if len(source) > 4096:
        raise ValueError("审核声明超过大小上限")
    claim = json.loads(source.decode("utf-8"), object_pairs_hook=_unique)  # Godot 负责协议字段的最终判定。
    if not isinstance(claim, dict) or claim.get("evidence_digest") != _digest(args.evidence):
        raise ValueError("声明的审核材料摘要与指定文件不一致")
    if claim.get("grant_basis") == "challenge_review":
        if args.rules is None or claim.get("ruleset_digest") != _digest(args.rules):
            raise ValueError("挑战审核的规则摘要与指定规则文件不一致")
    elif args.rules is not None:
        raise ValueError("只有挑战审核接受独立规则文件")
    prepared = scratch / "claim.json"  # 规范 ASCII 声明由 Godot 再次按类型解码、逐字节回比。
    prepared.write_text(json.dumps(claim, sort_keys=True, ensure_ascii=True, separators=(",", ":"), allow_nan=False), encoding="ascii")
    signed = scratch / "signed.json"  # 登记事务提交前，凭证只存在于本次隔离目录。
    with sqlite3.connect(registry, timeout=5) as db:  # 串行登记同一证书和发行号。
        db.execute("""CREATE TABLE IF NOT EXISTS grants (
            certificate_id TEXT PRIMARY KEY NOT NULL, reward TEXT NOT NULL, edition INTEGER NOT NULL,
            recipient_record TEXT NOT NULL, package BLOB NOT NULL, UNIQUE(reward,edition))""")
        db.execute("BEGIN IMMEDIATE")
        identity = (claim["certificate_id"], claim["reward_definition_id"], claim["edition_uid"])  # 发行号跨受领档案唯一。
        if db.execute("SELECT 1 FROM grants WHERE certificate_id=? OR (reward=? AND edition=?)", identity).fetchone():
            raise ValueError("证书 ID 或这款奖励的发行编号已登记；原包可用 export 取回")
        invoke(["issue", str(prepared), str(signed)], {"PVZ_REWARD_KEY": str(private_key)})
        wire = signed.read_bytes()  # 仅接收已通过 Godot 公钥回验的证书。
        if not 0 < len(wire) <= 4096:
            raise ValueError("签发器没有返回完整证书")
        db.execute("INSERT INTO grants VALUES (?,?,?,?,?)", (*identity, args.recipient_record.strip(), wire))
    _publish(args.output, wire)  # 先登记后交付；交付失败不重新签发。


def export(args, project: Path):
    """用 args 中的证书 ID 从 project 之外的登记取回原包并写入全新路径。"""
    registry = _external(args.registry, project)  # 只读访问已有登记，不意外新建空数据库。
    with sqlite3.connect(registry.as_uri() + "?mode=ro", uri=True) as db:  # 文件不存在时直接失败。
        row = db.execute("SELECT package FROM grants WHERE certificate_id=?", (args.certificate_id,)).fetchone()  # 精确匹配原证书。
    if row is None:
        raise ValueError("登记中没有该证书 ID")
    _publish(args.output, row[0])
