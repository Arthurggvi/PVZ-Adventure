shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://shaders/ui/main_menu/texture_region.gdshaderinc"
#include "res://shaders/ui/main_menu/harbor_lighting.gdshaderinc"

uniform sampler2D fixed_premult : filter_linear, repeat_disable;
uniform vec4 fixed_premult_region = vec4(0.0,0.0,1.0,1.0);
uniform sampler2D fixed_light_uv : filter_nearest, repeat_disable;
uniform vec4 fixed_light_uv_region = vec4(0.0,0.0,1.0,1.0);
// 码头四边形的全景 UV 包络，限制固定前景的绘制范围。
uniform vec4 region_uv;

void fragment() {
    vec2 scene_uv=harbor_scene_uv(UV,region_uv);
    vec2 light_uv=texture(fixed_light_uv,coastal_region_uv(scene_uv,fixed_light_uv_region)).rg;
    vec4 dock=relit_part(texture(fixed_premult,coastal_region_uv(scene_uv,fixed_premult_region)),texture(TEXTURE,light_uv).rgb,light_uv);
    COLOR=apply_entry_guide(dock,scene_uv);
}
