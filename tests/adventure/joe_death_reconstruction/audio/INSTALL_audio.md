# 音频安装与重建

此源码备份内包含两条可直接安装的正式 OGG：
- joe_death_final.ogg：48 kHz、立体声、8.000 秒，主爆 4.400 秒。
- joe_death_continue.ogg：48 kHz、立体声、5.000 秒，主爆 2.650 秒。

WAV母版、MP3试听和原始下载缓存保留在原远程 audio 目录；本备份没有重复打包它们。
audio_transfer_manifest.json 记录本次私有传输后逐文件核对的 SHA-256、采样数和声道。

## 安装
将本 audio 目录与预览其余源码一起放回：
res://tests/adventure/joe_death_reconstruction/audio/

正式预览可直接使用两条 OGG，不需要下载源素材或重新合成。
完整许可和制作说明见 README_audio.md、sources.json。

## 可选重建
依赖 Python、NumPy、FFmpeg，全部脚本只向当前 audio 目录写入。
在该 audio 目录运行：

```text
python fetch_sources.py
python build_audio.py
python finalize_metadata.py
python analyse_audio.py
python verify_audio.py
```

fetch_sources.py 从已核实的公开 CC0 地址下载缓存，无需登录或付费。
build_audio.py 还会只读复制原工程既有的：
assets/adventure/zombies/arbiter_x/audio/impact_explosion.ogg
assets/adventure/zombies/arbiter_x/audio/touchdown_scrape.ogg

finalize_metadata.py 补全这两份项目派生素材的来源和哈希。
之后可在保留 sources/ 缓存的情况下离线重复重建。
所有重建、测量和解码均输出文件或标准输出，不调用声卡播放、不改系统音量。

