## 专项采样器，仅由性能夹具装配，不进入正式战斗。
extends ElectricPeaFlightQuery

static var calls: Dictionary[String,int] = {}
static var micros: Dictionary[String,int] = {}
static var enabled: bool = false
static func record(name: String, started: int) -> void:
	if not enabled:
		return
	calls[name]=calls.get(name,0)+1
	micros[name]=micros.get(name,0)+Time.get_ticks_usec()-started

func begin_projectile_candidates(game: MainGameManager, source: Node2D, candidates: Array[Character000Base]) -> FlightCohort:
	var t:int=Time.get_ticks_usec()
	var cohort: FlightCohort=super(game,source,candidates)
	record("cohort",t)
	return cohort

func overlapping_target_indices(candidates: Array[Character000Base], start: Vector2, finish: Vector2, cohort: FlightCohort) -> Array[int]:
	var t:int=Time.get_ticks_usec()
	var sampled: bool=cohort!=null and cohort.sampled
	var result: Array[int]=super(candidates,start,finish,cohort)
	record("broadphase_cached" if sampled else "broadphase_cold",t)
	if enabled:
		calls["candidate_count"]=calls.get("candidate_count",0)+result.size()
	return result

func candidate_contact_fraction(index: int, area: Area2D, start: Vector2, finish: Vector2, cohort: FlightCohort) -> float:
	var t:int=Time.get_ticks_usec()
	var result:float=super(index,area,start,finish,cohort)
	record("exact_contact",t)
	return result
