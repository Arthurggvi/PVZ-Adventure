"""生成、核验、导入和取回官方限量奖励证书；命令只接收显式路径。"""

import argparse
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import time

import reward_issuer_registry as registry


def _arguments():
    """建立四个独立命令，发放与已经签发的证书导入分开授权。"""
    parser = argparse.ArgumentParser(description=__doc__)  # 保留既有工具路径和 Godot 可执行文件首参。
    parser.add_argument("godot", type=Path, help="本机 Godot 可执行文件（export 不启动引擎）")
    commands = parser.add_subparsers(dest="action", required=True)  # 旧的无凭证直发参数不再接受。
    sign = commands.add_parser("issue", help="根据人工审核资料签发并登记")  # 只供维护者。
    sign.add_argument("--claim", type=Path, required=True, help="已填写全部协议字段的审核声明 JSON")
    sign.add_argument("--evidence", type=Path, required=True, help="实际审核的材料或材料清单")
    sign.add_argument("--rules", type=Path, help="挑战规则原始文件，挑战审核必填")
    sign.add_argument("--private-key", type=Path, required=True, help="仓库外维护者 RSA-3072 私钥")
    sign.add_argument("--registry", type=Path, required=True, help="维护者固定使用的仓库外 SQLite 登记")
    sign.add_argument("--recipient-record", required=True, help="私有申请/获奖人核验记录的引用")
    sign.add_argument("--approve-issue", action="store_true", help="确认已核对身份、规则和证据并授权此签发")
    sign.add_argument("--output", type=Path, required=True, help="尚不存在的证书包文件")
    verify = commands.add_parser("verify", help="独立核验已签发的证书，无需玩家档案")  # 无私钥或登记依赖。
    verify.add_argument("certificate", type=Path)
    install = commands.add_parser("import", help="严格核验并写入指定玩家档案的新副本")  # 来源文件只读。
    install.add_argument("certificate", type=Path)
    install.add_argument("source", type=Path, help="来源 GlobalSaveGame.json")
    install.add_argument("destination", type=Path, help="尚未创建的输出目录")
    recover = commands.add_parser("export", help="从登记取回原始证书包")  # 登记提交后交付失败可恢复。
    recover.add_argument("registry", type=Path)
    recover.add_argument("certificate_id")
    recover.add_argument("output", type=Path)
    return parser.parse_args()


def _invoke(godot: Path, project: Path, scratch: Path, arguments: list, extra: dict):
    """在 scratch 中用 godot 运行 project 的 arguments 指令，extra 只用于签发进程。"""
    env = os.environ.copy()  # 避免继承其他签发者遗留的私钥路径。
    env.pop("PVZ_REWARD_KEY", None)
    env.update(APPDATA=str(scratch), LOCALAPPDATA=str(scratch), XDG_DATA_HOME=str(scratch),
               XDG_CONFIG_HOME=str(scratch), XDG_CACHE_HOME=str(scratch), PVZ_REWARD_ISOLATED=str(scratch), **extra)
    log = scratch / "godot.log"  # 单次日志有界，只检查成功标志，不回显私密数据或路径。
    command = [str(godot.resolve()), "--headless", "--path", str(project), "--log-file", str(log),
               "--scene", "res://tools/issue_valhalla_badge.tscn", "--", *arguments]
    with subprocess.Popen(command, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) as process:
        deadline = time.monotonic() + 40  # 超时阻止异常脚本持续写入。
        while process.poll() is None:
            if time.monotonic() >= deadline or (log.exists() and log.stat().st_size > 4 * 1024 * 1024):
                process.kill()
                process.wait()
                raise ValueError("Godot 超时或日志达到上限，奖励操作已中止")
            time.sleep(0.05)
    if process.returncode or not log.is_file() or log.stat().st_size > 4 * 1024 * 1024:
        raise ValueError("Godot 未完成奖励操作；请核对签发配置、证书和输入路径")
    if b"REWARD_COMMAND_OK" not in log.read_bytes().splitlines():
        raise ValueError("Godot 未报告奖励操作成功")


def main():
    """解析维护者指令、隔离运行环境并给出明确退出状态。"""
    args = _arguments()  # 启动前先检查全部显式授权参数。
    project = Path(__file__).resolve().parents[1]  # 引擎与证书校验使用同一工程。
    if args.action == "export":
        registry.export(args, project)
    else:
        if sys.platform not in ("win32", "linux") or not args.godot.is_file():
            raise ValueError("需要 Windows/Linux 的 Godot 可执行文件以隔离用户目录")
        with tempfile.TemporaryDirectory(prefix="pvz_reward_", dir=project.parent) as directory:
            scratch = Path(directory).resolve()  # 避免后台服务接触真实用户档案。
            if args.action == "issue":
                registry.issue(args, project, scratch, lambda cmd, extra: _invoke(args.godot, project, scratch, cmd, extra))
            elif args.action == "verify":
                _invoke(args.godot, project, scratch, ["verify", str(args.certificate.resolve())], {})
            else:
                _invoke(args.godot, project, scratch, ["import", str(args.certificate.resolve()),
                        str(args.source.resolve()), str(args.destination.resolve())], {})
    print("奖励操作已完成。")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, KeyError, sqlite3.Error) as error:
        raise SystemExit(f"奖励操作失败：{error}") from None
