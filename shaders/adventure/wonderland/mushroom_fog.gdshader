shader_type canvas_item;
render_mode unshaded;
// 不采样屏幕、不使用实时模糊；时间由关卡控制器传入。
uniform float clock = 0.0;
uniform sampler2D fog_noise : repeat_enable, filter_linear;
void fragment() {
    vec2 uv = UV;
    vec2 p = vec2(uv.x * 1.25 - clock*0.011, uv.y*2.4 + clock*0.002);
    float n = texture(fog_noise,p).r*0.68 + texture(fog_noise,p*2.1+0.51).r*0.32;
    float edge = max(1.0-smoothstep(0.07,0.28,uv.x), smoothstep(0.73,0.99,uv.x));
    float depth = max(1.0-smoothstep(0.13,0.42,uv.y),smoothstep(0.69,0.96,uv.y));
    float band = max(edge,depth);
    float a = smoothstep(0.34,0.85,n)*(0.014+0.068*band);
    COLOR = vec4(0.40,0.49,0.53,a);
}
