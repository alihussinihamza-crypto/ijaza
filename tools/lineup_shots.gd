extends SceneTree
## صفّ المشاة أو المركبات في لقطة من الأمام ومن الخلف، للنظر في نموذج جديد قبل قبوله (CLAUDE.md).
## اللقطات في build/lineup/ (خارج المستودع).
##
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --resolution 1600x720 \
##       --position 0,0 -s tools/lineup_shots.gd -- people
##   ... -s tools/lineup_shots.gd -- cars
##
## يُشغَّل بـ -s فلا يذكر أصناف المشروع بأسمائها: وصول ديناميكي فقط.

const OUT := "res://build/lineup/"


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _shot(file: String) -> void:
	var hud := root.get_node_or_null("PerfHud") as CanvasLayer
	if hud != null:
		hud.visible = false
	await _frames(3)
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(OUT + file)
	root.get_texture().get_image().save_png(path)
	print("lineup shot ", path)


func _stage() -> Node3D:
	var stage := Node3D.new()
	root.add_child(stage)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color("5d5a55")
	asphalt.roughness = 0.95
	ground.material_override = asphalt
	stage.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	stage.add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("b9c9d6")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c8ccd2")
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)
	return stage


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _frames(2)
	var what := "people" if "cars" not in OS.get_cmdline_user_args() else "cars"
	var stage := _stage()
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.current = true
	camera.fov = 40.0
	if what == "people":
		var models: Variant = load("res://scripts/world/people_models.gd")
		var records: Array = models.records()
		var per_row := 10
		for index in records.size():
			var person: Node3D = models.instance(records[index])
			stage.add_child(person)
			var row := index / per_row
			person.position = Vector3((index % per_row - per_row * 0.5 + 0.5) * 0.85, 0, -row * 2.2)
			var player := person.find_child("Player", true, false) as AnimationPlayer
			player.play("walk" if index % 2 == 0 else "idle")
			player.seek(0.3, true)
			player.pause()
		var rows := (records.size() + per_row - 1) / per_row
		for side: Array in [["front", 1.0], ["back", -1.0]]:
			var middle := Vector3(0, 1.0, -(rows - 1) * 1.1)
			camera.position = middle + Vector3(0, 1.6, float(side[1]) * (rows * 1.1 + 6.0))
			camera.look_at(middle + Vector3(0, -0.2, 0))
			await _shot("people_%s.png" % side[0])
	else:
		var vehicles: Variant = load("res://scripts/world/vehicle_models.gd")
		var ids: Array = root.get_node("ContentDB").call("get_doc", "vehicle_models").get("models", {}).keys()
		# -- cars <id> <id> ...: only these models.
		var wanted := OS.get_cmdline_user_args().slice(1)
		if not wanted.is_empty():
			ids = ids.filter(func(id: String) -> bool: return id in wanted)
		var paints := [Color("ecece8"), Color("b9bdc3"), Color("1d1f23"), Color("6a221e"), Color("22314f"), Color("b5a68a")]
		var per_row := 4
		for index in ids.size():
			var id: String = ids[index]
			if not vehicles.has(id):
				continue
			var car: MeshInstance3D = vehicles.instance(id, paints[index % paints.size()])
			stage.add_child(car)
			var row := index / per_row
			car.position = Vector3((index % per_row - per_row * 0.5 + 0.5) * 3.4, 0, -row * 8.0)
		var rows := (ids.size() + per_row - 1) / per_row
		for side: Array in [["front", 1.0], ["back", -1.0]]:
			var middle := Vector3(0, 0.8, -(rows - 1) * 4.0)
			camera.position = middle + Vector3(3.0 * float(side[1]), 3.5 + rows * 1.5, float(side[1]) * (rows * 4.0 + 9.0))
			camera.look_at(middle)
			await _shot("cars_%s.png" % side[0])
	quit()
