shader_type canvas_item;
render_mode unshaded;
// 仅底部前景叶片轻微位移；棋盘、菌体和远景全部保持原坐标。
uniform float clock = 0.0;
void fragment() {
    vec2 uv = UV;
    float w = smoothstep(0.875, 0.985, uv.y) * sin(3.1415926*uv.x);
    float wind = sin(uv.x*6.78 + uv.y*2.78 - clock*0.33);
    uv.x += 0.0018 * w * wind;
    COLOR = texture(TEXTURE,clamp(uv,vec2(0.0),vec2(1.0)));
}
