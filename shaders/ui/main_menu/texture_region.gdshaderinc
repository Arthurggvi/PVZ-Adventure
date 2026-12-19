// 原画 UV 转为裁切纹理的 UV。边缘保留原采样器 clamp，零值保护边由发布器验证。
vec2 coastal_region_uv(vec2 uv, vec4 region) {
    return (uv-region.xy)/region.zw;
}

// 入口蒙版在母图像素坐标裁切。全幅港口直接沿用原 UV，保留活动船边缘的双线性舍入。
vec2 coastal_entry_uv(vec2 uv, ivec2 canvas_size, vec4 pixel_rect) {
    if (pixel_rect.z == 0.0) {
        return uv;
    }
    return (uv * vec2(canvas_size) - pixel_rect.xy) / pixel_rect.zw;
}
