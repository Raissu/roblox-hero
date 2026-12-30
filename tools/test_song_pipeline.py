"""Offline tests. All files and asset IDs are isolated from the game catalog."""
import json
import tempfile
import unittest
import wave
from fractions import Fraction
from pathlib import Path
from unittest.mock import patch

import mido
import numpy as np
import soundfile as sf
import stem_audio as dsp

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
        with patch.object(cli, "separate", side_effect=AssertionError("Demucs inesperado")):
            duration = cli.prepare(self.root, "audio-teste")
        self.assertEqual(duration, 1000)
        self.assertEqual(cli.prepare(self.root, "audio-teste", True), duration)
        with self.assertRaises(ValueError):
            cli.prepare(self.root, "audio-teste")
        self.assertEqual(len(list((self.root / "roblox_upload").glob("*.mp3"))), 4)
        self.assertTrue((self.root / "guitar.opus").is_file())
        with patch("builtins.input", side_effect=["11", "22", "33", "44"]) as ids:
            cli.add(self.root, None, True, False)
        self.assertEqual(ids.call_count, 4)
        self.assertFalse((self.root / cli.SINGLE_MARKER).exists())

    def make_mix(self):
        mix = self.root / "song.opus"
        cli.run(cli.ffmpeg_path(), "-f", "lavfi", "-i", "anoisesrc=r=48000:amplitude=0.1:seed=42",
                "-t", "1", "-c:a", "libopus", mix)
        return mix

    def demucs_stub(self, names, shifts="2", overlap="0.25"):
        real_run = cli.subprocess.run

        def run(command, **kwargs):
            if command[:3] != [cli.sys.executable, "-m", "demucs"]:
                return real_run(command, **kwargs)
            self.assertEqual(command[3:13], ["-n", "htdemucs_6s", "--shifts",
                                             shifts, "--overlap", overlap, "--float32",
                                             "--clip-mode", "none", "-o"])
            audio = Path(command[-1])
            output = Path(command[-2]) / "htdemucs_6s" / audio.stem
            output.mkdir(parents=True)
            for name in names:
                cli.shutil.copyfile(audio, output / f"{name}.wav")
            return cli.subprocess.CompletedProcess(command, 0)

        return patch.object(cli.subprocess, "run", side_effect=run)

    def test_single_track_and_resume(self):
        mix = self.make_mix()
        original = mix.read_bytes()
        with self.demucs_stub(["guitar", "bass", "drums", "vocals", "other", "piano"]):
            cli.add(self.root, None, False, True)
        self.assertEqual(mix.read_bytes(), original)
        channels = {"guitar", "bass", "drums"}
        self.assertEqual({p.stem for p in self.root.glob("*.wav")}, channels)
        uploads = self.root / "roblox_upload"
        self.assertEqual({p.name for p in uploads.iterdir()},
                         {f"audio-teste_{name}.mp3" for name in channels})
        with patch.object(cli, "separate", side_effect=AssertionError("Demucs repetido")):
            with patch("builtins.input", side_effect=["11", "22", "33"]) as ids:
                cli.add(self.root, None, True, False)
            self.assertEqual(ids.call_count, 3)
            module = (self.catalog / "audio-teste.luau").read_text(encoding="utf-8")
            for key in ("Vocals", "Backing"):
                self.assertIn(f'{key} = "rbxassetid://101973932132693"', module)
            with patch.object(cli, "decode", side_effect=AssertionError("WAV já pronto")):
                cli.prepare(self.root, "novo-id")
            self.assertFalse((uploads / "novo-id_backing.mp3").exists())
            with self.assertRaisesRegex(ValueError, "Perfil diferente"):
                cli.prepare(self.root, "perfil", profile="fast")
            mix.write_bytes(b"outra mixagem")
            with self.assertRaisesRegex(ValueError, "Mixagem alterada"):
                cli.prepare(self.root, "audio-teste", resume=True)
            mix.write_bytes(original)
            (self.root / cli.SINGLE_MARKER).write_text(mix.name, encoding="utf-8")
            self.assertEqual(cli.prepare(self.root, "audio-teste", resume=True), 1000)

    def test_high_quality_and_legacy_profiles(self):
        self.make_mix()
        with self.demucs_stub(dsp.REFERENCES, "4", "0.5"):
            cli.prepare(self.root, "hq", profile="high-quality")
        marker = self.root / cli.SINGLE_MARKER
        info = json.loads(marker.read_text(encoding="utf-8"))
        self.assertEqual(info.pop("profile"), "high-quality")
        for old_fast, profile in [(False, "high-quality"), (True, "balanced")]:
            marker.write_text(json.dumps(dict(info, fast=old_fast)), encoding="utf-8")
            cli.prepare(self.root, profile, profile=profile)
            with self.assertRaisesRegex(ValueError, "Perfil diferente"):
                cli.prepare(self.root, "outro", profile="fast")

    def test_incomplete_demucs_does_not_publish(self):
        self.make_mix()
        with self.demucs_stub(["guitar", "drums"]), self.assertRaisesRegex(ValueError, "bass.wav"):
            cli.prepare(self.root, "audio-teste")
        self.assertFalse((self.root / cli.SINGLE_MARKER).exists())
        self.assertFalse(list(self.root.glob("*.wav")))
        self.assertFalse(list((self.root / "roblox_upload").iterdir()))

    def test_single_track_without_pause(self):
        self.make_mix()
        with self.demucs_stub(["guitar", "bass", "drums"], shifts="1"), patch(
            "builtins.input", side_effect=["11", "22", "33"]
        ) as ids:
            cli.add(self.root, None, False, False, profile="fast", cleanup=False)
        self.assertEqual([call.args[0].split()[0] for call in ids.call_args_list],
                         ["Guitar", "Bass", "Drums"])
        module = (self.catalog / "audio-teste.luau").read_text(encoding="utf-8")
        self.assertEqual(module.count("rbxassetid://101973932132693"), 2)

    def test_leakage_and_stereo_image(self):
        # Two isolated test frequencies with a known interferer, crossing batch boundaries.
        n = 131072
        t = np.arange(n) * 2 * np.pi / 2048
        wanted, spill = np.sin(37 * t), np.cos(193 * t)
        sources = np.zeros((6, n, 2), dtype="float32")
        sources[0] = (0.15 * wanted + 0.025 * spill)[:, None] * [1, -0.7]
        sources[3] = (0.25 * spill)[:, None]
        with tempfile.TemporaryDirectory() as folder:
            for name, data in zip(dsp.REFERENCES, sources):
                sf.write(Path(folder) / f"{name}.wav", data, 44100, subtype="FLOAT")
            dsp.clean_stems(Path(folder), self.root, n, True)
        y, rate = sf.read(self.root / "guitar.wav")
        self.assertEqual((len(y), rate), (n, 44100))
        y *= dsp.INPUT_GAIN
        np.testing.assert_allclose(y[:, 1], -0.7 * y[:, 0], atol=1e-6)
        def change_db(signal):
            return 20 * np.log10(abs(y[:, 0] @ signal / (sources[0, :, 0] @ signal)))
        self.assertLess(abs(change_db(wanted)), 0.01)
        self.assertLess(change_db(spill), -5)
        self.assertGreater(change_db(spill), -6.1)

    def test_no_boundary_or_phase_shift(self):
        frames = 100003
        signal = np.random.default_rng(7).uniform(-0.2, 0.2, (frames, 2)).astype("float32")
        with tempfile.TemporaryDirectory() as folder:
            for name in dsp.REFERENCES:
                sf.write(Path(folder) / f"{name}.wav", signal if name == "bass" else signal * 0,
                         44100, subtype="FLOAT")
            dsp.clean_stems(Path(folder), self.root, frames, True)
        y, _ = sf.read(self.root / "bass.wav")
        np.testing.assert_allclose(y * dsp.INPUT_GAIN, signal, atol=2e-7)

    def test_gain_preserves_balance_and_protects_mix(self):
        samples = np.sin(2 * np.pi * 500 * np.arange(48000) / 48000)
        for name, level in [("guitar", 0.9), ("bass", 0.45), ("drums", 0.3)]:
            sf.write(self.root / f"{name}.wav", np.column_stack([samples, samples]) * level, 48000)
        cli.prepare(self.root, "mix")
        files = [self.root / "roblox_upload" / f"mix_{stem}.mp3" for stem in dsp.INSTRUMENTS]
        rate, lengths, peaks = dsp.measure(files)
        self.assertEqual(rate, 48000)
        self.assertTrue((lengths == 48000).all())
        self.assertLess(peaks[-1], 0.85)
        self.assertGreater(peaks[-1], 0.7)
        self.assertAlmostEqual(peaks[0] / peaks[1], 2, delta=0.02)

    def test_retry_uses_pcm_without_new_separation(self):
        self.make_mix()
        verify = cli.verify
        attempts = []

        def check(exe, paths, single, expected):
            attempts.append(dsp.measure(paths)[2][-1])
            if len(attempts) == 1:
                raise cli.PeakOverflow(1.1)
            return verify(exe, paths, single, expected)

        with self.demucs_stub(dsp.REFERENCES), patch.object(cli, "verify", side_effect=check):
            self.assertEqual(cli.prepare(self.root, "retry"), 1000)
        self.assertEqual(len(attempts), 2)
        self.assertLess(attempts[1], attempts[0] * 0.85)

    def test_silent_separation_fails(self):
        cli.run(cli.ffmpeg_path(), "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo",
                "-t", "1", self.root / "song.wav")
        with self.demucs_stub(dsp.REFERENCES), self.assertRaisesRegex(ValueError, "silencioso"):
            cli.prepare(self.root, "silence")
        self.assertFalse(list((self.root / "roblox_upload").iterdir()))

    def test_short_mix_fails_before_separation(self):
        self.make_mix()
        with self.assertRaisesRegex(ValueError, "partitura termina"):
            cli.prepare(self.root, "short", min_ms=1200)

    def test_publish_preserves_existing_files(self):
        original = self.root / "guitar.wav"
        original.write_bytes(b"original")
        marker = self.root / cli.SINGLE_MARKER
        source = self.root / "notes.mid"
        with self.assertRaises(FileExistsError):
            cli.publish([(source, marker), (source, original)])
        self.assertFalse(marker.exists())
        self.assertEqual(original.read_bytes(), b"original")
