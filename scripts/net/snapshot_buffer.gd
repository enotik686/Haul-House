class_name SnapshotBuffer
extends RefCounted
## Jitter buffer for states from one remote peer. States arrive stamped with
## the sender's clock at irregular times (latency + jitter). We estimate the
## clock offset and sample `delay` seconds in the past, between the two
## states around that moment, so what we show moves at an even pace.
## Pure (times are passed in), so it is tested headless.

## How far behind the newest data we render. Must cover packet interval +
## latency jitter, or playback runs dry and stutters.
var delay: float = 0.1
## local_clock - remote_clock, estimated from the fastest packet seen. It
## relaxes upwards very slowly so clock drift cannot freeze playback.
var offset: float = NAN

const MAX_STATES: int = 64
const OFFSET_RELAX_PER_SEC: float = 0.002

var _times: PackedFloat64Array = PackedFloat64Array()
var _states: Array = []
var _last_local: float = 0.0


func push(remote_time: float, local_time: float, state: Variant) -> void:
	var off: float = local_time - remote_time
	if is_nan(offset):
		offset = off
	else:
		offset = minf(off, offset + OFFSET_RELAX_PER_SEC * maxf(0.0, local_time - _last_local))
	_last_local = local_time
	# Drop duplicates and states older than what we already hold (reordered packets
	# are inserted in place).
	var i: int = _times.size()
	while i > 0 and _times[i - 1] > remote_time:
		i -= 1
	if i > 0 and is_equal_approx(_times[i - 1], remote_time):
		return
	_times.insert(i, remote_time)
	_states.insert(i, state)
	while _times.size() > MAX_STATES:
		_times.remove_at(0)
		_states.remove_at(0)


func is_empty() -> bool:
	return _states.is_empty()


func latest() -> Variant:
	return null if _states.is_empty() else _states[_states.size() - 1]


## The two states around render time and the blend factor between them:
## {"a": state, "b": state, "k": 0..1}. Holds the newest state if data ran out.
func sample(local_time: float) -> Dictionary:
	if _states.is_empty():
		return {}
	var target: float = local_time - offset - delay
	var n: int = _times.size()
	if target <= _times[0]:
		return {"a": _states[0], "b": _states[0], "k": 0.0}
	if target >= _times[n - 1]:
		return {"a": _states[n - 1], "b": _states[n - 1], "k": 0.0}
	var i: int = n - 2
	while i > 0 and _times[i] > target:
		i -= 1
	var span: float = _times[i + 1] - _times[i]
	var k: float = 0.0 if span <= 0.0 else (target - _times[i]) / span
	# Anything older than the pair in use is no longer needed.
	while i > 1:
		_times.remove_at(0)
		_states.remove_at(0)
		i -= 1
	return {"a": _states[i], "b": _states[i + 1], "k": k}
