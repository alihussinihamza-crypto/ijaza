class_name WorldProps
extends RefCounted
## مجسّمات بسيطة مشتركة بين الخرائط: سيارة واقفة، نخلة، خزان ماء.

const GLASS := Color("1b232c")
const TYRE := Color("17191c")
const TRUNK := Color("7a5a3a")
const FROND := Color("2e7d4f")
const TANK := Color("d9d9d4")


## سيارة واقفة أو مركبة مرور في الشبكة نفسها. style: hatchback, sedan, suv, pickup, minibus.
static func add_car(builder: MeshBuilder, pose: Transform3D, size: Vector3, color: Color, style: String = "sedan") -> void:
	CarMesh.build(builder, builder, pose, size, color, style)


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
