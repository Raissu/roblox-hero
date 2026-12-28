"""Run with python -m unittest discover -s tools."""
import unittest
from fractions import Fraction

from import_clone_hero import hopo_ticks, midi_notes, Timeline, convert, sections, select, playable, reduce_chart


ASSETS = dict(Guitar="1", Bass="2", Drums="3", Backing="4")
FIXTURE = """[Song]
{
  Name = "Example"
  Artist = "Test"
  Resolution = 192
  Offset = -0.125
}
[SyncTrack]
{
  384 = B 180000
  0 = B 120000
  192 = B 60000
}
[MediumSingle]
{
  96 = N 3 384
  96 = N 0 0
  96 = N 5 0
}
[HardDrums]
{
  384 = N 4 0
  384 = N 68 0
}
[Events]
{
  768 = E "end"
}"""


class ImportTest(unittest.TestCase):
    def test_tempo_and_cross_boundary_hold(self):
        clock = Timeline(sections(FIXTURE))
        self.assertEqual(clock.seconds(96), Fraction(1, 8))
        self.assertEqual(clock.seconds(480) - clock.seconds(96), Fraction(17, 12))
        self.assertEqual(clock.seconds(384 + 192 * 3000), Fraction(11, 8) + 1000)

    def test_chord_and_fallback(self):
        tracks = select(sections(FIXTURE))
        self.assertEqual(tracks["Guitar"]["Expert"], [(96, 1, 0), (96, 4, 384)])
        self.assertEqual(tracks["Bass"]["Expert"], [(96, 1, 0)])
        self.assertEqual(tracks["Drums"]["Expert"], [(384, 5, 0)])

    def test_difficulty_and_real_bass(self):
        data = sections(FIXTURE + """
[HardDoubleBass]
{
  192 = N 2 96
}
[ExpertSingle]
{
  192 = N 4 0
}""")
        tracks = select(data)
        self.assertEqual(tracks["Bass"]["Expert"], [(192, 3, 96)])
        self.assertEqual(tracks["Guitar"]["Expert"], [(192, 5, 0)])

    def test_open_collision(self):
        rows = [("0", "N 7 30"), ("0", "N 0 10"), ("0", "N 2 0"),
                ("12", "N 7 0"), ("12", "N 66 0")]
        self.assertEqual(playable(rows), [(0, 1, 30), (0, 3, 0), (12, 1, 0)])

    def test_native_levels(self):
        data = sections(FIXTURE)
        data["EasySingle"] = [("96", "N 1 0")]
        data["HardSingle"] = [("96", "N 2 0")]
        data["ExpertSingle"] = [("96", "N 4 0")]
        tracks = select(data)
        self.assertEqual(tracks["Guitar"]["Easy"], [(96, 2, 0)])
        self.assertEqual(tracks["Guitar"]["Medium"], [(96, 1, 0), (96, 4, 384)])
        self.assertEqual(tracks["Drums"]["Medium"], [(384, 5, 0)])
        del data["MediumSingle"]
        self.assertEqual(select(data)["Guitar"]["Medium"], [(96, 3, 0)])

    def test_reduction(self):
        timeline = Timeline(sections(FIXTURE))
        notes = [(tick, lane, 0) for tick in range(0, 960, 24) for lane in (1, 3, 5)]
        for easy, spacing, cap in [(True, 300, 3), (False, 180, 4)]:
            result = reduce_chart(notes, timeline, easy)
            times = sorted({timeline.seconds(t) for t, _, _ in result})
            self.assertGreater(len(times), 3)
            self.assertTrue(all((b - a) * 1000 >= spacing for a, b in zip(times, times[1:])))
            self.assertTrue(all(1 <= lane <= cap for _, lane, _ in result))
            if easy:
                self.assertEqual(len(times), len(result))
                self.assertTrue(all(t % timeline.resolution == 0 for t, _, _ in result))

    def test_hopo_rules(self):
        data = sections(FIXTURE)
        notes = [(0, 1, 0), (64, 3, 0), (120, 1, 0), (320, 4, 0), (410, 2, 0),
                 (450, 2, 0), (470, 1, 0), (470, 4, 0), (510, 2, 0)]
        rows = [(str(t), f"N {lane - 1} 0") for t, lane, _ in notes]
        data["HardSingle"] = rows + [("120", "N 5 0"), ("320", "N 5 0"), ("410", "N 6 0")]
        del data["MediumSingle"]
        self.assertEqual(hopo_ticks(data, "Guitar", "Medium", notes, 192), {64, 320, 410})
        self.assertFalse(hopo_ticks(data, "Drums", "Medium", notes, 192))
        module = convert(data, "fixture", stems=ASSETS)
        self.assertIn("hopoDefined = true", module)
        self.assertIn("0.041666666667, 3, 0, 1,", module)
        self.assertIn("0.1875, 1, 0, 0,", module)

    def test_midi_forced_hopo_and_strum(self):
        import mido
        events = []
        for pitch, delta in [(96, 0), (98, 300), (101, 0), (96, 50), (102, 0)]:
            events.append(mido.Message("note_on", note=pitch, velocity=90, time=delta))
            events.append(mido.Message("note_off", note=pitch, time=0))
        rows = [row for section, row in midi_notes(events, "DoubleBass", 480)
                if section == "ExpertDoubleBass"]
        notes = playable(rows)
        self.assertEqual(len(notes), 3)
        self.assertEqual(hopo_ticks({"ExpertDoubleBass": rows}, "Bass", "Expert", notes, 480), {300})

    def test_output(self):
        module = convert("\ufeff" + FIXTURE, "fixture", stems=ASSETS)
        self.assertTrue(module.startswith("--!strict"))
        self.assertIn("0.125, 4, 1.416666666667", module)
        self.assertIn('Vocals = "rbxassetid://4"', module)
        self.assertNotIn("Vocals = table.freeze", module)
        self.assertIn("duration = 2.041666666667", module)

    def test_invalid_source(self):
        for invalid in ("Resolution = 192", "0 = B 120000", "[HardDrums]"):
            with self.assertRaises((ValueError, KeyError)):
                convert(FIXTURE.replace(invalid, ""), "fixture", stems=ASSETS)
        with self.assertRaises(ValueError):
            convert(FIXTURE, "fixture", 500, stems=ASSETS)
