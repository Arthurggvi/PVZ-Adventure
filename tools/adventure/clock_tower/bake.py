"""从截面重建钟楼网格。执行 python -B tools/adventure/clock_tower/bake.py --godot <Godot4.7 路径>。"""
import argparse
from itertools import chain
from pathlib import Path
import shutil
import struct
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from isolated_godot import run_isolated


def generate(folder, relics=False):
    """单个构件生存期止于写入，避免保留全部 Python 顶点。"""
    from gears import gear_parts
    from hall import hall_parts
    from orrery import astro_parts
    from carriage import deck_parts
    from escapement import escapement_parts
    from transmission import transmission_parts
    from works import workshop_parts
    from quadrant import quadrant_parts
    if relics:
        from loom import loom_parts
        from seraph import seraph_parts
        from cathedral import cathedral_parts
        stream = chain(loom_parts(), seraph_parts(), cathedral_parts())
    else:
        stream = chain(gear_parts(), hall_parts(), astro_parts(), deck_parts(), escapement_parts(),
                       transmission_parts(), workshop_parts(), quadrant_parts())
    with (folder / 'parts.bin').open('wb') as output:
        output.write(bytes(4))
        names = set()  # 运输轨和机台滑轨共享构件表，禁止同名覆盖。
        for index, part in enumerate(stream):
            if part.name in names:
                raise ValueError(f"部件重名 {part.name}")
            names.add(part.name)
            part.write(output)
        output.seek(0)
        output.write(struct.pack('<I', index + 1))


def bake(executable, relics=False):
    """两道加工独占临时目录、子进程树与日志。最后原子替换交付资源。"""
    base = ROOT.parent / '_review'
    base.mkdir(exist_ok=True)
    asset = ROOT / 'assets/adventure/clock_tower' / ('relics.res' if relics else 'mechanism.res')
    with tempfile.TemporaryDirectory(prefix='clock-mesh-', dir=base) as work:
        folder = Path(work)
        (folder/'project.godot').write_text('config_version=5\n[application]\nconfig/name="ClockForge"\n', encoding="utf8")
        shutil.copyfile(HERE/'pack.gd', folder/'pack.gd')
        if relics:
            shutil.copyfile(HERE/'intaglio.gd', folder/'intaglio.gd')
        for name, cmd in [
            ('forms', [sys.executable,'-B',str(__file__),'--parts',str(folder)]+(['--relics'] if relics else [])),
            ('pack', [str(executable.resolve()),'--headless','--path',str(folder),'--script','res://pack.gd',
                      '--log-file',str(folder/'pack.log')])]:
            run = folder / name
            logs = folder / (name+'.log')
            console = folder / (name+'.out')
            code, failure = run_isolated(cmd, run, console, logs, 90., cwd=folder)
            info = (logs if logs.exists() else console).read_text(encoding='utf8', errors='replace')
            print(info[-3100:])
            if code or failure or 'ERROR:' in info:
                raise RuntimeError((name,code,failure))
        asset.parent.mkdir(parents=True,exist_ok=True)
        (folder/'mechanism.res').replace(asset)
        print('Packed', asset.stat().st_size, 'bytes')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument('--godot',type=Path)
    modes.add_argument('--parts',type=Path,help=argparse.SUPPRESS)
    parser.add_argument('--relics',action='store_true',help='只构建织布机、六翼与噩梦井壁')
    args = parser.parse_args()
    if args.parts:
        generate(args.parts,args.relics)
    else:
        bake(args.godot,args.relics)
