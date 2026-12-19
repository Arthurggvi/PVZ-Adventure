shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/character/john/body_lighting.gdshaderinc"
uniform vec2 eye_uv=vec2(.39,.26);
uniform vec2 face_uv=vec2(.39,.26);
uniform vec2 core_uv=vec2(.44,.45);
uniform float overload=0.0;
uniform float overload_clock=-1.0;
uniform sampler2D stand_mask : filter_linear,repeat_disable;
uniform float cut_arm=0.;
uniform bool arm_only=false;
uniform sampler2D ash_field:filter_nearest,repeat_disable;
uniform float ash_age=-1.;
uniform float ash_overdrive=0.;
// 实时身体动作包络，顺序为掌根支撑、腕甲剪流、远手回卷、最后反撑或失力。
uniform vec4 joint_effort=vec4(0.);
float armor_delay(int id){
 if(id==1)return .07;
 if(id==2)return .11;
 if(id==3)return .21;
 if(id==4)return .26;
 if(id==5)return .34;
 return .40;
}
varying vec2 local_pos;
varying vec2 world_pos;
varying vec4 tint;
void vertex(){
 local_pos=VERTEX;world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;tint=COLOR;
}
void fragment(){
 float phase_time=overload_clock>=0.?overload_clock:clock;
 vec2 q=(UV-face_uv)/vec2(.094,.088);
 float face=exp(-dot(q,q));
 // 保持原画眉骨、嘴部与机械目镜的轮廓，反射取自真实纹理亮度梯度。
 vec4 src=texture(TEXTURE,UV);
 vec2 pixel=TEXTURE_PIXEL_SIZE*2.8;
 vec4 dx=texture(TEXTURE,UV+vec2(pixel.x,0.))-texture(TEXTURE,UV-vec2(pixel.x,0.));
 vec4 dy=texture(TEXTURE,UV+vec2(0.,pixel.y))-texture(TEXTURE,UV-vec2(0.,pixel.y));
 float rim=clamp(-dy.a,0.,1.)*src.a;
 const vec3 luma=vec3(.2126,.7152,.0722);
 float slope=dot(dx.rgb*.62+dy.rgb*.78,luma);
 float cut=clamp(dx.a*.61+dy.a*.79,0.,1.)*src.a;
 vec4 field=texture(ash_field,UV);
 int id=int(floor(field.r*255./32.+.5));
 float load=smoothstep(3.80,6.44,phase_time);
 float metal=float(id>0);
 vec3 rgb=john_shade(src.rgb,UV,local_pos,world_pos,rim,eye_uv);
 rgb=mix(rgb,src.rgb*(1.+.13*load),face*.79);
 rgb*=mix(vec3(1.),vec3(.66,.57,.80),load*(1.-face*.82));
 float crest=smoothstep(.045,.34,slope)*(.35+.65*smoothstep(.12,.70,dot(src.rgb,luma)));
 float graze=smoothstep(-.55,.32,dot(UV-core_uv,vec2(1.35,-.80)));
 rgb+=vec3(.39,.20,.62)*(max(-slope,0.)*.47+rim*.22)*(overload*.55+load)*(.38+.62*metal);
 rgb+=vec3(1.,.84,.66)*(crest*.33+cut*.47)*graze*(.19+.81*load)*(.17+.83*metal);
 if(dot(abs(joint_effort),vec4(1.))>.002){
  // 三处入射只掠过对应的原生关节和金属纹理，受力阴影落在另一侧。
  vec2 near_zone=(UV-vec2(.704,.704))/vec2(.142,.185);
  vec2 far_zone=(UV-vec2(.167,.357))/vec2(.162,.192);
  float on_wrist=exp(-dot(near_zone,near_zone));
  float on_far=exp(-dot(far_zone,far_zone));
  float brace_light=on_wrist*(.27*joint_effort.x+1.21*joint_effort.y+.35*max(joint_effort.w,0.));
  float drag_light=on_far*joint_effort.z;
  float bite=on_wrist*joint_effort.y+on_far*joint_effort.z;
  rgb*=1.-(.10+.18*smoothstep(.05,.30,-slope))*bite*(1.-face);
  rgb+=(vec3(.90,.70,.54)*brace_light+vec3(.62,.39,.76)*drag_light)*(crest*.95+cut*.58+rim*.16+.06*metal);
  rgb+=max(-joint_effort.w,0.)*(on_wrist+on_far)*vec3(.23,.12,.29)*(crest+.32*rim);
 }
 if(id>0){
  // 沿原甲片边界依次松开锁扣，肩章、炉壳、腕箍和靴尖都有自己的应力时间。
  float release_at=id==4?2.28:(id==2?3.02:(id==1?3.65:(id==3?3.87:(id==5?4.50:5.10))));
  vec2 mask_step=1.7/vec2(textureSize(ash_field,0));
  float seam=max(abs(field.r-texture(ash_field,UV+vec2(mask_step.x,0.)).r),abs(field.r-texture(ash_field,UV-vec2(0.,mask_step.y)).r));
  float seat=smoothstep(.035,.105,seam);
  float latch=smoothstep(release_at-.075,release_at,clock)*exp(-max(clock-release_at,0.)*4.3);
  rgb*=1.-seat*.48*smoothstep(release_at,release_at+.22,clock);
  rgb+=vec3(1.40,1.11,.73)*seat*latch*(.37+.63*graze);
 }
 // 胸前晶体外缘持续变暗，光缩至同一块原画里的白金针点，失重破壳时熄灭。
 vec2 lens=(UV-core_uv)/vec2(.066,.044);
 float radius=length(vec2(lens.x+.15*lens.y,lens.y));
 float crystal=(1.-smoothstep(.79,1.10,radius))*smoothstep(.035,.30,src.b-src.g);
 float iris=mix(.92,.075,load);
 float ring=exp(-pow(abs(radius-iris)/mix(.17,.095,load),2.));
 float pupil=exp(-dot(lens,lens)/mix(.23,.019,load));
 float charge=1.-smoothstep(6.59,6.71,phase_time);
 rgb=mix(rgb,vec3(.075,.037,.125)+src.rgb*.11,crystal*load*.96);
 rgb+=crystal*charge*(ring*vec3(.78,.46,.91)+pupil*vec3(1.42,1.14,.78))*(.24+.94*load);
 float near_part=texture(stand_mask,UV).g;
 // Original rig masking; preserve the central torso backing behind the lifted forearm.
 vec2 central=(UV-vec2(.495,.465))/vec2(.23,.255);
 float backing=1.-smoothstep(.72,1.,dot(central,central));
 float alpha=arm_only?src.a*near_part*cut_arm:src.a*(1.-near_part*cut_arm*(1.-backing));
 // One source-aligned mask controls both the burn frontier and departure
 // of the separate real armour. Keep the native pose itself until it is ash.
 if(ash_age>=0.){
  if(id>0){
   float q=ash_age-armor_delay(id);
   float detached=smoothstep(0.,.095,q);
   float rim_hot=exp(-pow(abs(q-.015)/.060,2.));
   rgb+=vec3(1.15,.88,.65)*rim_hot*(.09+.81*crest+.42*cut);
   alpha*=1.-detached;
  }else{
   float born=.05+.83*field.g;
   float q=ash_age-born;
   float scorch=smoothstep(-.12,.015,q);
   float crumble=smoothstep(-.005,.135,q);
   float rim_hot=exp(-pow(abs(q+.015)/.048,2.));
   vec3 charred=vec3(.031,.021,.055)+src.rgb*(.12+.19*field.g);
   rgb=mix(rgb,charred,scorch*.94);
   rgb+=rim_hot*(vec3(.27,.10,.52)+vec3(.86,.73,.53)*smoothstep(.065,.27,slope))*(1.+ash_overdrive*.28);
   alpha*=1.-crumble;
  }
 }
 COLOR=vec4(rgb,alpha)*tint;
}

