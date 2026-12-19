// 冻土底图用地表遮罩控制草叶位移和共用雪面合成。
shader_type canvas_item;
#include "res://shaders/weather/snow_surface.gdshaderinc"
uniform sampler2D surface_material_mask : filter_linear, repeat_disable;
uniform vec3 flat_wind = vec3(0.0); // 世界风X、雪墙循环相位、阵风强度。
void vertex() {
    snow_surface_uv = snow_surface_vertex(VERTEX);
}
void fragment() {
    vec4 mask = texture(surface_material_mask,snow_surface_uv);
    // 仅软遮罩中的枯草发生亚像素位移，铁路、站房与地格不动。
    float wave = sin(snow_surface_uv.x*43.0 + snow_surface_uv.y*18.0 - flat_wind.y*TAU*14.0);
    float bend = clamp(flat_wind.x/105.0,-1.0,1.0)*(0.58+flat_wind.z*0.42);
    // 原有软遮罩固定草根和边界；最大草尖位移约 6–9 屏幕像素。
    float tip = smoothstep(0.035,0.61,mask.a);
    float displacement = tip*bend*(0.72*wave+0.28*sin(snow_surface_uv.y*34.0-flat_wind.y*TAU*9.0))*0.009;
    vec2 uv = clamp(UV+vec2(displacement,0.0),vec2(0.0),vec2(1.0));
    vec4 paint = texture(TEXTURE,uv);
    float brightness = max(paint.r,max(paint.g,paint.b));
    COLOR = vec4(snow_surface_color(paint.rgb, brightness, mask.b), paint.a);
}
