// Shared geometry deformation. CPU anchors implement the same operations.
// Full canvas retains source silhouette during idle, then follows the articulated parent.
uniform float torso_turn=0.;
uniform float head_turn=0.;
uniform vec2 pelvis_shift=vec2(0.);
uniform float step_open=0.;
uniform float wind_force=0.;
uniform float motion_clock=0.;
uniform float collapse=0.;
vec2 rot2(vec2 p,float a){float c=cos(a),s=sin(a);return vec2(c*p.x-s*p.y,s*p.x+c*p.y);}
vec2 deform_body(vec2 p){
 vec2 hip=vec2(153.,270.);
 float upper=1.-smoothstep(240.,340.,p.y);
 float leg=1.-smoothstep(325.,575.,p.y);
 vec2 u=hip+rot2(p-hip,torso_turn*upper);
 vec2 neck=hip+rot2(vec2(174.,87.)-hip,torso_turn);
 float head=1.-smoothstep(60.,115.,p.y);
 u=mix(u,neck+rot2(u-neck,head_turn),head);
 u+=pelvis_shift*max(upper,leg);
 // Small compensation step with preserved sole; no disconnected bone or scaling of actor.
 float shoe=smoothstep(375.,545.,p.y)*smoothstep(167.,205.,p.x)*(1.-collapse);
 u.x+=step_open*16.*shoe;
 u.y-=sin(step_open*3.14159265)*9.*shoe;
 float fabric=smoothstep(278.,378.,p.y)*smoothstep(32.,89.,abs(p.x-171.));
 u.x+=fabric*wind_force*(.57+.43*sin(p.y*.026-motion_clock*7.));
 u.y-=fabric*wind_force*.24*sin(p.y*.034-motion_clock*6.);
 return u;
}
