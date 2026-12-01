class_name OfficerPortrait
extends TextureRect
## رجل المرور حيّاً في الواجهة (القائمة، الأكاديمية، الاختبار): نافذة ثلاثية صغيرة خاصة به تُرسم ما دام ظاهراً.
## play(): walk, idle, talk, write, wave, point. بلا نموذج يبقى مخفياً.

const VIEW := Vector2i(360, 480)

var player: AnimationPlayer
var _view: SubViewport
## framing: "bust" (الصدر والرأس) أو "full" (الجسم كله).
var _framing := "bust"
var _first := "wave"
var _turn := 0


func _init(framing: String = "bust", first_motion: String = "wave") -> void:
	_framing = framing
	_first = first_motion
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED


func _ready() -> void:
	var record := PeopleModels.staff("officer")
	if record.is_empty():
		visible = false
		return
	_view = SubViewport.new()
	_view.size = VIEW
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_2X
	add_child(_view)
	var person := PeopleModels.instance(record)
	_view.add_child(person)
	for node in person.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).visibility_range_end = 0.0
		(node as MeshInstance3D).lod_bias = 4.0
	player = person.find_child("Player", true, false) as AnimationPlayer
	player.play("idle")
	var eye := Camera3D.new()
	_view.add_child(eye)
	if _framing == "full":
		eye.fov = 34.0
		eye.look_at_from_position(Vector3(0.2, 1.05, 3.6), Vector3(0, 0.98, 0), Vector3.UP)
	else:
		eye.fov = 26.0
		eye.look_at_from_position(Vector3(0.12, 1.5, 2.25), Vector3(0, 1.42, 0), Vector3.UP)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, 28, 0)
	sun.light_energy = 1.15
	_view.add_child(sun)
	var air := Environment.new()
	air.background_mode = Environment.BG_CLEAR_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("c9d2e0")
	air.ambient_light_energy = 0.75
	var world := WorldEnvironment.new()
	world.environment = air
	_view.add_child(world)
	texture = _view.get_texture()
	visibility_changed.connect(_sync)
	_sync()
	play(_first)


## حركة واحدة ثم عودة إلى الوقوف (الحديث والكتابة تتكرر حتى تُطلب غيرها).
func play(motion: String) -> void:
	if player == null or not player.has_animation(motion):
		return
	player.play(motion, 0.3)
	_turn += 1
	if motion in ["wave", "point"] and is_inside_tree():
		# الحركات مكررة الطبع: التلويح والإشارة مرة واحدة ثم يعود إلى وقفته.
		var mine := _turn
		var once := minf(player.get_animation(motion).length, 3.0)
		get_tree().create_timer(once).timeout.connect(func() -> void:
			if mine == _turn and is_instance_valid(player):
				player.play("idle", 0.4))


func _process(_delta: float) -> void:
	_sync()


## يُرسم ويتحرك فقط وهو ظاهر على الشاشة فعلاً (لا حين يُمرَّر بعيداً في صفحة طويلة أو تُغلق شاشته).
func _sync() -> void:
	if _view == null:
		return
	var showing := is_visible_in_tree() and get_global_rect().intersects(get_viewport_rect())
	var mode := SubViewport.UPDATE_ALWAYS if showing else SubViewport.UPDATE_DISABLED
	if _view.render_target_update_mode != mode:
		_view.render_target_update_mode = mode
	if player != null:
		player.active = showing
