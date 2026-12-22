class_name Voice
extends RefCounted
## Says short sentences aloud, for children who cannot read yet.
##
## It uses the voice that is built into Windows, so nothing is downloaded and
## nothing leaves the PC. Without a voice for the language of the game (or in
## tests) it stays quiet, and every page still works by its pictures.

var on := true
## What was said last, also when there is no voice. For tests.
var last_said := ""
var _voice := ""
var _voice_language := ""  # the language that _voice was looked up for


func say(text: String) -> void:
	if not on or text == "":
		return
	last_said = text
	if not available():
		return
	DisplayServer.tts_stop()  # the newest sentence matters, not the queue
	DisplayServer.tts_speak(text, _voice, 80, 1.0, 0.9)


## Does this PC have a voice for the language of the game?
func available() -> bool:
	if _voice == "" or _voice_language != Words.language:
		_voice_language = Words.language
		_voice = _find_voice()
	return _voice != ""


func stop() -> void:
	if _voice != "":
		DisplayServer.tts_stop()


func _find_voice() -> String:
	if DisplayServer.get_name() == "headless" or not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return ""
	var voices := DisplayServer.tts_get_voices_for_language(Words.language)
	return voices[0] if not voices.is_empty() else ""
