extends SceneTree
## يبني شبكة رجل المرور الجديدة وجلدها (Skin) من ناتج rig_transfer.py ويحفظهما موردين للعبة.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var source := args[0]
	var target := args[1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target.get_base_dir()))
	var verts := FileAccess.get_file_as_bytes(source + "/rigged/v.bin").to_vector3_array()
	var uv_raw := FileAccess.get_file_as_bytes(source + "/rigged/uv.bin").to_float32_array()
	var indices := FileAccess.get_file_as_bytes(source + "/rigged/i.bin").to_int32_array()
	var bones := FileAccess.get_file_as_bytes(source + "/rigged/bones.bin").to_int32_array()
	var weights := FileAccess.get_file_as_bytes(source + "/rigged/weights.bin").to_float32_array()
	var names := FileAccess.get_file_as_string(source + "/rig/names.txt").split("\n")
	var globals := FileAccess.get_file_as_bytes(source + "/rig/globals.bin").to_float32_array()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		tool.set_uv(Vector2(uv_raw[i * 2], uv_raw[i * 2 + 1]))
		tool.set_bones(PackedInt32Array([bones[i * 4], bones[i * 4 + 1], bones[i * 4 + 2], bones[i * 4 + 3]]))
		tool.set_weights(PackedFloat32Array([weights[i * 4], weights[i * 4 + 1], weights[i * 4 + 2], weights[i * 4 + 3]]))
		tool.add_vertex(verts[i])
	for index in indices:
		tool.add_index(index)
	tool.generate_normals()
	var mesh := tool.commit()
	var skin := Skin.new()
	for b in names.size():
		var o := b * 12
		var pose := Transform3D(
			Basis(Vector3(globals[o], globals[o + 1], globals[o + 2]), Vector3(globals[o + 3], globals[o + 4], globals[o + 5]), Vector3(globals[o + 6], globals[o + 7], globals[o + 8])),
			Vector3(globals[o + 9], globals[o + 10], globals[o + 11]))
		skin.add_named_bind(names[b], pose.affine_inverse())
	print("info saved mesh ", ResourceSaver.save(mesh, target + "_mesh.res"), " skin ", ResourceSaver.save(skin, target + "_skin.res"), " verts ", verts.size(), " tris ", indices.size() / 3, " aabb ", mesh.get_aabb())
	# اتجاه الأوجه: عمودي أعلى رأس يجب أن يشير إلى فوق.
	var arrays := mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var top := 0
	for i in verts.size():
		if verts[i].y > verts[top].y:
			top = i
	print("info top normal ", normals[top])
	quit()
