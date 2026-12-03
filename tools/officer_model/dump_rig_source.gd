extends SceneTree
## يُخرج هيكل رجل المرور المجلود (officer_rig.scn بهيكل Mixamo) وشبكته وأوزانها في فضاء الهيكل، لتُنقل الأوزان
## إلى مجسّم جديد بلا هيكل (transfer_rigged.py).
##
##   godot --headless -s tools/officer_model/dump_rig_source.gd -- <res://.../x_rig.scn> <res://.../x_anims.res> <مجلد العمل>
##
## يكتب في <مجلد>/src/: names.txt، parents.bin، rest.bin (التحويل العام لكل عظمة في الراحة: 12 عدداً)،
## v.bin (رؤوس الشبكة القديمة في وضع الراحة)، bones.bin و weights.bin (أربعة لكل رأس، أرقام عظام الهيكل)،
## و idle.bin (التحويل العام لكل عظمة في أول إطار من «الوقوف»: به تُربط القدمان مسطّحتين كما يقف).


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out := args[2] + "/src/"
	DirAccess.make_dir_recursive_absolute(out)
	var rig := (load(args[0]) as PackedScene).instantiate() as Node3D
	root.add_child(rig)
	var sk := rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var mi := rig.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var names: PackedStringArray = []
	var parents := PackedInt32Array()
	var rest := PackedFloat32Array()
	for b in sk.get_bone_count():
		names.append(sk.get_bone_name(b))
		parents.append(sk.get_bone_parent(b))
		var g := sk.get_bone_global_rest(b)
		for value in [g.basis.x, g.basis.y, g.basis.z, g.origin]:
			rest.append_array(PackedFloat32Array([value.x, value.y, value.z]))
	var skin := mi.skin
	var bind_bone := PackedInt32Array()
	var bind_pose: Array[Transform3D] = []
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if bone < 0:
			bone = sk.find_bone(skin.get_bind_name(i))
		bind_bone.append(bone)
		bind_pose.append(skin.get_bind_pose(i))
	var posed := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var drift := 0.0
	for s in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var vb: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var vw: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := vb.size() / v.size()
		for i in v.size():
			var p := Vector3.ZERO
			var best: Array = []
			for k in per:
				var w := vw[i * per + k]
				if w <= 0.0:
					continue
				var bone := bind_bone[vb[i * per + k]]
				p += (sk.get_bone_global_rest(bone) * bind_pose[vb[i * per + k]] * (mi.transform * v[i])) * w
				best.append([w, bone])
			best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
			drift = maxf(drift, p.distance_to(mi.transform * v[i]))
			posed.append(p)
			for k in 4:
				bones.append(int(best[k][1]) if k < best.size() else 0)
				weights.append(float(best[k][0]) if k < best.size() else 0.0)
	# أول إطار من الوقوف.
	var player := AnimationPlayer.new()
	rig.add_child(player)
	player.add_animation_library("", load(args[1]) as AnimationLibrary)
	await process_frame
	player.play("idle")
	player.seek(0.0, true)
	await process_frame
	player.seek(0.0, true)
	player.pause()
	var idle := PackedFloat32Array()
	for b in sk.get_bone_count():
		var g := sk.get_bone_global_pose(b)
		for value in [g.basis.x, g.basis.y, g.basis.z, g.origin]:
			idle.append_array(PackedFloat32Array([value.x, value.y, value.z]))
	for pair: Array in [["idle", idle.to_byte_array()], ["v", posed.to_byte_array()], ["bones", bones.to_byte_array()], ["weights", weights.to_byte_array()],
			["rest", rest.to_byte_array()], ["parents", parents.to_byte_array()]]:
		var file := FileAccess.open(out + str(pair[0]) + ".bin", FileAccess.WRITE)
		file.store_buffer(pair[1])
		file.close()
	var text := FileAccess.open(out + "names.txt", FileAccess.WRITE)
	text.store_string("\n".join(names))
	text.close()
	print("info source bones ", names.size(), " vertices ", posed.size(), " rest-vs-bind drift ", drift, " skeleton ", sk.transform)
	quit()
