class_name TrafficView
extends Node3D
## الجانب المرئي والفيزيائي لمركبات المرور: لكل مركبة في المحاكاة جسم متحرك بمجسّم بسيط.
## الجسم كله شبكة واحدة (نداء رسم واحد)، وأضواء الفرامل والإشارات شبكات صغيرة تظهر عند الحاجة فقط.

const WHEEL_RADIUS := 0.31
const BLINK_PERIOD := 0.66
const RED := Color("ff3b30")
const AMBER := Color("ffa51f")
## عند حد الخريطة حاجز يسد الطريق (RoadMap._build_road_closure)، والمرور يخرج من الخريطة ويدخلها من تحته.
## المركبة في هذه الأمتار الأخيرة لا تُرى ولا تُصدم: تظهر وتختفي قبل الحاجز، لا داخله (القرار 211).
const EDGE_HIDDEN := 7.0
## مدى رؤية المركبة بمستوى الرسوم العالي (يُضرب في range_scale).
const VISIBLE_RANGE := 190.0
## هامش حول جسمَي المركبة وسيارة اللاعب في فحص التداخل قبل أن تصير المركبة صلبة.
const SOLID_CLEARANCE := 0.3

## سيارة اللاعب: المركبة الخارجة من وراء الحد لا تصير صلبة وهي متداخلة معها.
var player: PlayerCar
## من مستوى الرسوم (RoadMap.apply_view_ranges).
var range_scale := 1.0:
	set(value):
		range_scale = value
		for agent: TrafficAgent in _nodes:
			var visual := (_nodes[agent] as Node).get_child(1) as GeometryInstance3D
			if visual.visibility_range_end > 0.0:
				visual.visibility_range_end = VISIBLE_RANGE * range_scale
				# إعلان جانبي المركبة (AdBoards.dress_vehicle) ينسخ مداها عند بنائه: بدونه بقيت لوحاته معلّقة في الهواء
				# بعد أن اختفت المركبة على «منخفضة».
				var livery := visual.get_node_or_null(^"Livery") as GeometryInstance3D
				if livery != null:
					livery.visibility_range_end = visual.visibility_range_end

var _sim: TrafficSim
var _nodes: Dictionary = {}
var _night_meshes: Dictionary = {}
var _night := false
var _meshes: Dictionary = {}
var _lamp_meshes: Dictionary = {}
var _red: StandardMaterial3D
var _amber: StandardMaterial3D
var _blink := 0.0
var _bounds := Rect2(-Vector2.ONE * 1e6, Vector2.ONE * 2e6)


func setup(sim: TrafficSim) -> void:
	_sim = sim
	_bounds = sim.network.bounds()
	name = "TrafficView"
	_red = _lamp_material(RED)
	_amber = _lamp_material(AMBER)
	sim.agent_added.connect(_on_added)
	sim.agent_removed.connect(_on_removed)
	for agent in sim.agents:
		_on_added(agent)


func body_count() -> int:
	return _nodes.size()


func _physics_process(delta: float) -> void:
	_blink = fmod(_blink + delta, BLINK_PERIOD)
	var lit := _blink < BLINK_PERIOD * 0.5
	for agent: TrafficAgent in _nodes:
		var body: AnimatableBody3D = _nodes[agent]
		var point := agent.position()
		var heading := agent.direction()
		body.global_transform = Transform3D(Basis(Vector3.UP, atan2(heading.x, heading.y)), Vector3(point.x, 0.0, point.y))
		var shown := _inside(point)
		body.visible = shown
		# المركبة التي ظهرت من وراء الحد فوق سيارة اللاعب (أو لصقها) تبقى بلا جسم حتى تفترقا:
		# جسم يظهر داخل جسم يقذفه المحرك، ويُحسب اصطداماً لم يقع.
		var solid := shown and (bool(body.get_meta(&"solid", true)) or not _touches_player(agent, point, heading))
		if bool(body.get_meta(&"solid", true)) != solid:
			body.set_meta(&"solid", solid)
			(body.get_child(0) as CollisionShape3D).set_deferred("disabled", not solid)
		var hazards := agent.hazards()
		var indicator := agent.indicator()
		# العجلات تدور بسرعة المركبة.
		var spin: float = body.get_meta("spin", 0.0) + agent.speed * delta / WHEEL_RADIUS
		body.set_meta("spin", fmod(spin, TAU))
		var visual := body.get_child(1) as MeshInstance3D
		VehicleModels.set_param(visual, &"wheel_turn", spin)
		if visual.has_meta("model") and bool(visual.get_meta("own_lamps", true)):
			# مصابيح النموذج نفسها: فرامل وإشارات.
			VehicleModels.set_param(visual, &"brake", 1.0 if agent.braking() else 0.0)
			VehicleModels.set_param(visual, &"turn", (2.0 if hazards else float(indicator)) if lit else 0.0)
			continue
		body.get_child(2).visible = agent.braking()
		body.get_child(3).visible = lit and (hazards or indicator == 1)
		body.get_child(4).visible = lit and (hazards or indicator == -1)


## هل جسم المركبة (بهامش) يتداخل مع جسم سيارة اللاعب؟ فحص المحاور الفاصلة لمستطيلين على الأرض.
func _touches_player(agent: TrafficAgent, point: Vector2, heading: Vector2) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var size: Array = agent.spec.get("size", [1.72, 1.45, agent.length])
	var forward := Vector2(player.global_basis.z.x, player.global_basis.z.z).normalized()
	var at := Vector2(player.global_position.x, player.global_position.z)
	return boxes_overlap(point, heading, Vector2(float(size[0]), agent.length) * 0.5 + Vector2.ONE * SOLID_CLEARANCE,
		at, forward, Vector2(player.body_size.x, player.body_size.z) * 0.5)


## مستطيلان على الأرض: المركز، الاتجاه (المحور الطولي)، ونصف العرض ونصف الطول.
static func boxes_overlap(a: Vector2, a_forward: Vector2, a_half: Vector2, b: Vector2, b_forward: Vector2, b_half: Vector2) -> bool:
	var axes := [a_forward, Vector2(a_forward.y, -a_forward.x), b_forward, Vector2(b_forward.y, -b_forward.x)]
	var gap := b - a
	for axis: Vector2 in axes:
		var reach_a := a_half.y * absf(axis.dot(a_forward)) + a_half.x * absf(axis.cross(a_forward))
		var reach_b := b_half.y * absf(axis.dot(b_forward)) + b_half.x * absf(axis.cross(b_forward))
		if absf(gap.dot(axis)) > reach_a + reach_b:
			return false
	return true


## أبعد من EDGE_HIDDEN عن حد الخريطة.
func _inside(point: Vector2) -> bool:
	var half := _bounds.size * 0.5 - Vector2(EDGE_HIDDEN, EDGE_HIDDEN)
	return absf(point.x) < half.x and absf(point.y) < half.y


func _on_added(agent: TrafficAgent) -> void:
	var size_data: Array = agent.spec.get("size", [1.72, 1.45, 4.4])
	var size := Vector3(size_data[0], size_data[1], size_data[2])
	var body := AnimatableBody3D.new()
	body.sync_to_physics = true
	body.set_meta("traffic_agent", agent)
	body.add_to_group("traffic")
	body.add_to_group(CameraRig.VEHICLE_GROUP)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, size.y - 0.25, size.z)
	collider.shape = box
	collider.position = Vector3(0, 0.25 + box.size.y * 0.5, 0)
	body.add_child(collider)
	var visual := _visual_for(agent, size)
	body.add_child(visual)
	# الترتيب ثابت: 2 فرامل، 3 إشارة يسار، 4 إشارة يمين.
	var lamps := _lamps_for(str(agent.spec.get("id", "car")), size)
	for index in 3:
		var lamp := MeshInstance3D.new()
		lamp.mesh = lamps[index]
		lamp.material_override = _red if index == 0 else _amber
		lamp.visible = false
		body.add_child(lamp)
	# مصابيح الليل: وهج أمامي وخلفي وحزمة ضوء على الطريق. تُخفى في النهار.
	var night := MeshInstance3D.new()
	night.mesh = _night_mesh(str(agent.spec.get("id", "car")), size)
	night.material_override = GroundFx.pool_material()
	night.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	night.visible = _night
	body.add_child(night)
	# الموضع قبل دخول الشجرة: جسم متحرك (sync_to_physics) يدخلها في الأصل (0، 0) ثم يُكنَس إلى موضعه،
	# فيصدم ما في وسط الخريطة (قذف سيارة اللاعب من التقاطع المركزي حين ظهرت مركبة جديدة على الحد).
	var point := agent.position()
	var heading := agent.direction()
	body.transform = global_transform.affine_inverse() * Transform3D(Basis(Vector3.UP, atan2(heading.x, heading.y)), Vector3(point.x, 0.0, point.y))
	add_child(body)
	_nodes[agent] = body


func _on_removed(agent: TrafficAgent) -> void:
	var body: Node = _nodes.get(agent)
	if body != null:
		_nodes.erase(agent)
		body.queue_free()


## نموذج سيارة حقيقي من النماذج المسموحة لهذا الصنف، بلون المركبة ومقاسها.
## إن غاب النموذج (ملفاته لم تُستورد) تُبنى الهيئة بالكود كما كانت.
func _visual_for(agent: TrafficAgent, size: Vector3) -> MeshInstance3D:
	var choices: Array = agent.spec.get("models", [])
	var usable: Array = choices.filter(func(id: Variant) -> bool: return VehicleModels.has(str(id)))
	if usable.is_empty():
		var built := MeshInstance3D.new()
		built.mesh = _body_mesh(agent, size)
		# نسخة من مادة العالم لهذه المركبة: دوران عجلاتها قيمة في مادتها.
		built.material_override = MeshBuilder.shared_material().duplicate()
		AdBoards.dress_vehicle(built, agent.spec, "", agent.get_instance_id())
		return built
	var model := str(usable[absi(hash(agent.color.to_html() + str(agent.get_instance_id()))) % usable.size()])
	var visual := VehicleModels.instance(model, agent.color, "Full", size.z)
	visual.set_meta("model", model)
	# نموذج بلا مصابيح معلَّمة (التكتك): تبقى له مصابيح الصندوق، وإلا لم يُرَ له ضوء فرامل ولا إشارة.
	visual.set_meta("own_lamps", bool(VehicleModels.info(model).get("lamps", true)))
	visual.lod_bias = 0.5
	visual.visibility_range_end = VISIBLE_RANGE * range_scale
	if agent.spec.has("band"):
		# شريط على الأبواب بلون آخر (التاكسي أبيض بشريط برتقالي، القرار 212).
		var height := VehicleModels.size(model).y
		VehicleModels.set_param(visual, &"band_color", Color(str(agent.spec.band)))
		VehicleModels.set_param(visual, &"band_on", 1.0)
		VehicleModels.set_param(visual, &"band_low", height * 0.36)
		VehicleModels.set_param(visual, &"band_high", height * 0.5)
	if agent.spec.get("id", "") == "taxi":
		# علامة التاكسي على السقف.
		var sign := MeshBuilder.new()
		sign.add_box(Transform3D(Basis(), Vector3(0, VehicleModels.size(model).y + 0.08, -0.15)), Vector3(0.46, 0.16, 0.2), Color("f5f5f2"))
		visual.add_child(sign.build_instance("TaxiSign"))
	# إعلان على جانبي المركبات الكبيرة (AdBoards، القرار 355).
	AdBoards.dress_vehicle(visual, agent.spec, model, agent.get_instance_id())
	return visual


## شبكة واحدة لكل نوع ولون، تتشاركها المركبات المتشابهة.
func _body_mesh(agent: TrafficAgent, size: Vector3) -> ArrayMesh:
	var key := "%s/%s" % [agent.spec.get("id", "car"), agent.color.to_html(false)]
	if not _meshes.has(key):
		var builder := MeshBuilder.new()
		WorldProps.add_car(builder, Transform3D(), size, agent.color, str(agent.spec.get("style", "sedan")))
		if agent.spec.get("id", "") == "taxi":
			# علامة التاكسي على السقف.
			builder.add_box(Transform3D(Basis(), Vector3(0, size.y + 0.09, -size.z * 0.04)), Vector3(0.46, 0.16, 0.2), Color("f5f5f2"))
		if agent.spec.has("band"):
			# شريط الأبواب في الهيئة المبنية بالكود أيضاً، وإلا صار التاكسي سيارة بيضاء كغيرها.
			for side: float in [-1.0, 1.0]:
				builder.add_box(Transform3D(Basis(), Vector3(side * (size.x * 0.5 + 0.005), size.y * 0.43, 0.0)),
					Vector3(0.012, size.y * 0.14, size.z * 0.62), Color(str(agent.spec.band)))
		_meshes[key] = builder.build()
	return _meshes[key]


func _lamps_for(spec_id: String, size: Vector3) -> Array:
	if not _lamp_meshes.has(spec_id):
		var half_x := size.x * 0.5
		var half_z := size.z * 0.5
		var height := 0.2 + (size.y - 0.2) * 0.34
		var brake := MeshBuilder.new()
		for side: float in [-1.0, 1.0]:
			brake.add_box(Transform3D(Basis(), Vector3(side * (half_x - 0.45), height, -half_z - 0.02)), Vector3(0.34, 0.14, 0.05), Color.WHITE)
		var sides: Array = []
		for side: float in [1.0, -1.0]:
			var lamp := MeshBuilder.new()
			for end: float in [-1.0, 1.0]:
				lamp.add_box(Transform3D(Basis(), Vector3(side * (half_x - 0.14), height, end * (half_z + 0.02))), Vector3(0.2, 0.14, 0.06), Color.WHITE)
			sides.append(lamp.build())
		_lamp_meshes[spec_id] = [brake.build(), sides[0], sides[1]]
	return _lamp_meshes[spec_id]


## مقدار الليل: مصابيح المركبات تُعرض في الليل فقط.
func set_night(night: float) -> void:
	_night = night > 0.5
	for agent: TrafficAgent in _nodes:
		(_nodes[agent] as Node).get_child(5).visible = _night


func _night_mesh(spec_id: String, size: Vector3) -> ArrayMesh:
	if not _night_meshes.has(spec_id):
		var fx := GroundFx.new()
		var half_x := size.x * 0.5
		var half_z := size.z * 0.5
		var height := 0.2 + (size.y - 0.2) * 0.36
		fx.add_pool(Transform3D(Basis(), Vector3(0, 0.05, half_z + 6.5)), Vector2(5.2, 13.0), Color(1.0, 0.93, 0.78, 0.5), GroundFx.BEAM)
		var upright := Basis(Vector3.RIGHT, PI * 0.5)
		for side: float in [-1.0, 1.0]:
			fx.add_pool(Transform3D(upright, Vector3(side * (half_x - 0.3), height, half_z + 0.03)), Vector2(0.9, 0.9), Color(1.0, 0.95, 0.8, 1.6))
			fx.add_pool(Transform3D(upright, Vector3(side * (half_x - 0.3), height, -half_z - 0.03)), Vector2(0.7, 0.7), Color(1.0, 0.08, 0.04, 1.2))
		# تُؤخذ الشبكة وحدها: العقد التي يبنيها GroundFx لا تدخل الشجرة، فتُحرَّر هنا (كانت تبقى يتيمة).
		var built: Array = fx.build()
		_night_meshes[spec_id] = (built[0] as MeshInstance3D).mesh
		for node: Node in built:
			node.free()
	return _night_meshes[spec_id]


func _lamp_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
