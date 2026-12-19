// A real 3D envelope rendered as optically thin plasma. It has no opaque
// stroke boundary and is depth-tested against the hot cores.
shader_type spatial;
render_mode unshaded,cull_back,blend_add,depth_draw_never,shadows_disabled,fog_disabled;
uniform bool rear=false;
uniform float clock=0.;
varying vec4 info;
varying float depth;
void vertex(){info=COLOR;depth=VERTEX.z;}
void fragment(){
 if(rear ? depth>0. : depth<0.)discard;
 float f=abs(dot(normalize(NORMAL),normalize(VIEW)));
 float u=UV.x*6.2831853;
 float v=UV.y;
 float strand=.5+.5*sin(u*7.+v*13.-clock*7.);
 float glow=(.12+.45*pow(f,.65))*(.52+.48*strand*strand);
 float endcap=sin(3.1415926*clamp(v,.001,.999));
 ALBEDO=mix(vec3(.23,.045,.92),vec3(.48,.70,1.),f*.65+info.r*.15);
 ALPHA=clamp(glow*info.g*(.65+.35*endcap)*.66,0.,.85);
}
