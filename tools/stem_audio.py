"""Processamento em blocos para stems estéreo. Todas as posições são em amostras."""
from contextlib import ExitStack

import numpy as np
import soundfile as sf

INSTRUMENTS = ("guitar", "bass", "drums")
REFERENCES = (*INSTRUMENTS, "vocals", "other", "piano")
MODEL_RATE = 44100
# Headroom before the Demucs WAV writer (some versions clamp even float WAV).
INPUT_GAIN = 0.25


def clean_stems(folder, output, frames, cleanup):
    """Use competing sources as evidence, never add them to the three outputs."""
    names = REFERENCES if cleanup else INSTRUMENTS
    with ExitStack() as stack:
        sources = []
        for name in names:
            path = folder / f"{name}.wav"
            if not path.is_file() or path.is_symlink():
                raise ValueError(f"Demucs não gerou {path.name}.")
            audio = stack.enter_context(sf.SoundFile(path))
            if (audio.samplerate, audio.channels, len(audio)) != (MODEL_RATE, 2, frames):
                raise ValueError(f"Demucs: formato ou duração incorreta em {path.name}.")
            sources.append(audio)
        targets = [stack.enter_context(sf.SoundFile(output / f"{name}.wav", "x",
                                                    MODEL_RATE, 2, subtype="FLOAT"))
                   for name in INSTRUMENTS]
        for block in separate_blocks(sources, frames, cleanup):
            for target, samples in zip(targets, block):
                target.write(samples / INPUT_GAIN)


def separate_blocks(sources, frames, cleanup):
    """Overlap-add with common stereo masks to keep the stereo image and phase."""
    size, hop, batch = 2048, 512, 96
    # Periodic Hann, 75% overlap. Four shifted squared windows sum to 1.5.
    window = np.hanning(size + 1)[:-1].astype("float32")
    synthesis = window / 1.5
    tail = size - hop
    carry = np.zeros((3, tail, 2), dtype="float32")
    for start in range(-tail, frames, hop * batch):
        count = min(batch, (frames - start + hop - 1) // hop)
        step = count * hop
        length = step + tail
        left = max(0, -start)
        data = np.zeros((len(sources), length, 2), dtype="float32")
        for row, source in zip(data, sources):
            source.seek(max(0, start))
            source.read(out=row[left:], fill_value=0)
        if not np.isfinite(data).all() or np.abs(data).max() >= 1:
            raise ValueError("Saída do Demucs com amostras inválidas ou saturadas.")
        if not cleanup:
            yield data[:, left:min(step, frames - start)]
            continue
        slices = np.lib.stride_tricks.sliding_window_view(data, size, axis=1)[:, ::hop]
        spec = np.fft.rfft(slices * window, axis=-1)
        power = (np.abs(spec) ** 2).sum(axis=2)
        # Only attenuate bins where a competing source clearly dominates.
        # A 0.5 floor avoids hard gating tails and shared harmonics.
        ratio = power[:3] / (power.sum(axis=0) + 1e-18)
        mask = 0.5 + 0.5 * np.minimum(1, 4 * ratio)
        # Smooth without borrowing attenuation from neighbouring empty bins.
        middle = mask[:, :, 1:-1]
        middle[:] = np.maximum(middle, (mask[:, :, :-2] + 2 * middle + mask[:, :, 2:]) / 4)
        spec[:3] *= mask[:, :, None, :]
        cleaned = np.fft.irfft(spec[:3], axis=-1)
        cleaned *= synthesis
        result = np.zeros((3, length, 2), dtype="float32")
        result[:, :tail] = carry
        for i in range(count):
            result[:, i * hop:i * hop + size] += cleaned[:, i].transpose(0, 2, 1)
        yield result[:, left:min(step, frames - start)]
        carry = result[:, step:]


def measure(paths):
    """Read PCM or gapless MP3, checking each stem and the unity-gain sum."""
    with ExitStack() as stack:
        streams = [stack.enter_context(sf.SoundFile(path)) for path in paths]
        rate = streams[0].samplerate
        if rate not in (MODEL_RATE, 48000) or any(
                s.samplerate != rate or s.channels != 2 for s in streams):
            raise ValueError("Esperado estéreo em 44,1 ou 48 kHz na mesma taxa.")
        peaks = np.zeros(len(streams) + 1)
        lengths = np.zeros(len(streams), dtype=int)
        while True:
            mix = np.zeros((65536, 2), dtype="float32")
            active = False
            for i, stream in enumerate(streams):
                block = stream.read(len(mix), dtype="float32")
                if len(block):
                    active = True
                    lengths[i] += len(block)
                    if not np.isfinite(block).all():
                        raise ValueError(f"Amostras inválidas em {paths[i].name}.")
                    peaks[i] = max(peaks[i], np.abs(block).max())
                    mix[:len(block)] += block
            if not active:
                break
            peaks[-1] = max(peaks[-1], np.abs(mix).max())
        return rate, lengths, peaks
