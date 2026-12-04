class_name RoadMap
extends DrivingWorld
## خريطة مبنية من قطع الطرق: تولّد الإسفلت والأرصفة والعلامات والمباني من الشبكة،
## وتشغّل المرور والمشاة والإشارات الضوئية.
## كل الثابت يُدمج في شبكتين (مجسّمات وطلاء) ليبقى نداءا رسم فقط.

signal pedestrian_endangered
## سيارة اللاعب صدمت ماشياً فسقط. speed_kmh سرعة الصدمة.
signal pedestrian_struck(walker: PedestrianSim.Walker, speed_kmh: float)
signal traffic_hit

const GROUND := Color("b5ab96", MeshBuilder.KIND_GROUND)
const ASPHALT := Color("595c62", MeshBuilder.KIND_ASPHALT)
const BUMP := Color("686b70", MeshBuilder.KIND_ASPHALT)
const SIDEWALK := Color("aeada7", MeshBuilder.KIND_SIDEWALK)
const MEDIAN := Color("9a9c9f", MeshBuilder.KIND_MEDIAN)
const WHITE := Color("f5f5f2")
const YELLOW := Color("f2b705")
const POLE := Color("26282c")
const LAMP_OFF := Color("15171a")
const STREET_LAMP_POLE := Color("7d838a")
const STREET_LAMP_LENS := Color("f6f1d6")
const STREET_LAMP_HEIGHT := 6.2
const STREET_LAMP_ARM := 1.7
const CAMERA_POLE := Color("8d9299")
const CAMERA_BODY := Color("ecebe6")
const SCHOOL := Color("f2d27a")
const BARRIER := Color("c8372d")
const VERGE := Color("b8a988")
const GUARD_RAIL := Color("b4b9bf")
const CHECKPOINT_STEEL := Color("5d6670")
const CHECKPOINT_ROOF := Color("d9dcdf")
const CHECKPOINT_BOOTH := Color("e6e2d6")
const GUARD_RAIL_HEIGHT := 0.75
## بيوت ملبوخة ومصبوغة، وبيوت طابوق أصفر (الغالب في أحياء العراق).
## الألوان بقيم sRGB كما تُقاس على الجدران تحت شمس العراق: رمليّ وبيج وكريمي مغبرّ، لا أبيض ناصع ولا ألوان باستيل
## (القرار 212). قليل منها مصبوغ بلون هادئ.
const HOUSE_COLORS := ["d6c4a2", "e0d2b6", "cbb692", "c8bdab", "d8c19d", "bcab90", "dacdb9", "c4ad88", "b7bfa9", "cdb4a0"]
const BRICK_COLORS := ["d0b585", "c5a877", "d6bf93", "bc9f70", "cbb07f"]
const AWNING_COLORS := ["1f5fa8", "f2b705", "c8372d", "2e7d4f"]
const LAMP_GLOW := Color("ffd9a0", 0.55)
const ROOF_ROOM := Vector3(2.5, 2.4, 2.7)
## ألوان سيارات الشارع العراقي: الأبيض أكثرها، ثم الفضي والرمادي والأسود، وقليل من الأحمر الداكن والكحلي والبيج.
const PARKED_COLORS := ["ecece8", "ecece8", "ecece8", "b9bdc3", "b9bdc3", "6e737a", "1d1f23", "1d1f23", "6a221e", "22314f", "b5a68a"]
## أقل مسافة بين شاخصتين على الرصيف: لوحتان أقرب من ذلك تغطي إحداهما الأخرى من زاوية السائق.
const SIGN_GAP := 3.2
const TREE_CLEAR_OF_SIGN := 5.0
const PARKED_MODELS := ["sedan", "saloon", "hatchback", "compact", "wagon", "suv", "offroad", "pickup", "minivan"]
const SIGNAL_COLORS := {
	SignalController.State.GREEN: Color("3fd46b"),
	SignalController.State.YELLOW: Color("f2b705"),
	SignalController.State.RED: Color("e0483d"),
}
const SIGNAL_ROW := {
	SignalController.State.RED: 0, SignalController.State.YELLOW: 1, SignalController.State.GREEN: 2,
}
const PAINT_HEIGHT := 0.02
const KERB_HEIGHT := 0.09
const MEDIAN_HEIGHT := 0.22
const BUMP_HEIGHT := 0.07
const DASH := 3.0
const PLAYER_RADIUS := 2.3
const BOUNDARY_THICKNESS := 0.28
## علامة على جسم مبنى فيه محل في طابقه الأرضي (يقرؤها AdBoards).
const SHOP_META := &"shop"
const HOUSE_WALL_HEIGHT := 1.9
const SHOP_BARRIER_HEIGHT := 0.5
const EDGE_TURN_GAP := 15.0
const DETAIL_RANGE := 170.0
const FOLIAGE_RANGE := 340.0
## ما وراء حد الخريطة لا يُرسم من أبعد من هذا.
const BEYOND_RANGE := 300.0
## بُعد شجر الحديقة عن السور إلى داخل البيت.
const GARDEN_SETBACK := 1.3

## نسخة خفيفة للمشهد خلف القائمة (القرار 231): لا أجسام صلبة (وسجل عوائق المشاة يُجمع منها قبل حذفها)، والمقبرة بلا قبور،
## وصف واحد وراء الحد، وأعداد المرور والمشاة من perf_budget.json تحت quality.menu. تُضبط قبل setup.
var backdrop := false
var network := RoadNetwork.new()
var traffic := TrafficSim.new()
var walkers := PedestrianSim.new()
## ما يقف على الأرض في طريق المشاة: يُجمع عند البناء، ويدور المشاة حوله (القرار 190).
var walk_obstacles := WalkObstacles.new()

## عوائق إضافية أمام مركبات المرور غير سيارة اللاعب (دورية المرور الواقفة مثلاً).
var extra_obstacles: Array[Dictionary] = []
## السيارات الواقفة: أجسام ثابتة يدور المشاة حولها.
var _parked_bodies: Array[Dictionary] = []

## طابع الخريطة: "" حي سكني، "downtown" عمارات فوق محلات، "open" أرض مفتوحة حول طريق سريع.
var _style := ""
var _car: PlayerCar
var _static_body := StaticBody3D.new()
## إعلانات الشوارع (AdBoards، القرار 350).
var _ads: AdBoards
var _edge_body := StaticBody3D.new()
var _solid := MeshBuilder.new()
var _paint := MeshBuilder.new()
## تفاصيل بلا ظل حي: السيارات الواقفة والأسلاك. الظل الحي يرسم كل مضلع مرة ثانية.
var _detail := MeshBuilder.new()
## النخيل والشجر: شبكة بمادة الأوراق (ألواح مقصوصة بالألفا) لكل قطعة من الخريطة.
var _foliage := Foliage.new()
var _fx := GroundFx.new()
var _signs := SignAtlas.new()
var _sign_index := 0
var _posts := SignPosts.new()
var _shown_limit := 0.0
var _rng := RandomNumberGenerator.new()
## عشوائية الزرع الزائد (حدائق البيوت): مستقلة عن _rng.
var _green := RandomNumberGenerator.new()
var _traffic_view: TrafficView
var _walker_view: PedestrianView
## [التقاطع، الذراع، المصباح، مواضع الأحمر والأصفر والأخضر].
var _signal_heads: Array = []
var _populated := false
var _range_scale := 1.0
## عدد المركبات والمشاة الذي بُنيت به الخريطة (قبل حد المشهد خلف القائمة).
var built_counts := Vector2i.ZERO
## المكان الذي تبدأ عنده القيادة (من layout.places، القرار 303). فارغ: البداية الافتراضية للخريطة. يُضبط قبل setup.
var place_id := ""
## ما يخصّ المدينة (المعالم، النهر والجسور، تفاصيل شوارعها): يُنشأ لطابع "city" وحده (القرار 301).
var _city: CityDistrict


func setup(map_layout: Dictionary) -> void:
	layout = map_layout
	_style = str(layout.get("style", ""))
	name = "RoadMap"
	_rng.seed = 20261130
	_green.seed = 20261201
	if _style == "city":
		_city = CityDistrict.new(self)
	var pieces := ContentDB.get_doc("road_pieces")
	network.build(layout, pieces)
	for problem in network.errors:
		push_error("RoadMap: %s" % problem)
	_static_body.name = "Static"
	add_child(_static_body)
	_build_ground()
	_flush_chunk("Ground")
	var group := int(layout.get("chunk_cells", 1))
	if group > 1:
		_build_grouped(group)
	else:
		for cell: Vector2i in network.tiles:
			_build_road_tile(network.tiles[cell])
			_flush_chunk("%d_%d" % [cell.x, cell.y])
		_build_blocks()
	_build_beyond()
	_build_street_names()
	for bump in network.bumps:
		_build_bump(bump)
	for camera: Dictionary in layout.get("cameras", []):
		_build_camera(camera)
	_flush_chunk("Extras")
	var paint := _paint.build_instance("Paint")
	paint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paint)
	for effect in _fx.build():
		add_child(effect)
	for post in _posts.build():
		add_child(post)
	add_child(_signs)
	var signs := _signs.build_instance()
	if signs != null:
		add_child(signs)
	# --- إعلانات الشوارع (AdBoards، القرار 350): بعد المباني والشواخص وقبل جمع عوائق المشاة. نداء واحد معزول.
	_ads = AdBoards.dress(self, _static_body, _posts)
	add_child(_ads)
	# ---

	var settings: Dictionary = layout.get("traffic", {})
	# أصناف المرور لهذه الخريطة: ما كُتب أنه لا يسير فيها يُستثنى (لا تكتك على الطريق السريع).
	var map_id := str(layout.get("id", ""))
	var classes: Array = ContentDB.get_records("traffic_vehicles").filter(
		func(spec: Dictionary) -> bool: return not (spec.get("not_on", []) as Array).has(map_id))
	built_counts = level_counts()
	var vehicles := built_counts.x
	var pedestrians := built_counts.y
	if backdrop:
		var menu: Dictionary = ContentDB.get_doc("perf_budget").get("quality", {}).get("menu", {})
		vehicles = mini(vehicles, int(menu.get("vehicles", vehicles)))
		pedestrians = mini(pedestrians, int(menu.get("pedestrians", pedestrians)))
	# عوائق المشاة تُجمع من الأجسام الصلبة قبل أن تُحذف في المشهد الخفيف: بدونها مشى مشاة القائمة في الجدران (القرار 258).
	_collect_walk_obstacles()
	if backdrop:
		# بلا سيارة لاعب: الأجسام الصلبة لا يصدمها شيء.
		_static_body.queue_free()
		_edge_body.queue_free()
		# وأجسام الإعلانات (لوحاتها في سجل عوائق المشاة من قبل، يكتبها AdBoards نفسه).
		_ads.free_bodies()
	traffic.setup(network, classes, vehicles, float(settings.get("chaos", 0.25)), _rng.randi())
	walkers.obstacles = walk_obstacles
	var backdrop_at: Dictionary = layout.get("backdrop", {})
	if backdrop and backdrop_at.has("cell"):
		# مشاة القائمة القليلون حول مدار الكاميرا (MenuBackdrop يدور حول القطعة نفسها).
		walkers.focus = network.cell_center(Vector2i(int(backdrop_at.cell[0]), int(backdrop_at.cell[1])))
	walkers.setup(network, traffic, pedestrians, _rng.randi())
	walkers.endangered.connect(func(_walker: PedestrianSim.Walker) -> void: pedestrian_endangered.emit())
	walkers.struck.connect(func(walker: PedestrianSim.Walker, speed: float, _push: Vector2) -> void:
		pedestrian_struck.emit(walker, speed * 3.6))
	_traffic_view = TrafficView.new()
	add_child(_traffic_view)
	_traffic_view.setup(traffic)
	_walker_view = PedestrianView.new()
	add_child(_walker_view)
	_walker_view.setup(walkers, layout)
	apply_view_ranges(float(GameSettings.detail("range_scale", 1.0)))
	_place_spawn()


## عدد المركبات والمشاة (x, y) بمستوى الرسوم الحالي. يُقرأ عند البناء فقط: تغيير المستوى أثناء القيادة
## يظهر في القيادة التالية، وقائمة الإيقاف تقول ذلك (counts_wait_for_next_drive، القرار 252).
func level_counts() -> Vector2i:
	var settings: Dictionary = layout.get("traffic", {})
	return Vector2i(scaled_count(int(settings.get("vehicles", 12)), float(GameSettings.detail("traffic_share", 1.0))),
		scaled_count(int(settings.get("pedestrians", 10)), float(GameSettings.detail("pedestrian_share", 1.0))))


## هل اختار اللاعب مستوى بأعداد غير التي بُنيت بها هذه القيادة؟
func counts_wait_for_next_drive() -> bool:
	return level_counts() != built_counts


## عدد من الخريطة مضروباً في نسبة مستوى الرسوم، ولا ينزل إلى الصفر إن لم يكن صفراً.
static func scaled_count(count: int, share: float) -> int:
	return 0 if count <= 0 else maxi(1, roundi(count * share))


## مدى الرؤية من مستوى الرسوم: كل مدى في الخريطة (التفاصيل، الزرع، ما وراء الحد، الواقفات، المرور، المشاة)
## مضروباً في scale. المدى الأصلي يُحفظ في العنصر نفسه، فالتغيير يُعاد من غير تراكم.
func apply_view_ranges(scale: float) -> void:
	_range_scale = scale
	if _traffic_view != null:
		_traffic_view.range_scale = scale
	_scale_ranges(self)


func _scale_ranges(node: Node) -> void:
	for child in node.get_children():
		# مركبات المرور يضبط مداها TrafficView نفسه (range_scale): ضربها هنا مرة ثانية جعلها 190 × s² (القرار 251).
		if child == _traffic_view:
			continue
		var shape := child as GeometryInstance3D
		if shape != null and shape.visibility_range_end > 0.0:
			if not shape.has_meta(&"full_range"):
				shape.set_meta(&"full_range", shape.visibility_range_end)
			shape.visibility_range_end = float(shape.get_meta(&"full_range")) * _range_scale
		_scale_ranges(child)


## عوائق المشاة: كل جسم صلب يعلو فوق الرصيف (مبانٍ، أسوار، سيارات واقفة، السيطرة)، وقواعد الشواخص.
## الأعمدة والشجر والحاويات بلا جسم صلب تُسجَّل حيث تُبنى. الرصيف والجزرة والمطب يُمشى عليها.
func _collect_walk_obstacles() -> void:
	for child in _static_body.get_children():
		var collider := child as CollisionShape3D
		if collider == null or not (collider.shape is BoxShape3D):
			continue
		var size := (collider.shape as BoxShape3D).size
		var origin := collider.transform.origin
		if origin.y + size.y * 0.5 < 0.3 or origin.y - size.y * 0.5 > 1.9:
			continue
		var forward := collider.transform.basis.z
		walk_obstacles.add_box(Vector2(origin.x, origin.z), Vector2(forward.x, forward.z), Vector2(size.x * 0.5, size.z * 0.5), "solid")
	for foot: Vector3 in _posts.feet:
		walk_obstacles.add_post(Vector2(foot.x, foot.z), 0.06, "sign")


## مقدار الليل (0 إلى 1): اللوحات تضيء من الداخل. الباقي يقرؤه المظلّل من المتغير العام.
func set_night(night: float) -> void:
	_signs.set_night(night)
	_traffic_view.set_night(night)


## يُخرج ما بُني حتى الآن شبكةً مستقلة ويبدأ غيرها. كل قطعة من الخريطة شبكتها،
## فما خرج من مجال الكاميرا (ومن مجال الظل) لا يُرسم. شبكة واحدة للخريطة كلها كانت تُرسم كلها دائماً.
## far: إن لم يكن صفراً لا تُرسم الشبكة الصلبة أبعد منه (ما وراء حد الخريطة: يُرى من قربه فقط).
func _flush_chunk(label: String, far := 0.0) -> void:
	if not _solid.is_empty():
		var solid := _solid.build_instance("Solid_" + label)
		if far > 0.0:
			solid.visibility_range_end = far
			solid.visibility_range_end_margin = 20.0
		add_child(solid)
	if not _detail.is_empty():
		var detail := _detail.build_instance("Detail_" + label)
		detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# التفاصيل الصغيرة لا تُرى من بعيد.
		detail.visibility_range_end = DETAIL_RANGE
		detail.visibility_range_end_margin = 10.0
		add_child(detail)
	if not _foliage.is_empty():
		var plants := _foliage.build_instance("Foliage_" + label)
		plants.visibility_range_end = FOLIAGE_RANGE
		plants.visibility_range_end_margin = 20.0
		add_child(plants)
	_solid = MeshBuilder.new()
	_detail = MeshBuilder.new()
	_foliage = Foliage.new()


func attach_player(car: PlayerCar) -> void:
	_car = car
	if _traffic_view != null:
		_traffic_view.player = car
	car.touched.connect(_on_player_touched)


func speed_limit_at(position: Vector3) -> float:
	var found := network.locate(Vector2(position.x, position.z))
	if found.is_empty():
		return 0.0
	var segment := found.segment as LaneSegment
	# داخل صندوق التقاطع يبقى حدّ الشارع الذي جاءت منه السيارة (انظر RuleEngine._check_speed).
	if segment.kind != LaneSegment.Kind.CONNECTOR or _shown_limit <= 0.0:
		_shown_limit = segment.posted_limit * 3.6
	return _shown_limit


func _physics_process(delta: float) -> void:
	if _car != null:
		traffic.obstacles = [{
			"position": Vector2(_car.global_position.x, _car.global_position.z),
			"velocity": Vector2(_car.linear_velocity.x, _car.linear_velocity.z),
			"radius": PLAYER_RADIUS,
		}]
		traffic.obstacles.append_array(extra_obstacles)
	if not _populated:
		# المركبات تُوزَّع بعد معرفة موضع اللاعب، حتى لا تظهر واحدة فوقه.
		_populated = true
		traffic.populate()
	walkers.bodies = _vehicle_bodies()
	walkers.staff = _staff_on_foot()
	walkers.step(delta)
	traffic.step(delta)
	_update_signals()


## أجسام المركبات كما يراها المشاة: المرور، سيارة اللاعب، الواقفات، وما أُضيف (الدورية، الإسعاف).
func _vehicle_bodies() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for agent in traffic.agents:
		var size: Array = agent.spec.get("size", [1.8, 1.45, agent.length])
		found.append({"position": agent.position(), "heading": agent.direction(),
			"half": Vector2(float(size[0]) * 0.5, agent.length * 0.5), "speed": agent.speed})
	if _car != null:
		var forward := Vector2(_car.global_basis.z.x, _car.global_basis.z.z).normalized()
		var velocity := Vector2(_car.linear_velocity.x, _car.linear_velocity.z)
		found.append({"position": Vector2(_car.global_position.x, _car.global_position.z), "heading": forward,
			"half": Vector2(_car.body_size.x * 0.5, _car.body_size.z * 0.5), "speed": velocity.length(),
			"velocity": velocity, "player": true})
	found.append_array(_parked_bodies)
	for extra: Dictionary in extra_obstacles:
		if extra.has("heading"):
			found.append({"position": extra.position, "heading": extra.heading,
				"half": extra.get("half", Vector2(1.0, 2.3)), "speed": 0.0})
	return found


## رجل المرور والمسعف حين يمشيان في الشارع (من العوائق الإضافية): المشاة يتنحّون عنهما.
func _staff_on_foot() -> Array[Vector2]:
	var found: Array[Vector2] = []
	for extra: Dictionary in extra_obstacles:
		if extra.get("person", false):
			found.append(extra.position)
	return found


func _on_player_touched(body: Node, _speed_kmh: float) -> void:
	if body.has_meta("traffic_agent"):
		traffic.mark_crashed(body.get_meta("traffic_agent"))
		traffic_hit.emit()


## مكان من layout.places بمعرّفه، أو قاموس فارغ.
func place(id: String) -> Dictionary:
	for entry: Dictionary in layout.get("places", []):
		if str(entry.get("id", "")) == id:
			return entry
	return {}


func _place_spawn() -> void:
	var spawn: Dictionary = layout.get("spawn", {})
	if not place(place_id).is_empty():
		spawn = place(place_id).spawn
	var cell_data: Array = spawn.get("cell", [0, 0])
	var tile: Dictionary = network.tiles.get(Vector2i(cell_data[0], cell_data[1]), {})
	var lanes: Array = tile.get("arms", {}).get(spawn.get("arm", "n"), {}).get(spawn.get("direction", "in"), [])
	if lanes.is_empty():
		push_error("RoadMap: spawn does not point at a lane")
		return
	var lane: LaneSegment = lanes[lanes.size() - 1]
	var point := lane.position_at(3.0)
	var heading := lane.direction_at(3.0)
	spawn_pose = Transform3D(Basis(Vector3.UP, atan2(heading.x, heading.y)), Vector3(point.x, 0.05, point.y))


# ---------------------------------------------------------------------------
# بناء الثابت
# ---------------------------------------------------------------------------

func _flat(point: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(point.x, height, point.y)


## وضعية محورها +Z المحلي على الاتجاه المطلوب.
func _pose(point: Vector2, forward: Vector2, height: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(forward.x, forward.y)), _flat(point, height))


func _add_solid_box(transform: Transform3D, size: Vector3, color: Color, visible: bool = true) -> void:
	if visible:
		_solid.add_box(transform, size, color)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.transform = transform
	_static_body.add_child(collider)


## مبنى له جسم تصادم، وواجهاته تُرسم بنوافذها وأبوابها في مادة العالم.
func _add_building(transform: Transform3D, size: Vector3, color: Color, shop: bool = false, brick: bool = false) -> void:
	var kind := MeshBuilder.KIND_SHOP if shop else (MeshBuilder.KIND_BRICK if brick else MeshBuilder.KIND_FACADE)
	_solid.add_building(transform, size, color, kind)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.transform = transform
	if shop:
		# المحل معلَّم صراحة (AdBoards يعلّق عليه الرايات ولوحات السطح): ارتفاعه يختلف من خريطة لأخرى.
		collider.set_meta(SHOP_META, true)
	_static_body.add_child(collider)


func _build_ground() -> void:
	var area := network.bounds()
	# أرض خارج الحد تتسع لما وراءه (_build_beyond): صفّا مبانٍ على 3 و 31 متراً منه.
	var margin := 50.0 if _style != "open" else 30.0
	_add_solid_box(Transform3D(Basis(), Vector3(0, -0.5, 0)),
		Vector3(area.size.x + margin * 2.0, 1.0, area.size.y + margin * 2.0), GROUND, false)
	if _city != null and layout.has("river"):
		# النهر شريط بلا أرض: الماء تحته وضفتاه (CityDistrict.build_ground).
		_city.build_ground(area, margin)
	else:
		_solid.add_flat_quad(Transform3D(Basis(), Vector3(0, -0.03, 0)),
			Vector2(area.size.x + margin * 2.0, area.size.y + margin * 2.0), GROUND)
	# جدران غير مرئية عند حدود الخريطة: المرور يخرج منها، وسيارة اللاعب لا.
	var half := area.size * 0.5
	var walls := [
		[Vector3(0, 2, half.y + 0.5), Vector3(area.size.x + 2.0, 4, 1)],
		[Vector3(0, 2, -half.y - 0.5), Vector3(area.size.x + 2.0, 4, 1)],
		[Vector3(half.x + 0.5, 2, 0), Vector3(1, 4, area.size.y + 2.0)],
		[Vector3(-half.x - 0.5, 2, 0), Vector3(1, 4, area.size.y + 2.0)],
	]
	# جسم مستقل في مجموعة map_edge: لمسه ليس حادثاً (انظر PlayerCar._on_body_entered).
	_edge_body.name = "MapEdge"
	_edge_body.add_to_group("map_edge")
	add_child(_edge_body)
	for wall: Array in walls:
		var collider := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = wall[1]
		collider.shape = box
		collider.position = wall[0]
		_edge_body.add_child(collider)


func _build_road_tile(tile: Dictionary) -> void:
	var center: Vector2 = tile.center
	var half: float = tile.half
	var arms: Dictionary = tile.arms
	var piece: Dictionary = tile.piece
	var widest_sidewalk := 0.0
	for arm: String in arms:
		widest_sidewalk = maxf(widest_sidewalk, network.profiles[arms[arm].profile].sidewalk)
	_solid.add_flat_quad(_pose(center, Vector2(0, 1), 0.0), Vector2(half * 2.0, half * 2.0), ASPHALT)

	for arm: String in RoadNetwork.DIRS:
		var outward: Vector2 = RoadNetwork.DIRS[arm]
		var right := RoadNetwork.right_of(outward)
		if arms.has(arm):
			_build_arm(tile, arm, outward, right)
		elif _style != "open":
			# جهة بلا ذراع: الرصيف يغلق فم الصندوق.
			var kerb := center + outward * (half + widest_sidewalk * 0.5)
			_add_solid_box(_pose(kerb, outward, KERB_HEIGHT * 0.5),
				Vector3((half + widest_sidewalk) * 2.0, KERB_HEIGHT, widest_sidewalk), SIDEWALK)
			if _city != null:
				_city.close_mouth(tile, arm, half, widest_sidewalk)
	if piece.get("median_through", false):
		# الجزرة عبر الصندوق بعرض أضيق جزرتي الذراعين (قطعة تنتقل من شارع إلى آخر).
		var median_half := INF
		for arm: String in arms:
			median_half = minf(median_half, float(network.profiles[arms[arm].profile].median_half))
		var axis := Vector2(1, 0) if arms.has("e") else Vector2(0, 1)
		_add_solid_box(_pose(center, axis, MEDIAN_HEIGHT * 0.5),
			Vector3(median_half * 2.0, MEDIAN_HEIGHT, half * 2.0), MEDIAN)
		if _city != null and not piece.get("checkpoint", false):
			_city.dress_median(center, axis, median_half, half * 2.0, network.profiles[arms[arms.keys()[0]].profile])
	_build_through_markings(tile)
	if piece.get("checkpoint", false):
		_build_checkpoint(tile)
	if (tile.junction as RoadJunction).lights != null:
		_build_signal_poles(tile)
	if piece.get("bridge", false) and _city != null:
		# على الجسر: ماء تحت الأركان ودرابزين، لا مبانٍ.
		_city.build_bridge(tile, half + widest_sidewalk)
		return
	_build_corner_lots(tile, half + widest_sidewalk)


## ما يحفّ الشارع في هذا الذراع: houses, shops, open.
func _frontage(tile: Dictionary, arm: String) -> String:
	return str(network.profiles[tile.arms[arm].profile].get("frontage", "houses"))


## مواضع الخطوط المتقطعة بين مسارات الاتجاه الواحد (بُعدها عن محور الطريق).
func _lane_dividers(profile: Dictionary) -> Array[float]:
	var dividers: Array[float] = []
	var offsets: Array = profile.lane_offsets
	for i in offsets.size() - 1:
		dividers.append((float(offsets[i]) + float(offsets[i + 1])) * 0.5)
	return dividers


## قطعة مستقيمة (ذراعان متقابلان): خطوط المسارات تكمل عبر صندوقها، فلا تنقطع كل 44 متراً.
func _build_through_markings(tile: Dictionary) -> void:
	var arms: Dictionary = tile.arms
	if arms.size() != 2 or not ((arms.has("n") and arms.has("s")) or (arms.has("e") and arms.has("w"))):
		return
	if arms[arms.keys()[0]].profile != arms[arms.keys()[1]].profile:
		# قطعة انتقال من شارع إلى آخر: لكل ذراع خطوطه حتى الصندوق.
		return
	if tile.piece.get("uturn", false) or tile.piece.get("crossings", []).size() > 0 or tile.piece.get("checkpoint", false):
		return
	var outward: Vector2 = RoadNetwork.DIRS[arms.keys()[0]]
	var right := RoadNetwork.right_of(outward)
	var profile: Dictionary = network.profiles[arms[arms.keys()[0]].profile]
	var center: Vector2 = tile.center
	var half: float = tile.half
	var from := center - outward * (half + 1.0)
	var to := center + outward * (half + 1.0)
	if float(profile.median_half) > 0.0:
		for side: float in [-1.0, 1.0]:
			_line(from + right * side * (float(profile.median_half) + 0.2), to + right * side * (float(profile.median_half) + 0.2), 0.14, YELLOW)
			for divider: float in _lane_dividers(profile):
				_dashes(from + right * side * divider, to + right * side * divider)
			var shoulder := float(profile.get("shoulder", 0.0))
			if shoulder > 0.0:
				_line(center - outward * half + right * side * (float(profile.half_width) - shoulder),
					center + outward * half + right * side * (float(profile.half_width) - shoulder), 0.16, WHITE)
	else:
		_dashes(from, to)


## سيطرة في صندوق القطعة: مظلة فوق الطريق، حواجز خرسانية بين المسارات، كشك على الجزرة، ولافتة تقول ذلك.
## بلا أشخاص: لا نموذج عندنا لمن يقف فيها (docs/TODO_CONTENT.md).
func _build_checkpoint(tile: Dictionary) -> void:
	var arms: Dictionary = tile.arms
	var outward: Vector2 = RoadNetwork.DIRS[arms.keys()[0]]
	var right := RoadNetwork.right_of(outward)
	var profile: Dictionary = network.profiles[arms[arms.keys()[0]].profile]
	var center: Vector2 = tile.center
	var road_half: float = profile.half_width
	var span := road_half + 1.2
	# المظلة وأعمدتها.
	for side: float in [-1.0, 1.0]:
		_add_solid_box(_pose(center + right * side * span, outward, 2.7), Vector3(0.4, 5.4, 0.4), CHECKPOINT_STEEL)
	_add_solid_box(_pose(center, outward, 2.7), Vector3(0.5, 5.4, 0.5), CHECKPOINT_STEEL)
	_solid.add_box(_pose(center, outward, 5.55), Vector3(span * 2.0 + 1.6, 0.3, 9.0), CHECKPOINT_ROOF)
	_solid.add_box(_pose(center, outward, 5.3), Vector3(span * 2.0 + 1.7, 0.22, 9.2), CHECKPOINT_STEEL)
	# كشك على الجزرة الوسطية بنوافذ داكنة.
	_add_solid_box(_pose(center, outward, 1.25), Vector3(float(profile.median_half) * 2.0 - 0.4, 2.5, 3.0), CHECKPOINT_BOOTH)
	_solid.add_box(_pose(center, outward, 1.65), Vector3(float(profile.median_half) * 2.0 - 0.36, 0.8, 2.4), WorldProps.GLASS)
	# حواجز خرسانية حمراء وبيضاء على خطوط المسارات قبل المظلة وبعدها: المسارات تبقى مفتوحة والسائق يخفّف.
	for side: float in [-1.0, 1.0]:
		var lines: Array[float] = _lane_dividers(profile)
		lines.append(road_half - float(profile.get("shoulder", 0.0)))
		for lateral: float in lines:
			var stripe := 0
			for along: float in [-9.0, -5.5, 5.5, 9.0]:
				var at := center + outward * along + right * side * lateral
				_add_solid_box(_pose(at, outward, 0.4), Vector3(0.45, 0.8, 1.8), BARRIER if stripe % 2 == 0 else WHITE)
				stripe += 1
	# لافتة على وجهَي المظلة، تواجه القادم من كل اتجاه.
	for face: float in [-1.0, 1.0]:
		var facing := outward * face
		_solid.add_box(_pose(center + facing * 4.62, facing, 4.6), Vector3(9.0, 1.2, 0.1), Color("0d4f8b"))
		var label := Label3D.new()
		label.text = "CHECKPOINT_SIGN"
		label.font = UiTheme.font_bold
		label.font_size = 96
		label.pixel_size = 0.0075
		label.outline_size = 0
		label.modulate = Color.WHITE
		label.shaded = false
		label.double_sided = false
		label.transform = _pose(center + facing * 4.7, facing, 4.6)
		add_child(label)
	# ضوء تحت المظلة في الليل.
	_fx.add_pool(_pose(center, outward, PAINT_HEIGHT + 0.015), Vector2(span * 2.0, 12.0), LAMP_GLOW)


func _build_arm(tile: Dictionary, arm: String, outward: Vector2, right: Vector2) -> void:
	var center: Vector2 = tile.center
	var half: float = tile.half
	var profile: Dictionary = network.profiles[tile.arms[arm].profile]
	var road_half: float = profile.half_width
	var sidewalk: float = profile.sidewalk
	var reach := network.tile_size * 0.5 - half
	var middle := center + outward * (half + reach * 0.5)
	var has_crossing: bool = tile.piece.get("crossings", []).has(arm)
	var lanes_in: Array = tile.arms[arm]["in"]
	var first_in: LaneSegment = lanes_in[0]

	_solid.add_flat_quad(_pose(middle, outward), Vector2(road_half * 2.0, reach), ASPHALT)
	var open := _frontage(tile, arm) == "open"
	for side: float in [-1.0, 1.0]:
		var kerb := middle + right * side * (road_half + sidewalk * 0.5)
		if open:
			# طريق خارجي: حافة ترابية مستوية بلا رصيف.
			_solid.add_flat_quad(_pose(kerb, outward, 0.005), Vector2(sidewalk, reach), VERGE)
		else:
			_add_solid_box(_pose(kerb, outward, KERB_HEIGHT * 0.5), Vector3(sidewalk, KERB_HEIGHT, reach), SIDEWALK)

	_build_boundary(tile, arm, outward, right)
	# الشواخص أولاً: الشجرة تُزرع بعدها حيث لا تحجب شاخصة.
	_build_traffic_signs(tile, arm, outward, right)
	_build_street_lamp(tile, arm, outward, right)
	if _city != null:
		_city.dress_arm(tile, arm, outward, right)

	var median_half: float = profile.median_half
	var from_box := 0.0
	if has_crossing:
		from_box = RoadNetwork.CROSSING_OFFSET + 2.0
	if median_half > 0.0:
		var length := reach - from_box
		if first_in.is_entry:
			# عند حافة الخريطة تنتهي الجزرة قبل الحد: فتحة يستدير منها السائق ويعود.
			length = maxf(length - EDGE_TURN_GAP, 0.0)
		if length > 1.0:
			var median := center + outward * (half + from_box + length * 0.5)
			_add_solid_box(_pose(median, outward, MEDIAN_HEIGHT * 0.5),
				Vector3(median_half * 2.0, MEDIAN_HEIGHT, length), MEDIAN)
			if _city != null:
				_city.dress_median(median, outward, median_half, length, profile)
		# نخيل على الجزرة الوسطية.
		var planted := from_box + 4.0
		var last_palm := from_box
		while planted < from_box + length - 2.0:
			WorldProps.add_palm(_foliage, _detail, _flat(center + outward * (half + planted), MEDIAN_HEIGHT), _rng.randf_range(5.2, 6.8))
			# شجيرات مقصوصة بين نخلة وأخرى، إن اتسعت الجزرة لها.
			if median_half >= 0.7:
				var shrub_at := last_palm + 2.2
				while shrub_at < planted - 1.6:
					_foliage.add_shrub(_flat(center + outward * (half + shrub_at), MEDIAN_HEIGHT), minf(median_half * 1.1, 0.85))
					shrub_at += 2.4
			last_palm = planted
			planted += _rng.randf_range(10.0, 13.0)
		for side: float in [-1.0, 1.0]:
			_line(center + outward * (half + from_box) + right * side * (median_half + 0.2),
				center + outward * (half + reach) + right * side * (median_half + 0.2), 0.14, YELLOW)
			# خط متقطع بين كل مسارين متجاورين.
			for divider: float in _lane_dividers(profile):
				_dashes(center + outward * (half + 1.0) + right * side * divider,
					center + outward * (half + reach) + right * side * divider)
			var shoulder := float(profile.get("shoulder", 0.0))
			if shoulder > 0.0:
				# خط متصل يفصل المسار الأيمن عن كتف الطريق.
				_line(center + outward * half + right * side * (road_half - shoulder),
					center + outward * (half + reach) + right * side * (road_half - shoulder), 0.16, WHITE)
	else:
		_dashes(center + outward * (half + 1.0), center + outward * (half + reach))
		var strip: float = profile.parking_strip
		if strip > 0.0:
			for side: float in [-1.0, 1.0]:
				_line(center + outward * (half + 1.0) + right * side * (road_half - strip),
					center + outward * (half + reach) + right * side * (road_half - strip), 0.1, WHITE)
			_build_parked_cars(tile, arm, outward, right, road_half - strip * 0.5, reach, has_crossing)

	# خط التوقف أمام المسارات الداخلة (على يمين القادم، أي جهة -right).
	var control: String = (tile.junction as RoadJunction).control
	# خط التوقف حيث يجب الوقوف فعلاً: إشارة ضوئية، خروج من فرعي إلى رئيسي، أو خط عبور.
	# الشارع الرئيسي عند تقاطع بلا إشارة له الأسبقية: خط عليه يوقف المتعلّم حيث لا يجب، فيعطّل السير.
	if (control == "signals") or first_in.is_minor or has_crossing:
		var back := first_in.length - first_in.stop_s
		var inner := median_half + 0.2
		var outer := road_half - float(profile.parking_strip) - 0.2
		var at := center + outward * (half + back)
		_line(at - right * inner, at - right * outer, 0.4, WHITE)
	if has_crossing:
		var crossing := center + outward * (half + RoadNetwork.CROSSING_OFFSET)
		var across := -road_half + 0.6
		while across < road_half - 0.3:
			_paint.add_flat_quad(_pose(crossing + right * across, outward, PAINT_HEIGHT), Vector2(0.55, 3.0),
				MeshBuilder.surface(WHITE, MeshBuilder.KIND_PAINT))
			across += 1.1
	if first_in.is_entry:
		_build_edge_gantry(center + outward * (half + reach - 5.0), outward, road_half + sidewalk * 0.5)
		# تخطيط مائل قبل الحد.
		var hatch := -road_half + 0.8
		while hatch < road_half - 0.5:
			_line(center + outward * (half + reach - 3.6) + right * hatch,
				center + outward * (half + reach - 0.6) + right * (hatch + 1.2), 0.3, WHITE)
			hatch += 2.0
		_build_road_closure(center + outward * (half + reach), outward, road_half + sidewalk)


## شواخص هذا الذراع، بالرسوم نفسها التي في «دليل السائق»:
## «قف» للخارج من فرعي، حد السرعة لمن يدخل الشارع، وعبور المشاة عند خطوطه.
## القادم إلى التقاطع يسير على جهة -right، والخارج منه على جهة +right. الشاخصة على يمين من تخاطبه.
func _build_traffic_signs(tile: Dictionary, arm: String, outward: Vector2, right: Vector2) -> void:
	var center: Vector2 = tile.center
	var half: float = tile.half
	var profile: Dictionary = network.profiles[tile.arms[arm].profile]
	var kerb := float(profile.half_width) + 0.55
	var reach := network.tile_size * 0.5 - half
	var first_in: LaneSegment = tile.arms[arm]["in"][0]
	var lights := (tile.junction as RoadJunction).lights != null
	if lights:
		# عمود الإشارة يحجز موضعه: شاخصة ملاصقة له تبدو معلّقة عليه.
		_posts.reserve(_flat(_signal_pole_base(tile, arm), KERB_HEIGHT))
	# شواخص القادم إلى التقاطع على يمينه، الأقرب إلى التقاطع أولاً. كل شاخصة تأخذ موضعها المرغوب،
	# وإن كان مشغولاً ابتعدت عن التقاطع حتى تجد مكاناً (كانت «ممنوع الاستدارة» و«عبور المشاة» و«قف» تتراكب).
	var incoming: Array = []
	if first_in.is_minor and not lights:
		incoming.append(["stop", first_in.length - first_in.stop_s + 0.4])
	if tile.piece.get("uturn_forbidden", false) and network.is_major(tile.arms[arm].profile):
		# حيث تعدّ اللعبة الاستدارة ممنوعة تقول ذلك شاخصة.
		incoming.append(["no_u_turn", 4.0])
	if tile.piece.get("crossings", []).has(arm):
		incoming.append(["pedestrian_crossing", RoadNetwork.CROSSING_OFFSET + 3.4])
	if lights and reach > 16.0:
		incoming.append(["warn_traffic_signals", reach - 2.5])
	if tile.piece.get("school", false):
		# على رصيف القادم إلى المدرسة، حيث يراها قبل أن يبلغها.
		incoming.append(["warn_children", reach - 3.0])
	for entry: Array in incoming:
		_plant_sign(str(entry[0]), center + outward * half - right * kerb, outward, float(entry[1]), reach, outward)
	# حد السرعة لمن خرج من التقاطع إلى هذا الشارع. الرقم من بيانات القطعة (مؤقت حتى يصل الحد الرسمي).
	var first_out: LaneSegment = tile.arms[arm]["out"][0]
	var limit := "speed_limit_%d" % roundi(first_out.posted_limit * 3.6)
	if reach > 10.0 and (tile.arms as Dictionary).size() >= 3:
		_plant_sign(limit, center + outward * half + right * kerb, outward, 7.0, reach, -outward)


## يزرع شاخصة على حافة الرصيف، على بعد along من صندوق التقاطع أو أبعد إن كان الموضع مشغولاً.
## إن لم يبقَ مكان في الذراع تُزرع في موضعها المرغوب: شاخصة متراكبة خير من شاخصة غائبة (ويفضحها الاختبار).
func _plant_sign(sign_id: String, kerb_at_box: Vector2, outward: Vector2, along: float, reach: float, facing: Vector2) -> void:
	var wanted := along
	while along <= reach - 0.5 and not _posts.is_free(_flat(kerb_at_box + outward * along, KERB_HEIGHT), SIGN_GAP):
		along += 0.5
	if along > reach - 0.5:
		along = wanted
	_posts.add(sign_id, _flat(kerb_at_box + outward * along, KERB_HEIGHT), facing, _solid)


## قوس فوق الشارع عند حد منطقة القيادة، عليه لافتة تقول ذلك. المرور يمرّ من تحته، وسيارة اللاعب تعود.
func _build_edge_gantry(at: Vector2, outward: Vector2, half_span: float) -> void:
	var right := RoadNetwork.right_of(outward)
	for side: float in [-1.0, 1.0]:
		_solid.add_cylinder(_pose(at + right * side * half_span, outward, 3.1), 0.13, 6.2, 6, STREET_LAMP_POLE)
		walk_obstacles.add_post(at + right * side * half_span, 0.13, "gantry")
	_solid.add_box(_pose(at, outward, 6.1), Vector3(half_span * 2.0 + 0.4, 0.22, 0.22), STREET_LAMP_POLE)
	_solid.add_box(_pose(at, outward, 5.3), Vector3(7.4, 1.5, 0.12), Color("0d4f8b"))
	var label := Label3D.new()
	label.text = "MAP_EDGE_SIGN"
	label.font = UiTheme.font_bold
	label.font_size = 96
	label.pixel_size = 0.0075
	label.outline_size = 0
	label.modulate = Color.WHITE
	label.shaded = false
	label.double_sided = false
	# اللافتة تواجه القادم نحو الحد.
	label.transform = _pose(at - outward * 0.08, -outward, 5.3)
	add_child(label)


## نهاية طريق عند حد الخريطة (القرار 211): صف حواجز خرسانية بعرض الشارع ورصيفيه، طرفها العلوي مخطط بالأحمر والأبيض،
## وأمامها حاجز طرق مخطط عاكس على أعمدة بمصابيح صفراء. صلب وفي مجموعة map_edge: من يبلغه يقف ولا يُحسب عليه اصطدام.
## مركبات المرور تخرج من الخريطة وتدخلها هنا، فلا تُرى في الأمتار الأخيرة قبله (TrafficView.EDGE_HIDDEN).
## edge: منتصف الشارع على حد الخريطة. half_span: نصف عرض الشارع مع رصيفه.
func _build_road_closure(edge: Vector2, outward: Vector2, half_span: float) -> void:
	var right := RoadNetwork.right_of(outward)
	var line := edge - outward * 0.7
	var count := maxi(ceili(half_span * 2.0 / 3.0), 1)
	var piece := half_span * 2.0 / count
	var concrete := MeshBuilder.surface(Color("b8b4aa"), MeshBuilder.KIND_CONCRETE)
	var striped := MeshBuilder.surface(BARRIER, MeshBuilder.KIND_HAZARD)
	for i in count:
		# حاجز «جيرسي»: قاعدة عريضة تدق نحو الأعلى.
		var at := line + right * ((i + 0.5) * piece - half_span)
		var length := piece - 0.08
		_solid.add_box(_pose(at, outward, 0.16), Vector3(length, 0.32, 0.64), concrete)
		_solid.add_box(_pose(at, outward, 0.47), Vector3(length, 0.3, 0.4), concrete)
		_solid.add_box(_pose(at, outward, 0.74), Vector3(length, 0.24, 0.24), striped)
	# حاجز الطرق المخطط أمام الخرسانة.
	var front := line - outward * 1.4
	var bays := maxi(ceili(half_span * 2.0 / 3.4), 1)
	var bay := half_span * 2.0 / bays
	var post := Color("d9d8d2")
	for i in bays + 1:
		var at := front + right * (i * bay - half_span)
		_solid.add_box(_pose(at, outward, 0.78), Vector3(0.09, 1.56, 0.09), post)
		_solid.add_box(_pose(at, outward, 0.03), Vector3(0.5, 0.06, 0.5), post.darkened(0.4))
		if i % 2 == 0:
			_solid.add_box(_pose(at, outward, 1.64), Vector3(0.18, 0.16, 0.12), MeshBuilder.surface(Color("ffb020"), MeshBuilder.KIND_LIGHT))
			_fx.add_pool(_pose(at - outward * 0.8, outward, PAINT_HEIGHT + 0.02), Vector2(3.0, 3.0), Color("ffb020", 0.5))
		if i < bays:
			var middle := front + right * ((i + 0.5) * bay - half_span)
			for height: float in [0.82, 1.3]:
				_solid.add_box(_pose(middle, outward, height), Vector3(bay - 0.12, 0.28, 0.04), striped)
	# جسم واحد للحاجز كله في مجموعة حد الخريطة.
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(half_span * 2.0, 1.6, 2.3)
	collider.shape = box
	collider.transform = _pose(line - outward * 0.6, outward, 0.8)
	_edge_body.add_child(collider)
	# الحاجز عائق للمشاة أيضاً، بعرضه كله ومعه الحاجز المخطط أمامه.
	walk_obstacles.add_box(line - outward * 1.0, outward, Vector2(half_span, 1.6), "edge_barrier")


## ما وراء حد الخريطة (القرار 211): المدينة لا تنتهي في فراغ. صف مبانٍ خلف الحد، وكل شارع يخرج من الخريطة يكمل
## إسفلته خلف الحاجز بين المباني. بلا أجسام: الجدار غير المرئي عند الحد يسبقها. layout.beyond يغيّر ما في كل جهة
## (city، open). الطريق السريع أرض مفتوحة أصلاً، وفوق نهر المدينة لا تُبنى مبانٍ.
func _build_beyond() -> void:
	var beyond: Dictionary = layout.get("beyond", {})
	var half := network.bounds().size * 0.5
	var builder := RandomNumberGenerator.new()
	builder.seed = 20261202
	for side: String in ["n", "e", "s", "w"]:
		var outward: Vector2 = RoadNetwork.DIRS[side]
		var kind := str(beyond.get(side, "open" if _style == "open" else "city"))
		var reach := half.y if absf(outward.y) > 0.5 else half.x
		var span := half.x if absf(outward.y) > 0.5 else half.y
		var along := RoadNetwork.right_of(outward)
		if kind != "city":
			continue
		# الشوارع الخارجة من هذه الجهة: موضعها على امتداد الحد ونصف عرضها.
		var roads: Array[Vector2] = []
		for lane: LaneSegment in network.entries:
			if lane.arm != side or lane.lane_index != 0:
				continue
			var tile: Dictionary = network.tiles[lane.cell]
			var profile: Dictionary = network.profiles[tile.arms[side].profile]
			var wide := float(profile.half_width) + float(profile.sidewalk)
			roads.append(Vector2((tile.center as Vector2).dot(along), wide))
			var stub := outward * (reach + 15.0) + along * (tile.center as Vector2).dot(along)
			_solid.add_flat_quad(_pose(stub, outward, 0.0), Vector2(float(profile.half_width) * 2.0, 30.0), ASPHALT)
			for edge: float in [-1.0, 1.0]:
				_solid.add_box(_pose(stub + along * edge * (wide - float(profile.sidewalk) * 0.5), outward, KERB_HEIGHT * 0.5),
					Vector3(float(profile.sidewalk), KERB_HEIGHT, 30.0), SIDEWALK)
		# صفّان: الأول على الحد تقطعه الشوارع الخارجة، والثاني بعد ثلاثين متراً بلا فتحات، فينتهي كل شارع
		# خارج بمبانٍ تسدّ آخره كتقاطع على شكل T، لا بالأفق.
		# خلف القائمة صف واحد: الكاميرا تدور بعيداً عن الحد.
		for row in (1 if backdrop else 2):
			var start := reach + (3.0 if row == 0 else 31.0)
			var at := -span - 26.0
			while at < span + 26.0:
				var lot := builder.randf_range(9.0, 16.0)
				var blocked := false
				for road in roads:
					if row == 0 and at + lot > road.x - road.y - 0.5 and at < road.x + road.y + 0.5:
						at = road.x + road.y + 0.6
						blocked = true
				if blocked:
					continue
				if _city != null and _city.over_river(along * (at + lot * 0.5), lot * 0.5 + 2.0):
					at += lot
					continue
				var depth := builder.randf_range(11.0, 16.0)
				var height := builder.randf_range(5.0, 11.0) if _style != "downtown" and _style != "city" \
					else 4.4 + 3.3 * builder.randi_range(2, 5)
				height += 3.0 * row
				var color := Color(BRICK_COLORS[builder.randi() % BRICK_COLORS.size()]) if builder.randf() < 0.5 \
					else Color(HOUSE_COLORS[builder.randi() % HOUSE_COLORS.size()])
				var middle := outward * (start + depth * 0.5) + along * (at + lot * 0.5)
				var size := Vector3(lot - 0.3, height, depth) if absf(outward.y) > 0.5 else Vector3(depth, height, lot - 0.3)
				_solid.add_building(Transform3D(Basis(), _flat(middle, height * 0.5)), size, color,
					MeshBuilder.KIND_BRICK if color.g < 0.7 else MeshBuilder.KIND_FACADE)
				_solid.add_box(Transform3D(Basis(), _flat(middle, height + 0.07)), size + Vector3(0.3, -height + 0.14, 0.3),
					MeshBuilder.surface(color.darkened(0.12), MeshBuilder.KIND_CONCRETE))
				at += lot
		_flush_chunk("Beyond_" + side, BEYOND_RANGE)


## لافتات أسماء الشوارع (زرقاء بكتابة بيضاء) على الرصيف، من layout.streets: مفتاح الاسم في ui.csv وقطعه.
func _build_street_names() -> void:
	for street: Dictionary in layout.get("streets", []):
		for cell_data: Array in street.get("cells", []):
			var tile: Dictionary = network.tiles.get(Vector2i(int(cell_data[0]), int(cell_data[1])), {})
			if tile.is_empty():
				continue
			var arm: String = (tile.arms as Dictionary).keys()[0]
			var outward: Vector2 = RoadNetwork.DIRS[arm]
			var right := RoadNetwork.right_of(outward)
			var profile: Dictionary = network.profiles[tile.arms[arm].profile]
			var lamp_side := 1.0 if arm == "n" or arm == "e" else -1.0
			var reach := network.tile_size * 0.5 - float(tile.half)
			var lateral := float(profile.half_width) + float(profile.sidewalk) - 0.5
			var along := reach * 0.3
			var foot := (tile.center as Vector2) + outward * (float(tile.half) + along) - right * lamp_side * lateral
			while along < reach - 1.0 and not _posts.is_free(_flat(foot, KERB_HEIGHT), SIGN_GAP):
				along += 1.0
				foot = (tile.center as Vector2) + outward * (float(tile.half) + along) - right * lamp_side * lateral
			_posts.reserve(_flat(foot, KERB_HEIGHT))
			walk_obstacles.add_post(foot, 0.05, "street_name")
			_solid.add_cylinder(_pose(foot, outward, 1.5), 0.05, 3.0, 6, STREET_LAMP_POLE)
			_solid.add_box(_pose(foot, outward, 2.85), Vector3(3.5, 0.6, 0.06), Color("f2f2ee"))
			_solid.add_box(_pose(foot, outward, 2.85), Vector3(3.4, 0.5, 0.08), Color("1d4f91"))
			for face: float in [-1.0, 1.0]:
				var label := Label3D.new()
				label.text = str(street.get("key", ""))
				label.font = UiTheme.font_bold
				label.font_size = 64
				label.pixel_size = 0.0034
				label.outline_size = 0
				label.modulate = Color.WHITE
				label.shaded = false
				label.double_sided = false
				# لا يُرسم من بعيد، ويُقصّ بالألفا فلا يدخل فرز الشفاف.
				label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
				label.visibility_range_end = DETAIL_RANGE
				label.transform = _pose(foot + outward * face * 0.05, outward * face, 2.85)
				add_child(label)


## المسافة من نقطة إلى حد منطقة القيادة على اتجاه السير، أو INF إن كان الاتجاه إلى الداخل.
func distance_to_edge(point: Vector2, heading: Vector2) -> float:
	var half := network.bounds().size * 0.5
	var nearest := INF
	if heading.x > 0.2:
		nearest = minf(nearest, (half.x - point.x) / heading.x)
	elif heading.x < -0.2:
		nearest = minf(nearest, (-half.x - point.x) / heading.x)
	if heading.y > 0.2:
		nearest = minf(nearest, (half.y - point.y) / heading.y)
	elif heading.y < -0.2:
		nearest = minf(nearest, (-half.y - point.y) / heading.y)
	return nearest


## عمود إنارة ملاصق للسور، ذراعه فوق الرصيف. عمود لكل ذراع، والجهتان تتناوبان على طول الشارع.
## بلا جسم صلب: ملاصق للسور فلا تبلغه السيارة، وما لا جسم له لا يعلّقها.
func _build_street_lamp(tile: Dictionary, arm: String, outward: Vector2, right: Vector2) -> void:
	var profile: Dictionary = network.profiles[tile.arms[arm].profile]
	var side := 1.0 if arm == "n" or arm == "e" else -1.0
	var reach := network.tile_size * 0.5 - float(tile.half)
	var lateral := float(profile.half_width) + float(profile.sidewalk) - 0.2
	var center: Vector2 = tile.center
	var foot := center + outward * (float(tile.half) + reach * 0.55) + right * side * lateral
	var inward := -right * side
	_solid.add_box(_pose(foot, outward, KERB_HEIGHT + 0.22), Vector3(0.22, 0.44, 0.22), STREET_LAMP_POLE.darkened(0.25))
	walk_obstacles.add_post(foot, 0.11, "street_lamp")
	_solid.add_cylinder(_pose(foot, outward, STREET_LAMP_HEIGHT * 0.5), 0.075, STREET_LAMP_HEIGHT, 6, STREET_LAMP_POLE, 0.05)
	_solid.add_box(_pose(foot + inward * STREET_LAMP_ARM * 0.5, outward, STREET_LAMP_HEIGHT),
		Vector3(STREET_LAMP_ARM, 0.07, 0.07), STREET_LAMP_POLE)
	var head := foot + inward * STREET_LAMP_ARM
	_solid.add_box(_pose(head, outward, STREET_LAMP_HEIGHT - 0.02), Vector3(0.62, 0.12, 0.24), STREET_LAMP_POLE.darkened(0.15))
	_solid.add_box(_pose(head, outward, STREET_LAMP_HEIGHT - 0.09), Vector3(0.46, 0.04, 0.16),
		MeshBuilder.surface(STREET_LAMP_LENS, MeshBuilder.KIND_LIGHT))
	# بقعة ضوء المصباح على الشارع في الليل.
	_fx.add_pool(_pose(head + inward * 2.2, outward, PAINT_HEIGHT + 0.015), Vector2(15.0, 15.0), LAMP_GLOW)
	_fx.add_pool(_pose(head, outward, KERB_HEIGHT + 0.02), Vector2(5.0, 5.0), LAMP_GLOW)
	if _frontage(tile, arm) == "open":
		return
	# أسلاك المولدات تعبر الشارع من العمود إلى البيوت المقابلة.
	var top := _flat(foot, STREET_LAMP_HEIGHT - 0.5)
	for i in 3:
		var landing := foot + inward * (lateral * 2.0 + 0.3) + outward * _rng.randf_range(-7.0, 7.0)
		WorldProps.add_wire(_detail, top + Vector3(0, i * 0.12, 0), _flat(landing, _rng.randf_range(3.4, 5.0)), _rng.randf_range(0.5, 1.1))
	# على الرصيف المقابل: شجرة، وأحياناً حاوية نفايات.
	var across := center + outward * (float(tile.half) + reach * _rng.randf_range(0.3, 0.75)) - right * side * (lateral - 0.25)
	if not network.is_major(tile.arms[arm].profile) and _rng.randf() < 0.7:
		var tree_height := _rng.randf_range(4.2, 5.6)
		var tree_turn := _rng.randf() * TAU
		# تاج الشجرة يحجب شاخصة قريبة منه: لا تُزرع عندها.
		if _posts.is_free(_flat(across, KERB_HEIGHT), TREE_CLEAR_OF_SIGN):
			WorldProps.add_tree(_foliage, _flat(across, KERB_HEIGHT), tree_height, tree_turn)
			walk_obstacles.add_post(across, 0.25, "tree")
	# عند حد الخريطة حاجز على الرصيف في هذا الموضع: لا حاوية فيه.
	if _rng.randf() < 0.3 and not (tile.arms[arm]["in"][0] as LaneSegment).is_entry:
		var bin_at := center + outward * (float(tile.half) + reach * 0.9) + right * side * (lateral - 0.35)
		WorldProps.add_bin(_detail, _pose(bin_at, right, KERB_HEIGHT))
		walk_obstacles.add_box(bin_at, right, Vector2(0.63, 0.43), "bin")


## سور على الحافة الخارجية للرصيف في الجانبين: البيوت العراقية خلف أسوارها، والمحلات أمامها حاجز منخفض.
## يغلق الأرض بين المباني، فلا تخرج السيارة من الشارع إلى ما وراء الرصيف.
func _build_boundary(tile: Dictionary, arm: String, outward: Vector2, right: Vector2) -> void:
	var center: Vector2 = tile.center
	var profile: Dictionary = network.profiles[tile.arms[arm].profile]
	var lateral := float(profile.half_width) + float(profile.sidewalk) + BOUNDARY_THICKNESS * 0.5
	var frontage := _frontage(tile, arm)
	var shopfront := frontage == "shops" or frontage == "souq"
	var height := SHOP_BARRIER_HEIGHT if shopfront else HOUSE_WALL_HEIGHT
	var color := Color("b9b4a8") if shopfront else Color(HOUSE_COLORS[_rng.randi() % HOUSE_COLORS.size()]).darkened(0.06)
	if frontage == "open":
		# حاجز معدني على حافة الطريق الخارجي.
		height = GUARD_RAIL_HEIGHT
		color = GUARD_RAIL
	var far := network.tile_size * 0.5
	for side: float in [-1.0, 1.0]:
		# السور يبدأ من حافة رصيف الشارع المتقاطع في هذه الجهة، فيلتقي السوران عند الركن.
		var near: float = float(tile.half) + float(profile.sidewalk)
		for other: String in tile.arms:
			if (RoadNetwork.DIRS[other] as Vector2).is_equal_approx(right * side):
				var crossing: Dictionary = network.profiles[tile.arms[other].profile]
				near = float(crossing.half_width) + float(crossing.sidewalk)
		var length := far - near
		if length < 0.5:
			continue
		var middle := center + outward * (near + length * 0.5) + right * side * lateral
		var pose := _pose(middle, outward, height * 0.5)
		if _city != null and (tile.piece.get("bridge", false) or _city.lot_owner(tile.cell, right * side + outward) != ""):
			# على الجسر درابزين فوق الماء، وأمام معلم مفتوح سياج يُرى من خلاله (القرار 302). للسيارة جسم كالسور.
			_city.build_fence(middle, outward, length, tile.piece.get("bridge", false))
		elif frontage == "open":
			_solid.add_box(_pose(middle, outward, height - 0.16), Vector3(0.1, 0.32, length), color)
			var posts := maxi(int(length / 4.0), 1)
			for i in posts + 1:
				_solid.add_box(_pose(center + outward * (near + length * float(i) / posts) + right * side * lateral, outward, height * 0.5),
					Vector3(0.12, height, 0.12), color.darkened(0.2))
		else:
			_solid.add_building(pose, Vector3(BOUNDARY_THICKNESS, height, length), color,
				MeshBuilder.KIND_CONCRETE if shopfront else MeshBuilder.KIND_WALL)
			if not shopfront:
				_build_garden(center + outward * near + right * side * (lateral + GARDEN_SETBACK), outward, length)
		var collider := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(BOUNDARY_THICKNESS, maxf(height, 1.0), length)
		collider.shape = box
		collider.transform = pose
		_static_body.add_child(collider)


## حدائق البيوت خلف أسوارها: شجر ونخل يطل من فوق السور. عشوائيتها مستقلة حتى لا تغيّر ترتيب بقية الخريطة.
func _build_garden(from: Vector2, along: Vector2, length: float) -> void:
	var at := _green.randf_range(2.5, 6.0)
	while at < length - 2.0:
		var spot := _flat(from + along * at)
		if _green.randf() < 0.3:
			_foliage.add_palm(spot, _green.randf_range(4.2, 6.0))
		else:
			_foliage.add_tree(spot, _green.randf_range(3.6, 4.8), _green.randf() * TAU)
		at += _green.randf_range(8.0, 15.0)


func _line(from: Vector2, to: Vector2, width: float, color: Color) -> void:
	_paint.add_ground_line(from, to, width, PAINT_HEIGHT, MeshBuilder.surface(color, MeshBuilder.KIND_PAINT))


func _dashes(from: Vector2, to: Vector2) -> void:
	var along := to - from
	var length := along.length()
	var direction := along / length
	var at := 0.0
	while at + DASH <= length:
		_line(from + direction * at, from + direction * (at + DASH), 0.12, WHITE)
		at += DASH * 2.0


func _build_parked_cars(tile: Dictionary, arm: String, outward: Vector2, right: Vector2, lateral: float, reach: float, has_crossing: bool) -> void:
	# لا واقفة في ذراع فيه خط عبور: المشاة يقطعون الشارع هناك أيضاً بعيداً عن الخط، والواقفة تقف في طريقهم.
	if tile.piece.get("bumps", []).has(arm) or reach < 12.0 or has_crossing:
		return
	var center: Vector2 = tile.center
	var half: float = tile.half
	# الواقفة أبعد ما يسمح به الشارع عن التقاطع: اللعبة تعلّم ألّا يُوقف قربه، فلا تخالف سياراتها ما تعلّمه
	# ولا تحجب الرؤية عند خط التوقف (كانت على 6 أمتار منه في تسجيل 0.4.0).
	# في قطعة مستقيمة: قرب وسطها. وفي قطعة تقاطع أو منعطف: عند طرف ذراعها، حيث تلتقي بالقطعة المجاورة.
	var arms: Array = tile.piece.get("arms", {}).keys()
	var through := arms.size() == 2 and ((arms.has("n") and arms.has("s")) or (arms.has("e") and arms.has("w")))
	var nearest := 3.0 if through else maxf(reach - 3.4, 6.0)
	var farthest := 9.0 if through else reach - 2.5
	for side: float in [-1.0, 1.0]:
		if _rng.randf() > 0.62:
			continue
		var along := _rng.randf_range(nearest, farthest)
		var point := center + outward * (half + along) + right * side * lateral
		# السيارة الواقفة تتجه مع سير جهتها: جهة +right خارجة، وجهة -right داخلة.
		var facing := outward * side
		var model: String = PARKED_MODELS[_rng.randi() % PARKED_MODELS.size()]
		var color := Color(PARKED_COLORS[_rng.randi() % PARKED_COLORS.size()])
		var size := VehicleModels.size(model) if VehicleModels.has(model) else Vector3(1.72, 1.45, 4.3)
		var parked := WorldProps.parked_model(model, color, _pose(point, facing))
		if parked != null:
			add_child(parked)
		else:
			WorldProps.add_car(_detail, _pose(point, facing), size, color, "sedan", false)
		_parked_bodies.append({"position": point, "heading": facing, "half": Vector2(size.x * 0.5, size.z * 0.5), "speed": 0.0})
		_fx.add_shadow(_pose(point, facing, PAINT_HEIGHT + 0.01), Vector2(size.x + 0.7, size.z + 0.7))
		_add_solid_box(_pose(point, facing, 0.75), Vector3(size.x - 0.2, 1.3, size.z), color, false)


func _build_bump(bump: Dictionary) -> void:
	var across: Vector2 = bump.across
	var along := Vector2(across.y, -across.x)
	# مطب بلا علامة، بلون قريب من الإسفلت كما في الأحياء.
	_add_solid_box(_pose(bump.center, along, BUMP_HEIGHT * 0.5 - 0.01),
		Vector3(float(bump.half) * 2.0, BUMP_HEIGHT, 0.7), BUMP)


## قاعدة عمود الإشارة الضوئية لذراع: على رصيف يمين القادم، بعد خط التوقف بقليل.
func _signal_pole_base(tile: Dictionary, arm: String) -> Vector2:
	var outward: Vector2 = RoadNetwork.DIRS[arm]
	var profile: Dictionary = network.profiles[tile.arms[arm].profile]
	var lane: LaneSegment = tile.arms[arm]["in"][0]
	var back := lane.length - lane.stop_s + 0.6
	return (tile.center as Vector2) + outward * (float(tile.half) + back) \
		- RoadNetwork.right_of(outward) * (float(profile.half_width) + 0.7)


func _build_signal_poles(tile: Dictionary) -> void:
	for arm: String in tile.arms:
		var outward: Vector2 = RoadNetwork.DIRS[arm]
		var base := _signal_pole_base(tile, arm)
		_solid.add_box(_pose(base, outward, 1.9), Vector3(0.16, 3.8, 0.16), POLE)
		walk_obstacles.add_post(base, 0.08, "signal_pole")
		var housing := _pose(base, outward, 3.2)
		_solid.add_box(housing, Vector3(0.42, 1.3, 0.3), POLE)
		var slots: Array[Vector3] = []
		for row in 3:
			var slot := housing * Vector3(0, 0.4 - row * 0.4, 0.17)
			slots.append(slot)
			_solid.add_box(Transform3D(housing.basis, slot), Vector3(0.26, 0.26, 0.03), LAMP_OFF)
		var lamp := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.3, 0.3, 0.06)
		lamp.mesh = mesh
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lamp.material_override = material
		lamp.transform = Transform3D(housing.basis, slots[0])
		add_child(lamp)
		_signal_heads.append([tile.junction, arm, lamp, slots])


## كاميرا مراقبة على عمود: للإشارة الحمراء قبل خط التوقف، وللسرعة في منتصف القطعة.
## مجسّم فقط. من يرصد المخالفة فعلاً هو LawSession من بيانات الخريطة نفسها.
func _build_camera(camera: Dictionary) -> void:
	var at: Array = camera.get("cell", [])
	var tile: Dictionary = network.tiles.get(Vector2i(at[0], at[1]) if at.size() == 2 else Vector2i(-1, -1), {})
	if tile.is_empty():
		return
	var center: Vector2 = tile.center
	var half: float = tile.half
	var widest := 0.0
	for arm: String in tile.arms:
		widest = maxf(widest, float(network.profiles[tile.arms[arm].profile].half_width))
	for arm: String in tile.arms:
		var profile: Dictionary = network.profiles[tile.arms[arm].profile]
		if float(profile.half_width) < widest:
			continue
		var outward: Vector2 = RoadNetwork.DIRS[arm]
		var right := RoadNetwork.right_of(outward)
		var lane: LaneSegment = tile.arms[arm]["in"][0]
		var along := half + lane.length - lane.stop_s + 7.0 if camera.get("type", "") == "red_light" else lane.length * 0.5 + half
		var base := center + outward * along - right * (float(profile.half_width) + 0.9)
		_solid.add_box(_pose(base, outward, 2.5), Vector3(0.14, 5.0, 0.14), CAMERA_POLE)
		walk_obstacles.add_post(base, 0.07, "camera_pole")
		# الذراع تمتد فوق الرصيف نحو الطريق، والكاميرا تواجه القادمين.
		_solid.add_box(_pose(base + right * 0.6, outward, 4.9), Vector3(1.3, 0.1, 0.1), CAMERA_POLE)
		_solid.add_box(_pose(base + right * 1.2, outward, 4.72), Vector3(0.3, 0.26, 0.5), CAMERA_BODY)
		_solid.add_box(_pose(base + right * 1.2 + outward * 0.26, outward, 4.72), Vector3(0.16, 0.16, 0.04), POLE)
		_solid.add_box(_pose(base + right * 0.75 + outward * 0.1, outward, 4.72), Vector3(0.22, 0.22, 0.2), CAMERA_BODY)


func _update_signals() -> void:
	for head: Array in _signal_heads:
		var lights: SignalController = (head[0] as RoadJunction).lights
		var state := lights.state_for(head[1])
		var lamp: MeshInstance3D = head[2]
		var slots: Array[Vector3] = head[3]
		# الأحمر أعلى، ثم الأصفر، ثم الأخضر: الموضع يدل على الحالة لا اللون وحده.
		lamp.position = slots[SIGNAL_ROW[state]]
		(lamp.material_override as StandardMaterial3D).albedo_color = SIGNAL_COLORS[state]


## مبانٍ في أركان قطعة الطريق الأربعة. corridor: نصف عرض الممر الذي يشغله الطريق ورصيفه.
func _build_corner_lots(tile: Dictionary, corridor: float) -> void:
	var center: Vector2 = tile.center
	var lot := network.tile_size * 0.5 - corridor
	if lot < 6.0:
		if _city != null:
			# قطعة المدينة التي ينتقل فيها الشارع إلى الطريق الخارجي: لا مكان لمبانٍ، فالحاجز يغلق جهتيها (القرار 380).
			_build_open_sides(tile, corridor)
		return
	var on_main := false
	var open := false
	for arm: String in tile.arms:
		on_main = on_main or _frontage(tile, arm) == "shops"
		open = open or _frontage(tile, arm) == "open"
	if open:
		_build_open_sides(tile, corridor)
		return
	var storeys := _storeys(tile)
	var souq := false
	for arm: String in tile.arms:
		souq = souq or _frontage(tile, arm) == "souq"
	on_main = on_main or souq
	var offset := corridor + lot * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			# الواجهات المطلة على شارع: جهة كل ذراع موجود.
			var streets: Array[Vector2] = []
			if tile.arms.has("e" if sx < 0.0 else "w") or tile.arms.has("n") or tile.arms.has("s"):
				streets.append(Vector2(-sx, 0))
			if tile.arms.has("n" if sz < 0.0 else "s") or tile.arms.has("e") or tile.arms.has("w"):
				streets.append(Vector2(0, -sz))
			var lot_at := center + Vector2(sx * offset, sz * offset)
			# ركن يطل على معلم مفتوح (حديقة، جامعة، مستشفى، النهر): ساحته الأمامية بدل البيت (القرار 302).
			var owner := _city.lot_owner(tile.cell, Vector2(sx, sz)) if _city != null else ""
			if owner != "":
				_city.build_forecourt(lot_at, Vector2(lot, lot), owner, streets)
				continue
			_build_house(lot_at, lot - 1.2, on_main, streets, storeys, _frontage_of(tile))
	# الجهة التي بلا ذراع يسدّها صف مبانٍ بين الركنين، فلا تتسرب السيارة من الشارع إلى ما خلفه.
	for arm: String in RoadNetwork.DIRS:
		if tile.arms.has(arm):
			continue
		var outward: Vector2 = RoadNetwork.DIRS[arm]
		var at := center + outward * offset
		var size := Vector2(corridor * 2.0 - 1.5, lot - 1.2)
		if absf(outward.x) > 0.5:
			size = Vector2(size.y, size.x)
		var owner := _city.lot_owner(tile.cell, outward) if _city != null else ""
		if owner != "":
			var streets: Array[Vector2] = [-outward]
			_city.build_forecourt(at, size + Vector2(1.5, 1.2), owner, streets)
			continue
		_build_row(at, size, on_main, -outward, storeys, _frontage_of(tile))


## أعلى عدد طوابق تسمح به شوارع القطعة (storeys في مقطع الشارع)، أو صفر إن لم يحدده مقطع.
func _storeys(tile: Dictionary) -> Vector2i:
	var found := Vector2i.ZERO
	for arm: String in tile.arms:
		var range_of: Array = network.profiles[tile.arms[arm].profile].get("storeys", [])
		if range_of.size() == 2 and int(range_of[1]) > found.y:
			found = Vector2i(int(range_of[0]), int(range_of[1]))
	return found


## ما يحفّ أعرض شوارع القطعة (الذي تطل عليه مبانيها).
func _frontage_of(tile: Dictionary) -> String:
	var widest := -1.0
	var found := "houses"
	for arm: String in tile.arms:
		var profile: Dictionary = network.profiles[tile.arms[arm].profile]
		if float(profile.half_width) > widest or str(profile.get("frontage", "")) == "souq":
			widest = INF if str(profile.get("frontage", "")) == "souq" else float(profile.half_width)
			found = str(profile.get("frontage", "houses"))
	return found


## قطعة طريق خارجي: الجهات التي بلا ذراع يسدّها الحاجز المعدني نفسه، ولا مبانٍ حولها.
func _build_open_sides(tile: Dictionary, corridor: float) -> void:
	var center: Vector2 = tile.center
	for arm: String in RoadNetwork.DIRS:
		if tile.arms.has(arm):
			continue
		var outward: Vector2 = RoadNetwork.DIRS[arm]
		var lateral := corridor + BOUNDARY_THICKNESS * 0.5
		var length := corridor * 2.0
		var pose := _pose(center + outward * lateral, RoadNetwork.right_of(outward), GUARD_RAIL_HEIGHT * 0.5)
		_solid.add_box(_pose(center + outward * lateral, RoadNetwork.right_of(outward), GUARD_RAIL_HEIGHT - 0.16),
			Vector3(0.1, 0.32, length), GUARD_RAIL)
		var collider := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(BOUNDARY_THICKNESS, 1.0, length)
		collider.shape = box
		collider.transform = pose
		_static_body.add_child(collider)
		# حافة ترابية تكمل حافة الذراعين.
		var verge := corridor - float(tile.half)
		_solid.add_flat_quad(_pose(center + outward * (float(tile.half) + verge * 0.5), RoadNetwork.right_of(outward), 0.005),
			Vector2(verge, float(tile.half) * 2.0), VERGE)


func _build_blocks() -> void:
	for row in network.rows:
		for col in network.cols:
			var cell := Vector2i(row, col)
			if network.tiles.has(cell):
				continue
			if _build_block(cell):
				_flush_chunk("Block_%d_%d" % [row, col])


## يبني ما في قطعة بلا طريق. يعيد false إن لم يُبنَ فيها شيء الآن (المعلم يُبنى مرة واحدة على قطعه كلها).
func _build_block(cell: Vector2i) -> bool:
	var center := network.cell_center(cell)
	var kind := block_kind(cell)
	if _city != null and _city.build_block(cell, kind):
		return true
	if kind.begins_with("place:"):
		return false
	if kind == "school":
		_build_school(center)
		return true
	if kind == "open":
		_build_open_land(center)
		return true
	var quarter := network.tile_size * 0.25
	var storeys := Vector2i(5, 9) if kind == "towers" and _style == "city" else Vector2i.ZERO
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_build_house(center + Vector2(sx * quarter, sz * quarter), quarter * 2.0 - 3.0, kind == "towers", [], storeys)
	WorldProps.add_palm(_foliage, _detail, _flat(center), _rng.randf_range(5.0, 7.0))
	return true


## نوع القطعة التي بلا طريق من layout.blocks، أو المعتاد لطابع الخريطة. "" خارج الخريطة أو على طريق.
func block_kind(cell: Vector2i) -> String:
	if network.tiles.has(cell) or cell.x < 0 or cell.y < 0 or cell.x >= network.rows or cell.y >= network.cols:
		return ""
	var usual := "open" if _style == "open" else ("towers" if _style == "downtown" else "houses")
	return str(layout.get("blocks", {}).get("%d,%d" % [cell.x, cell.y], usual))


## خريطة كبيرة (layout.chunk_cells = 2): كل مربع من 2×2 قطعة شبكة واحدة لكل مادة، طرقاً ومبانيَ معاً.
## نصف نداءات الرسم أو أقل، والمجال الذي لا يُرسم يبقى معقولاً (القرار 210).
func _build_grouped(group: int) -> void:
	var groups: Dictionary = {}
	for row in network.rows:
		for col in network.cols:
			var key := Vector2i(row / group, col / group)
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(Vector2i(row, col))
	for key: Vector2i in groups:
		for cell: Vector2i in groups[key]:
			if network.tiles.has(cell):
				_build_road_tile(network.tiles[cell])
			else:
				_build_block(cell)
		_flush_chunk("Group_%d_%d" % [key.x, key.y])


## أرض مفتوحة على جانب الطريق الخارجي: نخيل متفرق، وأحياناً بيت مزرعة بعيد عن الطريق.
func _build_open_land(center: Vector2) -> void:
	var span := network.tile_size * 0.5 - 3.0
	for i in _rng.randi_range(1, 4):
		var at := center + Vector2(_rng.randf_range(-span, span), _rng.randf_range(-span, span))
		WorldProps.add_palm(_foliage, _detail, _flat(at), _rng.randf_range(4.5, 7.5))
	if _rng.randf() < 0.22:
		var at := center + Vector2(_rng.randf_range(-8.0, 8.0), _rng.randf_range(-6.0, 6.0))
		var size := Vector3(_rng.randf_range(7.0, 11.0), _rng.randf_range(3.4, 4.6), _rng.randf_range(6.0, 9.0))
		var color := _wall_color(true)
		_solid.add_building(Transform3D(Basis(), _flat(at, size.y * 0.5)), size, color, MeshBuilder.KIND_BRICK)
		_build_roof(at, size, color, false)


## storeys: أقل الطوابق وأكثرها (من مقطع الشارع، القرار 302)، أو صفر للمعتاد. frontage: ما يحفّ الشارع.
func _build_house(at: Vector2, lot: float, shop: bool, streets: Array[Vector2] = [], storeys := Vector2i.ZERO,
		frontage := "") -> void:
	var width := lot * _rng.randf_range(0.72, 0.95)
	var depth := lot * _rng.randf_range(0.72, 0.95)
	var height := 4.4 if shop else _rng.randf_range(3.6, 7.4)
	if shop and _style == "downtown":
		# عمارة فوق المحلات: من ثلاثة طوابق إلى ستة.
		height = 4.4 + 3.3 * _rng.randi_range(2, 5)
		width = lot * _rng.randf_range(0.86, 0.98)
		depth = lot * _rng.randf_range(0.86, 0.98)
	if storeys != Vector2i.ZERO:
		var floors := _rng.randi_range(storeys.x, storeys.y)
		height = (4.4 if shop else 3.4) + 3.2 * (floors - 1)
		width = lot * _rng.randf_range(0.9, 0.99)
		depth = lot * _rng.randf_range(0.86, 0.98)
		# في المدينة يقف البناء على حافة الرصيف: الواجهات متصلة كما في الشارع العراقي.
		for street in streets:
			at += street * ((width if absf(street.x) > 0.5 else depth) - lot) * -0.5 * (1.0 if lot > width else 0.0)
	var brick := not shop and _rng.randf() < 0.55
	var color := _wall_color(brick)
	if _city != null:
		color = _city.wall_color(brick, frontage)
	var size := Vector3(width, height, depth)
	_add_building(Transform3D(Basis(), _flat(at, height * 0.5)), size, color, shop, brick)
	_build_roof(at, size, color, shop)
	if _city != null:
		_city.dress_building(at, size, color, streets, shop, frontage)
	if shop:
		_build_shopfront(at, size, streets)
	else:
		if height > 6.3 and not streets.is_empty():
			_build_balcony(at, size, color, streets[_rng.randi() % streets.size()])
	if _rng.randf() < 0.25:
		WorldProps.add_palm(_foliage, _detail, _flat(at + Vector2(lot * 0.5, lot * 0.5)), _rng.randf_range(4.5, 6.5))


## صف مبانٍ متلاصقة بمقاس محدد (عرض على x، عمق على z). street: جهة الشارع الذي يطل عليه.
func _build_row(at: Vector2, size: Vector2, shop: bool, street: Vector2 = Vector2.ZERO, storeys := Vector2i.ZERO,
		frontage := "") -> void:
	var height := 4.4 if shop else _rng.randf_range(3.6, 6.4)
	if shop and _style == "downtown":
		height = 4.4 + 3.3 * _rng.randi_range(1, 4)
	if storeys != Vector2i.ZERO:
		height = (4.4 if shop else 3.4) + 3.2 * (_rng.randi_range(storeys.x, storeys.y) - 1)
	var brick := not shop and _rng.randf() < 0.55
	var color := _wall_color(brick)
	if _city != null:
		color = _city.wall_color(brick, frontage)
	var box := Vector3(size.x, height, size.y)
	_add_building(Transform3D(Basis(), _flat(at, height * 0.5)), box, color, shop, brick)
	_build_roof(at, box, color, shop)
	var streets: Array[Vector2] = []
	if street != Vector2.ZERO:
		streets.append(street)
	if _city != null:
		_city.dress_building(at, box, color, streets, shop, frontage)
	if shop:
		_build_shopfront(at, box, streets)


## لون جدار مع فرق صغير بين بيت وآخر.
func _wall_color(brick: bool) -> Color:
	var palette: Array = BRICK_COLORS if brick else HOUSE_COLORS
	var color := Color(str(palette[_rng.randi() % palette.size()]))
	return color.lightened(_rng.randf_range(0.0, 0.07)).darkened(_rng.randf_range(0.0, 0.07))


## السطح: إفريز، سياج، وما على سطوح البيوت: بيتونة الدرج، خزان ماء، طبق استقبال.
func _build_roof(at: Vector2, size: Vector3, color: Color, shop: bool) -> void:
	var top := size.y
	var trim := MeshBuilder.surface(color.darkened(0.1), MeshBuilder.KIND_CONCRETE)
	_solid.add_box(Transform3D(Basis(), _flat(at, top + 0.07)), Vector3(size.x + 0.32, 0.14, size.z + 0.32), trim)
	var rail := 0.45 if shop else 0.9
	var wall := MeshBuilder.surface(color.darkened(0.04), MeshBuilder.KIND_CONCRETE)
	for side: float in [-1.0, 1.0]:
		_detail.add_box(Transform3D(Basis(), _flat(at + Vector2(side * (size.x * 0.5 - 0.1), 0), top + 0.14 + rail * 0.5)),
			Vector3(0.2, rail, size.z), wall)
		_detail.add_box(Transform3D(Basis(), _flat(at + Vector2(0, side * (size.z * 0.5 - 0.1)), top + 0.14 + rail * 0.5)),
			Vector3(size.x - 0.4, rail, 0.2), wall)
	if shop:
		return
	var roof := top + 0.14
	if size.x > 6.0 and size.z > 6.0 and _rng.randf() < 0.6:
		var corner := Vector2(size.x * 0.5 - ROOF_ROOM.x * 0.5 - 0.5, size.z * 0.5 - ROOF_ROOM.z * 0.5 - 0.5)
		corner *= Vector2(1.0 if _rng.randf() < 0.5 else -1.0, 1.0 if _rng.randf() < 0.5 else -1.0)
		_detail.add_building(Transform3D(Basis(), _flat(at + corner, roof + ROOF_ROOM.y * 0.5)), ROOF_ROOM, color.darkened(0.05), MeshBuilder.KIND_FACADE)
		_detail.add_box(Transform3D(Basis(), _flat(at + corner, roof + ROOF_ROOM.y + 0.06)), ROOF_ROOM * Vector3(1.1, 0.0, 1.1) + Vector3(0, 0.12, 0), trim)
	if _rng.randf() < 0.65:
		WorldProps.add_water_tank(_detail, _flat(at + Vector2(-size.x * 0.22, -size.z * 0.2), roof + 0.25))
		_detail.add_box(Transform3D(Basis(), _flat(at + Vector2(-size.x * 0.22, -size.z * 0.2), roof + 0.13)), Vector3(1.3, 0.25, 1.3), POLE)
	if _rng.randf() < 0.7:
		WorldProps.add_dish(_detail, _flat(at + Vector2(size.x * 0.18, -size.z * 0.3), roof), _rng.randf() * TAU)


## شرفة فوق مدخل البيت في الطابق الأول، بسياج.
func _build_balcony(at: Vector2, size: Vector3, color: Color, street: Vector2) -> void:
	var floors := maxf(1.0, floorf(size.y / 3.1))
	var level := size.y / floors
	var out := (size.x if absf(street.x) > 0.5 else size.z) * 0.5
	var deep := 1.1
	var wide := 3.2
	var middle := at + street * (out + deep * 0.5)
	var slab := MeshBuilder.surface(color.darkened(0.12), MeshBuilder.KIND_CONCRETE)
	var wall := MeshBuilder.surface(color.lightened(0.05), MeshBuilder.KIND_CONCRETE)
	_solid.add_box(_pose(middle, street, level - 0.07), Vector3(wide, 0.16, deep), slab)
	_solid.add_box(_pose(at + street * (out + deep - 0.05), street, level + 0.5), Vector3(wide, 0.9, 0.1), wall)
	var along := Vector2(street.y, -street.x)
	for side: float in [-1.0, 1.0]:
		_solid.add_box(_pose(middle + along * side * (wide * 0.5 - 0.05), street, level + 0.5), Vector3(0.1, 0.9, deep), wall)


## واجهة المحل: مظلة قماش مخططة على جهة الشارع، ولوحة باسم المحل فوق كل فتحة.
func _build_shopfront(at: Vector2, size: Vector3, streets: Array[Vector2]) -> void:
	var awning := MeshBuilder.surface(Color(AWNING_COLORS[_rng.randi() % AWNING_COLORS.size()]), MeshBuilder.KIND_AWNING)
	for street in streets:
		var facing_z := absf(street.y) > 0.5
		var wide := size.x if facing_z else size.z
		var out := (size.z if facing_z else size.x) * 0.5
		var along := Vector2(street.y, -street.x)
		# المظلة مائلة إلى الأسفل نحو الشارع.
		var tilt := _pose(at + street * (out + 0.65), street, 3.02) * Transform3D(Basis(Vector3.RIGHT, 0.24), Vector3.ZERO)
		_solid.add_box(tilt, Vector3(wide, 0.06, 1.4), awning)
		var columns := maxi(1, int(floorf(wide / 2.6)))
		var cell := wide / columns
		for i in columns:
			var offset := (i + 0.5) * cell - wide * 0.5
			var width := minf(cell - 0.45, 2.5)
			var board := Vector2(width, minf(width / SignAtlas.ASPECT, 0.86))
			var point := at + street * (out + 0.09) + along * offset
			_solid.add_box(_pose(at + street * (out + 0.04) + along * offset, street, 3.9), Vector3(board.x + 0.12, board.y + 0.12, 0.08), POLE)
			_signs.add_sign(_pose(point, street, 3.9), board, _sign_index)
			_sign_index += 1


func _build_school(center: Vector2) -> void:
	var size := network.tile_size
	_add_building(Transform3D(Basis(), _flat(center + Vector2(0, size * 0.18), 4.0)),
		Vector3(size * 0.7, 8.0, size * 0.28), SCHOOL)
	_solid.add_box(Transform3D(Basis(), _flat(center + Vector2(0, size * 0.18), 8.2)),
		Vector3(size * 0.72, 0.4, size * 0.3), SCHOOL.darkened(0.15))
	# سور الساحة.
	var wall := size * 0.5 - 2.0
	for side: float in [-1.0, 1.0]:
		_add_solid_box(Transform3D(Basis(), _flat(center + Vector2(side * wall, 0), 1.0)), Vector3(0.3, 2.0, wall * 2.0), SCHOOL.darkened(0.08))
		_add_solid_box(Transform3D(Basis(), _flat(center + Vector2(0, side * wall), 1.0)), Vector3(wall * 2.0, 2.0, 0.3), SCHOOL.darkened(0.08))
	WorldProps.add_palm(_foliage, _detail, _flat(center + Vector2(-8, -8)), 6.0)
	WorldProps.add_palm(_foliage, _detail, _flat(center + Vector2(8, -8)), 5.5)
	# شاخصة الأطفال تُزرع على رصيف شارع المدرسة (_build_traffic_signs)، لا هنا: أركان المدرسة خلف البيوت.
