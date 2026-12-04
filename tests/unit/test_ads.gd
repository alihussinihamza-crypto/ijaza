extends GutTest
## بيانات إعلانات الشوارع (data/ads.json) وأطالسها، والرجوع إلى المجموعة العامة حين تغيب الخاصة (القرارات 350 وما بعده).

const KINDS := ["safety", "shop"]


func after_each() -> void:
	AdBoards.force_set = ""
	AdBoards.private_dir = "res://assets/ads/private/"


func _doc() -> Dictionary:
	return ContentDB.get_doc("ads")


func test_every_design_has_a_cell_a_kind_a_theme_and_both_languages() -> void:
	var doc := _doc()
	assert_false(doc.is_empty(), "ads.json is loaded")
	for set_name: String in ["private", "public"]:
		var counts := {}
		for entry: Dictionary in doc.sets[set_name]:
			var label := "%s/%s" % [set_name, entry.get("id", "?")]
			assert_true(doc.atlas.has(entry.get("format", "")), label + ": known format")
			assert_true(KINDS.has(entry.get("kind", "")), label + ": known kind")
			counts[entry.format] = int(counts.get(entry.format, 0)) + 1
			if entry.get("layout", "") == "poster":
				continue
			assert_true(doc.themes.has(entry.get("theme", "")), label + ": known theme")
			var block: Dictionary = doc.texts.get(entry.get("text", ""), {})
			assert_false(block.is_empty(), label + ": known text")
			for field: String in block:
				for language: String in ["ar", "en"]:
					assert_ne(str(block[field].get(language, "")), "", "%s %s.%s" % [label, field, language])
		for format: String in counts:
			var spec: Dictionary = doc.atlas[format]
			assert_true(int(counts[format]) <= int(spec.columns) * int(spec.rows), "%s/%s fits its atlas" % [set_name, format])


## المجموعة العامة تملأ الخانات نفسها بالأنواع نفسها: الوضع في الشارع لا يتغير حين تغيب الصور.
func test_public_set_mirrors_the_private_one_kind_for_kind() -> void:
	for format: String in ["wide", "tall"]:
		AdBoards.force_set = "private"
		var private_safety := AdBoards.designs(format, "safety").size()
		var private_all := AdBoards.designs(format).size()
		AdBoards.force_set = "public"
		assert_eq(AdBoards.designs(format, "safety").size(), private_safety, format + " safety designs")
		assert_eq(AdBoards.designs(format).size(), private_all, format + " designs")
		assert_gt(AdBoards.designs(format, "shop").size(), 0, format + " has shop ads (vehicles, banners)")


func test_public_designs_use_no_photo() -> void:
	for entry: Dictionary in _doc().sets.public:
		assert_false(entry.has("photo"), str(entry.id) + " is drawn from shapes and type")


## لا رقم ولا غرامة في نص إعلان (CLAUDE.md القاعدة 2): نصيحة فقط.
func test_slogans_state_no_number() -> void:
	var digits := RegEx.create_from_string("[0-9٠-٩۰-۹]")
	var texts: Array = [_doc().campaign_tag]
	for block: Dictionary in _doc().texts.values():
		texts.append_array(block.values())
	for text: Dictionary in texts:
		for language: String in text:
			assert_null(digits.search(str(text[language])), "no number in: " + str(text[language]))


func test_public_atlases_exist_at_the_size_the_data_gives() -> void:
	for format: String in ["wide", "tall"]:
		var path := AdBoards.PUBLIC_DIR + "ads_%s.png" % format
		assert_true(ResourceLoader.exists(path), path)
		var texture := load(path) as Texture2D
		var spec: Dictionary = _doc().atlas[format]
		assert_eq(texture.get_width(), int(spec.cell[0]) * int(spec.columns), path + " width")
		assert_eq(texture.get_height(), int(spec.cell[1]) * int(spec.rows), path + " height")


## على جهاز بناء جديد (بلا المجلد الخاص) تعمل اللعبة بالمجموعة العامة.
func test_missing_private_folder_falls_back_to_the_public_set() -> void:
	AdBoards.private_dir = "res://assets/ads/no_such_folder/"
	assert_eq(AdBoards.active_set(), "public")
	var shared := AdBoards.material("wide")
	var atlas := shared.get_shader_parameter("atlas") as Texture2D
	assert_not_null(atlas, "the public atlas is loaded")
	assert_eq(atlas.resource_path, AdBoards.PUBLIC_DIR + "ads_wide.png")


func test_private_set_is_used_when_present() -> void:
	var present := ResourceLoader.exists(AdBoards.private_dir + "ads_wide.png") and ResourceLoader.exists(AdBoards.private_dir + "ads_tall.png")
	assert_eq(AdBoards.active_set(), "private" if present else "public")


## الأطالس على مجسّمات ثلاثية الأبعاد: مضغوطة للبطاقة بمستويات تصغير (القرار 233)، الخاصة أيضاً إن وُجدت.
func test_ad_atlases_are_compressed_with_mipmaps() -> void:
	for folder: String in [AdBoards.PUBLIC_DIR, AdBoards.private_dir]:
		for format: String in ["wide", "tall"]:
			var path := folder + "ads_%s.png" % format
			if not FileAccess.file_exists(path + ".import"):
				continue
			var config := ConfigFile.new()
			assert_eq(config.load(path + ".import"), OK, path)
			assert_eq(int(config.get_value("params", "compress/mode", -1)), 2, path + " is compressed for the card")
			assert_true(bool(config.get_value("params", "mipmaps/generate", false)), path + " has mipmaps")


func test_cells_tile_the_atlas() -> void:
	var first := AdBoards.cell_rect("wide", 0)
	var last := AdBoards.cell_rect("wide", 7)
	assert_almost_eq(first.position, Vector2.ZERO, Vector2(0.0001, 0.0001))
	assert_almost_eq(last.end, Vector2.ONE, Vector2(0.0001, 0.0001))


## إعلان الشاحنة شبكة بموضعه في الأطلس ومادة مشتركة: لا قيم لكل مركبة في المادة (القرار 104).
func test_vehicle_livery_shares_one_material_and_reads_from_outside() -> void:
	AdBoards.force_set = "public"
	var spec := {"id": "box_truck", "size": [2.5, 3.1, 6.6]}
	var made: Array[MeshInstance3D] = []
	for seed in 40:
		var visual := MeshInstance3D.new()
		autofree(visual)
		var decal := AdBoards.dress_vehicle(visual, spec, "box_truck" if VehicleModels.has("box_truck") else "", seed)
		if decal != null:
			made.append(decal)
	assert_gt(made.size(), 20, "most box trucks carry an ad")
	assert_lt(made.size(), 40, "not every one")
	for decal in made:
		assert_eq(decal.material_override, AdBoards.material("wide"), "one shared material")
		var arrays := decal.mesh.surface_get_arrays(0)
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in normals.size():
			# كل وجه على جانب ويشير إلى خارجه.
			assert_almost_eq(absf(normals[i].x), 1.0, 0.001)
			assert_gt(normals[i].x * vertices[i].x, 0.0, "faces outward")
	var plain := MeshInstance3D.new()
	autofree(plain)
	assert_null(AdBoards.dress_vehicle(plain, {"id": "saloon", "size": [1.9, 1.4, 4.4]}, "", 1), "no ad on a saloon car")
