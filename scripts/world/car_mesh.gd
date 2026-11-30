class_name CarMesh
extends RefCounted
## هيئة سيارة منخفضة المضلعات تُبنى بالكود: جسم مشطوف الحواف يضيق عند المقدمة والمؤخرة،
## مقصورة زجاجية مائلة بأعمدتها، أقواس عجلات، مصابيح، شبك، ولوحتان. بلا شعار ولا طراز حقيقي.
## المحور +Z مقدمة السيارة و +X يسار السائق، والأرض عند y = 0.

const GLASS := Color("16202b")
const TYRE := Color("131416")
const RIM := Color("b4b9c1")
const DARK := Color("1b1d21")
const LAMP_FRONT := Color("f6f2dc")
const LAMP_REAR := Color("b01e19")
const PLATE := Color("f3f3ef")
const CLEARANCE := 0.19
const CHAMFER := 0.07
const SKIN := 0.008

## مواضع على طول السيارة (نسبة من الطول: الخلف -0.5 والمقدمة +0.5) وارتفاعات (نسبة مما فوق الخلوص).
const STYLES := {
	"hatchback": {"rear_base": -0.47, "roof_rear": -0.33, "roof_front": 0.05, "front_base": 0.24, "belt": 0.56, "hood": 0.52, "deck": 0.56},
	"sedan": {"rear_base": -0.31, "roof_rear": -0.17, "roof_front": 0.08, "front_base": 0.25, "belt": 0.58, "hood": 0.53, "deck": 0.6},
	"suv": {"rear_base": -0.47, "roof_rear": -0.38, "roof_front": 0.06, "front_base": 0.22, "belt": 0.56, "hood": 0.54, "deck": 0.56},
	"pickup": {"rear_base": -0.04, "roof_rear": -0.02, "roof_front": 0.17, "front_base": 0.3, "belt": 0.55, "hood": 0.52, "deck": 0.5},
	"minibus": {"rear_base": -0.495, "roof_rear": -0.47, "roof_front": 0.36, "front_base": 0.46, "belt": 0.46, "hood": 0.42, "deck": 0.46},
}


## يبني السيارة. body يأخذ الهيكل السفلي وما عليه، و cabin يأخذ المقصورة (قد يكونان البنّاء نفسه).
## options: wheels (true) يرسم العجلات، wheelbase و track و wheel_radius بالمتر.
static func build(body: MeshBuilder, cabin: MeshBuilder, pose: Transform3D, size: Vector3, color: Color,
		style: String = "sedan", options: Dictionary = {}) -> void:
	var shape: Dictionary = STYLES.get(style, STYLES["sedan"])
	var width := size.x
	var length := size.z
	var tall := size.y - CLEARANCE
	var belt := CLEARANCE + tall * float(shape.belt)
	var nose := CLEARANCE + tall * float(shape.hood)
	var deck := CLEARANCE + tall * float(shape.deck)
	var rear_base: float = shape.rear_base
	var front_base: float = shape.front_base

	# محطات الهيكل من الخلف إلى الأمام: [الموضع، أعلى الهيكل، نصف العرض، أسفل الهيكل].
	var marks: Array[float] = [-0.5, -0.47, rear_base, front_base, 0.45, 0.5]
	var stations: Array = []
	for mark in marks:
		if not stations.is_empty() and mark - float(stations.back()[4]) < 0.012:
			continue
		var top := deck
		if mark > rear_base + 0.001:
			top = belt
		if mark > front_base + 0.001:
			top = lerpf(belt - 0.03, nose - 0.06, (mark - front_base) / (0.5 - front_base))
		var at_end := absf(mark) > 0.495
		stations.append([mark * length, top - (0.07 if at_end else 0.0), width * (0.455 if at_end else 0.5),
			CLEARANCE + (0.1 if at_end else 0.0), mark])

	var light := color.lightened(0.1)
	var core := Vector3(0, CLEARANCE + tall * 0.25, 0)
	for i in stations.size() - 1:
		var a: Array = stations[i]
		var b: Array = stations[i + 1]
		var inside := Vector3(0, core.y, (float(a[0]) + float(b[0])) * 0.5)
		for side: float in [1.0, -1.0]:
			body.add_face(pose, PackedVector3Array([
				Vector3(side * float(a[2]), a[3], a[0]), Vector3(side * float(b[2]), b[3], b[0]),
				Vector3(side * float(b[2]), float(b[1]) - CHAMFER, b[0]), Vector3(side * float(a[2]), float(a[1]) - CHAMFER, a[0]),
			]), color, inside)
			body.add_face(pose, PackedVector3Array([
				Vector3(side * float(a[2]), float(a[1]) - CHAMFER, a[0]), Vector3(side * float(b[2]), float(b[1]) - CHAMFER, b[0]),
				Vector3(side * (float(b[2]) - CHAMFER), b[1], b[0]), Vector3(side * (float(a[2]) - CHAMFER), a[1], a[0]),
			]), light, inside)
		# صندوق البيك أب داكن من الأعلى.
		var bed := style == "pickup" and float(b[4]) <= rear_base + 0.001 and float(a[4]) > -0.49
		body.add_face(pose, PackedVector3Array([
			Vector3(float(a[2]) - CHAMFER, a[1], a[0]), Vector3(-(float(a[2]) - CHAMFER), a[1], a[0]),
			Vector3(-(float(b[2]) - CHAMFER), b[1], b[0]), Vector3(float(b[2]) - CHAMFER, b[1], b[0]),
		]), DARK if bed else color.lightened(0.05), inside)
		body.add_face(pose, PackedVector3Array([
			Vector3(a[2], a[3], a[0]), Vector3(-float(a[2]), a[3], a[0]),
			Vector3(-float(b[2]), b[3], b[0]), Vector3(b[2], b[3], b[0]),
		]), DARK, inside)
	for end: Array in [stations[0], stations[stations.size() - 1]]:
		body.add_face(pose, PackedVector3Array([
			Vector3(end[2], end[3], end[0]), Vector3(end[2], float(end[1]) - CHAMFER, end[0]),
			Vector3(float(end[2]) - CHAMFER, end[1], end[0]), Vector3(-(float(end[2]) - CHAMFER), end[1], end[0]),
			Vector3(-float(end[2]), float(end[1]) - CHAMFER, end[0]), Vector3(-float(end[2]), end[3], end[0]),
		]), color.darkened(0.06), core)

	_add_ends(body, pose, stations, width)
	_add_sides(body, pose, size, belt, shape, options, style)
	_add_cabin(cabin, pose, size, color, belt, shape, style)
	# المرآتان الجانبيتان مع المقصورة: تُخفيان معها في منظور الداخل (مرايا الواجهة تقوم مقامهما).
	for side: float in [1.0, -1.0]:
		cabin.add_box(pose * Transform3D(Basis(), Vector3(side * (width * 0.5 + 0.07), belt + 0.07, front_base * length - 0.14)),
			Vector3(0.16, 0.11, 0.07), color)
	if options.get("wheels", true):
		_add_wheels(body, pose, size, options)


## المقدمة والمؤخرة: مصابيح، شبك، صدّام داكن، لوحة.
static func _add_ends(body: MeshBuilder, pose: Transform3D, stations: Array, width: float) -> void:
	for facing: float in [1.0, -1.0]:
		var end: Array = stations[stations.size() - 1] if facing > 0.0 else stations[0]
		var z := float(end[0]) + facing * SKIN
		var top: float = end[1]
		var bottom: float = end[3]
		var half: float = end[2]
		var inside := Vector3(0, top, float(end[0]) - facing)
		_plate(body, pose, Vector3(0, bottom + 0.13, z), Vector2(half * 2.0, 0.26), DARK, inside)
		_plate(body, pose, Vector3(0, bottom + 0.14, z + facing * SKIN), Vector2(0.48, 0.12), PLATE, inside)
		for side: float in [1.0, -1.0]:
			var lamp := Vector3(side * (half - 0.2), top - 0.2, z)
			_plate(body, pose, lamp, Vector2(0.32, 0.15), LAMP_FRONT if facing > 0.0 else LAMP_REAR, inside)
		if facing > 0.0:
			_plate(body, pose, Vector3(0, top - 0.21, z), Vector2(half * 2.0 - 0.86, 0.15), DARK, inside)


## لوح رقيق عمودي يواجه المحور Z (للمصابيح واللوحات).
static func _plate(body: MeshBuilder, pose: Transform3D, center: Vector3, size: Vector2, color: Color, inside: Vector3) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	body.add_face(pose, PackedVector3Array([
		center + Vector3(-hx, -hy, 0), center + Vector3(hx, -hy, 0), center + Vector3(hx, hy, 0), center + Vector3(-hx, hy, 0),
	]), color, inside)


## الجانبان: حافة سفلية داكنة، أقواس العجلات، وخطوط الأبواب.
static func _add_sides(body: MeshBuilder, pose: Transform3D, size: Vector3, belt: float, shape: Dictionary,
		options: Dictionary, style: String) -> void:
	var half := size.x * 0.5 + SKIN
	var length := size.z
	var radius := float(options.get("wheel_radius", 0.31))
	var axle := float(options.get("wheelbase", length * 0.6)) * 0.5
	for side: float in [1.0, -1.0]:
		var inside := Vector3(0, 0.5, 0)
		body.add_face(pose, PackedVector3Array([
			Vector3(side * half, CLEARANCE, -length * 0.46), Vector3(side * half, CLEARANCE, length * 0.44),
			Vector3(side * half, CLEARANCE + 0.12, length * 0.44), Vector3(side * half, CLEARANCE + 0.12, -length * 0.46),
		]), DARK, inside)
		for end: float in [1.0, -1.0]:
			var arch := PackedVector3Array()
			for step in 7:
				var angle := PI * step / 6.0
				arch.append(Vector3(side * (half + SKIN), radius + sin(angle) * (radius + 0.09), end * axle + cos(angle) * (radius + 0.09)))
			body.add_face(pose, arch, DARK, inside)
		var seams: Array[float] = [float(shape.front_base) - 0.03, (float(shape.roof_rear) + float(shape.roof_front)) * 0.5]
		if style == "sedan" or style == "suv" or style == "minibus":
			seams.append(float(shape.roof_rear) + 0.02)
		for seam in seams:
			var z := seam * length
			body.add_face(pose, PackedVector3Array([
				Vector3(side * half, CLEARANCE + 0.16, z - 0.012), Vector3(side * half, CLEARANCE + 0.16, z + 0.012),
				Vector3(side * half, belt - CHAMFER - 0.02, z + 0.012), Vector3(side * half, belt - CHAMFER - 0.02, z - 0.012),
			]), DARK, inside)
			# مقبض الباب.
			body.add_face(pose, PackedVector3Array([
				Vector3(side * half, belt - 0.2, z - 0.2), Vector3(side * half, belt - 0.2, z - 0.07),
				Vector3(side * half, belt - 0.16, z - 0.07), Vector3(side * half, belt - 0.16, z - 0.2),
			]), DARK, inside)


## المقصورة: زجاج أمامي وخلفي مائلان، زجاج جانبي، سقف، وأعمدة بلون الهيكل.
static func _add_cabin(cabin: MeshBuilder, pose: Transform3D, size: Vector3, color: Color, belt: float,
		shape: Dictionary, style: String) -> void:
	var length := size.z
	var top := size.y
	var low := size.x * 0.47
	var high := size.x * 0.415
	var z0 := float(shape.rear_base) * length
	var z1 := float(shape.roof_rear) * length
	var z2 := float(shape.roof_front) * length
	var z3 := float(shape.front_base) * length
	var inside := Vector3(0, belt + 0.05, (z1 + z2) * 0.5)
	cabin.add_face(pose, PackedVector3Array([
		Vector3(low, belt, z0), Vector3(-low, belt, z0), Vector3(-high, top, z1), Vector3(high, top, z1)]), GLASS, inside)
	cabin.add_face(pose, PackedVector3Array([
		Vector3(high, top, z1), Vector3(-high, top, z1), Vector3(-high, top, z2), Vector3(high, top, z2)]), color.lightened(0.06), inside)
	cabin.add_face(pose, PackedVector3Array([
		Vector3(high, top, z2), Vector3(-high, top, z2), Vector3(-low, belt, z3), Vector3(low, belt, z3)]), GLASS.lightened(0.06), inside)
	var posts: Array[float] = [(z1 + z2) * 0.5]
	if style == "minibus":
		posts.clear()
		var count := int((z2 - z1) / 1.15)
		for i in range(1, count):
			posts.append(lerpf(z1, z2, float(i) / count))
	for side: float in [1.0, -1.0]:
		cabin.add_face(pose, PackedVector3Array([
			Vector3(side * low, belt, z0), Vector3(side * high, top, z1), Vector3(side * high, top, z2), Vector3(side * low, belt, z3)]), GLASS, inside)
		var out := side * SKIN
		# العمود الخلفي والأمامي على حافتَي الزجاج، وحافة السقف.
		cabin.add_face(pose, PackedVector3Array([
			Vector3(side * low + out, belt, z0), Vector3(side * high + out, top, z1),
			Vector3(side * high + out, top, z1 + 0.11), Vector3(side * low + out, belt, z0 + 0.13)]), color, inside)
		cabin.add_face(pose, PackedVector3Array([
			Vector3(side * low + out, belt, z3), Vector3(side * high + out, top, z2),
			Vector3(side * high + out, top, z2 - 0.1), Vector3(side * low + out, belt, z3 - 0.12)]), color, inside)
		var rail := lerpf(low, high, 0.9)
		cabin.add_face(pose, PackedVector3Array([
			Vector3(side * high + out, top, z1), Vector3(side * high + out, top, z2),
			Vector3(side * rail + out, lerpf(belt, top, 0.9), z2 + 0.02), Vector3(side * rail + out, lerpf(belt, top, 0.9), z1 - 0.02)]), color, inside)
		for post in posts:
			cabin.add_face(pose, PackedVector3Array([
				Vector3(side * low + out, belt, post - 0.045), Vector3(side * low + out, belt, post + 0.045),
				Vector3(side * high + out, top, post + 0.045), Vector3(side * high + out, top, post - 0.045)]), color, inside)


static func _add_wheels(body: MeshBuilder, pose: Transform3D, size: Vector3, options: Dictionary) -> void:
	var radius := float(options.get("wheel_radius", 0.31))
	var axle := float(options.get("wheelbase", size.z * 0.6)) * 0.5
	# الوجه الخارجي للإطار يبرز قليلاً عن جانب الهيكل، وإلا غطّاه.
	var half_track := size.x * 0.5 - 0.085
	var sideways := Basis(Vector3.FORWARD, PI * 0.5)
	for side: float in [1.0, -1.0]:
		for end: float in [1.0, -1.0]:
			var hub := Vector3(side * half_track, radius, end * axle)
			body.add_cylinder(pose * Transform3D(sideways, hub), radius, 0.21, 10, TYRE)
			var cap := PackedVector3Array()
			for step in 8:
				var angle := TAU * step / 8.0
				cap.append(hub + Vector3(side * 0.11, sin(angle) * radius * 0.6, cos(angle) * radius * 0.6))
			body.add_face(pose, cap, RIM, hub)
