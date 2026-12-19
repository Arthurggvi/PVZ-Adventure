shader_type canvas_item;
render_mode unshaded;
// 整屏仅一次捕获；重影时才追加一次采样。
uniform sampler2D captured : hint_screen_texture, repeat_disable, filter_linear;
uniform float clock = 0.0;
uniform float fault : hint_range(0.0,1.0) = 0.0;
uniform vec3 tear_a = vec3(0.0);
uniform vec3 tear_b = vec3(0.0);
uniform float tracking_y = -1.0;
uniform vec2 ghost = vec2(0.0);
uniform float signal_loss : hint_range(0.0,1.0) = 0.0;
// 稳定现实取零；走片期间仅渐变色彩和遮罩，不扭曲纵向坐标。
uniform float color_recovery : hint_range(0.0,1.0) = 0.0;
uniform vec3 film_gate = vec3(-2.0,0.0,0.0);
uniform float exposure = 1.0;
uniform float film_grain = 0.0;
float hash21(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float luma(vec3 rgb) {
    return dot(rgb,vec3(0.2126,0.7152,0.0722));
}
#include "res://shaders/canvas_frame.gdshaderinc"

void fragment() {
    vec2 uv = game_uv(SCREEN_UV);
    // 每个信号帧更新粒状噪声，而非屏幕上固定的颗粒贴图。
    vec2 p = floor(uv/game_pixel(SCREEN_PIXEL_SIZE));
    float frame_id = floor(clock*24.0);
    float grain = hash21(p+vec2(frame_id*17.0,frame_id*3.0))-0.5;
    float line = hash21(vec2(floor(p.y/2.0),frame_id+91.0))-0.5;
    float streak = hash21(vec2(floor(p.x/15.0),floor(p.y/2.0)+frame_id*11.0))-0.5;
    vec3 output_rgb;
    if (signal_loss == 1.0) {
        // 完全断讯时原画贡献严格为零；保留相同的雪花和之后的片门叠加。
        float static_value = 0.30 + grain*0.32 + line*0.15 + streak*0.14;
        output_rgb = vec3(static_value);
    } else {
        // 撕裂区域使用实际偏移采样；CPU 输入端采用相同的边界与位移。
        float in_a = step(abs(uv.y-tear_a.x),tear_a.y);
        float in_b = step(abs(uv.y-tear_b.x),tear_b.y);
        float shift = in_a*tear_a.z+in_b*tear_b.z;
        vec2 src = vec2(clamp(uv.x+shift,0.0,1.0),uv.y);
        vec3 rgb = texture(captured,game_sample(src)).rgb;
        if (color_recovery == 1.0) {
            // 完整彩色胶片不需要灰度、重影或电子故障分支。
            output_rgb = rgb;
        } else {
            float gray = luma(rgb);
            if (ghost.y > 0.001) {
                float echo = luma(texture(captured,game_sample(vec2(src.x+ghost.x,src.y))).rgb);
                gray = mix(gray,echo,ghost.y);
            }
            gray = clamp(pow(max(gray,0.0),0.93)*1.05-0.012,0.0,1.0);
            float track = 1.0-smoothstep(0.012,0.085,abs(uv.y-tracking_y));
            float core = 1.0-smoothstep(0.002,0.018,abs(uv.y-tracking_y));
            float tear = max(in_a*abs(tear_a.z),in_b*abs(tear_b.z))*48.0;
            float noise = grain*(0.078+fault*0.12+track*0.15+tear*0.065)
                        + line*(0.013+fault*0.045+track*0.18)
                        + streak*(0.008+track*0.10+tear*0.035);
            float scan = (1.0-step(1.0,mod(p.y,3.0)))*0.030;
            float edge = smoothstep(0.28,0.84,length((uv-0.5)*vec2(1.0,0.8)));
            float value = gray*(1.0-scan-edge*0.09-fault*0.04-track*0.18)+noise+core*0.10;
            output_rgb = mix(vec3(value), rgb, color_recovery);
        }
        output_rgb = output_rgb * exposure + vec3(grain * film_grain);
        if (signal_loss > 0.001) {
            float static_value = 0.30 + grain*0.32 + line*0.15 + streak*0.14;
            output_rgb = mix(output_rgb,vec3(static_value),signal_loss);
        }
    }
    // 走片的柔边黑色帧间隔掠过整个画面，不产生垂直命中偏差。
    if (film_gate.z > 0.001) {
        float d = abs(uv.y-film_gate.x);
        float mask = (1.0-smoothstep(max(0.0,film_gate.y-0.012),film_gate.y+0.012,d))*film_gate.z;
        float rim = (1.0-smoothstep(0.001,0.007,abs(d-film_gate.y)))*film_gate.z;
        output_rgb = mix(output_rgb,vec3(0.018,0.016,0.013),mask);
        output_rgb += vec3(0.030,0.022,0.013)*rim;
    }
    COLOR = vec4(clamp(output_rgb,vec3(0.0),vec3(1.0)),1.0);
}
