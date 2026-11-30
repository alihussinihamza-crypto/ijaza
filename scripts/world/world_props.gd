class_name WorldProps
extends RefCounted
## مجسّمات بسيطة مشتركة بين الخرائط: سيارة واقفة، نخلة، خزان ماء.

const GLASS := Color("1b232c")
const TYRE := Color("17191c")
const TRUNK := Color("7a5a3a")
const FROND := Color("2e7d4f")
const TANK := Color("d9d9d4")


## جسم سيارة مبسّط: صندوق سفلي ومقصورة وأربع عجلات، كله في الشبكة نفسها.
## cabin: نسبتا بداية المقصورة ونهايتها على طول السيارة (من -0.5 في الخلف إلى 0.5 في الأمام).
static func add_car(builder: MeshBuilder, pose: Transform3D, size: Vector3, color: Color, cabin: Array = [-0.3, 0.12]) -> void:
	var clearance := 0.2
	var lower_height := (size.y - clearance) * 0.48
	var lower := Vector3(size.x, lower_height, size.z)
	builder.add_box(pose * Transform3D(Basis(), Vector3(0, clearance + lower_height * 0.5, 0)), lower, color)
	var rear: float = cabin[0]
	var front: float = cabin[1]
	var cabin_height := size.y - clearance - lower_height
	var cabin_size := Vector3(size.x * 0.9, cabin_height, (front - rear) * size.z)
	var cabin_center := Vector3(0, clearance + lower_height + cabin_height * 0.5, (front + rear) * 0.5 * size.z)
	builder.add_box(pose * Transform3D(Basis(), cabin_center), cabin_size, GLASS)
	builder.add_box(pose * Transform3D(Basis(), cabin_center + Vector3(0, cabin_height * 0.5, 0)),
		Vector3(cabin_size.x + 0.02, 0.06, cabin_size.z + 0.02), color)
	var axle := Basis(Vector3.FORWARD, PI * 0.5)
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			var wheel := Vector3(side * (size.x * 0.5 - 0.08), 0.3, end * size.z * 0.31)
			builder.add_cylinder(pose * Transform3D(axle, wheel), 0.3, 0.2, 8, TYRE)


## نخلة: جذع وسعف.
static func add_palm(builder: MeshBuilder, base: Vector3, height: float) -> void:
	builder.add_cylinder(Transform3D(Basis(), base + Vector3(0, height * 0.5, 0)), 0.22, height, 6, TRUNK, 0.16)
	for i in 6:
		var around := Basis(Vector3.UP, TAU * i / 6.0)
		var droop := around * Basis(Vector3.RIGHT, 0.45)
		builder.add_box(Transform3D(droop, base + Vector3(0, height, 0) + droop.z * 1.2), Vector3(0.5, 0.05, 2.4), FROND)


## خزان ماء على السطح.
static func add_water_tank(builder: MeshBuilder, base: Vector3) -> void:
	builder.add_cylinder(Transform3D(Basis(), base + Vector3(0, 0.6, 0)), 0.55, 1.2, 8, TANK)
