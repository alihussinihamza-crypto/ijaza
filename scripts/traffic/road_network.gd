class_name RoadNetwork
extends RefCounted
## شبكة الطرق: تُبنى من خريطة قطع (data/maps/*.json) ومن تعريف القطع (data/road_pieces.json).
## لكل قطعة أذرع تلتقي في صندوق تقاطع وسطها. من الوصف تُولَّد المسارات والوصلات وتعارضاتها.
## المحاور: +Z شمال، +X غرب. الصفوف من الشمال إلى الجنوب، والأعمدة من الغرب إلى الشرق.

const DIRS := {"n": Vector2(0, 1), "s": Vector2(0, -1), "w": Vector2(1, 0), "e": Vector2(-1, 0)}
const OPPOSITE := {"n": "s", "s": "n", "e": "w", "w": "e"}
## خطوة الخلية (صف، عمود) عند التحرك في كل اتجاه.
const STEP := {"n": Vector2i(-1, 0), "s": Vector2i(1, 0), "w": Vector2i(0, -1), "e": Vector2i(0, 1)}
const KMH := 1.0 / 3.6
const TURN_SPEED_KMH := 20.0
const UTURN_SPEED_KMH := 12.0
const BUMP_SPEED_KMH := 10.0
const BUMP_HALF_ZONE := 3.5
## سرعة المرور داخل السيطرة. من تصميمنا (لا نص عندنا في آداب السيطرات).
const CHECKPOINT_SPEED_KMH := 15.0
const CONFLICT_DISTANCE := 1.3
const CROSSING_OFFSET := 2.4
const STOP_BEFORE_CROSSING := 2.2
const STOP_BEFORE_BOX := 0.8
const CURVE_SAMPLES := 10

var tile_size := 44.0
var rows := 0
var cols := 0
var profiles: Dictionary = {}
## Vector2i(صف، عمود) -> قاموس القطعة: piece, center, half, arms, junction.
var tiles: Dictionary = {}
var segments: Array[LaneSegment] = []
var junctions: Array[RoadJunction] = []
var entries: Array[LaneSegment] = []
var exits: Array[LaneSegment] = []
## خطوط عبور المشاة: center, across (اتجاه العبور), outward (اتجاه الذراع), half (نصف عرض الطريق),
## sidewalk (عرض الرصيف), reach (طول الرصيف المتاح بعد الخط), quiet_street, cell, arm.
var crossings: Array[Dictionary] = []
## المطبات: center, across, half.
var bumps: Array[Dictionary] = []
## السيطرات: كل عنصر {center, axis, half, cell}. axis اتجاه الطريق عندها.
var checkpoints: Array[Dictionary] = []
var errors: PackedStringArray = []

var _signal_times: Dictionary = {}


## طريق رئيسي (له الأسبقية على الفرعي، وإشارته الخضراء أطول): خاصية major في مقطعه.
func is_major(profile_id: String) -> bool:
	return bool(profiles.get(profile_id, {}).get("major", false))


## يمين اتجاه السير: من يتجه شمالاً يمينه الشرق (-X).
static func right_of(direction: Vector2) -> Vector2:
	return Vector2(-direction.y, direction.x)


func build(map: Dictionary, pieces_doc: Dictionary) -> void:
	tile_size = pieces_doc.get("tile_size", 44.0)
	profiles = pieces_doc.get("profiles", {})
	_signal_times = pieces_doc.get("signals", {})
	var grid: Array = map.get("grid", [])
	rows = grid.size()
	cols = 0 if rows == 0 else (grid[0] as Array).size()
	var pieces: Dictionary = pieces_doc.get("pieces", {})
	for row in rows:
		for col in cols:
			var piece_id: String = grid[row][col]
			if piece_id == ".":
				continue
			if not pieces.has(piece_id):
				errors.append("unknown piece '%s' at row %d col %d" % [piece_id, row, col])
				continue
			_build_tile(Vector2i(row, col), piece_id, pieces[piece_id])
	_link_tiles()


func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(((cols - 1) * 0.5 - cell.y) * tile_size, ((rows - 1) * 0.5 - cell.x) * tile_size)


func cell_at(point: Vector2) -> Vector2i:
	return Vector2i(
		roundi((rows - 1) * 0.5 - point.y / tile_size), roundi((cols - 1) * 0.5 - point.x / tile_size))


## حدود الخريطة: Rect2 في المستوى الأفقي.
func bounds() -> Rect2:
	var size := Vector2(cols * tile_size, rows * tile_size)
	return Rect2(-size * 0.5, size)


## أقرب مسار إلى نقطة: {segment, s, lateral}، أو قاموس فارغ إن لم يكن قربها طريق.
func locate(point: Vector2, max_lateral: float = 6.0) -> Dictionary:
	var best := {}
	var best_lateral := max_lateral
	var home := cell_at(point)
	for row in range(home.x - 1, home.x + 2):
		for col in range(home.y - 1, home.y + 2):
			var tile: Dictionary = tiles.get(Vector2i(row, col), {})
			for segment: LaneSegment in tile.get("segments", []):
				var hit := segment.project(point)
				if hit.y < best_lateral:
					best_lateral = hit.y
					best = {"segment": segment, "s": hit.x, "lateral": hit.y}
	return best


func _build_tile(cell: Vector2i, piece_id: String, piece: Dictionary) -> void:
	var arms: Dictionary = piece.get("arms", {})
	var center := cell_center(cell)
	var half := 0.0
	for arm: String in arms:
		half = maxf(half, profiles[arms[arm]].half_width)
	var junction := RoadJunction.new()
	junction.control = piece.get("control", "none")
	junction.center = center
	junction.half = half
	junction.cell = cell
	junctions.append(junction)
	var tile := {"cell": cell, "piece_id": piece_id, "piece": piece, "center": center, "half": half,
		"arms": {}, "junction": junction, "segments": []}
	tiles[cell] = tile

	for arm: String in arms:
		var profile: Dictionary = profiles[arms[arm]]
		var outward: Vector2 = DIRS[arm]
		var right := right_of(outward)
		var edge := center + outward * tile_size * 0.5
		var box := center + outward * half
		var has_crossing: bool = piece.get("crossings", []).has(arm)
		var lanes_in: Array[LaneSegment] = []
		var lanes_out: Array[LaneSegment] = []
		var offsets: Array = profile.lane_offsets
		for index in offsets.size():
			var offset: float = offsets[index]
			var lane_in := _new_segment(tile, LaneSegment.Kind.ARM_IN, arm, index, profile)
			lane_in.set_points(PackedVector2Array([edge - right * offset, box - right * offset]))
			lane_in.junction = junction
			lane_in.is_minor = junction.control == "stop_minor" and not is_major(arms[arm])
			var back := STOP_BEFORE_BOX
			if has_crossing:
				back = CROSSING_OFFSET + STOP_BEFORE_CROSSING + 1.0
			lane_in.stop_s = lane_in.length - back
			lanes_in.append(lane_in)
			junction.in_lanes.append(lane_in)
			var lane_out := _new_segment(tile, LaneSegment.Kind.ARM_OUT, arm, index, profile)
			lane_out.set_points(PackedVector2Array([box + right * offset, edge + right * offset]))
			lanes_out.append(lane_out)
		tile.arms[arm] = {"profile": arms[arm], "in": lanes_in, "out": lanes_out}
		if has_crossing:
			crossings.append({"center": center + outward * (half + CROSSING_OFFSET), "across": right,
				"outward": outward, "half": profile.half_width, "sidewalk": profile.sidewalk,
				"reach": tile_size * 0.5 - half - CROSSING_OFFSET - 1.0,
				"quiet_street": not is_major(arms[arm]), "cell": cell, "arm": arm,
				# crowd: كم ضعفاً من المشاة يعبرون هنا (السوق والمدرسة والجامعة أزحم).
				"crowd": maxi(int(piece.get("crowd", 1)), 1)})
		if piece.get("bumps", []).has(arm):
			var middle := (tile_size * 0.5 + half) * 0.5
			bumps.append({"center": center + outward * middle, "across": right, "half": profile.half_width})
			var along_in := lanes_in[0].length - (middle - half)
			var along_out := middle - half
			for lane in lanes_in:
				lane.slow_zones.append(Vector3(along_in - BUMP_HALF_ZONE, along_in + BUMP_HALF_ZONE, BUMP_SPEED_KMH * KMH))
			for lane in lanes_out:
				lane.slow_zones.append(Vector3(along_out - BUMP_HALF_ZONE, along_out + BUMP_HALF_ZONE, BUMP_SPEED_KMH * KMH))

	if piece.has("slow_kmh"):
		# شارع مزدحم (السوق): المرور يزحف على طوله كله كما يزحف عند المطب. لا حد قانوني جديد: الشاخصة حد الشارع.
		for arm: String in tile.arms:
			for lane: LaneSegment in (tile.arms[arm]["in"] as Array) + (tile.arms[arm]["out"] as Array):
				lane.slow_zones.append(Vector3(0.0, lane.length, float(piece.slow_kmh) * KMH))
	_build_connectors(tile, piece)
	if junction.control == "signals":
		_build_signals(tile, arms)
	if piece.get("checkpoint", false):
		# السيطرة في صندوق القطعة: الوصلات المستقيمة فيه كلها منطقة بطيئة.
		var axis: Vector2 = DIRS[arms.keys()[0]]
		checkpoints.append({"center": center, "axis": axis, "half": half, "cell": cell})
		for connector: LaneSegment in junction.connectors:
			connector.checkpoint = true
			connector.slow_zones.append(Vector3(0.0, connector.length, CHECKPOINT_SPEED_KMH * KMH))


func _new_segment(tile: Dictionary, kind: LaneSegment.Kind, arm: String, lane_index: int, profile: Dictionary) -> LaneSegment:
	var segment := LaneSegment.new()
	segment.id = segments.size()
	segment.kind = kind
	segment.arm = arm
	segment.lane_index = lane_index
	segment.cell = tile.cell
	segment.speed_limit = float(profile.speed_limit_kmh) * KMH
	segment.posted_limit = segment.speed_limit
	segments.append(segment)
	tile.segments.append(segment)
	return segment


func _build_connectors(tile: Dictionary, piece: Dictionary) -> void:
	var junction: RoadJunction = tile.junction
	# منعطف (ذراعان متعامدان، بلا خيار آخر): كل مسار ينعطف إلى المسار المقابل له، كما في شارع السور في النجف.
	var arm_list: Array = tile.arms.keys()
	var bend: bool = arm_list.size() == 2 and OPPOSITE[arm_list[0]] != arm_list[1]
	for from_arm: String in tile.arms:
		var lanes_in: Array = tile.arms[from_arm]["in"]
		var heading: Vector2 = -DIRS[from_arm]
		for lane_in: LaneSegment in lanes_in:
			var innermost := lane_in.lane_index == 0
			var outermost := lane_in.lane_index == lanes_in.size() - 1
			for to_arm: String in tile.arms:
				var lanes_out: Array = tile.arms[to_arm]["out"]
				var out_dir: Vector2 = DIRS[to_arm]
				var turn := LaneSegment.Turn.STRAIGHT
				var target := 0
				if to_arm == from_arm:
					# الاستدارة من فتحة الجزرة: من المسار الأيسر إلى المسار الأيسر المقابل.
					if not piece.get("uturn", false) or not innermost:
						continue
					turn = LaneSegment.Turn.UTURN
				elif out_dir.is_equal_approx(heading):
					target = mini(lane_in.lane_index, lanes_out.size() - 1)
				elif out_dir.is_equal_approx(right_of(heading)):
					# الانعطاف يميناً من المسار الأيمن إلى المسار الأيمن.
					turn = LaneSegment.Turn.RIGHT
					target = lanes_out.size() - 1
					if bend:
						target = mini(lane_in.lane_index, lanes_out.size() - 1)
					elif not outermost:
						continue
				else:
					# الانعطاف يساراً من المسار الأيسر إلى المسار الأيسر.
					turn = LaneSegment.Turn.LEFT
					if bend:
						target = mini(lane_in.lane_index, lanes_out.size() - 1)
					elif not innermost:
						continue
				var lane_out: LaneSegment = lanes_out[target]
				var connector := _new_segment(tile, LaneSegment.Kind.CONNECTOR, from_arm, lane_in.lane_index, {"speed_limit_kmh": 0})
				connector.turn = turn
				connector.previous = lane_in
				connector.junction = junction
				connector.is_minor = lane_in.is_minor
				connector.set_points(_curve(lane_in.points[1], heading, lane_out.points[0], out_dir, turn))
				connector.speed_limit = minf(lane_in.speed_limit, lane_out.speed_limit)
				# داخل التقاطع يبقى حد الطريق الذي جئت منه.
				connector.posted_limit = lane_in.posted_limit
				if turn == LaneSegment.Turn.UTURN:
					connector.speed_limit = UTURN_SPEED_KMH * KMH
				elif turn != LaneSegment.Turn.STRAIGHT:
					connector.speed_limit = minf(connector.speed_limit, TURN_SPEED_KMH * KMH)
				connector.next = [lane_out]
				lane_in.next.append(connector)
				junction.connectors.append(connector)
			if lane_in.next.is_empty():
				errors.append("lane %d of arm %s in %s leads nowhere" % [lane_in.lane_index, from_arm, tile.piece_id])
	# التعارضات: وصلتان من مسارين مختلفين تندمجان في مسار واحد أو تتقاربان داخل الصندوق.
	for i in junction.connectors.size():
		for j in range(i + 1, junction.connectors.size()):
			var a := junction.connectors[i]
			var b := junction.connectors[j]
			if a.previous == b.previous:
				continue
			if a.next[0] == b.next[0] or _min_distance(a, b) < CONFLICT_DISTANCE:
				a.conflicts.append(b)
				b.conflicts.append(a)


func _curve(from: Vector2, heading: Vector2, to: Vector2, out_dir: Vector2, turn: LaneSegment.Turn) -> PackedVector2Array:
	if turn == LaneSegment.Turn.STRAIGHT:
		return PackedVector2Array([from, to])
	var reach := from.distance_to(to) * (1.25 if turn == LaneSegment.Turn.UTURN else 0.55)
	var c1 := from + heading * reach
	var c2 := to - out_dir * reach
	var result := PackedVector2Array()
	for i in CURVE_SAMPLES + 1:
		result.append(from.bezier_interpolate(c1, c2, to, float(i) / CURVE_SAMPLES))
	return result


func _min_distance(a: LaneSegment, b: LaneSegment) -> float:
	var best := INF
	var step := 0.75
	var s := 0.0
	while s <= a.length:
		best = minf(best, b.project(a.position_at(s)).y)
		s += step
	return best


func _build_signals(tile: Dictionary, arms: Dictionary) -> void:
	var lights := SignalController.new()
	var major: Array = []
	var minor: Array = []
	for arm: String in arms:
		if is_major(arms[arm]):
			major.append(arm)
		else:
			minor.append(arm)
	if major.is_empty() or minor.is_empty():
		# تقاطع طريقين من النوع نفسه: المحور الشرقي-الغربي مجموعة والشمالي-الجنوبي أخرى.
		major = []
		minor = []
		for arm: String in arms:
			if arm == "e" or arm == "w":
				major.append(arm)
			else:
				minor.append(arm)
	lights.groups = [major, minor]
	lights.green_s = [_signal_times.get("main_green_s", 22.0), _signal_times.get("minor_green_s", 14.0)]
	lights.yellow_s = _signal_times.get("yellow_s", 3.0)
	lights.all_red_s = _signal_times.get("all_red_s", 2.0)
	(tile.junction as RoadJunction).lights = lights


## يربط المسار الخارج من كل قطعة بالمسار الداخل في جارتها، ويعلّم مداخل الخريطة ومخارجها.
func _link_tiles() -> void:
	for cell: Vector2i in tiles:
		var tile: Dictionary = tiles[cell]
		for arm: String in tile.arms:
			var neighbour_cell: Vector2i = cell + STEP[arm]
			var outside := neighbour_cell.x < 0 or neighbour_cell.x >= rows or neighbour_cell.y < 0 or neighbour_cell.y >= cols
			var neighbour: Dictionary = tiles.get(neighbour_cell, {})
			var facing: Dictionary = neighbour.get("arms", {}).get(OPPOSITE[arm], {})
			var lanes_out: Array = tile.arms[arm]["out"]
			var lanes_in: Array = tile.arms[arm]["in"]
			if facing.is_empty():
				if not outside:
					errors.append("arm %s at row %d col %d has no road to join" % [arm, cell.x, cell.y])
				for lane: LaneSegment in lanes_out:
					lane.is_exit = true
					exits.append(lane)
				for lane: LaneSegment in lanes_in:
					lane.is_entry = true
					entries.append(lane)
				continue
			if facing.profile != tile.arms[arm].profile:
				errors.append("road types differ across the edge %s of row %d col %d" % [arm, cell.x, cell.y])
				continue
			for lane: LaneSegment in lanes_out:
				var joined: LaneSegment = facing["in"][lane.lane_index]
				lane.next = [joined]
				joined.feeders.append(lane)
