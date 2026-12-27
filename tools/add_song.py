"""Assistente local para preparar stems e cadastrar músicas no Blox Hero."""
import argparse
import math
import re
import shutil
import subprocess
import sys
import tempfile
import unicodedata
import wave
from datetime import datetime
from pathlib import Path

from import_clone_hero import (
    SONGS, STEMS, TRACKS, Timeline, convert, destination, find_song, load_source, select, validate_slug,
)

FORMATS = {".ogg": "ogg", ".opus": "ogg", ".mp3": "mp3", ".wav": "wav",
           ".flac": "flac", ".m4a": "mov"}
RATE = 48000
MODEL = "htdemucs_6s"
SILENT_ID = "101973932132693"
SINGLE_MARKER = ".bloxhero-single-track"


def slugify(title):
    plain = unicodedata.normalize("NFKD", title).encode("ascii", "ignore").decode()
    return re.sub("[^a-z0-9]+", "-", plain.lower()).strip("-")


def remove(slug):
    path = find_song(SONGS, slug)
    if not path:
        raise ValueError(f"Música não encontrada: {slug}")
    if input(f"Retirar {path.name} do catálogo? Digite {slug} para confirmar: ").strip() != slug:
        print("Cancelado. Nenhum arquivo alterado.")
        return
    archive = SONGS.parents[2] / ".cache" / "removed-songs"
    archive.mkdir(parents=True, exist_ok=True)
    backup = archive / (datetime.now().strftime("%Y%m%d-%H%M%S-%f-") + path.name)
    path.rename(backup)
    print(f"Removida. Para restaurar, mova este arquivo de volta para {SONGS}:\n{backup}")


def ffmpeg_path():
    exe = shutil.which("ffmpeg")
    if exe:
        return exe
    try:
        import imageio_ffmpeg
        return imageio_ffmpeg.get_ffmpeg_exe()
    except (ImportError, RuntimeError) as exc:
        raise ValueError("Instale FFmpeg com python -m pip install imageio-ffmpeg") from exc


def run(exe, *args):
    command = [exe, "-nostdin", "-hide_banner", "-loglevel", "error", "-xerror", "-n", *args]
    result = subprocess.run(command, capture_output=True, encoding="utf-8", errors="replace")
    if result.returncode:
        raise ValueError(f"FFmpeg: {result.stderr.strip() or result.returncode}")
    return result.stdout


def sources(folder):
    """Prefer a complete stem over split copies. Never include vocals or preview."""
    files = {}
    for path in sorted(folder.iterdir()):
        if path.is_file() and path.suffix.lower() in FORMATS:
            files.setdefault(path.stem.lower(), []).append(path)

    def take(*aliases):
        for name in aliases:
            if name in files:
                if len(files[name]) > 1:
                    raise ValueError(f"Há mais de uma versão de {name}. Mantenha apenas uma.")
                return files[name]
        return []

    parts = {
        "Guitar": take("guitar"),
        "Bass": take("bass", "rhythm"),
        "Drums": take("drums") or [p for i in range(1, 5) for p in take(f"drums_{i}")],
        "Backing": take("backing", "song") + take("keys"),
    }
    if not any(parts.values()):
        raise ValueError("Não encontrei stems de áudio compatíveis.")
    return parts


def decode(exe, inputs, target):
    args = []
    for path in inputs:
        args.extend(["-protocol_whitelist", "file", "-f", FORMATS[path.suffix.lower()], "-i", path])
    graph = "".join(f"[{i}:a:0]aresample={RATE},aformat=channel_layouts=stereo[a{i}];"
                    for i in range(len(inputs)))
    graph += "".join(f"[a{i}]" for i in range(len(inputs)))
    if len(inputs) > 1:
        graph += (f"amix=inputs={len(inputs)}:duration=longest:normalize=0,"
                  "alimiter=limit=0.95:level=0:latency=1[out]")
    else:
        graph += "anull[out]"
    run(exe, *args, "-filter_complex", graph, "-map", "[out]", "-c:a", "pcm_s16le", target)
    with wave.open(str(target), "rb") as wav:
        return wav.getnframes()


def separate(exe, mix, temp):
    print("Modo Single Track detectado: iniciando separação automática via Demucs...", flush=True)
    # Normalize compressed formats even when only imageio-ffmpeg is installed.
    audio = temp / "song.wav"
    if not 0 < decode(exe, [mix], audio) < RATE * 420:
        raise ValueError("O áudio precisa ter duração positiva e inferior a 7 minutos.")
    result = subprocess.run([sys.executable, "-m", "demucs", "-n", MODEL,
                             "--shifts", "2", "-o", str(temp), str(audio)])
    if result.returncode:
        raise ValueError("Demucs falhou. Confira a saída acima, a instalação "
                         "(python -m pip install demucs) e o acesso ao modelo.")
    stems = {}
    for key in TRACKS:
        path = temp / MODEL / audio.stem / f"{key.lower()}.wav"
        if not path.is_file() or path.is_symlink() or not path.stat().st_size:
            raise ValueError(f"Demucs não gerou {path.name}.")
        stems[key] = [path]
    return stems


def publish(files):
    """Only roll back new files from this run if copying is interrupted."""
    created = []
    try:
        for source, target in files:
            with source.open("rb") as src, target.open("xb") as dest:
                created.append(target)
                shutil.copyfileobj(src, dest)
    except BaseException:
        for target in reversed(created):
            target.unlink(missing_ok=True)
        raise


def verify(exe, paths):
    """Decode each MP3 completely, including gapless trimming, before accepting IDs."""
    durations = []
    for path in paths:
        if not path.is_file() or path.is_symlink() or not 0 < path.stat().st_size < 20_000_000:
            raise ValueError(f"MP3 ausente, inválido ou grande demais: {path}")
        log = run(exe, "-f", "mp3", "-i", path, "-progress", "pipe:1", "-f", "null", "-")
        times = re.findall(r"^out_time_us=(\d+)$", log, re.M)
        if not times or int(times[-1]) == 0:
            raise ValueError(f"Sem áudio decodificável: {path}")
        durations.append(int(times[-1]))
    if max(durations) - min(durations) > 1000:
        raise ValueError("Os MP3 têm durações diferentes. Prepare novamente os arquivos.")
    if max(durations) >= 420_000_000:
        raise ValueError("A faixa excede o limite de duração para upload.")
    return math.ceil(max(durations) / 1000)


def prepare(folder, slug, resume=False):
    validate_slug(slug)
    exe = ffmpeg_path()
    output = folder / "roblox_upload"
    if output.resolve().parent != folder.resolve() or output.is_symlink():
        raise ValueError("A saída precisa ficar dentro da pasta da música.")
    marker = folder / SINGLE_MARKER
    paths = {k: output / f"{slug}_{k.lower()}.mp3" for k in STEMS}
    if resume:
        if marker.is_file():
            paths.pop("Backing")
        return verify(exe, paths.values())
    if any(p.exists() or p.is_symlink() for p in paths.values()):
        raise ValueError("Já existem MP3 de destino. Use --resume ou mova-os antes de refazer.")
    parts = sources(folder)
    backing = parts["Backing"]
    mix = backing[0] if len(backing) == 1 and backing[0].stem.lower() == "song" else None
    reuse = marker.is_file()
    if reuse:
        expected = {k: [folder / f"{k.lower()}.wav"] for k in TRACKS}
        if (not mix or marker.read_text(encoding="utf-8") != mix.name
                or any(parts[k] != expected[k] for k in TRACKS)):
            raise ValueError("Pacote Single Track alterado. Confira os WAVs e " + SINGLE_MARKER)
    needs_separation = mix is not None and not any(parts[k] for k in TRACKS)
    if reuse or needs_separation:
        paths.pop("Backing")
        del parts["Backing"]
    output.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output) as scratch:
        temp = Path(scratch)
        files = []
        if needs_separation:
            parts = separate(exe, mix, temp)
            stamp = temp / SINGLE_MARKER
            stamp.write_text(mix.name, encoding="utf-8")
            files.append((stamp, marker))
            for inputs in parts.values():
                wav = inputs[0]
                files.append((wav, folder / wav.name))
        frames = 0
        for stem, inputs in parts.items():
            print(f"  {stem}: {', '.join(p.name for p in inputs) or 'ausente, canal silencioso'}")
            if inputs:
                frames = max(frames, decode(exe, inputs, temp / f"{stem}.wav"))
        if not 0 < frames < RATE * 420:
            raise ValueError("O áudio precisa ter duração positiva e inferior a 7 minutos.")
        for stem, path in paths.items():
            args = (["-i", temp / f"{stem}.wav"] if parts[stem] else
                    ["-f", "lavfi", "-i", f"anullsrc=r={RATE}:cl=stereo"])
            run(exe, *args, "-af", f"apad=whole_len={frames},atrim=end_sample={frames}",
                "-map_metadata", "-1", "-c:a", "libmp3lame", "-b:a", "192k", temp / path.name)
        duration = verify(exe, [temp / path.name for path in paths.values()])
        files.extend((temp / path.name, path) for path in paths.values())
        publish(files)
        for path in paths.values():
            print(f"  OK  {path.name}")
    return duration


def asset_id(stem):
    while True:
        entry = input(f"  {stem} — Asset ID: ").strip()
        match = re.fullmatch(r"(?:rbxassetid://)?([1-9][0-9]{0,18})", entry)
        if match and int(match[1]) < 2**63:
            return match[1]
        print("Use o ID numérico positivo ou rbxassetid:// seguido do ID.")


def add(folder, slug, resume, prepare_only):
    print("ETAPA A  /  Partitura e áudio")
    folder = folder or input("Pasta da música: ").strip().strip("\"'")
    if not folder:
        raise ValueError("Informe uma pasta.")
    folder = Path(folder).expanduser().resolve()
    files = {p.name.lower(): p for p in folder.iterdir() if p.is_file()}
    source = next((files[n] for n in ("notes.chart", "notes.mid", "notes.midi") if n in files), None)
    if source is None:
        raise ValueError("Pasta sem notes.chart ou notes.mid.")
    data = load_source(source)
    meta = dict(data["Song"])
    for key, label in (("Name", "Título"), ("Artist", "Artista")):
        if not meta.get(key, "").strip():
            meta[key] = input(label + ": ").strip()
            if not meta[key]:
                raise ValueError(f"{label} obrigatório.")
    data["Song"] = list(meta.items())
    slug = slug or slugify(meta["Name"]) or input("ID da música: ").strip()
    target = destination(SONGS, slug)
    print(f"{meta['Artist']} — {meta['Name']}  /  {source.name}  /  ID: {slug}")
    tracks = select(data)
    for role, levels in tracks.items():
        print(f"  {role}: " + ", ".join(f"{k} {len(v)}" for k, v in levels.items()))
    duration = prepare(folder, slug, resume)
    clock = Timeline(data)
    if any(clock.seconds(t + n) * 1000 > duration for levels in tracks.values()
           for notes in levels.values() for t, _, n in notes):
        raise ValueError("A partitura termina depois do áudio. Confira o pacote e o delay do song.ini.")
    print(f"Áudio validado ({duration / 1000:.3f} s): {folder / 'roblox_upload'}")
    if prepare_only:
        print("Para continuar, execute python tools/add_song.py --resume")
        return
    single = (folder / SINGLE_MARKER).is_file()
    channels = TRACKS if single else STEMS
    print(f"\nETAPA B  /  Envie os {len(channels)} MP3 ao Creator Hub e autorize a experiência.")
    if single:
        print(f"Backing e Vocals silenciosos: rbxassetid://{SILENT_ID}")
    print("Cole os IDs aprovados. Para parar e retomar depois, use Ctrl+C e --resume.")
    stems = {stem: asset_id(stem) for stem in channels}
    if single:
        stems["Backing"] = SILENT_ID
    module = convert(data, slug, duration, stems=stems)
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open("x", encoding="utf-8", newline="\n") as stream:
        stream.write(module)
    print(f"Cadastrada: {target}\nReinicie o teste no Studio após a sincronização do Rojo.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--folder", help="Pasta que contém notes.chart ou notes.mid")
    parser.add_argument("--id", help="ID alternativo, por exemplo artista-musica")
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--remove", metavar="ID", help="Retirar uma música do catálogo")
    action.add_argument("--prepare-only", action="store_true", help="Parar antes dos Asset IDs")
    action.add_argument("--resume", action="store_true", help="Reutilizar os MP3 já preparados")
    args = parser.parse_args()
    try:
        if args.remove is not None:
            remove(args.remove)
        else:
            add(args.folder, args.id, args.resume, args.prepare_only)
    except (KeyboardInterrupt, EOFError):
        print("\nInterrompido. Nenhum upload automático.")
        return 1
    except (OSError, ValueError, KeyError, IndexError, ZeroDivisionError, wave.Error) as exc:
        print(f"Erro: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
