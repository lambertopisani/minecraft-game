"""Records every sentence the game says, in Spanish and English.

The game plays these files, so it needs no voice from Windows. Run this again
when a spoken sentence changes; game/tests/test_words.gd finds missing ones.
Recordings that exist are kept, so delete a file to record it again.

    pip install kokoro-onnx soundfile        (and ffmpeg)
    python tools/voices/make_voices.py kokoro-v1.0.onnx voices-v1.0.bin

Both model files are on the releases page of github.com/thewh1teagle/kokoro-onnx
(Kokoro 82M, Apache 2.0 licence). Everything runs on this PC.
"""
import pathlib
import re
import subprocess
import sys
import tempfile

import numpy
import soundfile
from kokoro_onnx import Kokoro

GAME = pathlib.Path(__file__).resolve().parent.parent.parent / "game"
VOICES = {"es": ("ef_dora", "es-419"), "en": ("af_heart", "en-us")}  # es-419 = Latin American
SPEED = 0.9


def spoken():
    """The sentences given to _ask() and voice.say(), and the names of the blocks and animals."""
    out = []
    for path in ["main.gd", "ui/together_panel.gd", "ui/island_pages.gd"]:
        out += re.findall(r'(?:_ask|voice\.say)\("([^"]+)"\)', (GAME / path).read_text(encoding="utf8"))
    for path in ["core/blocks.gd", "core/animals.gd"]:
        out += re.findall(r'\{"name": "([^"]+)"', (GAME / path).read_text(encoding="utf8"))
    return [t for t in out if t != "Bottom rock"]  # nobody can hold that one


def main():
    wav = str(pathlib.Path(tempfile.mkdtemp()) / "voice.wav")
    kokoro = Kokoro(sys.argv[1], sys.argv[2])
    spanish = dict(re.findall(r'"([^"]+)":\s*"([^"]+)"', (GAME / "services/words.gd").read_text(encoding="utf8")))
    for language, (voice, accent) in VOICES.items():
        folder = GAME / "voices" / language
        folder.mkdir(parents=True, exist_ok=True)
        for text in spoken():
            name = re.sub(r"[^a-z]+", "_", text.lower()).strip("_")
            if (folder / f"{name}.ogg").exists():
                continue
            say = spanish[text] if language == "es" else text
            if say[-1] not in "?!.":
                say += "."
            sound, rate = kokoro.create(say, voice=voice, speed=SPEED, lang=accent)
            loud = numpy.flatnonzero(numpy.abs(sound) > 0.01)
            sound = sound[max(0, loud[0] - rate // 20):loud[-1] + rate // 8]
            sound = sound / numpy.abs(sound).max() * 0.85
            soundfile.write(wav, sound, rate)
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav,
                            "-c:a", "libvorbis", "-q:a", "4", str(folder / f"{name}.ogg")], check=True)
            print(language, name, f"{len(sound) / rate:.1f} s", say)


if __name__ == "__main__":
    main()
