// 单一共享身体部件材质；基于原精灵透明边界形成附着薄雪，不增加贴图或节点。
shader_type canvas_item;
varying vec4 body_color;
void vertex() {
    body_color = COLOR;
}
void fragment() {
    vec4 paint=texture(TEXTURE,UV);
    float dy=TEXTURE_PIXEL_SIZE.y;
    // 沿美术部件向上取样，只在实体的上缘形成粉雪；软边保留原轮廓。
    vec2 near_uv=UV-vec2(0.0,dy*3.0);
    vec2 far_uv=UV-vec2(0.0,dy*8.0);
    float a=near_uv.y < 0.0 ? 0.0 : texture(TEXTURE,near_uv).a;
    float b=far_uv.y < 0.0 ? 0.0 : texture(TEXTURE,far_uv).a;
    float edge=smoothstep(0.32,0.93,paint.a)*(1.0-smoothstep(0.18,0.86,b));
    float soft=1.0-smoothstep(0.10,0.88,a);
    float pattern=0.76+0.24*sin(UV.x*39.0+sin(UV.x*89.0)*0.8);
    float frost=clamp(edge*pattern*(0.54+0.30*soft),0.0,0.86);
    float lum=dot(paint.rgb,vec3(0.2126,0.7152,0.0722));
    vec3 base=mix(paint.rgb,vec3(lum),0.15);
    vec3 snow=mix(vec3(0.78,0.84,0.89),vec3(0.96,0.98,0.99),soft);
    COLOR=vec4(mix(base,snow,frost)*body_color.rgb,paint.a*body_color.a);
}
