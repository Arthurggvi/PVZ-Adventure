## Append smooth, tapered history ribbons to the existing geometry batch.
## Samples come from the exact capture trajectory, not a screen-facing triangle.
extends RefCounted
static func append(history:PackedVector2Array,center:Vector2,size:float,time:float,heat:float,name_id:String,verts:PackedVector2Array,uvs:PackedVector2Array,colors:PackedColorArray,ids:PackedInt32Array)->void:
	if history.size()<3 or time<.035:return
	var birth:float=smoothstep(.035,.23,time)
	var width:float=(9. if name_id=="core_chassis" else 4.5)*size
	var fade:float=birth*(.40+.34*heat)
	var length:float=0.
	for j:int in range(1,history.size()):length+=history[j].distance_to(history[j-1])
	fade*=smoothstep(2.,22.,length)
	if fade<.005:return
	var count:int=history.size()
	for lane:int in range(3):
		var base:int=verts.size()
		var offset:float=float(lane-1)*.48
		for j:int in range(count):
			var f:float=float(j)/float(count-1)
			var tangent:Vector2=history[maxi(0,j-1)]-history[mini(count-1,j+1)]
			if tangent.length_squared()<.001:tangent=history[0]-history[count-1]
			var normal:Vector2=tangent.normalized().orthogonal()
			var taper:float=maxf(.02,pow(1.-f,1.25))
			var centre:Vector2=history[j]-center+normal*offset*width*taper
			var span:Vector2=normal*width*taper*(.78 if lane!=1 else 1.)
			verts.append(centre+span);verts.append(centre-span)
			uvs.append(Vector2(10.+f,0.));uvs.append(Vector2(10.+f,1.))
			var c:=Color(1.,.9,1.,fade*(1.-f*.65))
			colors.append(c);colors.append(c)
			if j>0:
				var a:int=base+(j-1)*2;var b:int=base+j*2
				ids.append_array(PackedInt32Array([a,a+1,b+1,a,b+1,b]))

