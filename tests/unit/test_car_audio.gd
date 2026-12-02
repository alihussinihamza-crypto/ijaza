extends GutTest
## أصوات القيادة المولَّدة (tools/make_audio.py) ومنطق مزج المحرك (EngineSound) والمستويات.
## قياس الملفات نفسها (قص، التحام، طيف) في tools/check_audio.py، ويناديه tools/build.sh.

var _engine: EngineSound


func before_each() -> void:
	_engine = EngineSound.new(AudioMix.doc())


func test_every_generated_sound_loads_and_loops_where_it_should() -> void:
	var doc := AudioMix.doc()
	assert_false(doc.is_empty(), "data/audio.json is read by ContentDB")
	for sound_id: String in doc.get("sounds", {}):
		var info: Dictionary = doc.sounds[sound_id]
		var stream := AudioMix.sound(sound_id)
		assert_not_null(stream, sound_id)
		if stream == null:
			continue
		if bool(info.loop):
			assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, sound_id)
			assert_eq(stream.loop_begin, 0, sound_id + ": the whole file is the loop, no crossfade")
		else:
			assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, sound_id + " plays once")
		assert_almost_eq(stream.get_length(), float(info.seconds), 0.01, sound_id)


func test_engine_loops_hold_a_whole_number_of_engine_cycles() -> void:
	var layers: Array = AudioMix.doc().engine.layers
	assert_eq(layers.size(), 6, "six engine speeds")
	for layer: Dictionary in layers:
		var frames := int(layer.cycle_samples) * int(layer.cycles)
		for kind: String in ["base", "load"]:
			var stream := AudioMix.stream(str(layer[kind].file), true, frames)
			assert_not_null(stream)
			assert_eq(stream.loop_end, frames, "%s loops on a cycle boundary" % layer[kind].file)
			assert_almost_eq(stream.get_length() * stream.mix_rate, float(frames), 1.0)
		# أربع أسطوانات بأربعة أشواط: الدورة الكاملة دورتان للعمود.
		assert_almost_eq(float(layer.rpm), float(layer.rate) * 120.0 / float(layer.cycle_samples), 0.01)


func test_crossfade_keeps_power_and_uses_at_most_two_neighbours() -> void:
	var rpm := 450.0
	while rpm <= 7000.0:
		var weights := _engine.weights(rpm)
		var power := 0.0
		var used := 0
		for w: float in weights:
			power += w * w
			if w > 0.0001:
				used += 1
		assert_almost_eq(power, 1.0, 0.001, "equal-power crossfade at %d rpm" % rpm)
		assert_between(used, 1, 2, "%d rpm" % rpm)
		rpm += 7.0


func test_no_audible_layer_is_pitched_beyond_thirty_percent() -> void:
	var lowest := _engine.layer_rpm[0] / 1.3
	var highest := _engine.layer_rpm[_engine.layer_count() - 1] * 1.3
	assert_lt(lowest, 650.0, "idle (750 to 800 rpm) is covered")
	assert_gt(highest, 6400.0, "the highest redline is covered")
	var rpm := lowest
	while rpm <= highest:
		var weights := _engine.weights(rpm)
		for i in weights.size():
			if weights[i] > 0.0001:
				var stretch := rpm / _engine.layer_rpm[i]
				assert_between(stretch, 1.0 / 1.3 - 0.0001, 1.3 + 0.0001, "layer %d at %d rpm" % [i, rpm])
				assert_almost_eq(_engine.pitch(i, rpm), stretch, 0.0001)
		rpm += 5.0
	# خارج المجال: الحدّة تقف عند حدّها ولا تمدّ الحلقة أكثر.
	assert_almost_eq(_engine.pitch(_engine.layer_count() - 1, 9000.0), 1.3, 0.0001)
	assert_almost_eq(_engine.pitch(0, 100.0), 1.0 / 1.3, 0.0001)


func test_crossfade_has_no_jumps() -> void:
	var previous := _engine.weights(600.0)
	var rpm := 600.0
	while rpm < 6800.0:
		rpm += 2.0
		var weights := _engine.weights(rpm)
		for i in weights.size():
			assert_lt(absf(weights[i] - previous[i]), 0.05, "smooth at %d rpm" % rpm)
		previous = weights


func test_engine_gets_louder_with_rpm_and_lifting_off_is_quieter() -> void:
	assert_gt(_engine.base_level_db(4000.0, 1.0), _engine.base_level_db(800.0, 0.0) + 4.0)
	assert_lt(_engine.base_level_db(3000.0, 0.0), _engine.base_level_db(3000.0, 1.0) - 2.0, "overrun is quieter")
	assert_almost_eq(_engine.base_level_db(800.0, 0.0), _engine.base_level_db(800.0, 1.0), 0.01, "idle has no overrun")
	assert_lt(_engine.load_level_db(3000.0, 0.0), -60.0, "no throttle, no load layer")
	assert_gt(_engine.load_level_db(3000.0, 1.0), _engine.load_level_db(3000.0, 0.3) + 3.0)
	assert_almost_eq(EngineSound.spin_gain(0.0), 0.0, 0.0001)
	assert_almost_eq(EngineSound.spin_gain(800.0), 1.0, 0.0001)


func test_street_ambience_sits_far_below_the_engine() -> void:
	var idle := _engine.base_level_db(800.0, 0.0)
	var downtown := CarAudio.street_level_db(1.0, 0.0)
	assert_gt(idle - downtown, 20.0, "downtown by day is at least 20 dB under the idling engine")
	assert_lt(CarAudio.street_level_db(0.55, 0.0), downtown - 4.0, "the residential district is quieter")
	assert_lt(CarAudio.street_level_db(1.0, 1.0), downtown - 5.0, "night is quieter")


func test_volume_steps_cycle_through_off() -> void:
	assert_eq(AudioMix.next_level(1.0), 0.5)
	assert_eq(AudioMix.next_level(0.5), 0.25)
	assert_eq(AudioMix.next_level(0.25), 0.0)
	assert_eq(AudioMix.next_level(0.0), 1.0)
	assert_eq(AudioMix.next_level(0.33), 0.5, "an unknown value starts the cycle again")


func test_settings_drive_the_music_and_effects_buses() -> void:
	var saved_music: Variant = GameSettings.value(AudioMix.MUSIC_SETTING)
	var saved_effects: Variant = GameSettings.value(AudioMix.EFFECTS_SETTING)
	assert_eq(GameSettings.DEFAULTS[AudioMix.MUSIC_SETTING], 1.0)
	assert_eq(GameSettings.DEFAULTS[AudioMix.EFFECTS_SETTING], 1.0)
	GameSettings.set_value(AudioMix.MUSIC_SETTING, 0.25)
	GameSettings.set_value(AudioMix.EFFECTS_SETTING, 0.0)
	var music := AudioServer.get_bus_index(AudioMix.MUSIC_BUS)
	var effects := AudioServer.get_bus_index(AudioMix.EFFECTS_BUS)
	assert_gt(music, 0)
	assert_gt(effects, 0)
	assert_almost_eq(AudioServer.get_bus_volume_db(music), -12.04, 0.1)
	assert_false(AudioServer.is_bus_mute(music))
	assert_true(AudioServer.is_bus_mute(effects), "effects at 0 are muted")
	assert_eq(AudioServer.get_bus_send(music), &"Master")
	GameSettings.cycle(AudioMix.EFFECTS_SETTING, AudioMix.VOLUME_LEVELS)
	assert_false(AudioServer.is_bus_mute(effects))
	assert_almost_eq(AudioServer.get_bus_volume_db(effects), 0.0, 0.01)
	GameSettings.set_value(AudioMix.MUSIC_SETTING, saved_music)
	GameSettings.set_value(AudioMix.EFFECTS_SETTING, saved_effects)


func test_volume_text_reads_percent_or_off() -> void:
	assert_eq(DrivingHud.volume_text(0.5), "50%")
	assert_eq(DrivingHud.volume_text(1.0), "100%")
	assert_eq(DrivingHud.volume_text(0.0), TranslationServer.translate("STATE_OFF"))
	for key: String in ["MENU_SOUND", "SETTING_MUSIC", "SETTING_EFFECTS"]:
		assert_ne(tr(key), key, key + " is translated")


func test_law_sounds_still_build_from_code() -> void:
	assert_eq(LawAudio.make_siren_loop().loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_eq(LawAudio.make_shutter().loop_mode, AudioStreamWAV.LOOP_DISABLED)
