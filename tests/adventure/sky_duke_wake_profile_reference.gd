## Offline reference for regenerating and validating the lead aircraft tail mask.
extends RefCounted

const RADIUS := 9

static func bake(source: Image, crop: Rect2i) -> PackedByteArray:
	var raw := PackedFloat32Array()
	raw.resize(crop.size.y)
	for row: int in crop.size.y:
		raw[row] = 0.75
		for x: int in range(crop.end.x - 1, crop.position.x - 1, -1):
			if source.get_pixel(x, crop.position.y + row).a >= 0.42:
				raw[row] = float(x - crop.position.x + 1) / float(crop.size.x)
				break
	var texels := PackedByteArray()
	texels.resize(raw.size())
	for row: int in raw.size():
		var total := 0.0
		var weights := 0
		for neighbor: int in range(maxi(0, row - RADIUS), mini(raw.size(), row + RADIUS + 1)):
			var weight: int = RADIUS + 1 - absi(neighbor - row)
			weights += weight
			total += raw[neighbor] * weight
		texels[row] = clampi(roundi(total * 255.0 / float(weights)), 0, 255)
	return texels
