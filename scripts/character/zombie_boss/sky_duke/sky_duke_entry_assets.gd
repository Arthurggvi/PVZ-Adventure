## First blue entrance atlas, owned only by the trial transition and its first actor.
extends RefCounted

const CLIP := preload("res://resources/adventure/animations/sky_duke/teleport_out.tres")
const PAGE_PATH := "res://assets/adventure/zombies/sky_duke/%s_%s_%02d.webp"


## Entrance reverses the normal teleport clip. Include every visible page in playback order.
static func paths() -> PackedStringArray:
	var result := PackedStringArray()
	var last: int = CLIP.page_at(CLIP.visible_frame_count - 1)
	for page: int in range(last, -1, -1):
		result.append(PAGE_PATH % ["blue", "teleport_out", page])
	return result


## Only take the small, explicit entrance lease from the existing transition handoff.
static func collect(prepared: Array) -> Dictionary[String, Texture2D]:
	var result: Dictionary[String, Texture2D] = {}
	var allowed: PackedStringArray = paths()
	for resource: Variant in prepared:
		if resource is Texture2D and allowed.has(resource.resource_path):
			result[resource.resource_path] = resource
	return result
