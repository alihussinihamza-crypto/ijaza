class_name LawAudio
extends Node
## أصوات المحاسبة المؤقتة، مولَّدة بالكود: صفارة الدورية، رنين الهاتف، وطقّة الكاميرا.
## تُستبدل بتسجيلات حقيقية في المرحلة 5.

var law: LawSession

var _siren := AudioStreamPlayer.new()
var _ring := AudioStreamPlayer.new()
var _shutter := AudioStreamPlayer.new()


func setup(law_session: LawSession) -> void:
	law = law_session
	name = "LawAudio"
	_siren.stream = make_siren_loop()
	_siren.volume_db = -17.0
	_ring.stream = make_ring_loop()
	_ring.volume_db = -9.0
	_shutter.stream = make_shutter()
	# طقّة الكاميرا ضجيج أبيض قصير: كانت -6 dB فتعلو قمتها على المحرك كله (القرار 170).
	_shutter.volume_db = -13.0
	AudioMix.ensure_buses()
	for player: AudioStreamPlayer in [_siren, _ring, _shutter]:
		player.bus = AudioMix.EFFECTS_BUS
		add_child(player)
	law.camera_flashed.connect(func() -> void: _shutter.play())


func _process(_delta: float) -> void:
	_set_playing(_siren, law.stop.state == PoliceStop.State.ORDERED and not law.ended)
	_set_playing(_ring, law.phone == LawSession.Phone.RINGING and not law.ended)


func _set_playing(player: AudioStreamPlayer, wanted: bool) -> void:
	if wanted and not player.playing:
		player.play()
	elif not wanted and player.playing:
		player.stop()


## صفارة تصعد وتهبط بين نغمتين.
static func make_siren_loop() -> AudioStreamWAV:
	var period := 0.9
	var frames := int(CarAudio.MIX_RATE * period)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var phase := 0.0
	for i in frames:
		var sweep := 0.5 - 0.5 * cos(TAU * float(i) / frames)
		var hz := lerpf(680.0, 1250.0, sweep)
		phase += TAU * hz / CarAudio.MIX_RATE
		samples[i] = (sin(phase) + 0.35 * sin(phase * 2.0) + 0.15 * sin(phase * 3.0)) * 0.45
	return CarAudio.to_stream(samples, true)


## رنين هاتف: نبضتان قصيرتان ثم صمت.
static func make_ring_loop() -> AudioStreamWAV:
	var frames := int(CarAudio.MIX_RATE * 1.6)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	for i in frames:
		var time := float(i) / CarAudio.MIX_RATE
		var burst := fmod(time, 0.5) < 0.32 and time < 1.0
		var warble := 1.0 if fmod(time, 0.05) < 0.025 else 0.75
		var value := sin(TAU * 1050.0 * warble * time) + 0.5 * sin(TAU * 1400.0 * warble * time)
		samples[i] = value * 0.35 if burst else 0.0
	return CarAudio.to_stream(samples, true)


static func make_shutter() -> AudioStreamWAV:
	var frames := int(CarAudio.MIX_RATE * 0.09)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var noise := RandomNumberGenerator.new()
	noise.seed = 7
	for i in frames:
		var fade := 1.0 - float(i) / frames
		samples[i] = (noise.randf() * 2.0 - 1.0) * fade * fade * 0.8
	return CarAudio.to_stream(samples, false)
