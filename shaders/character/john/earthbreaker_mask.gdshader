shader_type canvas_item;
render_mode unshaded, blend_add;
// 喷发片保持在实际钢板后方，中央透镜阴影不会被填白。
uniform sampler2D platform : filter_linear, repeat_disable; // 复用实际钢板透明遮罩
varying vec2 world; // 当前片元对应的世界坐标
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;}
void fragment(){
    vec2 uv=(world+vec2(200.,0.))/vec2(1500.,750.);
    vec2 p=(uv-vec2(.58,.43))*vec2(960.,480.);
    float n=length(p),impact=39./sqrt(1.-2./39.)*n/length(vec2(637.5,n));
    float open=smoothstep(5.165,5.22,impact);
    float mask=texture(platform,clamp(uv,0.,1.)).a;
    COLOR.a*=open*(1.-mask);
}
