class_name WorldProps
extends RefCounted
## مجسّمات بسيطة مشتركة بين الخرائط: سيارة واقفة، نخلة، خزان ماء.

const GLASS := Color("1b232c")
const TYRE := Color("17191c")
const TANK := Color("d9d9d4")
const DATES := Color("a8641c")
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


## نخلة تمر: الجذع والسعف في شبكة النبات (Foliage)، وعذوق التمر تحت التاج في شبكة العالم.
static func add_palm(foliage: Foliage, builder: MeshBuilder, base: Vector3, height: float) -> void:
	foliage.add_palm(base, height)
	var crown := base + Vector3(0, height, 0)
	for i in 3:
		var hang := Basis(Vector3.UP, TAU * i / 3.0 + base.x).z
		builder.add_ellipsoid(Transform3D(Basis(), crown + hang * 0.42 + Vector3(0, -0.75, 0)), Vector3(0.15, 0.32, 0.15), DATES, 4, 2)


## شجرة شارع بتاج من عناقيد أوراق.
static func add_tree(foliage: Foliage, base: Vector3, height: float, turn: float = 0.0) -> void:
	foliage.add_tree(base, height, turn)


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
