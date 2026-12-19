shader_type canvas_item;
render_mode unshaded;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
varying vec2 board_uv;
void vertex(){board_uv=VERTEX/vec2(1536.,768.);}
void fragment(){
 vec2 p=board_uv;
 float inside=float(all(greaterThanEqual(p,vec2(0.)))&&all(lessThanEqual(p,vec2(1.))));
 float edge=max(max(1.-smoothstep(.10,.22,p.x),smoothstep(.80,.92,p.x)),
                 max(1.-smoothstep(.105,.205,p.y),smoothstep(.83,.91,p.y)));
 float platform=texture(platform_tex,clamp(p,0.,1.)).a;
 float outer=max(max(1.-smoothstep(.025,.12,p.x),smoothstep(.88,.975,p.x)),
                  max(1.-smoothstep(.035,.115,p.y),smoothstep(.90,.975,p.y)));
 COLOR.a*=inside*edge*mix(1.-smoothstep(.03,.85,platform),1.,outer*.78);
}

