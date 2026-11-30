extends GutTest
## الأصوات المؤقتة تُولَّد بالكود: حلقات سليمة بلا قفزة عند نقطة الالتحام.


func _sample(stream: AudioStreamWAV, index: int) -> float:
	return stream.data.decode_s16(index * 2) / 32767.0


func test_engine_loop_is_seamless_and_not_clipped() -> void:
	var stream := CarAudio.make_engine_loop()
	assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	var frames := stream.data.size() / 2
	assert_eq(stream.loop_end, frames)
	var peak := 0.0
	for i in frames:
		peak = maxf(peak, absf(_sample(stream, i)))
	assert_between(peak, 0.3, 0.99, "audible and not clipped")
	var step := absf(_sample(stream, 1) - _sample(stream, 0))
	var seam := absf(_sample(stream, 0) - _sample(stream, frames - 1))
	assert_lt(seam, step * 3.0 + 0.01, "the loop point has no click")


func test_tick_is_short_and_horn_loops() -> void:
	var tick := CarAudio.make_tick()
	assert_eq(tick.loop_mode, AudioStreamWAV.LOOP_DISABLED)
	assert_lt(tick.data.size() / 2.0 / CarAudio.MIX_RATE, 0.05, "a click, not a tone")
	assert_eq(CarAudio.make_horn_loop().loop_mode, AudioStreamWAV.LOOP_FORWARD)
