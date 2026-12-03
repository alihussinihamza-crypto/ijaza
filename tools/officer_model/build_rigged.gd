extends SceneTree
## يبدّل شبكة رجل المرور المجلود بالمجسّم الجديد الذي جلده transfer_rigged.py: الهيكل والحركات كما هما.
##
##   godot --headless -s tools/officer_model/build_rigged.gd -- <مجلد العمل> <res://.../source_rig.scn> <res://.../x_rig.scn>
##
## الشبكة تُبنى من الرؤوس والاتجاهات والخامة كما في الأصل، وتُولَّد لها مماسّات (لخامة الاتجاهات) ومستويات تفصيل.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var work := args[0] + "/rigged/"
	var names := FileAccess.get_file_as_string(args[0] + "/src/names.txt").split("\n")
	var verts := FileAccess.get_file_as_bytes(work + "v.bin").to_float32_array()
	var normals := FileAccess.get_file_as_bytes(work + "n.bin").to_float32_array()
	var uvs := FileAccess.get_file_as_bytes(work + "uv.bin").to_float32_array()
	var indices := FileAccess.get_file_as_bytes(work + "i.bin").to_int32_array()
	var bones := FileAccess.get_file_as_bytes(work + "bones.bin").to_int32_array()
	var weights := FileAccess.get_file_as_bytes(work + "weights.bin").to_float32_array()
	var bind := FileAccess.get_file_as_bytes(work + "bind.bin").to_float32_array()

	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := verts.size() / 3
	for i in count:
		tool.set_normal(Vector3(normals[i * 3], normals[i * 3 + 1], normals[i * 3 + 2]))
		tool.set_uv(Vector2(uvs[i * 2], uvs[i * 2 + 1]))
		tool.set_bones(PackedInt32Array([bones[i * 4], bones[i * 4 + 1], bones[i * 4 + 2], bones[i * 4 + 3]]))
		tool.set_weights(PackedFloat32Array([weights[i * 4], weights[i * 4 + 1], weights[i * 4 + 2], weights[i * 4 + 3]]))
		tool.add_vertex(Vector3(verts[i * 3], verts[i * 3 + 1], verts[i * 3 + 2]))
	# glTF: المثلث عكس عقارب الساعة من الأمام، و Godot مع عقاربها: يُقلب الترتيب.
	for t in indices.size() / 3:
		tool.add_index(indices[t * 3])
		tool.add_index(indices[t * 3 + 2])
		tool.add_index(indices[t * 3 + 1])
	tool.generate_tangents()
	var arrays := tool.commit_to_arrays()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(25.0, 60.0, [])
	var mesh := importer.get_mesh()
	mesh.resource_name = "officer"

	var skin := Skin.new()
	for b in names.size():
		var o := b * 12
		skin.add_named_bind(names[b], Transform3D(
			Basis(Vector3(bind[o], bind[o + 1], bind[o + 2]), Vector3(bind[o + 3], bind[o + 4], bind[o + 5]), Vector3(bind[o + 6], bind[o + 7], bind[o + 8])),
			Vector3(bind[o + 9], bind[o + 10], bind[o + 11])))

	var rig := (load(args[1]) as PackedScene).instantiate() as Node3D
	var body := rig.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	body.mesh = mesh
	body.skin = skin
	body.material_override = null
	var packed := PackedScene.new()
	packed.pack(rig)
	print("info saved rig ", ResourceSaver.save(packed, args[2]), " vertices ", count, " triangles ", indices.size() / 3, " aabb ", mesh.get_aabb())
	rig.free()
	quit()
