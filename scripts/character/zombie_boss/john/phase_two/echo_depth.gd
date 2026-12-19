## A world-space echo must be behind its actual source, regardless of lane.
extends RefCounted

## CanvasLayer is a separate render plane: callers attach character copies to
## the same world canvas, never to the foreground energy-effects CanvasLayer.
static func place(echo: CanvasItem, source: CanvasItem) -> void:
	var depth: int = 0
	var cursor: CanvasItem = source
	while is_instance_valid(cursor):
		depth += cursor.z_index
		if not cursor.z_as_relative:
			break
		cursor = cursor.get_parent() as CanvasItem
	echo.z_as_relative = false
	echo.z_index = clampi(depth - 1, RenderingServer.CANVAS_ITEM_Z_MIN, RenderingServer.CANVAS_ITEM_Z_MAX)
