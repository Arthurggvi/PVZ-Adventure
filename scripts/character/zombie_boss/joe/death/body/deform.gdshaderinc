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
 float tail=smoothstep(280.,503.,p.y)*smoothstep(32.,104.,abs(p.x-171.)); // 仅悬空的下摆可飘起。
 float flap=smoothstep(115.,245.,p.x); // 近、远两片衣料分别滞后。
 float phase=(p.y-280.)*.021-motion_clock*5.4+flap*1.8; // 波沿腰部向衣角传递。
 float wind=wind_force*tail; // 固定髋部和双靴，保持风压下的承重感。
 u.x+=wind*(.44+.40*sin(phase)+.12*sin(phase*1.67+flap));
 u.y-=wind*(.15+.25*flap+.19*cos(phase));
 return u;
}
