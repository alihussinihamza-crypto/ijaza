extends GutTest
## نماذج السيارات: مقدمتها على +Z كما تقودها اللعبة. نموذج «الصغيرة» دخل مقلوباً وسار بمؤخرته (0.4.2).


## نسبة الأحمر الصافي في مصابيح النموذج عند كل طرف: [الأمامي (+Z)، الخلفي (-Z)]. المصابيح الخلفية حمراء.
func _lamp_redness(id: String) -> Array:
	var mesh := VehicleModels.mesh(id, "Full")
	# الصورة الأصلية لا الخامة المستوردة: الخامة مضغوطة للبطاقة (القرار 233) فتتزحزح ألوان المصابيح الداكنة
	# قليلاً حول حدود هذا الفحص، وهو يسأل عن اتجاه النموذج لا عن الضغط.
	var image := Image.load_from_file(VehicleModels.DIR + id + ".png")
	var sums := [0.0, 0.0]
	var counts := [0, 0]
	var length := VehicleModels.size(id).z
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in points.size():
			# مصباح (قناة b)، وعند أحد الطرفين لا على الجانب.
			if colors[i].b < 0.5 or absf(points[i].z) < length * 0.3:
				continue
			var texel := image.get_pixel(
				clampi(int(uvs[i].x * image.get_width()), 0, image.get_width() - 1),
				clampi(int(uvs[i].y * image.get_height()), 0, image.get_height() - 1))
			var end := 0 if points[i].z > 0.0 else 1
			# أحمر صافٍ: الأحمر عالٍ والأخضر منخفض (البرتقالي إشارة، والأبيض مصباح أمامي).
			sums[end] += 1.0 if texel.r > 0.35 and texel.g < texel.r * 0.45 and texel.b < texel.r * 0.6 else 0.0
			counts[end] += 1
	return [sums[0] / maxi(counts[0], 1), sums[1] / maxi(counts[1], 1), counts[0], counts[1]]


func test_every_model_has_its_red_lamps_at_the_back() -> void:
	var ids: Array = ContentDB.get_doc("vehicle_models").get("models", {}).keys()
	assert_gt(ids.size(), 5)
	for id: String in ids:
		if not VehicleModels.has(id):
			pending("vehicle models are not imported on this machine")
			return
		if not bool(VehicleModels.info(id).get("lamps", true)):
			# نموذج من شبكة واحدة بلا مصابيح معلَّمة (التكتك): اتجاهه رُوجع بالعين في لقطة.
			continue
		var redness := _lamp_redness(id)
		gut.p("%s: front %.3f (%d), rear %.3f (%d)" % [id, redness[0], redness[2], redness[1], redness[3]])
		assert_gt(int(redness[2]), 0, id + " has lamps at the front")
		assert_gt(int(redness[3]), 0, id + " has lamps at the back")
		assert_gt(float(redness[1]), float(redness[0]), id + " drives tail first: more red in its lamps at +Z than at -Z")


func test_wheels_are_under_the_body_at_both_ends() -> void:
	for id: String in ContentDB.get_doc("vehicle_models").get("models", {}):
		var info := VehicleModels.info(id)
		if not info.has("axle_front"):
			continue
		assert_gt(float(info.axle_front), 0.0, id)
		assert_lt(float(info.axle_rear), 0.0, id)
