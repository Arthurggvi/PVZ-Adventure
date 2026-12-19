shader_type canvas_item;
render_mode unshaded;
// 深入炉膛时只显示在主桥镂空处；保留原精灵纹理，无新增尸体贴图。
uniform sampler2D platform : filter_linear, repeat_disable;
varying vec2 world_uv;
varying vec4 tint;
void vertex(){
    tint=COLOR;
    world_uv=((MODEL_MATRIX*vec4(VERTEX,0,1)).xy+vec2(200,0))/vec2(1500,750);
}
void fragment(){
    vec4 src=texture(TEXTURE,UV)*tint;
    float occlusion=texture(platform,clamp(world_uv,0.0,1.0)).a;
    COLOR=vec4(src.rgb*(vec3(.91,.73,.59)),src.a*(1.0-occlusion));
}
