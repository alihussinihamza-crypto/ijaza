extends GutTest
## مجسّم رجل المرور الذي زوّده صاحب المشروع (خارج المستودع، القرار 320): يقف على الأرض بطوله، وحركاته
## لا تمزّق شبكته. يُحسب الجلد على المعالج كما يحسبه كرت الشاشة: رأس × (وضع العظمة × معكوس وضع الربط).

const ACTIONS := {"idle": [0.0, 1.0], "walk": [0.2, 0.6], "wave": [0.8, 1.4], "talk": [0.5], "point": [1.0], "write": [1.0]}

var _record: Dictionary


func before_each() -> void:
	_record = PeopleModels.staff("officer")


func _installed() -> bool:
	var rig := str(_record.get("rig", ""))
	if _record.is_empty() or rig.is_empty() or not ResourceLoader.exists(rig + "_rig.scn"):
		pending("the owner's officer model is not installed on this machine")
		return false
	return true


## الرؤوس بعد الجلد في فضاء الشخص (القدمان عند y = 0 والوجه نحو +Z).
func _posed(person: Node3D, body: MeshInstance3D, skeleton: Skeleton3D) -> PackedVector3Array:
	var arrays := body.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / verts.size()
	var to_person := person.global_transform.affine_inverse() * skeleton.global_transform
	var matrices: Array[Transform3D] = []
	for bind in body.skin.get_bind_count():
		var bone := skeleton.find_bone(body.skin.get_bind_name(bind))
		matrices.append(to_person * skeleton.get_bone_global_pose(bone) * body.skin.get_bind_pose(bind))
	var out := PackedVector3Array()
	out.resize(verts.size())
	for i in verts.size():
		var p := Vector3.ZERO
		for k in per:
			var w := weights[i * per + k]
			if w > 0.0:
				p += (matrices[bones[i * per + k]] * verts[i]) * w
		out[i] = p
	return out


func _person() -> Array:
	var person := PeopleModels.instance(_record)
	add_child_autofree(person)
	var skeleton := person.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var body := person.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var player := person.find_child("Player", true, false) as AnimationPlayer
	return [person, skeleton, body, player]


func test_the_officer_stands_on_the_ground_at_his_height_facing_forward() -> void:
	if not _installed():
		return
	var parts := _person()
	var player := parts[3] as AnimationPlayer
	player.play("idle")
	player.seek(0.0, true)
	var posed := _posed(parts[0], parts[2], parts[1])
	var box := AABB(posed[0], Vector3.ZERO)
	for p in posed:
		box = box.expand(p)
	gut.p("officer standing: %s" % box)
	assert_almost_eq(box.position.y, 0.0, 0.03, "soles on the ground, not floating or sunk")
	assert_almost_eq(box.end.y, float(_record.get("height", 1.8)), 0.08, "the height written in people_models.json")
	assert_lt(box.size.x, 0.75, "arms down at his sides, not out in a T-pose")
	# الأمام +Z: مقدمة الحذاء أبعد إلى الأمام من الكعب.
	var toes := -INF
	var heels := INF
	for p in posed:
		if p.y < 0.05:
			toes = maxf(toes, p.z)
			heels = minf(heels, p.z)
	assert_gt(toes, -heels + 0.04, "he faces +Z like every other person")


func test_no_motion_tears_or_stretches_the_officer() -> void:
	if not _installed():
		return
	var parts := _person()
	var body := parts[2] as MeshInstance3D
	var player := parts[3] as AnimationPlayer
	var verts: PackedVector3Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var scale := ((parts[0] as Node3D).global_transform.affine_inverse() * (parts[1] as Skeleton3D).global_transform).basis.get_scale().x
	for action: String in ACTIONS:
		assert_true(player.has_animation(action), action)
		player.play(action)
		for fraction: float in ACTIONS[action]:
			player.seek(player.current_animation_length * fraction, true)
			var posed := _posed(parts[0], body, parts[1])
			var worst := 0.0
			var longest := 0.0
			var stretched := 0
			for t in range(0, index.size(), 3):
				for e in 3:
					var a := index[t + e]
					var b := index[t + (e + 1) % 3]
					# الرؤوس بمقياس الهيكل، والمرسومة بمقياس الشخص (متر).
					var rest := verts[a].distance_to(verts[b]) * scale
					if rest < 0.003:
						continue
					var grow := posed[a].distance_to(posed[b]) - rest
					worst = maxf(worst, (rest + grow) / rest)
					longest = maxf(longest, grow)
					if grow > 0.01:
						stretched += 1
			gut.p("%s at %.1f: worst stretch x%.2f, longest growth %.3f m, edges grown over 1 cm: %d" % [action, fraction, worst, longest, stretched])
			# الكتف وحده يتمدد حين تنزل الذراع من وضعية T (نحو 3.5 سم في أعلاه). التمزق أطول من ذلك بكثير.
			assert_lt(worst, 8.0, "%s: no polygon pulled into a long sliver" % action)
			assert_lt(longest, 0.06, "%s: the skin does not tear at a joint" % action)
			assert_lt(stretched, 1500, "%s: only the top of the shoulder stretches" % action)
