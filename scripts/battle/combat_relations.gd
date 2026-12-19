## Pure combat relationships. Collision masks only narrow broad-phase candidates.
extends RefCounted

enum Side { NEUTRAL, FRIENDLY, HOSTILE }
enum Policy { UNATTRIBUTED, HOSTILE_ONLY, ALL_CHARACTERS, SELF, ENVIRONMENT }

static func faction_of(actor: Variant) -> int:
	return actor.combat_faction() if is_instance_valid(actor) else Side.NEUTRAL

static func are_allies(source: Variant, target: Variant) -> bool:
	var side: int = faction_of(source)
	return side != Side.NEUTRAL and side == faction_of(target)

static func are_hostile(source: Variant, target: Variant) -> bool:
	return allows(faction_of(source), target)

## Source side may be a release snapshot; target side is always live.
static func allows(side: int, target: Variant, policy: int = Policy.HOSTILE_ONLY,
		source_id: int = 0, exclude_boss: bool = false) -> bool:
	if not is_instance_valid(target):
		return false
	if policy == Policy.UNATTRIBUTED or policy == Policy.ENVIRONMENT:
		return true
	if policy == Policy.SELF:
		return source_id != 0 and target.get_instance_id() == source_id
	if source_id != 0 and target.get_instance_id() == source_id:
		return false
	if exclude_boss and target.combat_is_boss():
		return false
	var other: int = faction_of(target)
	if policy == Policy.ALL_CHARACTERS:
		return other != Side.NEUTRAL
	return side != Side.NEUTRAL and other != Side.NEUTRAL and side != other

static func can_target(source: Variant, target: Variant) -> bool:
	return is_instance_valid(source) and is_instance_valid(target) and not target.is_death \
		and not target.is_queued_for_deletion() and target.combat_target_active() and allows(faction_of(source), target,
			Policy.HOSTILE_ONLY, source.get_instance_id(), source.is_hypno)
