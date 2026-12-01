extends SceneTree
## يقرأ ملف FBX (شبكة واحدة) ويُخرج رؤوسه وإحداثيات خامته وفهارسه ملفات خام في <المجلد>/raw.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[1])
	var doc := FBXDocument.new()
	var state := FBXState.new()
	doc.append_from_file(args[0], state)
	var scene := doc.generate_scene(state)
	var node := scene.get_child(0) as MeshInstance3D
	var arrays := node.mesh.surface_get_arrays(0)
	for pair: Array in [["v", Mesh.ARRAY_VERTEX], ["n", Mesh.ARRAY_NORMAL], ["uv", Mesh.ARRAY_TEX_UV], ["i", Mesh.ARRAY_INDEX]]:
		var data: Variant = arrays[pair[1]]
		if data == null:
			print("info none ", pair[0])
			continue
		var file := FileAccess.open(args[1] + "/" + str(pair[0]) + ".bin", FileAccess.WRITE)
		file.store_buffer(data.to_byte_array())
		file.close()
		print("info wrote ", pair[0], " ", data.size())
	print("info xform ", node.transform)
	quit()
