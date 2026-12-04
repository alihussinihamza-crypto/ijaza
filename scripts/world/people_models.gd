class_name PeopleModels
extends RefCounted
## نماذج المشاة: أشخاص بهياكل عظمية وحركتَي مشي ووقوف مسجّلتين (Microsoft Rocketbox، انظر CREDITS.md).
## كل شخص شبكة واحدة بثلاث مواد صغيرة (جسم، رأس، شعر)، ومستويات تفصيل تُولَّد عند الاستيراد.

const DIR := "res://assets/people/"

const RECORDED_RIG := "Bip01"

static var _materials: Dictionary = {}
static var _libraries: Dictionary = {}
static var _heights: Dictionary = {}
static var _dress_materials: Dictionary = {}


## الأشخاص الذين وُجدت ملفاتهم: النموذج (base، أو id إن غاب)، وخامة الزي (look) إن كان له زي مصبوغ.
static func records() -> Array:
	return (ContentDB.get_doc("people_models").get("people", []) as Array).filter(
		func(entry: Dictionary) -> bool:
			var base := base_of(entry)
			if not ResourceLoader.exists(DIR + "%s/%s.fbx" % [base, base]):
				return false
			var look := str(entry.get("look", ""))
			return look.is_empty() or ResourceLoader.exists(DIR + "%s/%s_body.png" % [base, look]))


static func available() -> bool:
	return not records().is_empty()


## النموذج الذي يُبنى منه الشخص: أكثر من شخص يتشاركون نموذجاً واحداً بأزياء مصبوغة أو مشية أخرى.
static func base_of(record: Dictionary) -> String:
	return str(record.get("base", record.get("id", "")))


## مجموعة الحركات (animations في الملف): الجنس، أو motion إن كانت له مشية أخرى (كبار السن: مشية بطيئة).
static func motion_of(record: Dictionary) -> String:
	return str(record.get("motion", record.get("gender", "m")))


## سرعة المشي التي سُجّلت بها حركة المشي: سرعة العرض تُنسب إليها حتى لا تنزلق القدمان.
## record: الشخص (لكل مجموعة حركات سرعتها في walk_speeds)، أو فارغ لسرعة المشية العادية.
static func walk_speed(record: Dictionary = {}) -> float:
	var doc := ContentDB.get_doc("people_models")
	var speeds: Dictionary = doc.get("walk_speeds", {})
	var motion := motion_of(record) if not record.is_empty() else ""
	return float(speeds.get(motion, doc.get("walk_speed_ms", 1.35)))


## خليط المشاة (data/people_mix.json): وزن كل فئة (groups في سجل الشخص) في خليط بهذا الاسم.
static func mix(mix_name: String) -> Dictionary:
	var mixes: Dictionary = ContentDB.get_doc("people_mix").get("mixes", {})
	return mixes.get(mix_name, mixes.get(default_mix(), {}))


static func default_mix() -> String:
	return str(ContentDB.get_doc("people_mix").get("default", "residential"))


## اسم خليط الخريطة: people_mix في تخطيطها إن ذُكر، وإلا خليط طابعها (style) من map_styles.
static func mix_for_map(layout: Dictionary) -> String:
	if layout.has("people_mix"):
		return str(layout.people_mix)
	var styles: Dictionary = ContentDB.get_doc("people_mix").get("map_styles", {})
	return str(styles.get(str(layout.get("style", "")), default_mix()))


## يختار شخصاً للماشي رقم slot من خليط: الفئة بوزنها (عشوائية ثابتة من الرقم واسم الخليط)،
## ثم أشخاص الفئة بالتناوب (turns يحفظ دور كل فئة بين النداءات) حتى لا يتكرر الزي نفسه متجاوراً.
## فئة بلا أشخاص موجودين تُترك، وإن لم يبقَ شيء يُختار من الجميع بالتناوب.
static func pick(mix_name: String, slot: int, turns: Dictionary) -> Dictionary:
	var available_records := records()
	if available_records.is_empty():
		return {}
	var members := {}
	for record: Dictionary in available_records:
		for group: String in record.get("groups", []):
			if not members.has(group):
				members[group] = []
			(members[group] as Array).append(record)
	var weights := mix(mix_name)
	var total := 0.0
	for group: String in weights:
		if members.has(group):
			total += maxf(float(weights[group]), 0.0)
	var chosen := ""
	if total > 0.0:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s/%d" % [mix_name, slot])
		var roll := rng.randf() * total
		for group: String in weights:
			if not members.has(group) or float(weights[group]) <= 0.0:
				continue
			chosen = group
			roll -= float(weights[group])
			if roll < 0.0:
				break
	var pool: Array = members.get(chosen, available_records)
	var key := chosen if not chosen.is_empty() else "*"
	var turn := int(turns.get(key, 0))
	turns[key] = turn + 1
	return pool[turn % pool.size()]


## صاحب دور (officer, medic) من staff في الملف، أو قاموس فارغ إن غاب نموذجه.
static func staff(role: String) -> Dictionary:
	var record: Dictionary = ContentDB.get_doc("people_models").get("staff", {}).get(role, {})
	if record.is_empty() or not ResourceLoader.exists(DIR + "%s/%s.fbx" % [record.id, record.id]):
		return {}
	return record


## شخص جاهز: قدماه عند y = 0، وجهه نحو +Z، وله AnimationPlayer باسم Player فيه حركات جنسه (walk, idle, ...).
static func instance(record: Dictionary) -> Node3D:
	var id := base_of(record)
	var rigged := _rigged(record)
	if rigged != null:
		return rigged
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
			elif source != null and source.resource_name.contains("keffiyeh"):
				# الشماغ: قماش بخامته، بلا ألفا.
				kind = "keffiyeh"
			mesh.set_surface_override_material(surface, _material(id, kind, str(record.get("look", ""))))
		# يُرى الشخص بتفاصيله كاملة قريباً فقط، ويختفي من بعيد.
		mesh.lod_bias = 0.45
		mesh.visibility_range_end = 85.0
		mesh.visibility_range_end_margin = 8.0
		if not _heights.has(id):
			_heights[id] = mesh.get_aabb().size
	_wear(model, str(record.get("dress", "")))
	var player := AnimationPlayer.new()
	player.name = "Player"
	model.add_child(player)
	var rig := _rig_name(model)
	player.add_animation_library("", _library(motion_of(record), _pelvis_height(model, rig), rig))
	# النموذج يُكبَّر إلى طول الشخص، ويدور ليواجه +Z.
	var holder := Node3D.new()
	holder.name = str(record.get("id", id))
	holder.add_child(model)
	var size: Vector3 = _heights.get(id, Vector3.ONE)
	var tall := maxf(size.x, maxf(size.y, size.z))
	model.scale = Vector3.ONE * (float(record.get("height", 1.75)) / maxf(tall, 0.001))
	return holder


## شخص مجلود بهيكله الخاص (مجسّم رجل المرور من صاحب المشروع، هيكل Mixamo)، بحركات منقولة إليه مسبقاً
## (tools/officer_model/bake_rigged.gd)، أو مجسّم بلا هيكل جُلد على ذلك الهيكل نفسه (transfer_rigged.py، القرار 320).
## rig: مسار بلا لاحقة تتبعه _rig.scn و _anims.res وخامات officer_*.
## إن غاب شيء منها يعود null فتُستعمل الشخصية من المكتبة.
static func _rigged(record: Dictionary) -> Node3D:
	var rig := str(record.get("rig", ""))
	if rig.is_empty() or not ResourceLoader.exists(rig + "_rig.scn") or not ResourceLoader.exists(rig + "_anims.res"):
		return null
	var scene := load(rig + "_rig.scn") as PackedScene
	var library := load(rig + "_anims.res") as AnimationLibrary
	if scene == null or library == null:
		return null
	var model := scene.instantiate() as Node3D
	var folder := rig.get_base_dir() + "/"
	if not _dress_materials.has(rig):
		var material := StandardMaterial3D.new()
		if ResourceLoader.exists(folder + "officer_albedo.jpg"):
			material.albedo_texture = load(folder + "officer_albedo.jpg")
		if ResourceLoader.exists(folder + "officer_normal.png"):
			material.normal_enabled = true
			material.normal_texture = load(folder + "officer_normal.png")
			material.normal_scale = 0.8
		if ResourceLoader.exists(folder + "officer_rm.jpg"):
			# خامة glTF: الخشونة في القناة الخضراء، والمعدن في الزرقاء (أزرار وشارات).
			material.roughness_texture = load(folder + "officer_rm.jpg")
			material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			material.metallic_texture = load(folder + "officer_rm.jpg")
			material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
			material.metallic = 1.0
		material.roughness = 1.0
		material.metallic_specular = 0.3
		_dress_materials[rig] = material
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.material_override = _dress_materials[rig]
		mesh.lod_bias = 0.45
		mesh.visibility_range_end = 85.0
		mesh.visibility_range_end_margin = 8.0
	var player := AnimationPlayer.new()
	player.name = "Player"
	model.add_child(player)
	player.add_animation_library("", library)
	var holder := Node3D.new()
	holder.name = str(record.id)
	holder.add_child(model)
	model.scale = Vector3.ONE * (float(record.get("height", 1.75)) / float(record.get("rig_height", 0.98)))
	return holder


## «لباس» بديل للشخصية: شبكة أخرى مجلودة على الهيكل نفسه (مجسّم رجل المرور الذي زوّده صاحب المشروع،
## يُبنى بـ tools/make_officer_model.sh). الهيكل والحركات كما هي، وشبكة المكتبة تُزال.
## dress: مسار بلا لاحقة، تتبعه _mesh.res و _skin.res و .jpg. إن غابت الملفات بقيت الشخصية كما هي.
static func _wear(model: Node3D, dress: String) -> void:
	if dress.is_empty() or not ResourceLoader.exists(dress + "_mesh.res") \
			or not ResourceLoader.exists(dress + "_skin.res") or not ResourceLoader.exists(dress + ".jpg"):
		return
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	for node in model.find_children("*", "MeshInstance3D", true, false):
		node.get_parent().remove_child(node)
		node.free()
	var body := MeshInstance3D.new()
	body.name = "Dress"
	body.mesh = load(dress + "_mesh.res")
	body.skin = load(dress + "_skin.res")
	if not _dress_materials.has(dress):
		var material := StandardMaterial3D.new()
		material.albedo_texture = load(dress + ".jpg")
		material.roughness = 0.85
		material.metallic_specular = 0.25
		# الذراع مفصولة عن الجنب عند الإبط (كانتا ملتحمتين في المجسّم): الوجه الخلفي يسدّ ما ينكشف.
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_dress_materials[dress] = material
	body.material_override = _dress_materials[dress]
	body.lod_bias = 0.45
	body.visibility_range_end = 85.0
	body.visibility_range_end_margin = 8.0
	skeleton.add_child(body)
	body.skeleton = NodePath("..")


## ارتفاع حوض النموذج في وضعه الأصلي (عظم Bip01)، مقرَّباً: به تُنسب الحركات المسجّلة لهيكل أصغر (طفل).
## اسم جذر الهيكل: Bip01 للبالغين و Bip02 للأطفال في المكتبة. الحركات مسجّلة على Bip01 وتُعاد تسميتها.
static func _rig_name(model: Node3D) -> String:
	for node in model.find_children("*", "Skeleton3D", true, false):
		if (node as Skeleton3D).get_bone_count() > 0:
			return (node as Skeleton3D).get_bone_name(0)
	return RECORDED_RIG


static func _pelvis_height(model: Node3D, rig: String) -> float:
	for node in model.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		var bone := skeleton.find_bone(rig)
		if bone >= 0:
			var rest := skeleton.get_bone_rest(bone).origin.abs()
			return snappedf(maxf(rest.x, maxf(rest.y, rest.z)), 0.02)
	return 0.0


## الحركة مسجّلة والشخص يتقدم: يُثبَّت الجذر أفقياً ويبقى صعوده وهبوطه، والمحاكاة هي التي تنقله.
## pelvis: ارتفاع حوض النموذج؛ إن خالف ارتفاع الحوض المسجّل (طفل) نُسب إليه، فلا تطفو قدماه.
static func _pin_in_place(animation: Animation, track: int, pelvis: float) -> void:
	var keys := animation.track_get_key_count(track)
	if keys == 0:
		return
	var first: Vector3 = animation.track_get_key_value(track, 0)
	# المحور العمودي هو الأكبر قيمة (ارتفاع الحوض)، والآخران أفقيان.
	var up := first.abs().max_axis_index()
	var ratio := 1.0
	if pelvis > 0.0 and absf(first[up]) > 0.001:
		ratio = pelvis / absf(first[up])
		if absf(ratio - 1.0) < 0.08:
			ratio = 1.0
	for key in keys:
		var value: Vector3 = animation.track_get_key_value(track, key)
		var pinned := first * ratio
		pinned[up] = value[up] * ratio
		animation.track_set_key_value(track, key, pinned)


## look: زي مصبوغ (<look>_<kind>.png في مجلد النموذج)، وما لم يُصبغ من الأجزاء يبقى بخامته الأصلية.
static func _material(id: String, kind: String, look: String = "") -> StandardMaterial3D:
	var path := DIR + "%s/%s.png" % [id, kind]
	if not look.is_empty() and ResourceLoader.exists(DIR + "%s/%s_%s.png" % [id, look, kind]):
		path = DIR + "%s/%s_%s.png" % [id, look, kind]
	var key := path
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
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
static func _library(gender: String, pelvis: float = 0.0, rig: String = RECORDED_RIG) -> AnimationLibrary:
	var cache_key := "%s/%.2f/%s" % [gender, pelvis, rig]
	if not _libraries.has(cache_key):
		var library := AnimationLibrary.new()
		var names: Dictionary = ContentDB.get_doc("people_models").get("animations", {}).get(gender, {})
		for action: String in names:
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
						_pin_in_place(animation, track, pelvis)
					elif animation.track_get_type(track) == Animation.TYPE_POSITION_3D or animation.track_get_type(track) == Animation.TYPE_SCALE_3D:
						# مواضع العظام الأخرى أطوال هيكل من سُجّلت عليه الحركة: كل نموذج يبقى بأطوال هيكله.
						animation.remove_track(track)
				if rig != RECORDED_RIG:
					for track in animation.get_track_count():
						animation.track_set_path(track, NodePath(str(animation.track_get_path(track)).replace(RECORDED_RIG, rig)))
				library.add_animation(action, animation)
			source.free()
		_libraries[cache_key] = library
	return _libraries[cache_key]
