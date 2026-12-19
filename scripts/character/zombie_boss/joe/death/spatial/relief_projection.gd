## One perspective transform for the arena relief, actors and spatial energy.
## Depth is defined in furnace world units, not arbitrary screen offsets.
extends RefCounted
const UNIT:float=.01
var canvas:Transform2D
var inv:Transform2D
var size:Vector2
var eye:Vector3
var basis:Basis
## 同一次镜头投影共用转置矩阵，避免每顶点重新构造。
var _view_basis:Basis
var distance:float
var tan_half:float
var neutral_distance:float
var zoom:float
var active:bool=false

func bind(c:Transform2D,s:Vector2,e:Vector3,b:Basis,fov_tangent:float,enabled:bool)->void:
	canvas=c;inv=c.affine_inverse();size=s;eye=e;basis=b;_view_basis=b.transposed();tan_half=fov_tangent
	neutral_distance=size.y*UNIT*.5/tan_half
	zoom=(c.x.length()+c.y.length())*.5;distance=e.length();active=enabled

## The top and underside of each bridge are at separate depth coordinates.
func deck_depth(y:float)->float:
	return clampf((y-370.)*.87,-270.,270.)

func relief_position(p:Vector2,depth:float)->Vector3:
	var base:Vector2=canvas*p
	var z:float=clampf(depth*zoom*UNIT,-neutral_distance*1.65,neutral_distance*.55)
	var scale:float=(neutral_distance-z)/neutral_distance
	return Vector3((base.x-size.x*.5)*UNIT*scale,(size.y*.5-base.y)*UNIT*scale,z)

func screen(p:Vector2,depth:float)->Vector2:
	var local:Vector3=_view_basis*(relief_position(p,depth)-eye)
	var denom:float=maxf(.08,-local.z)*tan_half
	return Vector2(.5+.5*local.x/(denom*size.x/size.y),.5-.5*local.y/denom)*size

func point(p:Vector2,depth:float)->Vector2:return inv*screen(p,depth)

## Actual 3D volume stays on the same depth as the character's feet.
func volume_transform(base:Transform3D,depth:float)->Transform3D:
	var z:float=clampf(depth*zoom*UNIT,-neutral_distance*1.65,neutral_distance*.55)
	var k:float=(neutral_distance-z)/neutral_distance
	return Transform3D(Basis(base.basis.x*k,base.basis.y*k,base.basis.z*k),base.origin*k+Vector3(0.,0.,z))
