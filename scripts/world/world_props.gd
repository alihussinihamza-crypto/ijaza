class_name WorldProps
extends RefCounted
## مجسّمات بسيطة مشتركة بين الخرائط: سيارة واقفة، نخلة، خزان ماء.

const GLASS := Color("1b232c")
const TYRE := Color("17191c")
const TRUNK := Color("7a5a3a")
const FROND := Color("3f8a45")
const TANK := Color("d9d9d4")
const DATES := Color("a8641c")
const BARK := Color("5b4632")
const CANOPY := Color("3f7a3a")
const POLE_GREY := Color("6d7278")
const WIRE := Color("17181b")
const BIN := Color("2f6b45")


## سيارة واقفة أو مركبة مرور في الشبكة نفسها. style: hatchback, sedan, suv, pickup, minibus.
static func add_car(builder: MeshBuilder, pose: Transform3D, size: Vector3, color: Color, style: String = "sedan",
		lamps_lit: bool = true) -> void:
	CarMesh.build(builder, builder, pose, size, color, style, {"lamps_lit": lamps_lit})


## سيارة واقفة من النماذج الحقيقية: مصابيحها مطفأة، بلا ظل حي (لها ظل ناعم مرسوم)، وتختفي من بعيد.
## تعيد null إن غاب النموذج.
static func parked_model(model: String, color: Color, pose: Transform3D, length: float = 0.0) -> MeshInstance3D:
	if not VehicleModels.has(model):
		return null
	var node := VehicleModels.instance(model, color, "Full", length)
	node.transform = pose * Transform3D(Basis().scaled(node.scale), Vector3.ZERO)
	node.material_override = VehicleModels.parked_material(model, color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# الواقفة خلفية للمشهد: تنزل إلى تفاصيل أقل أبكر من السائرة.
	node.lod_bias = 0.3
	node.visibility_range_end = 130.0
	node.visibility_range_end_margin = 10.0
	return node


## نخلة: جذع يضيق إلى الأعلى، تاج من سعف يرتفع ثم يتدلى، وعذوق تمر تحته.
static func add_palm(builder: MeshBuilder, base: Vector3, height: float) -> void:
	var trunk := MeshBuilder.surface(TRUNK, MeshBuilder.KIND_TRUNK)
	builder.add_cylinder(Transform3D(Basis(), base + Vector3(0, height * 0.5, 0)), 0.24, height, 7, trunk, 0.17)
	var crown := base + Vector3(0, height, 0)
	var fronds := 11
	for i in fronds:
		var around := Basis(Vector3.UP, TAU * (i + 0.37 * (i % 2)) / fronds)
		var out := around.z
		var side := around.x
		var lift := 0.55 if i % 2 == 0 else 0.15
		var spine := [
			crown, crown + out * 1.1 + Vector3(0, lift + 0.35, 0),
			crown + out * 2.3 + Vector3(0, lift, 0), crown + out * 3.2 + Vector3(0, lift - 0.95, 0),
		]
		var widths := [0.16, 0.46, 0.36, 0.04]
		var green := MeshBuilder.surface(FROND.lightened(0.08 * (i % 3)), MeshBuilder.KIND_LEAF)
		for part in 3:
			var a0: Vector3 = spine[part] + side * float(widths[part])
			var a1: Vector3 = spine[part] - side * float(widths[part])
			var b0: Vector3 = spine[part + 1] + side * float(widths[part + 1])
			var b1: Vector3 = spine[part + 1] - side * float(widths[part + 1])
			var points := PackedVector3Array([a0, a1, b1, b0])
			var middle := (a0 + a1 + b0 + b1) * 0.25
			# السعفة تُرى من الوجهين.
			builder.add_face(Transform3D(), points, green, middle + Vector3.DOWN)
			builder.add_face(Transform3D(), points, green.darkened(0.12), middle + Vector3.UP)
	for i in 2:
		var hang := Basis(Vector3.UP, PI * i + 0.6).z
		builder.add_ellipsoid(Transform3D(Basis(), crown + hang * 0.4 + Vector3(0, -0.42, 0)), Vector3(0.16, 0.3, 0.16), DATES, 4, 2)


## شجرة شارع: جذع وتاج من خمس كتل مستديرة.
static func add_tree(builder: MeshBuilder, base: Vector3, height: float, turn: float = 0.0) -> void:
	builder.add_cylinder(Transform3D(Basis(), base + Vector3(0, height * 0.28, 0)), 0.15, height * 0.56, 6, BARK, 0.1)
	var around := Basis(Vector3.UP, turn)
	var blobs := [
		[Vector3(0, height * 0.74, 0), Vector3(1.35, 1.1, 1.3), 0.0],
		[Vector3(0.85, height * 0.63, 0.35), Vector3(0.95, 0.78, 0.9), 0.1],
		[Vector3(-0.7, height * 0.66, -0.45), Vector3(0.9, 0.74, 0.92), 0.16],
		[Vector3(-0.25, height * 0.6, 0.8), Vector3(0.82, 0.66, 0.8), 0.07],
		[Vector3(0.2, height * 0.9, -0.2), Vector3(0.85, 0.62, 0.85), -0.06],
	]
	for blob: Array in blobs:
		var shade := float(blob[2])
		var leaf := CANOPY.darkened(shade) if shade >= 0.0 else CANOPY.lightened(-shade)
		var green := MeshBuilder.surface(leaf, MeshBuilder.KIND_LEAF)
		# ثمانية أضلاع وأربع حلقات: بأقل من ذلك بدا التاج مكعباً على الهاتف.
		builder.add_ellipsoid(Transform3D(around, base + around * (blob[0] as Vector3)), blob[1], green, 8, 4)


## طبق استقبال على السطح.
static func add_dish(builder: MeshBuilder, base: Vector3, turn: float) -> void:
	builder.add_cylinder(Transform3D(Basis(), base + Vector3(0, 0.35, 0)), 0.03, 0.7, 4, POLE_GREY)
	var tilt := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -0.9)
	builder.add_ellipsoid(Transform3D(tilt, base + Vector3(0, 0.75, 0)), Vector3(0.48, 0.07, 0.48), TANK, 6, 2)
	builder.add_box(Transform3D(tilt, base + Vector3(0, 0.75, 0) + tilt.y * 0.3), Vector3(0.05, 0.36, 0.05), POLE_GREY)


## سلك متدلٍّ بين نقطتين: شريط رفيع يُرى من الجانبين.
static func add_wire(builder: MeshBuilder, from: Vector3, to: Vector3, sag: float) -> void:
	var pieces := 5
	var previous := from
	for i in range(1, pieces + 1):
		var t := float(i) / pieces
		var point := from.lerp(to, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		var strip := PackedVector3Array([
			previous + Vector3(0, 0.02, 0), point + Vector3(0, 0.02, 0),
			point - Vector3(0, 0.02, 0), previous - Vector3(0, 0.02, 0),
		])
		var across := (point - previous).cross(Vector3.UP).normalized()
		var middle := (previous + point) * 0.5
		builder.add_face(Transform3D(), strip, WIRE, middle + across)
		builder.add_face(Transform3D(), strip, WIRE, middle - across)
		previous = point


## حاوية نفايات على الرصيف.
static func add_bin(builder: MeshBuilder, pose: Transform3D) -> void:
	builder.add_box(pose * Transform3D(Basis(), Vector3(0, 0.55, 0)), Vector3(1.2, 0.9, 0.8), BIN)
	builder.add_box(pose * Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 1.04, 0)), Vector3(1.26, 0.08, 0.86), BIN.darkened(0.25))


## خزان ماء على السطح.
static func add_water_tank(builder: MeshBuilder, base: Vector3) -> void:
	builder.add_cylinder(Transform3D(Basis(), base + Vector3(0, 0.6, 0)), 0.55, 1.2, 8, TANK)
