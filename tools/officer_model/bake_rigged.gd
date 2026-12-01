extends SceneTree
## مجسّم رجل المرور المجلود (GLB بهيكل Mixamo، من Tripo) -> مشهد جاهز للعبة، وحركات الشخصية الحالية
## (Rocketbox: مشي، وقوف، حديث، كتابة، تلويح، إشارة) منقولة إلى هيكله ومحفوظة مسبقاً.
##
##   godot --headless -s tools/officer_model/bake_rigged.gd -- <officer.glb> <res://.../officer>
##
## يكتب <out>_rig.scn (الهيكل والشبكة) و <out>_anims.res (مكتبة الحركات). الخامات يكتبها make_officer_model.sh.
##
## النقل: الوضع المرجعي هو أول إطار من «الوقوف» في الشخصية الحالية. هيكل المجسّم (وضعية A) يُدار عظمةً عظمة
## حتى يطابق اتجاه كل عظمة اتجاه نظيرتها فيه (الذراعان تنزلان إلى الجنبين). ثم كل إطار: دوران العظمة
## في الشخصية الحالية منذ الوضع المرجعي يُطبَّق على نظيرتها في المجسّم. والحوض يتحرك بقدر حركته منسوباً لطوله.

const FPS := 30.0
## [عظمة Mixamo، عظمة Rocketbox، ابن Mixamo يحدّد الاتجاه، ابن Rocketbox المقابل] ("" = بلا اتجاه).
const MAP := [
	["Hips", "Bip01 Pelvis", "", ""],
	["Spine", "Bip01 Spine", "Spine1", "Bip01 Spine1"],
	["Spine1", "Bip01 Spine1", "Spine2", "Bip01 Spine2"],
	["Spine2", "Bip01 Spine2", "Neck", "Bip01 Neck"],
	["Neck", "Bip01 Neck", "Head", "Bip01 Head"],
	["Head", "Bip01 Head", "", ""],
]
const SIDES := [["Left", "L"], ["Right", "R"]]
const LIMBS := [
	["Shoulder", "Clavicle", "Arm", "UpperArm"],
	["Arm", "UpperArm", "ForeArm", "Forearm"],
	["ForeArm", "Forearm", "Hand", "Hand"],
	["Hand", "Hand", "HandMiddle1", "Finger2"],
	["UpLeg", "Thigh", "Leg", "Calf"],
	["Leg", "Calf", "Foot", "Foot"],
	["Foot", "Foot", "ToeBase", "Toe0"],
	["ToeBase", "Toe0", "", ""],
]
const FINGERS := [["Thumb", "0"], ["Index", "1"], ["Middle", "2"], ["Ring", "3"], ["Pinky", "4"]]


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out := args[1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(args[0], state) != OK:
		push_error("cannot read " + args[0])
		quit(1)
		return
	var source := doc.generate_scene(state)
	root.add_child(source)
	await process_frame
	var sk := source.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var mi := source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var sk_world := sk.global_transform
	var mesh_local := sk_world.affine_inverse() * mi.global_transform

	# مشهد اللعبة: جذر -> Skeleton3D (يحمل دوران المصدر) -> Body.
	var rig := Node3D.new()
	rig.name = "OfficerRig"
	sk.get_parent().remove_child(sk)
	mi.get_parent().remove_child(mi)
	rig.add_child(sk)
	sk.name = "Skeleton3D"
	sk.transform = sk_world
	for child in sk.get_children():
		child.get_parent().remove_child(child)
		child.free()
	sk.add_child(mi)
	mi.name = "Body"
	mi.transform = mesh_local
	mi.skeleton = NodePath("..")
	mi.material_override = null
	for surface in mi.mesh.get_surface_count():
		mi.mesh.surface_set_material(surface, null)
	sk.owner = rig
	mi.owner = rig
	root.add_child(rig)
	source.queue_free()
	await process_frame

	# الشخصية الحالية بشبكة المكتبة نفسها (بلا لباس).
	var models: Variant = load("res://scripts/world/people_models.gd")
	var record: Dictionary = (models.staff("officer") as Dictionary).duplicate()
	record.erase("dress")
	record.erase("rig")
	var person: Node3D = models.instance(record)
	root.add_child(person)
	var player := person.find_child("Player", true, false) as AnimationPlayer
	var rsk := person.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	await process_frame

	var pairs := _pairs()
	for pair: Array in pairs:
		for index in [0, 2]:
			if str(pair[index]) != "" and sk.find_bone("mixamorig_" + str(pair[index])) < 0:
				push_error("missing Mixamo bone " + str(pair[index]))
		for index in [1, 3]:
			if str(pair[index]) != "" and rsk.find_bone(str(pair[index])) < 0:
				push_error("missing Rocketbox bone " + str(pair[index]))

	_pose(player, "idle", 0.0)
	var r_ref := _globals(rsk)
	var order := _order(sk)
	var s_basis := sk.transform.basis.orthonormalized()
	var rest_local: Array[Transform3D] = []
	for b in sk.get_bone_count():
		rest_local.append(sk.get_bone_rest(b))
	var mapped := {}
	for pair: Array in pairs:
		mapped[sk.find_bone("mixamorig_" + str(pair[0]))] = pair
	# الوضع المرجعي للمجسّم (عالمي): الراحة، وكل عظمة تُدار لتوازي نظيرتها.
	var m_ref: Array[Transform3D] = []
	m_ref.resize(sk.get_bone_count())
	for b in order:
		var parent := sk.get_bone_parent(b)
		var current := (sk.transform * rest_local[b]) if parent < 0 else m_ref[parent] * rest_local[b]
		if mapped.has(b) and str(mapped[b][2]) != "":
			var child := sk.find_bone("mixamorig_" + str(mapped[b][2]))
			var dir_m := (current.basis * rest_local[child].origin).normalized()
			var rb := rsk.find_bone(str(mapped[b][1]))
			var rc := rsk.find_bone(str(mapped[b][3]))
			var dir_r := (r_ref[rc].origin - r_ref[rb].origin).normalized()
			if dir_m.length() > 0.5 and dir_r.length() > 0.5:
				current.basis = Basis(_arc(dir_m, dir_r)) * current.basis
		m_ref[b] = current
	var hips := sk.find_bone("mixamorig_Hips")
	var pelvis := rsk.find_bone("Bip01 Pelvis")
	var ratio := (m_ref[hips].origin.y) / maxf(r_ref[pelvis].origin.y, 0.01)

	var library := AnimationLibrary.new()
	for action in player.get_animation_list():
		var source_anim := player.get_animation(action)
		var animation := Animation.new()
		animation.length = source_anim.length
		animation.loop_mode = source_anim.loop_mode
		var tracks := {}
		for b in order:
			var track := animation.add_track(Animation.TYPE_ROTATION_3D)
			animation.track_set_path(track, NodePath("Skeleton3D:" + sk.get_bone_name(b)))
			tracks[b] = track
		var hips_track := animation.add_track(Animation.TYPE_POSITION_3D)
		animation.track_set_path(hips_track, NodePath("Skeleton3D:" + sk.get_bone_name(hips)))
		var previous := {}
		var frames := maxi(1, ceili(source_anim.length * FPS))
		for frame in frames + 1:
			var t := minf(frame / FPS, source_anim.length)
			_pose(player, action, t)
			var r_now := _globals(rsk)
			var m_now: Array[Transform3D] = []
			m_now.resize(sk.get_bone_count())
			for b in order:
				var parent := sk.get_bone_parent(b)
				var transform: Transform3D
				if mapped.has(b):
					var rb := rsk.find_bone(str(mapped[b][1]))
					var turn := r_now[rb].basis.orthonormalized() * r_ref[rb].basis.orthonormalized().inverse()
					var origin := m_ref[b].origin if parent < 0 else m_now[parent] * rest_local[b].origin
					transform = Transform3D(turn * m_ref[b].basis, origin)
				else:
					transform = m_now[parent] * (m_ref[parent].affine_inverse() * m_ref[b])
				if b == hips:
					transform.origin = m_ref[b].origin + (r_now[pelvis].origin - r_ref[pelvis].origin) * ratio
				m_now[b] = transform
				var local := (s_basis.inverse() * transform.basis) if parent < 0 else (m_now[parent].basis.orthonormalized().inverse() * transform.basis.orthonormalized())
				var q := local.orthonormalized().get_rotation_quaternion()
				if previous.has(b) and (previous[b] as Quaternion).dot(q) < 0.0:
					q = -q
				previous[b] = q
				animation.rotation_track_insert_key(tracks[b], t, q)
			animation.position_track_insert_key(hips_track, t, sk.transform.affine_inverse() * m_now[hips].origin)
		library.add_animation(action, animation)
		print("info baked ", action, " ", frames + 1, " frames, length ", source_anim.length)

	var packed := PackedScene.new()
	packed.pack(rig)
	print("info saved rig ", ResourceSaver.save(packed, out + "_rig.scn"), " anims ", ResourceSaver.save(library, out + "_anims.res"))
	var box := mi.get_aabb()
	print("info mesh height ", (sk.transform * mesh_local * box).size.y, " triangles ", (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
	quit()


func _pairs() -> Array:
	var pairs: Array = MAP.duplicate(true)
	for side: Array in SIDES:
		for limb: Array in LIMBS:
			pairs.append([side[0] + limb[0], "Bip01 %s %s" % [side[1], limb[1]],
				(side[0] + limb[2]) if limb[2] != "" else "", ("Bip01 %s %s" % [side[1], limb[3]]) if limb[3] != "" else ""])
		for finger: Array in FINGERS:
			var r := "Bip01 %s Finger%s" % [side[1], finger[1]]
			var m := "%sHand%s" % [side[0], finger[0]]
			pairs.append([m + "1", r, m + "2", r + "1"])
			pairs.append([m + "2", r + "1", m + "3", r + "2"])
			pairs.append([m + "3", r + "2", "", ""])
	return pairs


func _pose(player: AnimationPlayer, action: String, t: float) -> void:
	if player.current_animation != action:
		player.play(action)
	player.seek(t, true)
	player.pause()


func _globals(skeleton: Skeleton3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var world := skeleton.global_transform
	for b in skeleton.get_bone_count():
		out.append(world * skeleton.get_bone_global_pose(b))
	return out


## العظام بترتيب يسبق فيه الأبُ ابنَه.
func _order(skeleton: Skeleton3D) -> Array[int]:
	var out: Array[int] = []
	var pending := range(skeleton.get_bone_count())
	while not pending.is_empty():
		var rest: Array = []
		for b: int in pending:
			var parent := skeleton.get_bone_parent(b)
			if parent < 0 or out.has(parent):
				out.append(b)
			else:
				rest.append(b)
		pending = rest
	return out


## أقصر دوران ينقل الاتجاه a إلى b.
func _arc(a: Vector3, b: Vector3) -> Quaternion:
	var d := a.dot(b)
	if d > 0.99999:
		return Quaternion()
	if d < -0.99999:
		var axis := a.cross(Vector3.UP if absf(a.y) < 0.9 else Vector3.RIGHT).normalized()
		return Quaternion(axis, PI)
	return Quaternion(a.cross(b).normalized(), acos(clampf(d, -1.0, 1.0)))
