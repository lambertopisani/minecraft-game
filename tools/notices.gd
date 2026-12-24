extends SceneTree
## Writes "Credits and licenses.txt", which lies next to the installed game and in the zip that friends get.
## Godot's licence asks for its text in every copy, and so do the parts Godot is made of. The engine
## knows them all itself, so the list is right for the very version that builds the game.
##
##     godot --headless --path game -s <this file> -- <where to write it>
##
## tools/make_installer.py runs this. The first part is by hand, like CREDITS.md: change both together.

const OURS := """Block Island: credits and licenses
Block Island: créditos y licencias

The code of the game, the blocks and the drawings were made for Block Island.
It is not an official Minecraft product, and has nothing to do with Mojang or Microsoft.
El código del juego, los bloques y los dibujos se hicieron para Block Island.
No es un producto oficial de Minecraft ni tiene relación con Mojang o Microsoft.

This game uses Godot Engine, available under the following license: see part 1.

Also used:
- The voice in the game was recorded with Kokoro 82M, by hexgrad (Apache License 2.0).
  https://huggingface.co/hexgrad/Kokoro-82M
- The words in the help pictures are drawn with Fredoka, by the Fredoka project authors
  (SIL Open Font License 1.1). https://github.com/hafontia/Fredoka-One
- The installer was made with NSIS (zlib/libpng license). https://nsis.sourceforge.io/

The texts of these licenses are in part 3.
"""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Say where to write the file.")
		quit(1)
		return
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	if f == null:
		printerr("Cannot write ", args[0])
		quit(1)
		return
	var line := "\n" + "=".repeat(78) + "\n"
	var text := OURS + line + "1. Godot Engine (https://godotengine.org)" + line + "\n" + Engine.get_license_text().strip_edges() + "\n"
	text += line + "2. The parts of Godot Engine, who made them, and the license of each" + line
	for part in Engine.get_copyright_info():
		text += "\n" + part["name"] + "\n"
		for piece in part["parts"]:
			for who in piece["copyright"]:
				text += "    (c) " + who + "\n"
			text += "    License: " + piece["license"] + "\n"
	text += line + "3. The texts of the licenses" + line
	var licenses := Engine.get_license_info()
	for name in licenses:
		text += "\n--- " + name + " ---\n\n" + licenses[name].strip_edges() + "\n"
	# Notepad on older Windows needs both characters for a new line.
	f.store_string("\ufeff" + text.replace("\r", "").replace("\n", "\r\n"))
	f.close()
	quit()
