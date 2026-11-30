class_name SignalController
extends RefCounted
## إشارة ضوئية لتقاطع: مجموعتان من الأذرع تتناوبان الأخضر، وبينهما أصفر ثم أحمر للجميع.

enum State { GREEN, YELLOW, RED }

## أذرع كل مجموعة، مثل [["e", "w"], ["n", "s"]].
var groups: Array = [[], []]
var green_s: Array[float] = [22.0, 14.0]
var yellow_s := 3.0
var all_red_s := 2.0
var time := 0.0


func cycle_length() -> float:
	return green_s[0] + green_s[1] + 2.0 * (yellow_s + all_red_s)


func advance(delta: float) -> void:
	time = fmod(time + delta, cycle_length())


func state_for(arm: String) -> State:
	return _state_and_remaining(arm)[0]


## الثواني الباقية في الحالة الحالية لهذه الذراع (للعدّاد).
func seconds_left(arm: String) -> float:
	return _state_and_remaining(arm)[1]


func _state_and_remaining(arm: String) -> Array:
	var group := 0 if groups[0].has(arm) else 1
	var slot := green_s[0] + yellow_s + all_red_s
	# زمن المجموعة محسوباً من بداية أخضرها.
	var local := time if group == 0 else fmod(time - slot + cycle_length(), cycle_length())
	var green: float = green_s[group]
	if local < green:
		return [State.GREEN, green - local]
	if local < green + yellow_s:
		return [State.YELLOW, green + yellow_s - local]
	return [State.RED, cycle_length() - local]
