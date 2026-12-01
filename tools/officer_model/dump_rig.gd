extends SceneTree
## يُخرج شخصية المرور الحالية في وضع الوقوف (أول إطار من idle): رؤوسها بعد التحريك في فضاء الهيكل، وأوزانها، وعظامها.
func _initialize() -> void:
	_run()
func _run() -> void:
	await process_frame
	var D := OS.get_cmdline_user_args()[0] + "/rig/"
	DirAccess.make_dir_recursive_absolute(D)
	var models: Variant = load("res://scripts/world/people_models.gd")
	# الشخصية بشبكة المكتبة نفسها، لا باللباس البديل (وإلا نقلنا أوزان المجسّم إلى نفسه).
	var record: Dictionary = (models.staff("officer") as Dictionary).duplicate()
	record.erase("dress")
	var holder: Node3D = models.instance(record)
	root.add_child(holder)
	var player := holder.find_child("Player", true, false) as AnimationPlayer
	player.play("idle")
	player.seek(0.0, true)
	player.pause()
	await process_frame
	await process_frame
	var skeleton := holder.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var names: PackedStringArray = []
	var globals := PackedFloat32Array()
	var parents := PackedInt32Array()
	for b in skeleton.get_bone_count():
		names.append(skeleton.get_bone_name(b))
		parents.append(skeleton.get_bone_parent(b))
		var g := skeleton.get_bone_global_pose(b)
		for value in [g.basis.x, g.basis.y, g.basis.z, g.origin]:
			globals.append_array(PackedFloat32Array([value.x, value.y, value.z]))
	var to_holder := holder.global_transform.affine_inverse() * skeleton.global_transform
	print("info skeleton path ", holder.get_path_to(skeleton), " bones ", names.size(), " to_holder ", to_holder)
	var posed := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for node in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var skin := mi.skin
		print("info mesh ", mi.name, " path ", holder.get_path_to(mi), " skin binds ", skin.get_bind_count() if skin != null else -1, " skeleton ", mi.skeleton, " xform ", mi.transform)
		if skin == null:
			continue
		var bind_bone := PackedInt32Array()
		var bind_pose: Array[Transform3D] = []
		for i in skin.get_bind_count():
			var bone := skin.get_bind_bone(i)
			if bone < 0:
				bone = skeleton.find_bone(skin.get_bind_name(i))
			bind_bone.append(bone)
			bind_pose.append(skin.get_bind_pose(i))
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var vb: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var vw: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := vb.size() / v.size()
			print("info surface ", s, " verts ", v.size(), " influences ", per)
			for i in v.size():
				var out := Vector3.ZERO
				var best: Array = []
				for k in per:
					var w := vw[i * per + k]
					if w <= 0.0:
						continue
					var bind := vb[i * per + k]
					var bone := bind_bone[bind]
					out += (skeleton.get_bone_global_pose(bone) * bind_pose[bind] * v[i]) * w
					best.append([w, bone])
				best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
				posed.append(out)
				for k in 4:
					bones.append(int(best[k][1]) if k < best.size() else 0)
					weights.append(float(best[k][0]) if k < best.size() else 0.0)
	for pair: Array in [["posed", posed.to_byte_array()], ["bones", bones.to_byte_array()], ["weights", weights.to_byte_array()], ["globals", globals.to_byte_array()], ["parents", parents.to_byte_array()]]:
		var file := FileAccess.open(D + str(pair[0]) + ".bin", FileAccess.WRITE)
		file.store_buffer(pair[1])
		file.close()
	var text := FileAccess.open(D + "names.txt", FileAccess.WRITE)
	text.store_string("\n".join(names))
	text.close()
	var box := AABB(posed[0], Vector3.ZERO)
	for p in posed:
		box = box.expand(p)
	print("info posed verts ", posed.size(), " aabb ", box)
	quit()
