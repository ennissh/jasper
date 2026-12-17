"""Phase 0 simulation of S3, S4 and S5 inside a 512 MB arm64 container.

Throwaway spike code (not part of the jasper package). Each measurement runs in its own
process so RSS is attributable. Memory figures approximate a Pi Zero 2 W running the same
aarch64 wheels and models; CPU and latency figures come from a much faster CPU and are
reported raw, never as a go/no-go.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import types
import wave
from pathlib import Path

import numpy as np

MODELS = Path("/models")
OUT = Path("/out")
CLIPS = OUT / "clips"
SR = 16000
PY = sys.executable
SELF = str(Path(__file__).resolve())


def rss_kb(pid: int | str = "self") -> dict[str, int]:
    vals: dict[str, int] = {}
    with open(f"/proc/{pid}/status") as f:
        for line in f:
            if line.startswith(("VmRSS:", "VmHWM:")):
                k, v = line.split(":")
                vals[k] = int(v.split()[0])
    try:
        with open(f"/proc/{pid}/smaps_rollup") as f:
            for line in f:
                if line.startswith("Pss:"):
                    vals["Pss"] = int(line.split()[1])
    except OSError:
        pass
    return vals


def emit(name: str, data: dict[str, object]) -> None:
    print(f"RESULT {name} {json.dumps(data)}", flush=True)
    with open(OUT / f"{name}.json", "w") as f:
        json.dump(data, f, indent=2)


def to16k(audio: np.ndarray, sr: int) -> np.ndarray:
    if sr == SR:
        return audio
    n = int(len(audio) * SR / sr)
    return np.interp(np.linspace(0, len(audio) - 1, n), np.arange(len(audio)), audio)


def write_wav(path: Path, audio_f: np.ndarray) -> None:
    pcm = (np.clip(audio_f, -1, 1) * 32767).astype(np.int16)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def read_wav(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as w:
        return np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)


# --------------------------------------------------------------------------- S4: Piper
def s4_piper() -> None:
    from piper_tts import PiperVoice

    base = rss_kb()
    t0 = time.perf_counter()
    voice = PiperVoice.load(MODELS / "en_US-lessac-low.onnx")
    load_s = time.perf_counter() - t0
    after_load = rss_kb()
    text = "Wings of Fire book three. Is this what you want to play?"  # 11 words
    runs = []
    for _ in range(5):
        t0 = time.perf_counter()
        first = None
        samples = 0
        for chunk in voice.synthesize(text):
            if first is None:
                first = time.perf_counter() - t0
            samples += len(chunk.audio_float_array)
            sr = chunk.sample_rate
        runs.append({"first_chunk_s": round(first or 0, 3), "total_s": round(time.perf_counter() - t0, 3),
                     "audio_s": round(samples / sr, 2)})
    emit("s4_piper", {"voice": "en_US-lessac-low", "sample_rate": voice.config.sample_rate,
                      "rss_before_import_kb": base, "load_s": round(load_s, 3),
                      "rss_after_load_kb": after_load, "rss_end_kb": rss_kb(), "runs": runs,
                      "cpus": os.cpu_count()})


def gen_clips() -> None:
    """Synthesize wake-word positives (many voices) and negative speech as 16 kHz WAVs."""
    from piper_tts import PiperVoice, SynthesisConfig

    CLIPS.mkdir(parents=True, exist_ok=True)
    voice = PiperVoice.load(MODELS / "en_US-libritts_r-medium.onnx")
    rng = np.random.default_rng(7)
    speakers = rng.choice(voice.config.num_speakers, size=20, replace=False)

    def synth(text: str, spk: int, length: float) -> np.ndarray:
        cfg = SynthesisConfig(speaker_id=int(spk), length_scale=length)
        parts = [c.audio_float_array for c in voice.synthesize(text, syn_config=cfg)]
        return to16k(np.concatenate(parts), voice.config.sample_rate)

    for i, spk in enumerate(speakers):
        write_wav(CLIPS / f"pos_{i:02d}.wav", synth("Hey Jarvis.", spk, float(rng.uniform(0.85, 1.2))))
    negatives = [
        "Today we learn how octopuses change color to hide from sharks.",
        "Once upon a time, a little dragon lived at the edge of the forest.",
        "Hey there, kids, welcome back to another episode of the show.",
        "Jars of jam were lined up on the shelf, jasmine and apricot.",
        "The harvest was early this year, so the barn was full by August.",
        "Hey Jasmine, did you remember to feed the hamster before school?",
        "Play the next song, and turn the volume down a little please.",
        "Scientists say the James Webb telescope saw a very distant galaxy.",
    ]
    for i, text in enumerate(negatives):
        for j, spk in enumerate(speakers[:6]):
            write_wav(CLIPS / f"neg_{i:02d}_{j}.wav", synth(text, spk, 1.0))
    emit("clips", {"positives": len(speakers), "negatives": len(negatives) * 6,
                   "voice": "en_US-libritts_r-medium"})


# --------------------------------------------------------------------------- S3: wake word
def load_oww():  # type: ignore[no-untyped-def]
    # openwakeword/__init__ eagerly imports the verifier trainer (scipy + scikit-learn).
    # Stub it, which is option 3 in S3.md, so we measure only the inference path that would ship.
    stub = types.ModuleType("openwakeword.custom_verifier_model")
    stub.train_custom_verifier = None  # type: ignore[attr-defined]
    sys.modules["openwakeword.custom_verifier_model"] = stub
    from openwakeword.model import Model

    return Model(
        wakeword_models=[str(MODELS / "hey_jarvis_v0.1.onnx")],
        inference_framework="onnx",
        melspec_model_path=str(MODELS / "melspectrogram.onnx"),
        embedding_model_path=str(MODELS / "embedding_model.onnx"),
        ncpu=1,
    )


def run_stream(model, audio: np.ndarray, threshold: float = 0.5) -> tuple[int, float]:  # type: ignore[no-untyped-def]
    hits = 0
    peak = 0.0
    armed = True
    for k in range(0, len(audio) - 1280 + 1, 1280):
        score = float(model.predict(audio[k:k + 1280])["hey_jarvis_v0.1"])
        peak = max(peak, score)
        if score >= threshold and armed:
            hits += 1
            armed = False
        elif score < threshold * 0.5:
            armed = True
    return hits, peak


def s3_wake() -> None:
    base = rss_kb()
    t0 = time.perf_counter()
    model = load_oww()
    load_s = time.perf_counter() - t0
    after_load = rss_kb()
    rng = np.random.default_rng(1)

    def noise(sec: float) -> np.ndarray:
        return (rng.normal(0, 150, int(sec * SR))).astype(np.int16)

    pos_res = []
    cpu0, wall0, audio_s = time.process_time(), time.perf_counter(), 0.0
    for p in sorted(CLIPS.glob("pos_*.wav")):
        model.reset()
        clip = np.concatenate([noise(1.5), read_wav(p), noise(1.5)])
        audio_s += len(clip) / SR
        hits, peak = run_stream(model, clip)
        pos_res.append({"clip": p.name, "detected": hits > 0, "peak": round(peak, 3)})
    model.reset()
    neg = np.concatenate([np.concatenate([read_wav(n), noise(0.3)]) for n in sorted(CLIPS.glob("neg_*.wav"))])
    neg = np.concatenate([neg, noise(60)])
    audio_s += len(neg) / SR
    false_hits, neg_peak = run_stream(model, neg)
    cpu_s, wall_s = time.process_time() - cpu0, time.perf_counter() - wall0
    detected = sum(r["detected"] for r in pos_res)
    emit("s3_wake", {
        "framework": "onnx", "threads": 1, "load_s": round(load_s, 3),
        "rss_before_import_kb": base, "rss_after_load_kb": after_load, "rss_end_kb": rss_kb(),
        "positives_detected": f"{detected}/{len(pos_res)}", "positive_detail": pos_res,
        "negative_audio_min": round(len(neg) / SR / 60, 2), "false_accepts": false_hits,
        "negative_peak_score": round(neg_peak, 3),
        "audio_s": round(audio_s, 1), "cpu_s": round(cpu_s, 2), "wall_s": round(wall_s, 2),
        "cpu_fraction_of_one_core_this_host": round(cpu_s / audio_s, 4),
    })


def wake_realtime(seconds: float) -> None:
    """Live-like load for S5: one 80 ms frame every 80 ms."""
    model = load_oww()
    rng = np.random.default_rng(2)
    end = time.monotonic() + seconds
    nxt = time.monotonic()
    while time.monotonic() < end:
        model.predict(rng.normal(0, 150, 1280).astype(np.int16))
        nxt += 0.08
        time.sleep(max(0.0, nxt - time.monotonic()))


def core_stub(seconds: float) -> None:
    """Approximates the jasper core: asyncio + sqlite + pydantic + rapidfuzz + 2,000-item index."""
    import asyncio
    import sqlite3

    import pydantic
    import rapidfuzz  # noqa: F401
    from rapidfuzz import process
    from ruamel.yaml import YAML  # noqa: F401

    class Item(pydantic.BaseModel):
        title: str
        author: str
        series: str

    items = [Item(title=f"Book {i} of the Long Series Number {i % 37}", author=f"Author {i % 211}",
                  series=f"Series {i % 53}") for i in range(2000)]
    db = sqlite3.connect(":memory:")
    db.execute("create table t(title, author, series)")
    db.executemany("insert into t values (?,?,?)", [(x.title, x.author, x.series) for x in items])
    titles = [x.title for x in items]

    async def main() -> None:
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            process.extract("wings of fire three", titles, limit=5)
            await asyncio.sleep(1)

    asyncio.run(main())


def no_arena() -> None:
    """Disable onnxruntime's CPU memory arena for every session created after this call."""
    import onnxruntime as ort

    orig = ort.InferenceSession

    def make(path, sess_options=None, **kw):  # type: ignore[no-untyped-def]
        so = sess_options or ort.SessionOptions()
        so.enable_cpu_mem_arena = False
        return orig(path, sess_options=so, **kw)

    ort.InferenceSession = make  # type: ignore[misc]


def voice_combined(seconds: float, arena: bool) -> None:
    """One process: wake loop + resident Piper sharing one onnxruntime; speaks every 15 s."""
    if not arena:
        no_arena()
    from piper_tts import PiperVoice

    model = load_oww()
    voice = PiperVoice.load(MODELS / "en_US-lessac-low.onnx")
    rng = np.random.default_rng(3)
    end = time.monotonic() + seconds
    nxt = time.monotonic()
    next_say = time.monotonic() + 5
    while time.monotonic() < end:
        model.predict(rng.normal(0, 150, 1280).astype(np.int16))
        if time.monotonic() >= next_say:
            list(voice.synthesize("Wings of Fire book three. Is this what you want to play?"))
            next_say += 15
        nxt += 0.08
        time.sleep(max(0.0, nxt - time.monotonic()))


def piper_resident(seconds: float) -> None:
    from piper_tts import PiperVoice

    voice = PiperVoice.load(MODELS / "en_US-lessac-low.onnx")
    list(voice.synthesize("Warm up."))
    time.sleep(seconds)


# --------------------------------------------------------------------------- S5: total RSS
def cgroup_mem() -> int:
    try:
        return int(Path("/sys/fs/cgroup/memory.current").read_text()) // 1024
    except OSError:
        return -1


def s5_total(piper_mode: str, seconds: float = 90) -> None:
    sock = "/tmp/mpv.sock"
    combined = piper_mode.startswith("combined")
    procs: dict[str, subprocess.Popen[bytes]] = {
        "mpv": subprocess.Popen(
            ["mpv", "--no-video", "--ao=null", "--no-terminal", f"--input-ipc-server={sock}",
             "--cache=yes", "--cache-secs=60", "--demuxer-readahead-secs=60",
             "av://lavfi:sine=frequency=440:sample_rate=44100:duration=3600"]),
        "core": subprocess.Popen([PY, SELF, "core", str(seconds + 10)]),
    }
    if combined:
        procs["voice"] = subprocess.Popen([PY, SELF, "voice-combined", str(seconds + 10), piper_mode])
    else:
        procs["wake"] = subprocess.Popen([PY, SELF, "wake-realtime", str(seconds + 10)])
    if piper_mode == "resident":
        procs["piper"] = subprocess.Popen([PY, SELF, "piper-resident", str(seconds + 10)])
    time.sleep(10)  # let everything load
    samples = []
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        snap = {name: rss_kb(p.pid) for name, p in procs.items() if p.poll() is None}
        samples.append({"t": round(seconds - (end - time.monotonic())), "cgroup_kb": cgroup_mem(),
                        "rss_total_kb": sum(v.get("VmRSS", 0) for v in snap.values()),
                        "pss_total_kb": sum(v.get("Pss", 0) for v in snap.values()), "procs": snap})
        time.sleep(1)
    dead = [n for n, p in procs.items() if p.poll() is not None]
    for p in procs.values():
        p.terminate()
    for p in procs.values():
        p.wait(timeout=10)
    peak = max(samples, key=lambda s: s["rss_total_kb"])
    emit(f"s5_total_piper_{piper_mode}", {
        "piper_mode": piper_mode, "seconds": seconds, "died_early": dead,
        "peak_rss_total_mb": round(peak["rss_total_kb"] / 1024, 1),
        "peak_pss_total_mb": round(max(s["pss_total_kb"] for s in samples) / 1024, 1),
        "peak_cgroup_mb": round(max(s["cgroup_kb"] for s in samples) / 1024, 1),
        "per_process_at_peak_mb": {n: round(v.get("VmRSS", 0) / 1024, 1) for n, v in peak["procs"].items()},
        "per_process_pss_at_peak_mb": {n: round(v.get("Pss", 0) / 1024, 1) for n, v in peak["procs"].items()},
    })


def main() -> None:
    cmd = sys.argv[1]
    if cmd == "all":
        OUT.mkdir(exist_ok=True)
        steps = sys.argv[2].split(",") if len(sys.argv) > 2 else [
            "s4", "gen-clips", "s3", "s5-percall", "s5-resident", "s5-combined-arena", "s5-combined-noarena"]
        for step in steps:
            print(f"== {step}", flush=True)
            subprocess.run([PY, SELF, step], check=True)
    elif cmd == "s4":
        s4_piper()
    elif cmd == "gen-clips":
        gen_clips()
    elif cmd == "s3":
        s3_wake()
    elif cmd == "s5-percall":
        s5_total("per-call")
    elif cmd == "s5-resident":
        s5_total("resident")
    elif cmd == "s5-combined-arena":
        s5_total("combined-arena")
    elif cmd == "s5-combined-noarena":
        s5_total("combined-noarena")
    elif cmd == "voice-combined":
        voice_combined(float(sys.argv[2]), arena=sys.argv[3] == "combined-arena")
    elif cmd == "wake-realtime":
        wake_realtime(float(sys.argv[2]))
    elif cmd == "core":
        core_stub(float(sys.argv[2]))
    elif cmd == "piper-resident":
        piper_resident(float(sys.argv[2]))
    else:
        raise SystemExit(f"unknown command {cmd}")


if __name__ == "__main__":
    main()
