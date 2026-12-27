"""Convert a Clone Hero chart to one strict module under src/shared/Songs.

python tools/import_clone_hero.py notes.chart src/shared/Songs/JetPilot.luau \
    --id jet-pilot --duration-ms 129348 \
    --guitar 140704063511388 --bass 74276979360704 \
    --drums 133184222252861 --backing 101973932132693

Only five-lane playable notes are exported. Modifier flags, events and lyrics
are not notes. Durations use audio length if supplied, otherwise the later
of the end event and final sustain. No audio files are read or uploaded.
"""
import argparse
import json
import re
from bisect import bisect_right
from fractions import Fraction
from pathlib import Path

TRACKS = {"Guitar": "Single", "Bass": "DoubleBass", "Drums": "Drums"}
STEMS = (*TRACKS, "Backing")


def sections(text):
    result = {}
    current = None
    for number, raw in enumerate(text.lstrip("\ufeff").splitlines(), 1):
        line = raw.split("//", 1)[0].strip()
        if not line or line in ("{", "}"):
            continue
        if line.startswith("[") and line.endswith("]"):
            current = result.setdefault(line[1:-1], [])
            continue
        key, sep, value = line.partition("=")
        if current is None or not sep:
            raise ValueError(f"Invalid line {number}")
        value = value.strip()
        if value.startswith('"') and value.endswith('"'):
            value = value[1:-1]
        current.append((key.strip(), value))
    return result


class Timeline:
    """Exact piecewise integration. B is BPM * 1000, not time per beat."""

    def __init__(self, data):
        song = dict(data["Song"])
        resolution = self.resolution = int(song["Resolution"])
        changes = {int(k): int(v.split()[1]) for k, v in data["SyncTrack"]
                   if v.split()[:1] == ["B"]}
        self.ticks = sorted(changes)
        if resolution <= 0 or self.ticks[:1] != [0] or min(changes.values()) <= 0:
            raise ValueError("Expected positive resolution and tempo starting at zero")
        self.times = [Fraction(song.get("Offset", "0"))]
        self.rates = []
        for i, tick in enumerate(self.ticks):
            if i:
                delta = tick - self.ticks[i - 1]
                self.times.append(self.times[-1] + delta * self.rates[-1])
            self.rates.append(Fraction(60000, changes[tick] * resolution))

    def seconds(self, tick):
        if tick < 0:
            raise ValueError("Negative tick")
        i = bisect_right(self.ticks, tick) - 1
        return self.times[i] + (tick - self.ticks[i]) * self.rates[i]


def playable(rows):
    notes = {}
    for key, event in rows:
        fields = event.split()
        if fields[:1] != ["N"]:
            continue
        lane, length = map(int, fields[1:])
        tick = int(key)
        if tick < 0 or length < 0:
            raise ValueError("Negative note position or length")
        if lane == 7:
            lane = 0  # Merge with an existing first fret, keeping the longer hold.
        if 0 <= lane <= 4:
            pair = tick, lane + 1
            notes[pair] = max(length, notes.get(pair, 0))
    return [(t, lane, notes[t, lane]) for t, lane in sorted(notes)]


def reduce_chart(notes, timeline, easy):
    """Preserve source onsets. Prefer strong beats over nearby subdivisions."""
    resolution = timeline.resolution
    gap = Fraction(300 if easy else 180, 1000)
    groups = {}
    for tick, lane, length in notes:
        groups.setdefault(tick, []).append((lane, length))
    # Easy takes quarter notes. For entirely syncopated charts use the
    # nearest existing onset per beat instead of inventing new notes.
    def distance(tick):
        return min(tick % resolution, (-tick) % resolution)

    candidates = [t for t in groups if not easy or distance(t) == 0]
    if not candidates:
        nearest = {}
        for tick in sorted(groups, key=distance):
            nearest.setdefault((2 * tick + resolution) // (2 * resolution), tick)
        candidates = sorted(nearest.values())

    selected = []
    for tick in candidates:
        if selected and timeline.seconds(tick) - timeline.seconds(selected[-1]) < gap:
            if distance(tick) >= distance(selected[-1]):
                continue
            selected.pop()
        selected.append(tick)

    result = []
    for tick in selected:
        lanes = {}
        for lane, length in groups[tick]:
            key = min(lane, 3 if easy else 4)
            lanes[key] = max(length, lanes.get(key, 0))
        # Singles on Easy, at most a dyad on strong beats on Medium.
        result.append((tick, min(lanes), lanes[min(lanes)]))
        if not easy and not distance(tick) and len(lanes) > 1:
            result.append((tick, max(lanes), lanes[max(lanes)]))
    # Collapsing lanes can otherwise produce impossible overlapping holds.
    following = {}
    for i in reversed(range(len(result))):
        tick, lane, length = result[i]
        if lane in following:
            length = min(length, following[lane] - tick)
        following[lane] = tick
        result[i] = tick, lane, length
    return result


def select(data):
    timeline = Timeline(data)
    tracks = {}
    for role, suffix in TRACKS.items():
        native = {level: playable(data.get(level + suffix, []))
                  for level in ("Expert", "Hard", "Medium", "Easy")}
        expert = next((notes for notes in native.values() if notes), None)
        if not expert:
            if role != "Bass":
                raise ValueError(f"Missing playable {role} section")
            tracks[role] = {}
            for level, notes in tracks["Guitar"].items():
                lowest = {}
                for note in notes:
                    lowest.setdefault(note[0], note)
                tracks[role][level] = list(lowest.values())
            continue
        medium = native["Medium"] or native["Hard"] or reduce_chart(expert, timeline, False)
        tracks[role] = {
            "Easy": native["Easy"] or reduce_chart(medium, timeline, True),
            "Medium": medium,
            "Expert": expert,
        }
    return tracks


def decimal(value):
    return f"{float(value):.12f}".rstrip("0").rstrip(".")


def convert(text, song_id, duration_ms=None, *, stems):
    if any(not re.fullmatch(r"[1-9][0-9]*", stems.get(key, "")) for key in STEMS):
        raise ValueError("Provide four positive numeric Roblox asset IDs")
    if not re.fullmatch(r"[a-z0-9-]+", song_id):
        raise ValueError("Expected a lowercase song slug")
    data = sections(text)
    timeline = Timeline(data)
    seconds = timeline.seconds
    metadata = dict(data["Song"])
    title, artist = metadata.get("Name", "").strip(), metadata.get("Artist", "").strip()
    if not title or not artist:
        raise ValueError("Missing Song.Name or Song.Artist")
    tracks = select(data)
    last = max(seconds(t + n) for levels in tracks.values() for notes in levels.values() for t, _, n in notes)
    end = max((seconds(int(t)) for t, v in data.get("Events", [])
               if v == 'E "end"'), default=last)
    duration = max(last, end) if duration_ms is None else Fraction(duration_ms, 1000)
    if duration <= 0 or duration < last:
        raise ValueError(f"Audio ends before chart ({decimal(last)} s)")
    lines = [
        "--!strict", "", "-- Generated by tools/import_clone_hero.py. Times in seconds.",
        "local Types = require(script.Parent.Parent.Types.RhythmTypes)",
        f'local id = "{song_id}"', f"local duration = {decimal(duration)}", "",
        "local function chart(values: { number }): Types.ChartData",
        "\tlocal notes: { Types.NoteEvent } = {}",
        "\tfor i = 1, #values, 3 do",
        "\t\tlocal note: Types.NoteEvent = {",
        '\t\t\ttime = values[i], lane = values[i + 1], duration = values[i + 2], kind = "normal",',
        "\t\t}", "\t\ttable.insert(notes, table.freeze(note))", "\tend",
        "\treturn table.freeze({ trackId = id, duration = duration, notes = table.freeze(notes) })",
        "end", "", "local tempo: { Types.Tempo } = {",
    ]
    for tick, time, rate in zip(timeline.ticks, timeline.times, timeline.rates):
        beat = Fraction(tick, timeline.resolution)
        period = rate * timeline.resolution
        lines.append(f"\ttable.freeze({{ time = {decimal(time)}, beat = {decimal(beat)}, period = {decimal(period)} }}),")
    lines.extend(["}", "", "return table.freeze({", "\tid = id, durationSeconds = duration, looping = false,",
                  f"\ttitle = {json.dumps(title, ensure_ascii=False)},",
                  f"\tartist = {json.dumps(artist, ensure_ascii=False)},",
                  "\tstems = table.freeze({"])
    for stem in STEMS:
        lines.append(f'\t\t{stem} = "rbxassetid://{stems[stem]}",')
    lines.extend(["\t}),", "\ttempo = table.freeze(tempo),", "\tcharts = table.freeze({"])
    for role, levels in tracks.items():
        lines.append(f"\t\t{role} = table.freeze({{")
        for level, notes in levels.items():
            lines.append(f"\t\t\t{level} = chart({{")
            for tick, lane, length in notes:
                start = seconds(tick)
                sustain = seconds(tick + length) - start
                lines.append(f"\t\t\t\t{decimal(start)}, {lane}, {decimal(sustain)},")
            lines.append("\t\t\t}),")
        lines.append("\t\t}),")
    return "\n".join(lines + ["\t}),", "})", ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--id", required=True)
    parser.add_argument("--duration-ms", type=int)
    for stem in STEMS:
        parser.add_argument("--" + stem.lower(), required=True, help="Roblox asset ID")
    args = parser.parse_args()
    try:
        text = args.source.read_text(encoding="utf-8-sig")
        assets = {stem: getattr(args, stem.lower()) for stem in STEMS}
        module = convert(text, args.id, args.duration_ms, stems=assets)
        args.output.write_text(module, encoding="utf-8", newline="\n")
    except (OSError, KeyError, ValueError, IndexError, ZeroDivisionError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
