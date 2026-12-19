// 主窗口内原玩法画面所占范围（左上角和宽高），由 Godot 提供全局着色器参数。
// 只用于投影到主窗口的 2D 材质。独立视口仍然按自己的纹理尺寸采样。
global uniform vec4 pvza_game_frame;

// 主视口的归一坐标转为与棋盘、触摸和离屏光场一致的逻辑坐标。
vec2 game_uv(vec2 screen_point) {
    return (screen_point - pvza_game_frame.xy) / pvza_game_frame.zw;
}

// 只有读取 hint_screen_texture 时才变回主视口坐标，采样不越过边饰。
vec2 game_sample(vec2 point) {
    return pvza_game_frame.xy + clamp(point, vec2(0.0), vec2(1.0)) * pvza_game_frame.zw;
}

// 一个物理像素占原画面的比例。
vec2 game_pixel(vec2 screen_pixel) {
    return screen_pixel / pvza_game_frame.zw;
}
