class_name PedestrianView
extends Node3D
## رسم المشاة. إن وُجدت نماذج الأشخاص (PeopleModels) فكل ماشٍ شخص بهيكل عظمي وحركة مشي مسجّلة.
## وإن غابت: مجسّمات مبنية بالكود بثلاثة أزياء، كل زيّ نداء رسم واحد (MultiMesh) وحركته في مظلّل الرؤوس.

const SKIN := Color("cda98c")
const HAIR := Color("1d1712")
const SHOE := Color("1a1a1c")
const TROUSERS := [Color("2a3142"), Color("3b3a36"), Color("23262b"), Color("4a5568")]
const OUTFITS := ["shirt", "dishdasha", "shirt", "abaya", "shirt"]
const ROBE_COLORS := [Color("f1efe8"), Color("d9d5c7"), Color("b8bcc2"), Color("e7dcc3")]
const SHADER := "res://assets/shaders/people.gdshader"
## طور المشي يتقدم مع المسافة: خطوتان لكل 1.4 متر تقريباً.
const STRIDE_PER_METRE := 4.4
## ارتفاع الرصيف الذي يمشون عليه.
const PERSON_GROUND := 0.09
const LEG := 1.0
const ARM := 3.0

var _sim: PedestrianSim
var _crowds: Dictionary = {}
var _members: Dictionary = {}
var _phases := PackedFloat32Array()
var _tints: Array[Color] = []
var _scales := PackedFloat32Array()
var _people: Array[Node3D] = []
var _players: Array[AnimationPlayer] = []
## السرعة التي سُجّلت بها مشية كل ماشٍ (المشية البطيئة أبطأ).
var _walk_speeds := PackedFloat32Array()
## تقدّم سقوط كل ماشٍ من 0 (واقف) إلى 1 (على الأرض).
var _falls := PackedFloat32Array()
const FALL_S := 0.55
## يبدأ حركة المشي فوق هذه السرعة الفعلية، ويعود إلى الوقوف دون الأخرى (متر/ثانية).
const WALK_START := 0.25
const WALK_STOP := 0.1


## مناطق لها خليط مشاة خاص ({mix, at: Vector2 أو [x, z] بالمتر، radius}): المدرسة وما حولها أطفال بزيّهم.
## تُقرأ من people_zones في تخطيط الخريطة، ويمكن لمن يبني الخريطة أن يضيف إليها قبل setup.
var zones: Array = []
## الشخص الذي اختير لكل ماشٍ (سجله في people_models.json).
var chosen: Array[Dictionary] = []


## layout: تخطيط الخريطة (لخليط المشاة people_mix ومناطقه people_zones). بلا تخطيط: الخليط الافتراضي.
func setup(sim: PedestrianSim, layout: Dictionary = {}) -> void:
	_sim = sim
	name = "PedestrianView"
	var records := PeopleModels.records()
	if not records.is_empty():
		zones.append_array(layout.get("people_zones", []))
		var map_mix := PeopleModels.mix_for_map(layout)
		var turns := {}
		for index in sim.walkers.size():
			var walker := sim.walkers[index]
			var record := PeopleModels.pick(mix_at(walker.position, map_mix), index, turns)
			chosen.append(record)
			# كبار السن أبطأ: السرعة التي يقصدها الماشي تُضرب في pace.
			walker.speed *= float(record.get("pace", 1.0))
			var person := PeopleModels.instance(record)
			add_child(person)
			var player := person.find_child("Player", true, false) as AnimationPlayer
			player.play("walk")
			# كل ماشٍ في طور مختلف من خطوته.
			player.seek(fmod(index * 0.37, 1.0), true)
			_people.append(person)
			_players.append(player)
			_walk_speeds.append(PeopleModels.walk_speed(record))
		_process(0.0)
		return
	var material := ShaderMaterial.new()
	material.shader = load(SHADER)
	_phases.resize(sim.walkers.size())
	_scales.resize(sim.walkers.size())
	for index in sim.walkers.size():
		var outfit: String = OUTFITS[index % OUTFITS.size()]
		if not _members.has(outfit):
			_members[outfit] = []
		(_members[outfit] as Array).append(index)
		_phases[index] = index * 1.7
		# طفل بين كل سبعة، وتفاوت خفيف في الطول.
		_scales[index] = 0.68 if index % 7 == 5 and outfit == "shirt" else 0.94 + fmod(index * 0.37, 0.12)
		var tint: Color = sim.walkers[index].color
		if outfit == "dishdasha":
			tint = ROBE_COLORS[index % ROBE_COLORS.size()]
		_tints.append(tint)
	for outfit: String in _members:
		var crowd := MultiMesh.new()
		crowd.transform_format = MultiMesh.TRANSFORM_3D
		crowd.use_custom_data = true
		# لون النسخة أبيض ثابت: بدونه يصل لون الرؤوس إلى المظلّل أسود على العارض الخفيف.
		crowd.use_colors = true
		crowd.mesh = make_mesh(outfit, TROUSERS[_members.size() % TROUSERS.size()])
		crowd.mesh.surface_set_material(0, material)
		crowd.instance_count = (_members[outfit] as Array).size()
		var visual := MultiMeshInstance3D.new()
		visual.name = outfit.capitalize()
		visual.multimesh = crowd
		add_child(visual)
		_crowds[outfit] = crowd
	_process(0.0)


## خليط المشاة عند نقطة: أول منطقة تحويها، وإلا خليط الخريطة.
func mix_at(point: Vector2, map_mix: String) -> String:
	for zone: Dictionary in zones:
		var at: Variant = zone.get("at", Vector2.ZERO)
		var centre := at as Vector2 if at is Vector2 else Vector2(float(at[0]), float(at[1]))
		if point.distance_to(centre) <= float(zone.get("radius", 30.0)):
			return str(zone.get("mix", map_mix))
	return map_mix


func _process(delta: float) -> void:
	for index in _people.size():
		var person := _people[index]
		if index >= _sim.walkers.size():
			person.visible = false
			continue
		var walker := _sim.walkers[index]
		person.visible = not walker.gone
		if walker.gone:
			continue
		person.transform = Transform3D(Basis(Vector3.UP, atan2(walker.facing.x, walker.facing.y)),
			Vector3(walker.position.x, PERSON_GROUND, walker.position.y))
		var player := _players[index]
		if walker.down:
			# سقط: يميل في اتجاه الصدمة حتى يستلقي على الأرض، وتتوقف حركته. بلا دماء ولا إصابة ظاهرة.
			if _falls.size() <= index:
				_falls.resize(_sim.walkers.size())
			_falls[index] = minf(_falls[index] + delta / FALL_S, 1.0)
			var eased := 1.0 - pow(1.0 - _falls[index], 2.0)
			var push := Vector3(walker.fell_toward.x, 0, walker.fell_toward.y)
			var axis := Vector3.UP.cross(push).normalized() if push.length() > 0.01 else Vector3.RIGHT
			person.transform = Transform3D(Basis(axis, eased * PI * 0.5) * person.transform.basis,
				Vector3(walker.position.x, 0.02 + 0.12 * eased, walker.position.y) + push * 0.7 * eased)
			if player.is_playing():
				player.pause()
			continue
		if _falls.size() > index:
			_falls[index] = 0.0
		# يمشي ما دام يتقدم فعلاً، ويقف حين يقف (عتبتان حتى لا يتردد بين الحركتين).
		var walking := player.current_animation == "walk"
		var wanted := "walk" if walker.pace > (WALK_STOP if walking else WALK_START) else "idle"
		if player.current_animation != wanted or not player.is_playing():
			player.play(wanted, 0.3)
		# سرعة الحركة من سرعته الفعلية على الأرض: القدم لا تنزلق وهو يتباطأ أو يتبع من أمامه.
		player.speed_scale = clampf(walker.pace / _walk_speeds[index], 0.35, 1.6) if wanted == "walk" else 1.0
	for outfit: String in _crowds:
		var crowd: MultiMesh = _crowds[outfit]
		var members: Array = _members[outfit]
		for slot in members.size():
			var index: int = members[slot]
			if index >= _sim.walkers.size():
				# الماشي أُزيل من المحاكاة: نسخته تُصغَّر إلى لا شيء.
				crowd.set_instance_transform(slot, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
				continue
			var walker := _sim.walkers[index]
			var moving := walker.pace > WALK_STOP
			if moving:
				_phases[index] = fmod(_phases[index] + walker.pace * delta * STRIDE_PER_METRE, TAU)
			var size := 0.0 if walker.gone else _scales[index]
			var basis := Basis(Vector3.UP, atan2(walker.facing.x, walker.facing.y)).scaled(Vector3(size, size, size))
			var height := 0.09
			if walker.down:
				# الهيئة المبنية بالكود (بلا نماذج): من سقط يستلقي في اتجاه الصدمة.
				var push := Vector3(walker.fell_toward.x, 0, walker.fell_toward.y)
				var axis := Vector3.UP.cross(push).normalized() if push.length() > 0.01 else Vector3.RIGHT
				basis = Basis(axis, PI * 0.5) * basis
				height = 0.22
			crowd.set_instance_transform(slot, Transform3D(basis, Vector3(walker.position.x, height, walker.position.y)))
			var tint := _tints[index]
			crowd.set_instance_color(slot, Color.WHITE)
			crowd.set_instance_custom_data(slot, Color(tint.r, tint.g, tint.b, _phases[index] if moving else -1.0))


## مجسّم شخص واقف، وجهه نحو +Z وقدماه عند y = 0.
static func make_mesh(outfit: String, trousers: Color) -> ArrayMesh:
	var builder := MeshBuilder.new()
	var cloth := Color(1, 1, 1, 0)
	var cloth_shade := Color(0.86, 0.86, 0.86, 0)
	var black := Color("141416")
	var long_robe := outfit != "shirt"
	# الرجلان: تدوران حول الورك.
	for side: float in [1.0, -1.0]:
		builder.uv = Vector2(LEG if side > 0.0 else LEG + 1.0, 0.9)
		var leg_color := trousers
		if outfit == "dishdasha":
			leg_color = cloth_shade
		elif outfit == "abaya":
			leg_color = black
		# فخذ، ثم ساق وقدم تنثنيان عند الركبة (ارتفاعها 0.5 في people.gdshader).
		builder.add_box(Transform3D(Basis(), Vector3(side * 0.095, 0.7, 0)), Vector3(0.155, 0.43, 0.175), leg_color)
		builder.uv.x += 0.5
		builder.add_box(Transform3D(Basis(), Vector3(side * 0.095, 0.3, 0)), Vector3(0.135, 0.42, 0.15), leg_color)
		builder.add_box(Transform3D(Basis(), Vector3(side * 0.095, 0.05, 0.04)), Vector3(0.14, 0.1, 0.26), SHOE)
	builder.uv = Vector2.ZERO
	if long_robe:
		# ثوب طويل ثابت يغطي الرجلين إلا القدمين.
		var robe := black if outfit == "abaya" else cloth
		builder.add_box(Transform3D(Basis(), Vector3(0, 0.82, 0)), Vector3(0.44, 1.36, 0.3), robe)
		builder.add_box(Transform3D(Basis(), Vector3(0, 1.36, 0)), Vector3(0.48, 0.3, 0.28), robe)
	else:
		builder.add_box(Transform3D(Basis(), Vector3(0, 1.2, 0)), Vector3(0.42, 0.62, 0.24), cloth)
		builder.add_box(Transform3D(Basis(), Vector3(0, 0.92, 0)), Vector3(0.4, 0.1, 0.23), trousers)
	# الذراعان: كمّ بلون الثوب، وساعد ويد بلون البشرة.
	for side: float in [1.0, -1.0]:
		builder.uv = Vector2(ARM if side > 0.0 else ARM + 1.0, 1.46)
		var sleeve := black if outfit == "abaya" else cloth_shade
		var long_sleeve := long_robe
		builder.add_box(Transform3D(Basis(), Vector3(side * 0.27, 1.3 if not long_sleeve else 1.2, 0)),
			Vector3(0.12, 0.34 if not long_sleeve else 0.54, 0.13), sleeve)
		if not long_sleeve:
			builder.add_box(Transform3D(Basis(), Vector3(side * 0.27, 1.0, 0)), Vector3(0.09, 0.28, 0.1), SKIN)
		builder.add_box(Transform3D(Basis(), Vector3(side * 0.27, 0.86, 0.01)), Vector3(0.09, 0.11, 0.11), SKIN)
	builder.uv = Vector2.ZERO
	builder.add_box(Transform3D(Basis(), Vector3(0, 1.55, 0)), Vector3(0.11, 0.1, 0.11), SKIN)
	builder.add_ellipsoid(Transform3D(Basis(), Vector3(0, 1.68, 0.005)), Vector3(0.105, 0.128, 0.115), SKIN, 8, 5)
	match outfit:
		"abaya":
			# حجاب يغطي الرأس والرقبة ويُظهر الوجه.
			builder.add_ellipsoid(Transform3D(Basis(), Vector3(0, 1.69, -0.025)), Vector3(0.13, 0.15, 0.125), black, 8, 5)
			builder.add_box(Transform3D(Basis(), Vector3(0, 1.5, -0.01)), Vector3(0.3, 0.16, 0.24), black)
		"dishdasha":
			# غترة بيضاء وعقال.
			builder.add_ellipsoid(Transform3D(Basis(), Vector3(0, 1.71, -0.02)), Vector3(0.125, 0.115, 0.125), Color("f4f2ec"), 8, 4)
			builder.add_box(Transform3D(Basis(), Vector3(0, 1.56, -0.07)), Vector3(0.26, 0.2, 0.1), Color("f4f2ec"))
			builder.add_cylinder(Transform3D(Basis(), Vector3(0, 1.775, -0.005)), 0.112, 0.025, 8, black)
		_:
			builder.add_ellipsoid(Transform3D(Basis(), Vector3(0, 1.725, -0.02)), Vector3(0.112, 0.095, 0.122), HAIR, 8, 4)
	return builder.build()
