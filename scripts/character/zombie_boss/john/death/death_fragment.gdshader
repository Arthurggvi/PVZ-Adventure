shader_type canvas_item;
render_mode unshaded;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
uniform sampler2D disk_tex:filter_linear,repeat_disable;
uniform vec2 board_x=vec2(1.,0.);
uniform vec2 board_y=vec2(0.,1.);
uniform vec2 board_origin=vec2(0.);
uniform float depth=0.;
uniform vec2 piece_center=vec2(0.);
uniform vec2 sink_axis=vec2(0.);
uniform float heat=0.;
uniform float age=0.;
uniform float blast_age=0.;
uniform float opacity=1.;
varying vec2 world;
varying vec4 lighting;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;lighting=COLOR;}
float ridge(float x,float width){return 1.-smoothstep(width,width+.035,abs(fract(x)-.5));}
void fragment(){
 vec2 uv=(board_origin+world.x*board_x+world.y*board_y)/vec2(1536.,768.);
 float inside=float(all(greaterThanEqual(uv,vec2(0.)))&&all(lessThanEqual(uv,vec2(1.))));
 vec2 ray=(uv-vec2(.58,.43))*vec2(960.,480.);
 float impact=39./sqrt(1.-2./39.)*length(ray)/length(vec2(637.5,length(ray)));
 float horizon=smoothstep(5.23,5.35,impact);
 float bridge=texture(platform_tex,clamp(uv,0.,1.)).a;
 vec4 disk=texture(disk_tex,clamp(uv,0.,1.));
 // Gradual, spatially varying occlusion as the leading edge sinks behind
 // the real bridge. The native event horizon remains a per-pixel mask.
 float local_depth=depth+clamp(dot(uv*vec2(1536.,768.)-piece_center,sink_axis)*.0028,-.18,.18)*smoothstep(.10,.38,depth);
 float behind=smoothstep(.24,.94,local_depth),deep=smoothstep(.8,2.,local_depth);
 float mask=mix(1.,inside*horizon*(1.-bridge)*(1.-disk.a*.55*deep),behind);
 vec3 rgb;float alpha=1.;float finish=.44;float cut_edge=0.;
 if(UV.x<1.5){
  vec4 src=texture(TEXTURE,clamp(UV,0.,1.));
  rgb=src.rgb;alpha=src.a;
  finish=.26+.47*smoothstep(.18,.70,dot(src.rgb,vec3(.2126,.7152,.0722)));
 }else if(UV.x<4.){
  vec2 q=vec2(UV.x-2.,UV.y);
  // 前后两圈倒角露出铂金基材，中段是带轧制纹和夹层暗槽的深色钢板。
  cut_edge=max(1.-smoothstep(.11,.22,q.y),smoothstep(.73,.90,q.y));
  float groove=exp(-pow(abs(q.y-.61)/.067,2.));
  float grain=sin(q.y*97.+sin(q.x*16.)*.83)*(1.-smoothstep(.15,.72,fwidth(q.y)*35.));
  rgb=mix(vec3(.16,.125,.21),vec3(.65,.56,.48),cut_edge)*(.95+.045*grain)*(1.-.53*groove);
  finish=.58+.42*cut_edge;
 }else if(UV.x<6.){
  vec2 q=vec2(UV.x-4.,UV.y);
  vec3 original=texture(TEXTURE,clamp(q,0.,1.)).rgb;
  rgb=vec3(.13,.108,.165)+vec3(dot(original,vec3(.23,.59,.18)))*vec3(.28,.24,.31);
  finish=.48;
 }else{
  vec2 q=vec2(UV.x-10.,UV.y);
  float fall=pow(max(0.,1.-q.x),1.7);
  rgb=vec3(.86,.22,1.)*(.54+heat*.65)+vec3(.7,.6,.7)*pow(1.-abs(q.y*2.-1.),7.);
  alpha=fall*(1.-smoothstep(.45,.50,abs(q.y-.5)));
 }
 if(UV.x<6.){
  // 用真实翻转的法线接固定白金主光与实际吸积盘的入射方向，背向面保留紫黑轮廓。
  vec3 normal=normalize(lighting.rgb*2.-1.);
  vec2 toward=vec2(.58,.43)*vec2(1536.,768.)-piece_center;
  vec3 incident=normalize(vec3(toward*.003,-.56));
  vec3 view=vec3(0.,0.,-1.);
  vec3 key=normalize(vec3(-.46,-.66,-.60));
  float base_light=.61+.39*max(dot(normal,key),0.);
  float spec=pow(max(dot(normal,normalize(view+key)),0.),24.);
  float disk_spec=pow(max(dot(normal,normalize(view+incident)),0.),15.);
  float edge_view=pow(1.-clamp(-normal.z,0.,1.),2.);
  float reflected=clamp(.18+.89*disk.r+.31*heat,0.,1.);
  rgb*=base_light*mix(vec3(1.),vec3(.64,.50,.78),deep*.69);
  rgb+=finish*(spec*(.48+.52*cut_edge)*vec3(1.09,.90,.67)+disk_spec*reflected*vec3(.54,.33,.72));
  rgb+=heat*(edge_view*.49+cut_edge*.21)*vec3(.82,.58,.48);
  rgb+=(cut_edge*.66+spec*.24)*vec3(1.,.85,.67)*exp(-max(blast_age,0.)*9.5);
 }else{rgb*=lighting.rgb;}
 COLOR=vec4(rgb,alpha*opacity*mask*lighting.a);
}

