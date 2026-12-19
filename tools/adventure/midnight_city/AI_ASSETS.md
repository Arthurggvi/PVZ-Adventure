# 不日城 v0.3 AI 资产记录

本轮建筑、车辆、路灯、车台、直升机和近景构件均由本项目的可编辑几何模型构造并分通道烘焙。AI 仅生成电视广告内的平面展览海报，不参与城市透视、底图光晕或道路反射。

## CITY GALLERY / AFTER HOURS

- 生成日期：2026-12-12。
- 生成工具：当前会话内置 `image_gen`；没有指定或假定底层模型名。
- 原始输出：1672×941 PNG。
- 运行版本：768×432 WebP，quality=92，50,438 bytes。
- 正式资源：`assets/adventure/midnight_city/v3/ads/gallery_after_hours.webp`。
- 运行文件 SHA256：`3c92d278c2f7c0c3af4c82c8727e29debc6cf531eaeafc394158a3e5dd3c0abb`。
- 审核：查看原图及实际缩小后的街头屏幕；保留暗紫底、哑光雕塑和局部淡紫轮廓光，无湿润镜面、城市背景或固化的光晕。
- 尺寸差异：提示词要求 1536×864，工具实际输出以上述 1672×941 为准。

## 实际提示词

```text
Use case: ads-marketing. Asset type: a single flat 16:9 digital art-gallery billboard graphic inside a midnight Miami / vaporwave game, NOT a photo of a billboard, NOT a city image. Create a refined fine-art editorial campaign, wide 1536x864 composition. A beautifully modeled ancient Greek marble male sculpture head in three-quarter profile, looking gently left, placed on the right 55% of the frame; cropped at upper chest. Truly matte softly weathered warm-white marble with exquisite curls, precise anatomical planes, sculptural soft shadow. Background deep desaturated ink-violet (#202030), understated single diagonal translucent lilac plane behind the head. Quiet art direction, major dark negative space on the left. Restricted slate, dusty lilac, ivory palette; one small more saturated lavender rim light on the sculpture. Fine paper-like micrograin, no wetness, no chrome, no liquid look, no shiny plastic, no oily painterly smear. Exact typography: small widely spaced 'CITY GALLERY' top left; large elegant modern condensed white 'AFTER' then 'HOURS' on two lines left, subordinate small 'SCULPTURE / 24:00' below. Sophisticated museum exhibition graphic with excellent kerning, generous margins; clear bold silhouette readable when reduced to 300px wide. No frame, no street, no buildings, no ground reflections, no holographic UI, no lens flares, no bloom. The final image must be the flat poster itself filling the entire canvas.
```

另外三款矢量广告由 `scripts/adventure/midnight_city/city_advertisements.gd` 绘制，可直接编辑文字、版式和配色。所有广告通过楼体内屏挂点独立合成；直播阶段使用真实战斗背缓冲画面。
