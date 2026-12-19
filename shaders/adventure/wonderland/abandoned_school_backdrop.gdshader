shader_type canvas_item;
render_mode unshaded;
uniform sampler2D memory_texture : source_color, filter_linear, repeat_disable;
uniform float clock = 0.0;
uniform float era = 0.0;
uniform float disturbance = 0.0;
float region(vec2 uv, vec2 center, vec2 radius) {
    return 1.0-smoothstep(0.55,1.0,length((uv-center)/radius));
}
void fragment() {
    vec2 uv=UV;
    // 轻微局部摆动，不移动可种植格的边界。
    float canopy=region(uv,vec2(0.12,0.045),vec2(0.18,0.13));
    float net=region(uv,vec2(0.95,0.19),vec2(0.075,0.095));
    float puddles=max(region(uv,vec2(0.89,0.42),vec2(0.027,0.025)),
                      max(region(uv,vec2(0.91,0.62),vec2(0.030,0.035)),
                          region(uv,vec2(0.94,0.80),vec2(0.030,0.034))));
    vec2 sample_uv=clamp(uv+vec2(sin(clock*0.9+uv.y*29.0)*(canopy*0.0015+net*0.0011)
                       +sin(clock*1.4+uv.y*170.0)*puddles*0.0009,0.0),vec2(0.0),vec2(1.0));
    vec3 rgb;
    if (era <= 0.0001) {
        rgb=texture(TEXTURE,sample_uv).rgb;
    } else if (era >= 0.9999) {
        rgb=texture(memory_texture,sample_uv).rgb;
    } else {
        // 胶片切换表现为不同扫描行先后恢复，而非普通全屏透明度叠加。
        float line=floor(uv.y*24.0);
        float lag=sin(line*12.9898)*0.11*sin(era*3.14159);
        float blend=clamp(era+lag,0.0,1.0);
        rgb=mix(texture(TEXTURE,sample_uv).rgb,texture(memory_texture,sample_uv).rgb,blend);
    }
    COLOR=vec4(rgb,1.0);
}
