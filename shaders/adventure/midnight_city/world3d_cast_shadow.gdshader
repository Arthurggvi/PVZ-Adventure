shader_type canvas_item;
render_mode unshaded;
varying vec2 world;
varying float strength;
uniform vec4 deck_edges;
uniform vec2 deck_y;
void vertex(){
    world=(MODEL_MATRIX*vec4(VERTEX,0,1)).xy;
    strength=INSTANCE_CUSTOM.x;
}
void fragment(){
    vec2 q=UV;
    float radius=mix(.43,.24,smoothstep(.15,1.0,q.x));
    float side=1.0-smoothstep(radius*.42,radius,abs(q.y-.5));
    float along=smoothstep(0.0,.13,q.x)*(1.0-smoothstep(.48,1.0,q.x));
    // Stay on the real deck, including shadows originating at its edge.
    float t=clamp((world.y-deck_y.x)/max(deck_y.y-deck_y.x,.01),0.0,1.0);
    vec2 x=mix(deck_edges.xy,deck_edges.zw,t);
    float d=min(min(world.x-x.x,x.y-world.x),min(world.y-deck_y.x,deck_y.y-world.y));
    float clip=smoothstep(0.0,3.0,d);
    COLOR=vec4(.015,.020,.030,side*along*clip*strength);
}
