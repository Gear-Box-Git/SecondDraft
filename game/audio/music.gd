extends Node
## The score, in layers that rise and fall together. Autoload as `Music`.
##   Music.play("battle")            joins on the next beat; the old cue fades as the new one rises
##   Music.intensity(0.8)            0 calm .. 1 everything
##   Music.colour(1.0, 0.0)          how much Halyard and how much Ember is in the battle
## Cues and layers: audio/README.md

signal changed(cue: String)
## A cue that does not loop has ended. If it has a follower, that one starts by itself.
signal finished(cue: String)

const Table := preload("res://audio/sound_table.gd")
const Buses := preload("res://audio/audio_buses.gd")
const DIR := "res://assets/audio/music/"
const SILENT := -60.0

## Layer: [starts to come in at, fully in at]. Layers not named here are always up.
const LAYERS := {
	"yard_work": [0.05, 0.4], "yard_tune": [0.35, 0.65],
	"map_pulse": [0.15, 0.45], "map_tense": [0.5, 0.85],
	"battle_2": [0.2, 0.5], "battle_3": [0.55, 0.85],
	"foreman_2": [0.2, 0.5], "foreman_3": [0.55, 0.85],
}
## Where each cue sits until told otherwise.
const START := {"yard": 0.7, "map": 0.2, "battle": 0.55, "foreman": 0.6}
const THEN := {"victory": "rewind", "defeat": "rewind", "ending_mend": "credits", "ending_forge": "credits", "credits": "menu"}
## These pick up near where they were left, so a short visit elsewhere does not start them over.
const RESUME := ["menu", "yard", "map"]

## Files are all mastered alike. In play, music under gunfire has to leave room for it. Decibels.
const SEAT := {"battle": -6.0, "foreman": -5.0, "map": -3.0, "yard": -3.0, "rewind": -3.0}

class Deck:
	var player: AudioStreamPlayer
	var cue := ""
	var sync: AudioStreamSynchronized
	var level := 0.0     # 0..1 through its fade
	var toward := 0.0
	var secs := 1.0
	var at := {}         # stem -> level now, 0..1

var _decks: Array[Deck] = []
var _on := 0
var _want := ""          # cue waiting for the beat
var _want_fade := 2.0
var _then := ""
var _due := -1.0         # place in the current cue where the change happens, below 0 = at once
var _asked := 0.0        # place it was asked for
var _intensity := 0.5
var _halyard := 0.0
var _ember := 0.0
var _left := {}          # cue -> [position, when]
var _streams := {}
var _clock := 0.0
var _duck := 0.0
var _duck_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Buses.ensure()
	for i in 2:
		var d := Deck.new()
		d.player = AudioStreamPlayer.new()
		d.player.bus = &"Music"
		add_child(d.player)
		d.player.finished.connect(_ended.bind(d))
		_decks.append(d)


## The cue now playing, or about to.
func current() -> String:
	return _want if _want != "" else _decks[_on].cue


## Change to a cue. `then` names what follows a cue that ends ("-" for silence). Asking for the current cue does nothing.
func play(cue: String, then: String = "", fade_beats: float = 4.0) -> void:
	if not Table.CUES.has(cue):
		push_warning("No such music: %s" % cue)
		return
	_then = then if then != "" else String(THEN.get(cue, "-"))
	if cue == current():
		return
	if _want != "" and cue == _decks[_on].cue:
		_want = ""  # changed our mind before the beat came
		return
	if START.has(cue):
		_intensity = START[cue]
	warm(cue)
	_want = cue
	var d := _decks[_on]
	if d.cue == "" or not d.player.playing:
		_due = -1.0
		_want_fade = 0.6
	else:
		var beat: float = 60.0 / Table.CUES[d.cue].bpm
		_asked = _place(d)
		_due = (floorf(_asked / beat) + 1.0) * beat
		_want_fade = beat * maxf(fade_beats, 0.25)


func intensity(amount: float) -> void:
	_intensity = clampf(amount, 0.0, 1.0)


func colour(halyard: float, ember: float) -> void:
	_halyard = clampf(halyard, 0.0, 1.0)
	_ember = clampf(ember, 0.0, 1.0)


func stop(fade: float = 1.5) -> void:
	_want = ""
	_then = "-"
	for d in _decks:
		d.toward = 0.0
		d.secs = maxf(fade, 0.02)


## Step back for a moment, for something that must be heard: decibels down, for so many seconds.
func duck(amount: float = 6.0, seconds: float = 1.5) -> void:
	_duck = amount
	_duck_left = seconds


## Dull the music, for a pause menu.
func muffle(on: bool) -> void:
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(&"Music"), 1, on)


## Load a cue before it is needed.
func warm(cue: String) -> void:
	if _streams.has(cue) or not Table.CUES.has(cue):
		return
	var c: Dictionary = Table.CUES[cue]
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = c.stems.size()
	for i in c.stems.size():
		var s := load(DIR + c.stems[i] + ".ogg") as AudioStream
		if s == null:
			push_warning("Missing music file: %s" % c.stems[i])
			continue
		if s is AudioStreamOggVorbis:
			s.loop = c.loop
		sync.set_sync_stream(i, s)
	_streams[cue] = sync


func _process(delta: float) -> void:
	_clock += delta
	if _want != "":
		var d := _decks[_on]
		var pos := _place(d) if d.cue != "" and d.player.playing else -1.0
		# Whichever frame lies nearest the beat; or the loop has come round past it.
		if _due < 0.0 or pos < _asked - 0.5 or pos + delta * 0.5 >= _due:
			_begin()
	_duck_left = maxf(0.0, _duck_left - delta)
	for d in _decks:
		if d.cue == "":
			continue
		d.level = move_toward(d.level, d.toward, delta / d.secs)
		if d.level <= 0.0 and d.toward <= 0.0:
			_remember(d)
			d.player.stop()
			d.cue = ""
			continue
		# Equal power: the sum of old and new stays level.
		var db := linear_to_db(maxf(sin(d.level * PI * 0.5), 0.001))
		db += SEAT.get(d.cue, 0.0)
		if _duck_left > 0.0:
			db -= _duck * minf(1.0, _duck_left / 0.4)
		d.player.volume_db = db
		_layers(d, delta)


func _begin() -> void:
	var cue := _want
	_want = ""
	var old := _decks[_on]
	old.toward = 0.0
	old.secs = _want_fade
	_on = 1 - _on
	var d := _decks[_on]
	if d.cue != "":
		_remember(d)
	d.player.stop()
	d.cue = cue
	d.sync = _streams[cue]
	d.level = 0.0
	d.toward = 1.0
	# Something that opens with a stroke must not be faded in.
	d.secs = 0.03 if not Table.CUES[cue].loop else maxf(0.02, _want_fade * 0.75)
	d.at.clear()
	_layers(d, 1000.0)
	d.player.stream = d.sync
	d.player.volume_db = SILENT
	var from := 0.0
	if cue in RESUME and _left.has(cue) and _clock - _left[cue][1] < 900.0:
		var bar: float = 240.0 / Table.CUES[cue].bpm
		from = floorf(_left[cue][0] / bar) * bar
	d.player.play(from)
	changed.emit(cue)


func _place(d: Deck) -> float:
	return d.player.get_playback_position() + AudioServer.get_time_since_last_mix()


func _exit_tree() -> void:
	hush()


## Silence at once, and every tune let go. For the end of the program.
func hush() -> void:
	set_process(false)
	for d in _decks:
		if is_instance_valid(d.player):
			d.player.stop()
			d.player.stream = null


func _remember(d: Deck) -> void:
	if d.cue != "" and d.player.playing:
		_left[d.cue] = [d.player.get_playback_position(), _clock]


func _goal(stem: String) -> float:
	if stem == "battle_halyard":
		return _halyard * (0.55 + 0.45 * _intensity)
	if stem == "battle_ember":
		return _ember * (0.55 + 0.45 * _intensity)
	if LAYERS.has(stem):
		return smoothstep(LAYERS[stem][0], LAYERS[stem][1], _intensity)
	return 1.0


## Trouble arrives in about a second and a half and leaves over five, so the music does not twitch.
func _layers(d: Deck, delta: float) -> void:
	var stems: Array = Table.CUES[d.cue].stems
	for i in stems.size():
		var stem: String = stems[i]
		var goal := _goal(stem)
		var now: float = d.at.get(stem, goal)
		now = move_toward(now, goal, delta / (1.5 if goal > now else 5.0))
		d.at[stem] = now
		d.sync.set_sync_stream_volume(i, SILENT if now <= 0.001 else maxf(SILENT, linear_to_db(now)))


func _ended(d: Deck) -> void:
	var cue := d.cue
	if cue == "" or d != _decks[_on]:
		return
	d.cue = ""
	finished.emit(cue)
	if _want == "" and _then != "-" and _then != "":
		play(_then)
