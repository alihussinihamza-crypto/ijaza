class_name PedestrianView
extends Node3D
## رسم المشاة: مجسّم بسيط واحد يتكرر بنداء رسم واحد (MultiMesh)، ولكل ماشٍ لون ثيابه.

const SKIN := Color("d9a679")

var _sim: PedestrianSim
var _multimesh := MultiMesh.new()
var _time := 0.0


func setup(sim: PedestrianSim) -> void:
	_sim = sim
	name = "PedestrianView"
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.mesh = _make_mesh()
	_multimesh.instance_count = sim.walkers.size()
	for index in sim.walkers.size():
		_multimesh.set_instance_color(index, sim.walkers[index].color)
	var visual := MultiMeshInstance3D.new()
	visual.multimesh = _multimesh
	add_child(visual)
	_process(0.0)


func _process(delta: float) -> void:
	_time += delta
	for index in _sim.walkers.size():
		var walker := _sim.walkers[index]
		var moving := not walker.waiting and walker.frozen <= 0.0
		# اهتزاز خفيف مع الخطوات.
		var bob := absf(sin(_time * 7.0 + index)) * 0.05 if moving else 0.0
		var basis := Basis(Vector3.UP, atan2(walker.heading.x, walker.heading.y))
		_multimesh.set_instance_transform(index,
			Transform3D(basis, Vector3(walker.position.x, 0.09 + bob, walker.position.y)))


func _make_mesh() -> ArrayMesh:
	var builder := MeshBuilder.new()
	# الأبيض يأخذ لون الماشي، ولون البشرة يبقى قريباً من نفسه.
	builder.add_box(Transform3D(Basis(), Vector3(-0.1, 0.4, 0)), Vector3(0.16, 0.8, 0.2), Color(0.35, 0.35, 0.4))
	builder.add_box(Transform3D(Basis(), Vector3(0.1, 0.4, 0)), Vector3(0.16, 0.8, 0.2), Color(0.35, 0.35, 0.4))
	builder.add_box(Transform3D(Basis(), Vector3(0, 1.1, 0)), Vector3(0.46, 0.62, 0.26), Color.WHITE)
	builder.add_box(Transform3D(Basis(), Vector3(0, 1.56, 0)), Vector3(0.22, 0.26, 0.22), SKIN)
	var mesh := builder.build()
	return mesh
