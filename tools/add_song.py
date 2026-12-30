"""Assistente local para preparar stems e cadastrar músicas no Wacken Hero."""
import argparse
import hashlib
import json
import math
import re
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path
from time import perf_counter

import soundfile as sf

from stem_audio import INPUT_GAIN, MODEL_RATE, clean_stems, measure
from import_clone_hero import (
    SONGS, STEMS, TRACKS, chart_end, convert, destination, find_song, load_source, select, validate_slug,
)

FORMATS = {".ogg": "ogg", ".opus": "ogg", ".mp3": "mp3", ".wav": "wav",
           ".flac": "flac", ".m4a": "mov"}
RATE = 48000
MODEL = "htdemucs_6s"
PROFILES = {"fast": (1, 0.25), "balanced": (2, 0.25), "high-quality": (4, 0.5)}
SILENT_ID = "101973932132693"
SINGLE_MARKER = ".wackenhero-single-track"


def single_marker(folder):
    """Preserva o cache de pacotes preparados antes da mudança de nome."""
    current = folder / SINGLE_MARKER
    legacy = folder / ".bloxhero-single-track"
    return legacy if not current.exists() and legacy.is_file() else current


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


def decode(exe, inputs, target, rate, gain=1):
    args = []
    for path in inputs:
        args.extend(["-protocol_whitelist", "file", "-f", FORMATS[path.suffix.lower()], "-i", path])
    graph = "".join(f"[{i}:a:0]aresample={rate}:filter_size=64:osf=fltp,aformat=channel_layouts=stereo[a{i}];"
                    for i in range(len(inputs)))
    graph += "".join(f"[a{i}]" for i in range(len(inputs)))
    if len(inputs) > 1:
        graph += f"amix=inputs={len(inputs)}:duration=longest:normalize=0,"
    graph += f"volume={gain}[out]"
    run(exe, *args, "-filter_complex", graph, "-map", "[out]", "-c:a", "pcm_f32le", target)
    return sf.info(target).frames


def is_model_pcm(path):
    info = sf.info(path)
    return (info.format, info.subtype, info.samplerate, info.channels) == ("WAV", "FLOAT", MODEL_RATE, 2)


def separate(exe, mix, temp, profile, cleanup, min_ms):
    print("Modo Single Track detectado: iniciando separação automática via Demucs...", flush=True)
    audio = temp / "song.wav"
    frames = decode(exe, [mix], audio, MODEL_RATE, INPUT_GAIN)
    check_length(frames, MODEL_RATE, min_ms)
    shifts, overlap = PROFILES[profile]
    # Demucs already selects CUDA when available. Don't load torch twice.
    start = perf_counter()
    print(f"  {MODEL}: shifts={shifts}, overlap={overlap}, limpeza={cleanup}", flush=True)
    result = subprocess.run([sys.executable, "-m", "demucs", "-n", MODEL,
                             "--shifts", str(shifts), "--overlap", str(overlap),
                             "--float32", "--clip-mode", "none", "-o", str(temp), str(audio)])
    if result.returncode:
        raise ValueError("Demucs falhou. Confira a saída acima, a instalação "
                         "(python -m pip install demucs) e o acesso ao modelo.")
    separated = perf_counter()
    print(f"  Demucs: {separated - start:.2f} s", flush=True)
    clean_stems(temp / MODEL / audio.stem, temp, frames, cleanup)
    print(f"  Pós-processamento: {perf_counter() - separated:.2f} s", flush=True)
    return {key: [temp / f"{key.lower()}.wav"] for key in TRACKS}


def check_length(frames, rate, min_ms):
    if not 0 < frames < rate * 420:
        raise ValueError("O áudio precisa ter duração positiva e inferior a 7 minutos.")
    if math.ceil(frames * 1000 / rate) < min_ms:
        raise ValueError("A partitura termina depois do áudio. Confira o pacote e o delay do song.ini.")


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


class PeakOverflow(ValueError):
    def __init__(self, peak):
        super().__init__("Saturação nos MP3 ou na soma. Reduza o ganho das fontes.")
        self.peak = peak


def verify(exe, paths, single=False, expected=None):
    """Validate the actual decoded upload, including the sum after lossy coding."""
    paths = list(paths)
    for path in paths:
        if not path.is_file() or path.is_symlink() or not 0 < path.stat().st_size < 20_000_000:
            raise ValueError(f"MP3 ausente, inválido ou grande demais: {path}")
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(lambda path: run(exe, "-f", "mp3", "-i", path, "-f", "null", "-"), paths))
    rate, lengths, peaks = measure(paths)
    if min(lengths) != max(lengths) or (expected and (rate, lengths[0]) != expected):
        raise ValueError("Duração dos MP3 divergente. Prepare novamente os arquivos.")
    check_length(int(lengths[0]), rate, 0)
    for path, peak in zip(paths, peaks):
        if peak < 1e-6:
            if single:
                raise ValueError(f"Canal separado silencioso: {path.name}")
            print(f"  Atenção: {path.name} está silencioso.")
    if max(peaks) >= 1:
        raise PeakOverflow(max(peaks))
    print(f"  {rate} Hz, {lengths[0]} amostras. Pico da soma: "
          f"{20 * math.log10(max(peaks[-1], 1e-12)):.1f} dBFS")
    return math.ceil(int(lengths[0]) * 1000 / rate)


def mix_signature(mix):
    with mix.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def validate_cache(marker, mix, profile, cleanup, resume):
    raw = marker.read_text(encoding="utf-8")
    if raw == mix.name:
        print("  Separação antiga sem assinatura. Confira a origem dos WAVs.")
        return
    try:
        info = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise ValueError("Marcador Single Track inválido.") from exc
    if (not isinstance(info, dict) or info.get("mix") != mix.name
            or info.get("sha256") != mix_signature(mix)):
        raise ValueError("Mixagem alterada. Separe novamente em uma pasta nova.")
    cached = info.get("profile")
    if cached is None and isinstance(info.get("fast"), bool):
        cached = "balanced" if info["fast"] else "high-quality"
    if not resume and (cached != profile or info.get("cleanup") != cleanup):
        raise ValueError("Perfil diferente do cache. Use uma pasta nova para comparar.")
    print("  Reutilizando separação anterior.")


def prepare(folder, slug, resume=False, *, profile="balanced", cleanup=True, min_ms=0):
    validate_slug(slug)
    exe = ffmpeg_path()
    output = folder / "roblox_upload"
    if output.resolve().parent != folder.resolve() or output.is_symlink():
        raise ValueError("A saída precisa ficar dentro da pasta da música.")
    marker = single_marker(folder)
    paths = {k: output / f"{slug}_{k.lower()}.mp3" for k in STEMS}
    if resume and not marker.is_file():
        return verify(exe, paths.values())
    if not resume and any(p.exists() or p.is_symlink() for p in paths.values()):
        raise ValueError("Já existem MP3 de destino. Use --resume ou mova-os antes de refazer.")
    parts = sources(folder)
    backing = parts["Backing"]
    mix = backing[0] if len(backing) == 1 and backing[0].stem.lower() == "song" else None
    reuse = marker.is_file()
    if reuse:
        expected = {k: [folder / f"{k.lower()}.wav"] for k in TRACKS}
        if not mix or any(parts[k] != expected[k] for k in TRACKS):
            raise ValueError("Pacote Single Track alterado. Confira os WAVs e " + marker.name)
        validate_cache(marker, mix, profile, cleanup, resume)
    if resume:
        paths.pop("Backing")
        return verify(exe, paths.values(), True)
    needs_separation = mix is not None and not any(parts[k] for k in TRACKS)
    if reuse or needs_separation:
        paths.pop("Backing")
        del parts["Backing"]
    output.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output) as scratch:
        temp = Path(scratch)
        files = []
        if needs_separation:
            parts = separate(exe, mix, temp, profile, cleanup, min_ms)
            stamp = temp / SINGLE_MARKER
            stamp.write_text(json.dumps({"mix": mix.name, "sha256": mix_signature(mix),
                                         "profile": profile, "cleanup": cleanup}), encoding="utf-8")
            files.append((stamp, marker))
            for inputs in parts.values():
                wav = inputs[0]
                files.append((wav, folder / wav.name))
        single = reuse or needs_separation
        rate = MODEL_RATE if single else RATE
        start = perf_counter()
        pcm = {}
        for stem, inputs in parts.items():
            print(f"  {stem}: {', '.join(p.name for p in inputs) or 'ausente, canal silencioso'}")
            if inputs:
                if needs_separation or (reuse and is_model_pcm(inputs[0])):
                    pcm[stem] = inputs[0]
                else:
                    pcm[stem] = temp / f"{stem}.wav"
                    decode(exe, inputs, pcm[stem], rate)
        _, lengths, peaks = measure(list(pcm.values()))
        frames = int(max(lengths))
        check_length(frames, rate, min_ms)
        if single and min(peaks[:-1]) < 1e-6:
            raise ValueError("Canal separado silencioso. Confira a mixagem original.")
        if single and min(lengths) != frames:
            raise ValueError("Os WAVs separados têm durações diferentes.")
        # Use a single attenuator for all stems. Never boost a quiet recording.
        gain = min(1, 10 ** (-2 / 20) / max(max(peaks), 1e-12))
        for attempt in range(2):
            encoded = temp / f"encode-{attempt}"
            encoded.mkdir()
            print(f"  Ganho comum: {20 * math.log10(gain):.2f} dB")

            def encode(stem):
                args = (["-f", "wav", "-i", pcm[stem]] if stem in pcm else
                        ["-f", "lavfi", "-i", f"anullsrc=r={rate}:cl=stereo"])
                run(exe, *args, "-af", f"volume={gain},apad=whole_len={frames},atrim=end_sample={frames}",
                    "-map_metadata", "-1", "-c:a", "libmp3lame", "-b:a", "320k", encoded / paths[stem].name)
                return encoded / paths[stem].name

            with ThreadPoolExecutor(max_workers=4) as pool:
                uploads = list(pool.map(encode, paths))
            try:
                duration = verify(exe, uploads, single, (rate, frames))
                break
            except PeakOverflow as exc:
                if attempt:
                    raise
                print("  Pico após codificação. Recriando os MP3 a partir dos WAVs.")
                gain *= 10 ** (-2 / 20) / exc.peak
        files.extend(zip(uploads, paths.values()))
        print(f"  Conversão e validação: {perf_counter() - start:.2f} s")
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


def add(folder, slug, resume, prepare_only, *, profile="balanced", cleanup=True):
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
    min_ms = chart_end(data, tracks) * 1000
    duration = prepare(folder, slug, resume, profile=profile, cleanup=cleanup, min_ms=min_ms)
    if duration < min_ms:
        raise ValueError("A partitura termina depois do áudio. Confira o pacote e o delay do song.ini.")
    print(f"Áudio validado ({duration / 1000:.3f} s): {folder / 'roblox_upload'}")
    if prepare_only:
        print("Para continuar, execute python tools/add_song.py --resume")
        return
    single = single_marker(folder).is_file()
    channels = TRACKS if single else STEMS
    print(f"\nETAPA B  /  Envie os {len(channels)} MP3 ao Creator Hub e autorize a experiência.")
    if single:
        print(f"Backing e Vocals silenciosos: rbxassetid://{SILENT_ID}")
    print("Cole os IDs aprovados. Para parar e retomar depois, use Ctrl+C e --resume.")
    stems = {stem: asset_id(stem) for stem in channels}
    if single:
        stems["Backing"] = SILENT_ID
    module = convert(data, slug, duration, stems=stems, tracks=tracks)
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open("x", encoding="utf-8", newline="\n") as stream:
        stream.write(module)
    print(f"Cadastrada: {target}\nReinicie o teste no Studio após a sincronização do Rojo.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--folder", help="Pasta que contém notes.chart ou notes.mid")
    parser.add_argument("--id", help="ID alternativo, por exemplo artista-musica")
    quality = parser.add_mutually_exclusive_group()
    parser.set_defaults(profile="balanced")
    quality.add_argument("--fast", dest="profile", action="store_const", const="fast",
                         help="Demucs com 1 shift e overlap de 25%% (padrão: 2 shifts e 25%%)")
    quality.add_argument("--high-quality", dest="profile", action="store_const", const="high-quality",
                         help="Demucs com 4 shifts e overlap de 50%%")
    parser.add_argument("--no-cleanup", action="store_true", help="Desativar a redução de vazamento")
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--remove", metavar="ID", help="Retirar uma música do catálogo")
    action.add_argument("--prepare-only", action="store_true", help="Parar antes dos Asset IDs")
    action.add_argument("--resume", action="store_true", help="Reutilizar os MP3 já preparados")
    args = parser.parse_args()
    try:
        if args.remove is not None:
            remove(args.remove)
        else:
            add(args.folder, args.id, args.resume, args.prepare_only,
                profile=args.profile, cleanup=not args.no_cleanup)
    except (KeyboardInterrupt, EOFError):
        print("\nInterrompido. Nenhum upload automático.")
        return 1
    except (OSError, ValueError, KeyError, IndexError, ZeroDivisionError, sf.LibsndfileError) as exc:
        print(f"Erro: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
