shader_type canvas_item;
render_mode unshaded;
// 从根部到菌盖递增的形变权重；底部固定，参数由暂停感知时钟驱动。
uniform float sway = 0.0;
uniform float pulse = 0.0;
void fragment() {
    vec2 p = UV;
    float weight = pow(1.0 - p.y, 2.0);
    p.x += sway * weight;
    vec4 tex = texture(TEXTURE, clamp(p, vec2(0.0), vec2(1.0)));
    // 微弱的暖色响应只影响菌褶及较浅的菌体，不改变暗紫色阴影。
    float lum = dot(tex.rgb, vec3(0.2126, 0.7152, 0.0722));
    float gill = smoothstep(0.22, 0.61, lum) * smoothstep(0.24, 0.48, p.y) * (1.0 - smoothstep(0.7, 0.94, p.y));
    tex.rgb += vec3(0.34, 0.24, 0.12) * pulse * gill;
    COLOR = tex;
}
