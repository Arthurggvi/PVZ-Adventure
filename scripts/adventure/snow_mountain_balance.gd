## Snow Mountains mainline-only ice durability shared by both native ice mechanisms.
extends RefCounted

const ICE_HP: int = 800

static func durability_for(game: MainGameManager, fallback: int) -> int:
	if is_instance_valid(game) and AdventureSession.owns_battle(game.game_para) \
			and AdventureSession.active_stage_number == AdventureStageRegistry.SNOW_MOUNTAINS:
		return ICE_HP
	return fallback
