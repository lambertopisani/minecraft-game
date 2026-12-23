class_name Voice
extends AudioStreamPlayer
## Says short sentences aloud, for children who cannot read yet.
##
## Every sentence is a small recording in res://voices/<language>/, so it sounds
## the same on every PC and needs no voice from Windows. The recordings are made
## by tools/voices/make_voices.py.

var on := true
## What was said last. For tests.
var last_said := ""


## `text` is the English sentence; it is said in the language of the game.
func say(text: String) -> void:
	if not on or text == "":
		return
	last_said = Words.t(text)
	stop()  # the newest sentence matters, not the queue
	stream = recording(text)
	if stream:
		play()


## The sound file of a sentence, or null if there is none.
static func recording(text: String) -> AudioStream:
	var name := RegEx.create_from_string("[^a-z]+").sub(text.to_lower(), "_", true).trim_prefix("_").trim_suffix("_")
	var path := "res://voices/%s/%s.ogg" % [Words.language, name]
	return load(path) if ResourceLoader.exists(path) else null
