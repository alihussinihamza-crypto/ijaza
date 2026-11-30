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
	# الطلاء لامع يعكس السماء (انظر world.gdshader).
	color = MeshBuilder.surface(color, MeshBuilder.KIND_GLOSS)
	var width := size.x
	var length := size.z
	var tall := size.y - CLEARANCE
	var belt := CLEARANCE + tall * float(shape.belt)
	var nose := CLEARANCE + tall * float(shape.hood)
	var deck := CLEARANCE + tall * float(shape.deck)
	var rear_base: float = shape.rear_base
	var front_base: float = shape.front_base

	# محطات الهيكل من الخلف إلى الأمام: [الموضع بالمتر، أعلى الهيكل، نصف العرض، أسفل الهيكل، الموضع النسبي].
	# المؤخرة والمقدمة تستديران: تضيقان وتنخفضان وترتفع حافتهما السفلى.
	var marks: Array[float] = [-0.5, -0.49, -0.455, rear_base, rear_base + 0.02, (rear_base + front_base) * 0.5,
		front_base, front_base + (0.47 - front_base) * 0.35, front_base + (0.47 - front_base) * 0.7, 0.47, 0.49, 0.5]
	marks.sort()
	var stations: Array = []
	for mark in marks:
		if not stations.is_empty() and mark - float(stations.back()[4]) < 0.009:
			continue
		var top := deck
		if mark > rear_base + 0.001:
			top = belt
		if mark > front_base - 0.001:
			var along := clampf((mark - front_base) / (0.47 - front_base), 0.0, 1.0)
			top = lerpf(belt - 0.02, nose, along) + 0.03 * sin(along * PI)
		var edge := clampf((absf(mark) - 0.44) / 0.06, 0.0, 1.0)
		var rounded := edge * edge
		stations.append([mark * length, top - 0.11 * rounded, width * (0.5 - 0.055 * rounded),
			CLEARANCE + 0.12 * rounded, mark])

	var light := color.lightened(0.07)
	var lighter := color.lightened(0.11)
	var ring_colors: Array[Color] = [DARK, DARK, color, light, lighter, lighter, lighter, lighter, light, color, DARK, DARK]
	var rings: Array = []
	for station: Array in stations:
		var z: float = station[0]
		var top: float = station[1]
		var half: float = station[2]
		var bottom: float = station[3]
		var ring := PackedVector3Array()
		var profile := [
			Vector2(0.0, bottom), Vector2(half - 0.08, bottom), Vector2(half, bottom + 0.1),
			Vector2(half, top - 0.16), Vector2(half - 0.035, top - 0.05), Vector2(half - 0.13, top), Vector2(0.0, top),
		]
		for point: Vector2 in profile:
			ring.append(Vector3(point.x, point.y, z))
		for index in range(5, 0, -1):
			ring.append(Vector3(-(profile[index] as Vector2).x, (profile[index] as Vector2).y, z))
		rings.append(ring)
	body.uv = Vector2.ZERO
	body.add_loft(pose, rings, ring_colors, [0, 11])
	var core := Vector3(0, CLEARANCE + tall * 0.25, 0)
	for end: PackedVector3Array in [rings[0], rings[rings.size() - 1]]:
		body.add_face(pose, end, color.darkened(0.06), core)
	if style == "pickup":
		# أرضية الصندوق داكنة.
		var bed_rear := -0.45 * length
		var bed_front := rear_base * length - 0.04
		body.add_face(pose, PackedVector3Array([
			Vector3(width * 0.5 - 0.14, deck + SKIN, bed_rear), Vector3(-(width * 0.5 - 0.14), deck + SKIN, bed_rear),
			Vector3(-(width * 0.5 - 0.14), deck + SKIN, bed_front), Vector3(width * 0.5 - 0.14, deck + SKIN, bed_front),
		]), DARK, core)

	_add_ends(body, pose, stations, width, bool(options.get("lamps_lit", true)))
	_add_sides(body, pose, size, belt, shape, options, style)
	_add_cabin(cabin, pose, size, color, belt, shape, style)
	# المرآتان الجانبيتان مع المقصورة: تُخفيان معها في منظور الداخل (مرايا الواجهة تقوم مقامهما).
	for side: float in [1.0, -1.0]:
		cabin.add_box(pose * Transform3D(Basis(), Vector3(side * (width * 0.5 + 0.07), belt + 0.07, front_base * length - 0.14)),
			Vector3(0.16, 0.11, 0.07), color)
	if options.get("wheels", true):
		_add_wheels(body, pose, size, options)


## المقدمة والمؤخرة: مصابيح، شبك، صدّام داكن، لوحة.
static func _add_ends(body: MeshBuilder, pose: Transform3D, stations: Array, width: float, lit: bool = true) -> void:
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
			# مصابيح المركبة السائرة تتوهج في الليل. الواقفة مطفأة.
			var lens := LAMP_FRONT if facing > 0.0 else LAMP_REAR
			_plate(body, pose, lamp, Vector2(0.32, 0.15), MeshBuilder.surface(lens, MeshBuilder.KIND_LIGHT) if lit else lens, inside)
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
	var glass := MeshBuilder.surface(GLASS, MeshBuilder.KIND_GLASS)
	cabin.add_face(pose, PackedVector3Array([
		Vector3(low, belt, z0), Vector3(-low, belt, z0), Vector3(-high, top, z1), Vector3(high, top, z1)]), glass, inside)
	cabin.add_face(pose, PackedVector3Array([
		Vector3(high, top, z1), Vector3(-high, top, z1), Vector3(-high, top, z2), Vector3(high, top, z2)]), color.lightened(0.06), inside)
	cabin.add_face(pose, PackedVector3Array([
		Vector3(high, top, z2), Vector3(-high, top, z2), Vector3(-low, belt, z3), Vector3(low, belt, z3)]), glass, inside)
	var posts: Array[float] = [(z1 + z2) * 0.5]
	if style == "minibus":
		posts.clear()
		var count := int((z2 - z1) / 1.15)
		for i in range(1, count):
			posts.append(lerpf(z1, z2, float(i) / count))
	for side: float in [1.0, -1.0]:
		cabin.add_face(pose, PackedVector3Array([
			Vector3(side * low, belt, z0), Vector3(side * high, top, z1), Vector3(side * high, top, z2), Vector3(side * low, belt, z3)]), glass, inside)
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
			# علامة العجلة ومحورها: مادة العالم تديرها للمركبات المتحركة (wheel_turn).
			body.uv = Vector2(9.0, 0.0)
			body.uv2 = Vector2(hub.y, hub.z)
			# الوجه الخارجي فقط: الداخلي تحت السيارة.
			var outward := sideways if side > 0.0 else Basis(Vector3.FORWARD, -PI * 0.5)
			body.add_cylinder(pose * Transform3D(outward, hub), radius, 0.21, 12, TYRE, -1.0, false)
			add_rim(body, pose, hub, side, radius)
	body.uv = Vector2.ZERO
	body.uv2 = Vector2.ZERO


## جنط بخمسة أذرع: قرص فضي، بينه فراغات داكنة، ووسطه صرّة.
static func add_rim(body: MeshBuilder, pose: Transform3D, hub: Vector3, side: float, radius: float) -> void:
	var rim := PackedVector3Array()
	for step in 10:
		var angle := TAU * step / 10.0
		rim.append(hub + Vector3(side * 0.108, sin(angle) * radius * 0.64, cos(angle) * radius * 0.64))
	body.add_face(pose, rim, RIM, hub)
	for spoke in 5:
		var angle := TAU * (spoke + 0.5) / 5.0
		var gap := PackedVector3Array()
		for corner: Array in [[-0.3, 0.24], [0.3, 0.24], [0.2, 0.52], [-0.2, 0.52]]:
			var turn: float = angle + float(corner[0])
			gap.append(hub + Vector3(side * 0.113, sin(turn) * radius * float(corner[1]), cos(turn) * radius * float(corner[1])))
		body.add_face(pose, gap, DARK, hub)
