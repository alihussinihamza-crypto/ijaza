extends GutTest
## الصوت في جلسة حقيقية: المحرك من المفتاح إلى الإطفاء، الحلقات تتبع الدورات والحِمل، الساحة بلا شارع،
## والموسيقى: تُسمع في القائمة، تخفت في القيادة، وتعود دون أن تبدأ من أولها (القراران 170 و 171).

const SESSION_SCENE := "res://scenes/world/driving_session.tscn"
const STEP := 1.0 / 60.0

var _session: DrivingSession
var _audio: CarAudio
var _saved: Dictionary = {}
var _saved_record_path := ""


func before_all() -> void:
	_saved_record_path = DriverRecord.save_path
	DriverRecord.save_path = "user://test_sound_yard_record.json"
	for key: String in GameSettings.DEFAULTS:
		_saved[key] = GameSettings.value(key)


func before_each() -> void:
	for key: String in GameSettings.DEFAULTS:
		SaveSystem.set_setting(key, GameSettings.DEFAULTS[key])


func after_all() -> void:
	if FileAccess.file_exists(DriverRecord.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DriverRecord.save_path))
	DriverRecord.save_path = _saved_record_path
	for key: String in _saved:
		SaveSystem.set_setting(key, _saved[key])
	AudioMix.apply_settings()


func _open_session() -> void:
	_session = load(SESSION_SCENE).instantiate()
	add_child_autofree(_session)
	for i in 10:
		await get_tree().physics_frame
	_audio = _session.audio
	# خطوات معلومة الطول: الاختبار يقود الصوت بنفسه.
	_audio.set_process(false)


func _run(seconds: float) -> void:
	for i in int(seconds / STEP):
		_audio.update(STEP)


func _audible_engine_layers() -> Array[int]:
	var heard: Array[int] = []
	var voices := _audio.engine_voices()
	var layers := voices.size() / 2
	for i in layers:
		if voices[i].gain > 0.01:
			heard.append(i)
	return heard


func test_engine_starts_with_the_key_follows_rpm_and_stops() -> void:
	await _open_session()
	_run(0.5)
	assert_true(_audible_engine_layers().is_empty(), "no engine before the key")
	for voice: CarAudio.Voice in _audio.engine_voices():
		assert_false(voice.player.playing, "silent layers are not playing")

	_session.toggle_engine()
	assert_true(_session.car.drivetrain.engine_running)
	_run(0.2)
	assert_true(_audible_engine_layers().is_empty(), "the starter turns the engine before it catches")
	_run(2.0)
	assert_eq(_audible_engine_layers(), [0] as Array[int], "at idle only the idle loop plays")
	var idle_voice: CarAudio.Voice = _audio.engine_voices()[0]
	assert_true(idle_voice.player.playing)
	assert_between(idle_voice.player.pitch_scale, 0.77, 1.3)

	# حدّة كل حلقة مسموعة في حدود 30% عند أي دورات، وطبقتا الحِمل والأساس تبدآن معاً.
	for rpm: float in [900.0, 1400.0, 2000.0, 3000.0, 4300.0, 6200.0]:
		_audio.set_engine_state(rpm, 1.0, 1.0)
		for i in 12:
			for voice: CarAudio.Voice in _audio.engine_voices():
				voice.run(STEP)
		var voices := _audio.engine_voices()
		var layers := voices.size() / 2
		var heard := 0
		for i in layers:
			if voices[i].target > 0.0001:
				heard += 1
				assert_between(voices[i].player.pitch_scale, 1.0 / 1.3 - 0.001, 1.3 + 0.001, "%d rpm" % rpm)
				assert_eq(voices[i].player.playing, voices[i + layers].player.playing, "base and load start together")
		assert_between(heard, 1, 2, "%d rpm" % rpm)

	_session.toggle_engine()
	assert_false(_session.car.drivetrain.engine_running)
	for i in 90:
		await get_tree().physics_frame
		_audio.update(STEP)
	assert_true(_audible_engine_layers().is_empty(), "the engine falls silent as it spins down")
	for voice: CarAudio.Voice in _audio.engine_voices():
		assert_false(voice.player.playing)


func test_throttle_brings_in_the_load_layer_and_lifting_off_removes_it() -> void:
	await _open_session()
	_session.toggle_engine()
	_run(2.0)
	var load_voice: CarAudio.Voice = _audio.engine_voices()[_audio.engine_voices().size() / 2]
	var idle_db := load_voice.level_db
	_session.car.input.throttle = 1.0
	_run(0.4)
	assert_gt(load_voice.level_db, idle_db + 20.0, "pressing the throttle adds the on-load layer")
	_session.car.input.throttle = 0.0
	_run(1.0)
	var base_voice: CarAudio.Voice = _audio.engine_voices()[0]
	assert_lt(load_voice.level_db, base_voice.level_db - 30.0, "lifting off takes it away")


func test_volume_changes_are_smooth_not_steps() -> void:
	await _open_session()
	_session.toggle_engine()
	_run(2.0)
	var voice: CarAudio.Voice = _audio.engine_voices()[0]
	var before := voice.player.volume_db
	_audio.set_engine_state(2400.0, 1.0, 1.0)
	voice.run(STEP)
	# الهدف صار صفراً لهذه الحلقة، والإطار الواحد لا يُسقطها أكثر من بضعة ديسيبلات.
	assert_gt(voice.player.volume_db, before - 6.0, "no click: one frame moves the level a little")


func test_the_yard_has_no_street_and_the_horn_and_indicator_sound() -> void:
	await _open_session()
	_run(3.0)
	assert_false(_audio.street_voice().player.playing, "the training yard is quiet")
	_session.car.controls.horn = true
	_run(0.1)
	var horn: CarAudio.Voice = _audio.voices()[_audio.voices().size() - 1]
	assert_true(horn.player.playing)
	_session.car.controls.horn = false
	_run(0.5)
	assert_false(horn.player.playing, "the horn fades out and stops")


func test_street_plays_softly_when_the_session_says_so() -> void:
	await _open_session()
	_audio.set_surroundings(false, 1.0, 0.0)
	_run(4.0)
	var street := _audio.street_voice()
	assert_true(street.player.playing)
	assert_gt(street.gain, 0.9, "swells in over seconds, then stays")
	var day := street.player.volume_db
	_audio.set_surroundings(false, 1.0, 1.0)
	_run(0.1)
	assert_lt(street.player.volume_db, day - 5.0, "quieter at night")
	_audio.set_surroundings(false, 0.0, 0.0)
	_run(10.0)
	assert_false(street.player.playing)


func test_music_plays_in_the_menu_fades_out_for_a_drive_and_comes_back() -> void:
	if not MusicPlayer.available():
		pending("the owner's music is not on this machine (assets/audio/music/ is not in the public repo)")
		return
	var menu := Control.new()
	add_child_autofree(menu)
	var drive := DrivingSession.new()
	autofree(drive)
	var player := MusicPlayer.player()
	var starts := MusicPlayer.starts
	for i in 200:
		MusicPlayer.update(STEP, menu)
	assert_true(player.playing, "music in the menu")
	assert_gt(MusicPlayer.gain, 0.9)
	var first_starts := MusicPlayer.starts
	assert_lte(first_starts, starts + 1)
	for i in 100:
		MusicPlayer.update(STEP, drive)
	assert_almost_eq(MusicPlayer.gain, 0.0, 0.001, "faded out for the drive")
	assert_true(player.stream_paused, "paused, not stopped: it carries on where it was")
	for i in 30:
		MusicPlayer.update(STEP, menu)
	assert_false(player.stream_paused)
	assert_between(MusicPlayer.gain, 0.1, 0.5, "fading back in")
	assert_eq(MusicPlayer.starts, first_starts, "back in the menu it does not start over")
	MusicPlayer.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_true(player.stream_paused, "silent while the app is in the background")
	MusicPlayer.update(STEP, menu)
	assert_true(player.stream_paused)
	MusicPlayer.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	MusicPlayer.update(STEP, menu)
	assert_false(player.stream_paused)
	GameSettings.set_value(AudioMix.MUSIC_SETTING, 0.0)
	for i in 100:
		MusicPlayer.update(STEP, menu)
	assert_true(player.stream_paused, "music turned off by the player")


func test_missing_music_is_silent_not_an_error() -> void:
	# بلا الملف (جهاز بناء جديد) لا شيء يُشغَّل ولا خطأ. ومعه: الملف يحمل الحلقة.
	if MusicPlayer.available():
		assert_true((MusicPlayer.player().stream as AudioStreamOggVorbis).loop, "the theme loops")
		assert_eq(MusicPlayer.player().bus, AudioMix.MUSIC_BUS)
	else:
		MusicPlayer.update(STEP, null)
		assert_false(MusicPlayer.player().playing)
		assert_null(MusicPlayer.load_theme())
