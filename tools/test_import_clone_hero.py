"""Run with python -m unittest discover -s tools."""
import unittest
from fractions import Fraction

from import_clone_hero import Timeline, convert, sections, select


FIXTURE = """[Song]
{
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
        self.assertEqual(tracks["Guitar"], [(96, 1, 0), (96, 4, 384)])
        self.assertEqual(tracks["Bass"], [(96, 1, 0)])
        self.assertEqual(tracks["Drums"], [(384, 5, 0)])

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
        self.assertEqual(tracks["Bass"], [(192, 3, 96)])
        self.assertEqual(tracks["Guitar"], [(192, 5, 0)])

    def test_output(self):
        module = convert("\ufeff" + FIXTURE, "fixture")
        self.assertTrue(module.startswith("--!strict"))
        self.assertIn("0.125, 4, 1.416666666667", module)
        self.assertNotIn("Vocals", module)
        self.assertIn("duration = 2.041666666667", module)

    def test_invalid_source(self):
        for invalid in ("Resolution = 192", "0 = B 120000", "[HardDrums]"):
            with self.assertRaises((ValueError, KeyError)):
                convert(FIXTURE.replace(invalid, ""), "fixture")
        with self.assertRaises(ValueError):
            convert(FIXTURE, "fixture", 500)
