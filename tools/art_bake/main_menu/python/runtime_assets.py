"""把批准的美术工作目录无损发布为原生资源；不把生成脚本或外部路径带入游戏。"""
from pathlib import Path
from tempfile import TemporaryDirectory
import filecmp,hashlib,json,os,shutil,subprocess,time

import numpy as np
from PIL import Image

from .entry_assets import mask_channels, polygon_mask
from .render_regions import scan_source
from .packed_textures import prepare
from .texture_regions import bounds, scan_source as scan_texture_regions, source_pixels


def save_pack(request: dict, tools_config: Path, staging: Path, log: Path) -> None:
    """用独立 user:// 保存并重开原生纹理；异常刷屏或超过两分钟即停止该发布进程。"""
    code = Path(__file__).resolve().parents[1] # 调用工程中的唯一 Godot 资源保存器。
    settings = json.loads(tools_config.read_text(encoding="utf-8-sig")) # 离线工具安装位置。
    request_path = staging / "request.json" # 暂存输入只在本次发布时有效。
    request_path.write_text(json.dumps(request, indent=2), encoding="utf-8")
    env = os.environ.copy() # Windows/Linux 的制作进程均使用本次暂存区。
    for key in ("APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
        folder = staging / key
        folder.mkdir(exist_ok=True)
        env[key] = str(folder)
    engine_log = staging / "godot.log" # 显式接管引擎自带日志。
    command = [settings["godot"], "--headless", "--path", str(tools_config.parent / "godot"),
               "--log-file", str(engine_log), "--script", str(code / "godot/publish_runtime_pack.gd"),
               "--", str(request_path)]
    deadline = time.monotonic() + 120 # 六张新输入与原有纹理共用一个有限时的离线进程。
    limit = 4 * 1048576 # 终端与引擎日志共用 4 MiB 运行上限，各自保留最多 4 MiB。
    with log.open("wb") as stream, subprocess.Popen(command, env=env, stdout=stream, stderr=subprocess.STDOUT) as process:
        try:
            while process.poll() is None:
                total = log.stat().st_size + (engine_log.stat().st_size if engine_log.exists() else 0)
                if time.monotonic() >= deadline or total > limit:
                    raise RuntimeError("Native resource publishing exceeded its time or log limit")
                time.sleep(0.05)
        finally:
            if process.poll() is None:
                process.kill()
                process.wait(timeout=5)
            stream.truncate(min(log.stat().st_size, limit))
            if engine_log.is_file() and engine_log.stat().st_size > limit:
                with engine_log.open("r+b") as diagnostics:
                    diagnostics.truncate(limit)
    with log.open("rb") as stream: # 只读取有界的发布诊断；临时引擎日志随目录清理。
        output = stream.read(4 * 1048576).decode("utf-8", errors="replace")
    if process.returncode or "ERROR:" in output or "NATIVE_MENU_PACK_OK" not in output:
        raise RuntimeError("Native resource publishing failed: " + output[-6000:])


def _install_verified(pack: Path, destination: Path, backups: Path) -> None:
    """同一数据盘上发布已全部重开的资源，替换失败时还原已更新文件。"""
    installed = [] # 只记录本次确实更换的目标及其旧版本。
    try:
        files = sorted((p for p in pack.rglob("*") if p.is_file()), key=lambda p: (p.suffix != ".res", p))
        for source in files: # 先原生贴图，再放描述其物理布局的清单。
            relative = source.relative_to(pack) # 拷贝范围仅限本次暂存包。
            target = destination / relative
            previous = backups / relative # 旧文件保留至同一批次全部成功。
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.is_file():
                if filecmp.cmp(source, target, shallow=False):
                    continue
                previous.parent.mkdir(parents=True, exist_ok=True)
                try:
                    os.link(target, previous) # 不复制上一版资源的字节。
                except OSError:
                    shutil.copy2(target, previous) # 不支持硬链接的数据盘同样能回滚。
            source.replace(target)
            installed.append((target, previous))
    except BaseException:
        for target, previous in reversed(installed): # 未成功替换的旧文件始终留在原位置。
            if previous.exists():
                previous.replace(target)
            else:
                target.unlink()
        raise


def stage_noticeboard(staging: Path, code: Path, spec: dict, entries: Path) -> tuple[dict, dict, dict]:
    """暂存告示栏和投影的合成位置，并从木栏轮廓派生局部高亮蒙版。"""
    config = json.loads(entries.read_text(encoding="utf-8")) # 沿用正式入口的画幅和高亮样式。
    art = code / spec["art"] # 木栏与报纸的透明画片。
    shadow_art = code / spec["shadow_art"] # 与底图建筑阴影同方向的投影画片。
    with Image.open(art) as image: # 读取高亮蒙版的唯一轮廓源。
        width, height = image.size # 局部蒙版在母图上的范围。
        alpha = np.asarray(image.getchannel("A")).astype(np.float32) / 255 # 高亮权重的初始覆盖率。
    x, y = spec["origin"] # 木栏在母图中的左上角。
    offset_x, offset_y = spec["shadow_offset"] # 投影相对木栏的偏移，单位为原画像素。
    shadow_x, shadow_y = x + offset_x, y + offset_y # 投影在母图中的左上角。
    canvas_width, canvas_height = config["canvas"] # 正式菜单母图尺寸。
    if x < 0 or y < 0 or x + width > canvas_width or y + height > canvas_height:
        raise ValueError("Noticeboard lies outside the coastal canvas")
    with Image.open(shadow_art) as shadow: # 合成前核对透明画片的实际包围盒。
        if not (0 <= shadow_x <= canvas_width - shadow.width and 0 <= shadow_y <= canvas_height - shadow.height):
            raise ValueError("Noticeboard shadow lies outside the coastal canvas")
    mask = staging / "noticeboard.rg8" # 高亮材质读取的局部两通道数据。
    channels = np.stack(mask_channels(alpha, config["style"]), axis=-1) # R 为填色，G 为内缘。
    np.uint8(np.clip(channels, 0, 1) * 255 + .5).tofile(mask)
    key = "entry_assets/noticeboard.png" # 运行时高亮纹理目录中的逻辑名称。
    return (
        {"file": str(art), "origin": [x, y], "shadow_file": str(shadow_art), "shadow_origin": [shadow_x, shadow_y]},
        {key: {"file": str(mask), "size": [width, height], "format": "RG8"}},
        {key: [x, y, width, height]},
    )


def stage_furniture_market(staging: Path, entries: Path) -> tuple[dict, dict]:
    """从正式母图上的皮卡轮廓烘焙局部 RG8，沿用建筑内缘和透明度规则。"""
    config = json.loads(entries.read_text(encoding="utf-8"))
    entry = next(spec for spec in config["entries"] if spec["id"] == "furniture_market")
    width, height = config["canvas"]
    mask = np.zeros((height, width), np.float32)
    for outline in entry["shape"]:
        np.maximum(mask, polygon_mask(outline, (width, height)), out=mask)
    channels = mask_channels(mask, config["style"])
    x, y, w, h = bounds(np.any(np.stack(channels, axis=-1) > 0, axis=-1))
    region = np.stack([channel[y:y + h, x:x + w] for channel in channels], axis=-1)
    source = staging / "furniture_market.rg8"
    np.uint8(np.clip(region, 0, 1) * 255 + .5).tofile(source)
    key = "entry_assets/furniture_market.png"
    return {key: {"file": str(source), "size": [w, h], "format": "RG8"}}, {key: [x, y, w, h]}


def publish(workspace: Path, tools_config: Path) -> None:
    code=Path(__file__).resolve().parents[1]
    repo=code.parents[2]
    spec=json.loads((code/'runtime_inputs.json').read_text(encoding='utf-8'))
    assert hashlib.sha256((workspace/'master_original.png').read_bytes()).hexdigest()==spec['master_sha256']
    for relative in spec['files']:
        if not (workspace/relative).is_file():raise FileNotFoundError(workspace/relative)
    regions = scan_source(workspace)
    destination=repo/'assets/adventure/main_menu/coastal'
    (destination/'config').mkdir(parents=True,exist_ok=True)
    # 在任何复制前验证所有权，不能让一项同时归制作源和正式运行配置所有。
    assert not set(spec['configs']).intersection(spec['runtime_owned_configs']), 'Conflicting config ownership'
    for name in spec['runtime_owned_configs']:
        if not (destination/'config'/f'{name}.json').is_file():raise FileNotFoundError('Runtime config missing: '+name)
    report_dir=workspace/'reports';report_dir.mkdir(exist_ok=True)
    log=report_dir/'publish_runtime.log'
    with TemporaryDirectory(prefix=".coastal-publish-", dir=destination.parent) as folder:
        staging = Path(folder) # 同盘暂存，Godot 编辑器不导入中间文件。
        (staging / ".gdignore").touch()
        pack = staging / "pack" # 正式包仅在新资源均保存重开成功后变更。
        texture_regions = scan_texture_regions(workspace) # 原有船、风和发光纹理的裁切区域。
        packed, new_regions, atlas = prepare(staging, lambda key: source_pixels(workspace,key))
        texture_regions.update(new_regions)
        noticeboard, notice_mask, notice_region = stage_noticeboard(
            staging, code, spec["noticeboard"], destination / "config/entries.json",
        ) # 投影随地表着色，高亮仍只取木栏轮廓。
        market_mask, market_region = stage_furniture_market(staging, destination / "config/entries.json")
        packed.update(notice_mask)
        packed.update(market_mask)
        texture_regions.update(notice_region)
        texture_regions.update(market_region)
        report = staging / "native_resources.json" # 验证证据仅在同批次安装成功后保留。
        request = {"source":str(workspace),"output":str(pack),"installed_pack":str(destination),
                   "files":spec["files"] + list(notice_mask) + list(market_mask), "texture_regions":texture_regions,
                   "noticeboard":noticeboard, "packed_inputs":packed, "receiver_atlas":atlas, "report":str(report)}
        save_pack(request, tools_config, staging, log)
        for name in spec["configs"]: # 只复制归美术制作管线所有的配置。
            shutil.copy2(workspace/"config"/f"{name}.json", pack/"config"/f"{name}.json")
        (pack/"config/render_regions.json").write_text(json.dumps(regions,indent=2)+"\n",encoding="utf-8")
        _install_verified(pack, destination, staging/"previous")
        shutil.copyfile(report, report_dir/report.name)
    print('RUNTIME_ASSETS_PUBLISHED',destination,flush=True)
