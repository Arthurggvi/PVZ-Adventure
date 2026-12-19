shader_type canvas_item;
render_mode unshaded,blend_add;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
uniform sampler2D disk_tex:filter_linear,repeat_disable;
uniform vec2 board_x=vec2(1.,0.);
uniform vec2 board_y=vec2(0.,1.);
uniform vec2 board_origin=vec2(0.);
uniform float clock=0.;
varying vec2 world;
varying vec4 flow_data;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;flow_data=COLOR;}
void fragment(){
 vec2 board=board_origin+world.x*board_x+world.y*board_y;
 vec2 uv=board/vec2(1536.,768.);
 float inside=float(all(greaterThanEqual(uv,vec2(0.)))&&all(lessThanEqual(uv,vec2(1.))));
 vec2 ray=(uv-vec2(.58,.43))*vec2(960.,480.);
 float impact=39./sqrt(1.-2./39.)*length(ray)/length(vec2(637.5,length(ray)));
 float horizon=smoothstep(5.20,5.37,impact);
 float bridge=texture(platform_tex,clamp(uv,0.,1.)).a;
 float disk=texture(disk_tex,clamp(uv,0.,1.)).a;
 // Each historical vertex carries its own depth. The leading tip can enter
 // the hole while the tail is still above the bridge.
 float depth=flow_data.b*4.6;
 float behind=smoothstep(.19,.88,depth);
 float mask=mix(1.,inside*horizon*(1.-bridge)*(1.-disk*.28),behind);
 float side=abs(UV.y*2.-1.);
 float envelope=pow(max(0.,1.-side),2.2);
 float filaments=.58+.42*pow(.5+.5*sin(UV.x*44.+clock*15.+sin(UV.y*23.)*2.),3.);
 float core=pow(max(0.,1.-side),9.);
 float heat=flow_data.g;
 vec3 plasma=mix(vec3(.63,.17,1.),vec3(1.,.48,.13),heat);
 vec3 rgb=plasma*(envelope*filaments)+vec3(1.,.84,.91)*core*.9;
 COLOR=vec4(rgb*flow_data.r,inside*mask*flow_data.a*envelope);
}

