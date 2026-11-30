class_name DashboardLogic
extends RefCounted
## يقرّر أي ضوء تحذير يشتعل في لوحة العدادات. منطق خالص يُختبَر وحده.

## المعرّفات تطابق السجلات في data/dashboard_lights.json.
const LIGHT_IDS: PackedStringArray = [
	"engine", "oil", "battery", "handbrake", "seatbelt", "high_beam", "doors", "fuel", "temperature",
]

## عند تشغيل المحرك تشتعل الأضواء كلها لحظات ليتأكد السائق أنها تعمل.
const BULB_CHECK_S := 2.5
const LOW_FUEL_FRACTION := 0.12
const OVERHEAT_C := 112.0
const DAMAGE_ENGINE_LIGHT := 0.4


## state: engine_running, stalled, seconds_since_start, handbrake, seatbelt, high_beam,
## door_open, fuel_fraction, coolant_c, damage.
static func compute(state: Dictionary) -> Dictionary:
	var running: bool = state.get("engine_running", false)
	var stalled: bool = state.get("stalled", false)
	var bulb_check: bool = running and state.get("seconds_since_start", 99.0) < BULB_CHECK_S
	var lights := {}
	for id in LIGHT_IDS:
		lights[id] = bulb_check
	if not running and not stalled:
		# المحرك مطفأ ومفتاح التشغيل مغلق: اللوحة مظلمة.
		for id in LIGHT_IDS:
			lights[id] = false
		return lights
	if stalled:
		# المحرك انطفأ والتشغيل ما زال مفتوحاً: ضوءا الزيت والبطارية يشتعلان.
		lights["oil"] = true
		lights["battery"] = true
	lights["handbrake"] = lights["handbrake"] or state.get("handbrake", false)
	lights["seatbelt"] = lights["seatbelt"] or not state.get("seatbelt", true)
	lights["high_beam"] = lights["high_beam"] or state.get("high_beam", false)
	lights["doors"] = lights["doors"] or state.get("door_open", false)
	lights["fuel"] = lights["fuel"] or state.get("fuel_fraction", 1.0) < LOW_FUEL_FRACTION
	lights["temperature"] = lights["temperature"] or state.get("coolant_c", 0.0) > OVERHEAT_C
	lights["engine"] = lights["engine"] or state.get("damage", 0.0) >= DAMAGE_ENGINE_LIGHT
	return lights


static func bulb_check_done(state: Dictionary) -> bool:
	return state.get("engine_running", false) and state.get("seconds_since_start", 0.0) >= BULB_CHECK_S
