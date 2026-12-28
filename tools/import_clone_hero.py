r"""Convert a Clone Hero .chart or .mid to one strict module under src/shared/Songs.

python tools/import_clone_hero.py notes.chart \
    --id jet-pilot --duration-ms 129348 \
    --guitar 140704063511388 --bass 74276979360704 \
    --drums 133184222252861 --backing 101973932132693

Only five-lane playable notes are exported. Modifier flags, events and lyrics
are not notes. Durations use audio length if supplied, otherwise the later
of the end event and final sustain. No audio files are read or uploaded.
"""
import argparse
import configparser
import json
import re
from bisect import bisect_right
from collections import defaultdict, deque
from fractions import Fraction
from pathlib import Path

TRACKS = {"Guitar": "Single", "Bass": "DoubleBass", "Drums": "Drums"}
STEMS = (*TRACKS, "Backing")


SONGS = Path(__file__).resolve().parents[1] / "src" / "shared" / "Songs"
MIDI_TRACKS = {
    "Single": ("PART GUITAR", "T1 GEMS", "GUITAR"),
    "DoubleBass": ("PART BASS", "BASS", "PART RHYTHM", "RHYTHM"),
    "Drums": ("PART DRUMS", "PART DRUM", "DRUMS", "PART DRUMS_2X"),
}
LEVELS = ("Easy", "Medium", "Hard", "Expert")


SLUG = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")
MODULE_ID = re.compile(r'^\s*(?:local\s+)?id\s*=\s*["\']([a-z0-9-]+)["\']', re.M)


def validate_slug(slug):
    if (not SLUG.fullmatch(slug) or len(slug) > 128
            or re.fullmatch(r"con|prn|aux|nul|com[0-9]|lpt[0-9]", slug)):
        raise ValueError("ID inválido. Use letras minúsculas, números e hífens.")
    return slug


def find_song(folder, slug):
    validate_slug(slug)
    matches = []
    for path in folder.glob("*.luau"):
        if path.is_symlink() or not path.is_file():
            continue
        found = MODULE_ID.search(path.read_text(encoding="utf-8-sig"))
        if found and found[1] == slug:
            matches.append(path)
    if len(matches) > 1:
        raise ValueError(f"ID duplicado no catálogo: {slug}. Nenhum arquivo alterado.")
    return matches[0] if matches else None


def destination(folder, slug):
    existing = find_song(folder, slug)
    target = folder / f"{slug}.luau"
    if existing or target.exists() or target.is_symlink():
        raise ValueError(f"Já existe: {existing or target}. Escolha outro ID ou use --remove.")
    return target


def read_text(path):
    raw = path.read_bytes()
    if raw.startswith((b"\xff\xfe", b"\xfe\xff")):
        return raw.decode("utf-16")
    try:
        return raw.decode("utf-8-sig")
    except UnicodeDecodeError:
        return raw.decode("cp1252")


def midi_notes(track, suffix, ppq):
    """Pair note events per channel. Keep fret modifiers separate from playable notes."""
    active = defaultdict(deque)
    tick = 0
    for event in track:
        tick += event.time
        if event.type not in ("note_on", "note_off"):
            continue
        key = (event.channel, event.note)
        if event.type == "note_on" and event.velocity:
            active[key].append(tick)
            continue
        if not active[key]:
            continue
        start = active[key].popleft()
        for index, level in enumerate(LEVELS):
            lane = event.note - (60 + index * 12)
            if suffix == "Drums":
                if lane == -1 and level == "Expert":
                    lane = 0  # Expert+ kick
                elif lane == 5:
                    lane = 4  # Fold fifth pad into the outer pad.
            elif lane in (5, 6):
                yield level + suffix, (str(start), "F HOPO" if lane == 5 else "F STRUM")
                break
            elif lane == -1:
                lane = 0  # Open fret. Phase Shift open markers already use green.
            if 0 <= lane <= 4:
                length = tick - start
                # Rock Band uses short MIDI gates even for taps.
                if suffix == "Drums" or length * 3 < ppq:
                    length = 0
                yield level + suffix, (str(start), f"N {lane} {length}")
                break


def midi_sections(path):
    try:
        import mido
    except ImportError as exc:
        raise ValueError("Instale o leitor MIDI com python -m pip install mido") from exc
    # Phase Shift encodes all difficulties with 0xff in some SysEx messages.
    midi = mido.MidiFile(path, clip=True)
    ppq = midi.ticks_per_beat
    if ppq <= 0 or midi.type == 2:
        raise ValueError("MIDI precisa de uma linha de tempo comum em PPQ (tipo 0 ou 1).")
    data = {"Song": [("Resolution", str(ppq))], "Events": []}
    tempos = {0: 500000}
    named = {}
    for track in midi.tracks:
        name = track.name.strip().upper()
        named.setdefault(name, track)
        tick = 0
        for event in track:
            tick += event.time
            if event.type == "set_tempo":
                tempos[tick] = event.tempo
            elif event.type in ("text", "marker") and event.text.strip().lower() == "[end]":
                data["Events"].append((str(tick), 'E "end"'))
    # Preserve integer microseconds/quarter without rounding to integer milli-BPM.
    data["SyncTrack"] = [(str(t), f"B {Fraction(60_000_000_000, us)}")
                         for t, us in sorted(tempos.items())]
    for suffix, aliases in MIDI_TRACKS.items():
        for name in aliases:
            if name in named:
                notes = list(midi_notes(named[name], suffix, ppq))
                if notes:
                    for section, note in notes:
                        data.setdefault(section, []).append(note)
                    break
    return data


def load_source(path):
    """Read adjacent song.ini and normalize both formats to the same section model."""
    ini = path.with_name("song.ini")
    metadata = {}
    if ini.is_file():
        config = configparser.ConfigParser(interpolation=None, strict=False, allow_no_value=True)
        try:
            config.read_string(read_text(ini))
        except configparser.Error as exc:
            raise ValueError(f"song.ini inválido: {exc}") from exc
        for name in config.sections():
            if name.lower() == "song":
                metadata = dict(config[name])
    if path.suffix.lower() in (".mid", ".midi"):
        data = midi_sections(path)
    elif path.suffix.lower() == ".chart":
        data = sections(read_text(path))
    else:
        raise ValueError("Use notes.chart ou notes.mid")
    song = dict(data["Song"])
    artist, _, title = path.parent.name.partition(" - ")
    song["Name"] = metadata.get("name") or song.get("Name") or title
    song["Artist"] = metadata.get("artist") or song.get("Artist") or (artist if title else "")
    for key in ("Genre", "Instrumental"):
        if metadata.get(key.lower()):
            song[key] = metadata[key.lower()]
    if metadata.get("delay"):
        song["Offset"] = str(Fraction(song.get("Offset", "0")) + Fraction(metadata["delay"]) / 1000)
    data["Song"] = list(song.items())
    return data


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
        changes = {int(k): Fraction(v.split()[1]) for k, v in data["SyncTrack"]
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


def playable(rows, *, drums=False):
    notes = {}
    for key, event in rows:
        fields = event.split()
        if fields[:1] != ["N"]:
            continue
        lane, length = map(int, fields[1:])
        tick = int(key)
        if tick < 0 or length < 0:
            raise ValueError("Negative note position or length")
        if drums and lane == 5:
            lane = 4
        elif drums and lane == 32:
            lane = 0
        elif lane == 7:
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
        native = {level: playable(data.get(level + suffix, []), drums=role == "Drums")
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


def hopo_ticks(data, role, level, notes, resolution):
    """Single fret changes within a third of a beat, overridden by source flags."""
    if role == "Drums":
        return set()
    suffix = TRACKS[role]
    # Follow select's source priority, including Hard -> Medium and reductions.
    priority = {"Easy": ("Easy", "Medium", "Hard", "Expert"),
                "Medium": ("Medium", "Hard", "Expert", "Easy"),
                "Expert": ("Expert", "Hard", "Medium", "Easy")}
    rows = next((data[d + suffix] for d in priority[level]
                 if data.get(d + suffix) and playable(data[d + suffix])), [])
    flags = defaultdict(set)
    for tick, event in rows:
        tag = tuple(event.split()[:2])
        if tag in {("N", "5"), ("N", "6"), ("F", "HOPO"), ("F", "STRUM")}:
            flags[int(tick)].add(tag)
    result = set()
    for i in range(1, len(notes)):
        tick, lane, _ = notes[i]
        prev, prior_lane, _ = notes[i - 1]
        if (lane == prior_lane or tick == prev or (i >= 2 and notes[i - 2][0] == prev)
                or (i + 1 < len(notes) and notes[i + 1][0] == tick)):
            continue
        linked = (tick - prev) * 3 <= resolution
        marks = flags.get(tick, ())
        if ("N", "5") in marks:
            linked = not linked
        if ("N", "6") in marks or ("F", "HOPO") in marks:
            linked = True
        if linked and ("F", "STRUM") not in marks:
            result.add(tick)
    return result


def decimal(value):
    return f"{float(value):.12f}".rstrip("0").rstrip(".")


def chart_end(data, tracks):
    seconds = Timeline(data).seconds
    return max(seconds(t + n) for levels in tracks.values() for notes in levels.values()
               for t, _, n in notes)


def convert(text, song_id, duration_ms=None, *, stems, tracks=None):
    if any(not re.fullmatch(r"[1-9][0-9]*", stems.get(key, "")) for key in STEMS):
        raise ValueError("Provide four positive numeric Roblox asset IDs")
    validate_slug(song_id)
    data = sections(text) if isinstance(text, str) else text
    timeline = Timeline(data)
    seconds = timeline.seconds
    metadata = dict(data["Song"])
    title, artist = metadata.get("Name", "").strip(), metadata.get("Artist", "").strip()
    if not title or not artist:
        raise ValueError("Missing Song.Name or Song.Artist")
    tracks = tracks if tracks is not None else select(data)
    last = chart_end(data, tracks)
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
        "\tfor i = 1, #values, 4 do",
        "\t\tlocal note: Types.NoteEvent = {",
        '\t\t\ttime = values[i], lane = values[i + 1], duration = values[i + 2], kind = if values[i + 3] == 1 then "hopo" else "normal",',
        "\t\t}", "\t\ttable.insert(notes, table.freeze(note))", "\tend",
        "\treturn table.freeze({ trackId = id, duration = duration, notes = table.freeze(notes) })",
        "end", "", "local tempo: { Types.Tempo } = {",
    ]
    for tick, time, rate in zip(timeline.ticks, timeline.times, timeline.rates):
        beat = Fraction(tick, timeline.resolution)
        period = rate * timeline.resolution
        lines.append(f"\ttable.freeze({{ time = {decimal(time)}, beat = {decimal(beat)}, period = {decimal(period)} }}),")
    lines.extend(["}", "", "return table.freeze({", "\tid = id, durationSeconds = duration, looping = false, hopoDefined = true,",
                  f"\ttitle = {json.dumps(title, ensure_ascii=False)},",
                  f"\tartist = {json.dumps(artist, ensure_ascii=False)},"])
    genre = metadata.get("Genre", "").strip()
    if genre:
        lines.append(f"\tgenre = {json.dumps(genre, ensure_ascii=False)},")
    instrumental = metadata.get("Instrumental", "").strip().lower()
    if instrumental in {"true", "false", "1", "0", "yes", "no"}:
        enabled = instrumental in {"true", "1", "yes"}
        lines.append(f"\tinstrumental = {str(enabled).lower()},")
    lines.append("\tstems = table.freeze({")
    for stem in STEMS:
        lines.append(f'\t\t{stem} = "rbxassetid://{stems[stem]}",')
    # Legacy metadata only. The live mixer consumes four channels.
    lines.append(f'\t\tVocals = "rbxassetid://{stems["Backing"]}",')
    lines.extend(["\t}),", "\ttempo = table.freeze(tempo),", "\tcharts = table.freeze({"])
    for role, levels in tracks.items():
        lines.append(f"\t\t{role} = table.freeze({{")
        for level, notes in levels.items():
            lines.append(f"\t\t\t{level} = chart({{")
            linked = hopo_ticks(data, role, level, notes, timeline.resolution)
            for i in range(0, len(notes), 6):
                row = []
                for tick, lane, length in notes[i:i + 6]:
                    start = seconds(tick)
                    sustain = seconds(tick + length) - start
                    row.append(f"{decimal(start)}, {lane}, {decimal(sustain)}, {int(tick in linked)},")
                lines.append("\t\t\t\t" + " ".join(row))
            lines.append("\t\t\t}),")
        lines.append("\t\t}),")
    return "\n".join(lines + ["\t}),", "})", ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path, nargs="?")
    parser.add_argument("--id", required=True)
    parser.add_argument("--duration-ms", type=int)
    for stem in STEMS:
        parser.add_argument("--" + stem.lower(), required=True, help="Roblox asset ID")
    args = parser.parse_args()
    try:
        data = load_source(args.source)
        assets = {stem: getattr(args, stem.lower()) for stem in STEMS}
        module = convert(data, args.id, args.duration_ms, stems=assets)
        output = args.output or destination(SONGS, args.id)
        output.parent.mkdir(parents=True, exist_ok=True)
        with output.open("x", encoding="utf-8", newline="\n") as stream:
            stream.write(module)
        print(output)
    except (OSError, EOFError, KeyError, ValueError, IndexError, ZeroDivisionError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
