class_name PeopleModels
extends RefCounted
## نماذج المشاة: أشخاص بهياكل عظمية وحركتَي مشي ووقوف مسجّلتين (Microsoft Rocketbox، انظر CREDITS.md).
## كل شخص شبكة واحدة بثلاث مواد صغيرة (جسم، رأس، شعر)، ومستويات تفصيل تُولَّد عند الاستيراد.

const DIR := "res://assets/people/"
const ANIMATIONS := ["walk", "idle"]

static var _materials: Dictionary = {}
static var _libraries: Dictionary = {}
static var _heights: Dictionary = {}


static func records() -> Array:
	return (ContentDB.get_doc("people_models").get("people", []) as Array).filter(
		func(entry: Dictionary) -> bool: return ResourceLoader.exists(DIR + "%s/%s.fbx" % [entry.id, entry.id]))


static func available() -> bool:
	return not records().is_empty()


## سرعة المشي التي سُجّلت بها حركة المشي: سرعة العرض تُنسب إليها حتى لا تنزلق القدمان.
static func walk_speed() -> float:
	return float(ContentDB.get_doc("people_models").get("walk_speed_ms", 1.35))


## شخص جاهز: قدماه عند y = 0، وجهه نحو +Z، وله AnimationPlayer باسم Player فيه walk و idle.
static func instance(record: Dictionary) -> Node3D:
	var id := str(record.id)
	var scene := load(DIR + "%s/%s.fbx" % [id, id]) as PackedScene
	if scene == null:
		return null
	var model := scene.instantiate() as Node3D
	var imported := model.get_node_or_null("AnimationPlayer")
	if imported != null:
		imported.free()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(surface)
			var kind := "body"
			if source != null and source.resource_name.contains("head"):
				kind = "head"
			elif source != null and source.resource_name.contains("opacity"):
				kind = "opacity"
			mesh.set_surface_override_material(surface, _material(id, kind))
		# يُرى الشخص بتفاصيله كاملة قريباً فقط، ويختفي من بعيد.
		mesh.lod_bias = 0.45
		mesh.visibility_range_end = 85.0
		mesh.visibility_range_end_margin = 8.0
		if not _heights.has(id):
			_heights[id] = mesh.get_aabb().size
	var player := AnimationPlayer.new()
	player.name = "Player"
	model.add_child(player)
	player.add_animation_library("", _library(str(record.get("gender", "m"))))
	# النموذج يُكبَّر إلى طول الشخص، ويدور ليواجه +Z.
	var holder := Node3D.new()
	holder.name = id
	holder.add_child(model)
	var size: Vector3 = _heights.get(id, Vector3.ONE)
	var tall := maxf(size.x, maxf(size.y, size.z))
	model.scale = Vector3.ONE * (float(record.get("height", 1.75)) / maxf(tall, 0.001))
	return holder


## الحركة مسجّلة والشخص يتقدم: يُثبَّت الجذر أفقياً ويبقى صعوده وهبوطه، والمحاكاة هي التي تنقله.
static func _pin_in_place(animation: Animation, track: int) -> void:
	var keys := animation.track_get_key_count(track)
	if keys == 0:
		return
	var first: Vector3 = animation.track_get_key_value(track, 0)
	# المحور العمودي هو الأكبر قيمة (ارتفاع الحوض)، والآخران أفقيان.
	var up := first.abs().max_axis_index()
	for key in keys:
		var value: Vector3 = animation.track_get_key_value(track, key)
		var pinned := first
		pinned[up] = value[up]
		animation.track_set_key_value(track, key, pinned)


static func _material(id: String, kind: String) -> StandardMaterial3D:
	var key := id + "/" + kind
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		var path := DIR + "%s/%s.png" % [id, kind]
		if ResourceLoader.exists(path):
			material.albedo_texture = load(path)
		material.roughness = 0.85
		material.metallic_specular = 0.2
		if kind == "opacity":
			# شعر ورموش: قصّ بألفا، لا شفافية تُفرز.
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = 0.4
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[key] = material
	return _materials[key]


## مكتبة حركات تتشاركها كل النسخ من الجنس نفسه. الحركة تُؤخذ من ملفها كما سُجّلت، وتُكرَّر.
static func _library(gender: String) -> AnimationLibrary:
	if not _libraries.has(gender):
		var library := AnimationLibrary.new()
		var names: Dictionary = ContentDB.get_doc("people_models").get("animations", {}).get(gender, {})
		for action: String in ANIMATIONS:
			var scene := load(DIR + "anim/%s.fbx" % str(names.get(action, ""))) as PackedScene
			if scene == null:
				continue
			var source := scene.instantiate()
			var player := source.get_node_or_null("AnimationPlayer") as AnimationPlayer
			if player != null and not player.get_animation_list().is_empty():
				var animation := player.get_animation(player.get_animation_list()[0]).duplicate() as Animation
				animation.loop_mode = Animation.LOOP_LINEAR
				# مسارات لا عظم لها في الشخص (مساعدات التصدير) تُحذف.
				for track in range(animation.get_track_count() - 1, -1, -1):
					var path := str(animation.track_get_path(track))
					if not path.begins_with("Skeleton3D:"):
						animation.remove_track(track)
					elif path == "Skeleton3D:Bip01" and animation.track_get_type(track) == Animation.TYPE_POSITION_3D:
						_pin_in_place(animation, track)
				library.add_animation(action, animation)
			source.free()
		_libraries[gender] = library
	return _libraries[gender]
