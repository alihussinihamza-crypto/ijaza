class_name ConeField
extends Node3D
## أقماع الساحة: كل قمع جسم فيزيائي يسقط إذا صُدم، لكنها تُرسم كلها بنداء رسم واحد (MultiMesh).

signal cone_knocked(total: int)

const CONE_HEIGHT := 0.5
const CONE_RADIUS := 0.14
const CONE_MASS := 2.0
const KNOCK_TILT := 0.8
const KNOCK_DISTANCE := 0.45
const ORANGE := Color("f2620a")
const BAND := Color("f5f5f2")
const BASE := Color("26282c")

var _bodies: Array[RigidBody3D] = []
var _homes: Array[Transform3D] = []
var _knocked: Array[bool] = []
var _multimesh := MultiMesh.new()


func setup(positions: Array[Vector3]) -> void:
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.mesh = _make_mesh()
	_multimesh.instance_count = positions.size()
	var visual := MultiMeshInstance3D.new()
	visual.name = "Cones"
	visual.multimesh = _multimesh
	add_child(visual)

	var shape := CylinderShape3D.new()
	shape.radius = CONE_RADIUS
	shape.height = CONE_HEIGHT
	for i in positions.size():
		var body := RigidBody3D.new()
		body.mass = CONE_MASS
		body.add_to_group("cone")
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = Vector3(0, CONE_HEIGHT * 0.5, 0)
		body.add_child(collider)
		add_child(body)
		var home := Transform3D(Basis(), positions[i])
		body.transform = home
		_bodies.append(body)
		_homes.append(home)
		_knocked.append(false)
		_multimesh.set_instance_transform(i, home)


func knocked_count() -> int:
	return _knocked.count(true)


func reset() -> void:
	for i in _bodies.size():
		_bodies[i].linear_velocity = Vector3.ZERO
		_bodies[i].angular_velocity = Vector3.ZERO
		_bodies[i].transform = _homes[i]
		_knocked[i] = false
		_multimesh.set_instance_transform(i, _homes[i])


func _physics_process(_delta: float) -> void:
	for i in _bodies.size():
		var body := _bodies[i]
		if body.sleeping:
			continue
		_multimesh.set_instance_transform(i, body.transform)
		if _knocked[i]:
			continue
		var tilted := body.transform.basis.y.dot(Vector3.UP) < KNOCK_TILT
		var moved := body.transform.origin.distance_to(_homes[i].origin) > KNOCK_DISTANCE
		if tilted or moved:
			_knocked[i] = true
			cone_knocked.emit(knocked_count())


func _make_mesh() -> ArrayMesh:
	var builder := MeshBuilder.new()
	builder.add_box(Transform3D(Basis(), Vector3(0, 0.015, 0)), Vector3(0.36, 0.03, 0.36), BASE)
	# ستة أضلاع تكفي لقمع صغير، والشريط بلا قاعدة (لا تُرى): الساحة فيها أكثر من سبعين قمعاً.
	builder.add_cylinder(Transform3D(Basis(), Vector3(0, CONE_HEIGHT * 0.5, 0)), 0.13, CONE_HEIGHT - 0.03, 6, ORANGE, 0.03, false)
	builder.add_cylinder(Transform3D(Basis(), Vector3(0, CONE_HEIGHT * 0.55, 0)), 0.088, 0.09, 6, BAND, 0.07, false)
	return builder.build()
