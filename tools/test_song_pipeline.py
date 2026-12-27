"""Offline tests. All files and asset IDs are isolated from the game catalog."""
import tempfile
import unittest
import wave
from fractions import Fraction
from pathlib import Path
from unittest.mock import patch

import mido

import add_song as cli
from import_clone_hero import Timeline, load_source, select


def fixture(folder):
    midi = mido.MidiFile(ticks_per_beat=480)
    tempo = midi.add_track()
    tempo.append(mido.MetaMessage("set_tempo", tempo=500001))
    tempo.append(mido.MetaMessage("set_tempo", tempo=400003, time=480))
    for name, pitches in (("PART GUITAR", (95, 96, 101, 116)),
                          ("PART RHYTHM", (72,)), ("PART DRUMS", (100, 110))):
        track = midi.add_track(name)
        for i, pitch in enumerate(pitches):
            track.append(mido.Message("note_on", note=pitch, time=240 if i == 0 else 0))
        for i, pitch in enumerate(pitches):
            track.append(mido.Message("note_on", note=pitch, velocity=0,
                                      time=480 if i == 0 else 0))
    midi.save(folder / "notes.mid")
    (folder / "song.ini").write_text("[Song]\nname = Áudio Teste\nartist = Teste\ndelay = 25\n",
                                     encoding="utf-8-sig")


class PipelineTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.catalog = self.root / "src/shared/Songs"
        self.catalog.mkdir(parents=True)
        self.enterContext(patch.object(cli, "SONGS", self.catalog))
        fixture(self.root)

    def test_midi(self):
        data = load_source(self.root / "notes.mid")
        clock = Timeline(data)
        self.assertEqual(clock.seconds(0), Fraction(25, 1000))
        self.assertEqual(clock.seconds(720) - clock.seconds(240), Fraction(450002, 1000000))
        tracks = select(data)
        self.assertEqual(tracks["Guitar"]["Expert"], [(240, 1, 480)])
        self.assertEqual(tracks["Bass"]["Medium"], [(240, 1, 480)])
        self.assertEqual(tracks["Drums"]["Expert"], [(240, 5, 0)])
        self.assertTrue(all(len(levels) == 3 for levels in tracks.values()))

    def test_cli_and_removal(self):
        with (self.root / "song.ini").open("a", encoding="utf-8") as ini:
            ini.write("genre = Progressive Rock\ninstrumental = true\n")
        answers = [f'"{self.root}"', "invalid", "rbxassetid://11", "22", "33", "44"]
        with patch.object(cli, "prepare", return_value=1000), patch("builtins.input", side_effect=answers):
            cli.add(None, None, False, False)
        path = self.catalog / "audio-teste.luau"
        source = path.read_text(encoding="utf-8")
        self.assertIn('genre = "Progressive Rock",', source)
        self.assertIn("instrumental = true,", source)
        self.assertEqual(source.count("= chart({"), 9)
        self.assertEqual(source.count("rbxassetid://44"), 2)
        with self.assertRaises(ValueError):
            cli.destination(self.catalog, "audio-teste")
        for slug in ("../outside", "a/b", "CON", "foo.luau", r"..\evil", "nonexistent"):
            with self.assertRaises(ValueError):
                cli.remove(slug)
        with patch("builtins.input", return_value="cancel"):
            cli.remove("audio-teste")
        self.assertTrue(path.exists())
        with patch("builtins.input", return_value="audio-teste"):
            cli.remove("audio-teste")
        self.assertFalse(path.exists())
        backups = list((self.root / ".cache/removed-songs").glob("*.luau"))
        self.assertEqual(len(backups), 1)
        self.assertEqual(backups[0].read_text(encoding="utf-8"), source)

    def test_legacy_filename(self):
        path = self.catalog / "ExampleTrack.luau"
        path.write_text('local id = "example-track"\n', encoding="utf-8")
        self.assertEqual(cli.find_song(self.catalog, "example-track"), path)

        with self.assertRaises(ValueError):
            cli.destination(self.catalog, "example-track")

    def test_ffmpeg_opus_split_and_resume(self):
        exe = cli.ffmpeg_path()
        for name, frames in [("guitar", 24000), ("bass", 48000),
                             ("drums_1", 12000), ("drums_2", 36000), ("song", 48000)]:
            with wave.open(str(self.root / f"{name}.wav"), "wb") as wav:
                wav.setparams((1, 2, 48000, 0, "NONE", ""))
                wav.writeframes(bytes(2 * frames))
        cli.run(exe, "-i", self.root / "guitar.wav", "-c:a", "libopus", self.root / "guitar.opus")
        (self.root / "guitar.wav").unlink()
        for ignored in ("vocals.ogg", "rhythm.ogg", "preview.ogg"):
            (self.root / ignored).write_bytes(b"ignored")
        duration = cli.prepare(self.root, "audio-teste")
        self.assertEqual(duration, 1000)
        self.assertEqual(cli.prepare(self.root, "audio-teste", True), duration)
        with self.assertRaises(ValueError):
            cli.prepare(self.root, "audio-teste")
        self.assertEqual(len(list((self.root / "roblox_upload").glob("*.mp3"))), 4)
        self.assertTrue((self.root / "guitar.opus").is_file())
