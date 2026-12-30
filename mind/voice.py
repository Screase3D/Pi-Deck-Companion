"""Hearing and speaking, all of it on the deck."""

import collections
import os
import queue
import re
import subprocess
import threading
import time

import store

RATE = 16000
# 32 ms, what the detector for speech wants.
BLOCK = 512
# Nobody has said a word after the call.
PATIENCE = 6.0
# Longer orders than this are none.
LONGEST = 20.0
# What the name sounds like to a model that only knows English. Tried out with
# German and English voices.
NAMES = {
    "deck": ["▁HE Y ▁DE CK", "▁HI ▁DE CK", "▁HE Y ▁DE K", "▁HE Y ▁DE C", "▁HIGH ▁DE CK", "▁HI ▁DE AD"],
    "computer": ["▁COMP U TER"],
}


def _record():
    base = ["pw-record", "--rate", str(RATE), "--channels", "1", "--format", "s16", "-"]
    return base[:1] + ["--raw"] + base[1:], base


def _play(rate):
    base = ["pw-play", "--rate", str(rate), "--channels", "1", "--format", "s16", "-"]
    return base[:1] + ["--raw"] + base[1:], base


class Microphone:
    """Blocks of samples from the microphone in use."""

    def __init__(self, numpy):
        self.numpy = numpy
        self.process = None
        self.rest = None

    def hold(self):
        """Goes on recording, but nobody listens. A Bluetooth speaker changes
        how it is connected when a recording ends, and would swallow half of
        the answer."""
        over = threading.Event()

        def pour_away():
            while not over.is_set() and self.read() is not None:
                pass

        thread = threading.Thread(target=pour_away, daemon=True)
        thread.start()
        self.rest = (thread, over)

    def resume(self):
        if self.rest:
            thread, over = self.rest
            over.set()
            thread.join(timeout=2)
            self.rest = None

    def open(self):
        for command in _record():
            try:
                process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            except FileNotFoundError as error:
                raise store.Trouble("microphone", "pw-record") from error
            time.sleep(0.15)
            if process.poll() is None:
                self.process = process
                return
        raise store.Trouble("microphone")

    def read(self):
        data = self.process.stdout.read(BLOCK * 2) if self.process else b""
        if len(data) < BLOCK * 2:
            return None
        return self.numpy.frombuffer(data, dtype=self.numpy.int16).astype(self.numpy.float32) / 32768.0

    def close(self):
        self.resume()
        if self.process:
            # Nobody has read for a while, so it waits for room in the pipe and
            # hears nothing else.
            self.process.stdout.close()
            self.process.kill()
            self.process.wait()
            self.process = None


def words_for(text, german):
    """What should be read aloud: no markup, no signs nobody can say."""
    text = re.sub(r"```.*?```", " ", text, flags=re.S)
    text = re.sub(r"[*_#`>|]", "", text)
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"https?://\S+", "", text)
    signs = [("°C", " Grad" if german else " degrees"), ("%", " Prozent" if german else " percent"), ("GHz", " Gigahertz"), ("MHz", " Megahertz"),
             ("GB/s", " Gigabyte pro Sekunde" if german else " gigabytes per second"), ("GB", " Gigabyte"), ("MB", " Megabyte"),
             ("PPSSPP", "P P S S P P"), ("WLAN", "W-LAN" if german else "Wi-Fi"), ("&", " und " if german else " and ")]
    for sign, word in signs:
        text = text.replace(sign, word)
    return re.sub(r"\s+", " ", text).strip()


def phones(text, language):
    """The sounds, from espeak-ng. It leaves the punctuation out, which the
    voice needs for its melody."""
    parts = [(m.group(1).strip(), m.group(2)) for m in re.finditer(r"(.+?)([.!?;:,…]+(?=\s|$)|$)", text) if re.search(r"\w", m.group(1))]
    if not parts:
        return ""
    # Without the last line break the last letter gets lost.
    done = subprocess.run(["espeak-ng", "-q", "-v", language, "--ipa", "--stdin"], input="\n\n".join(p for p, _ in parts) + "\n",
                          capture_output=True, text=True, check=False)
    lines = [re.sub(r"\([a-z-]+\)", "", line).strip() for line in done.stdout.split("\n") if line.strip()]
    if len(lines) != len(parts):
        return " ".join(lines) + "."
    return " ".join(line + (mark[0].replace("…", ".") if mark else ".") for line, (_, mark) in zip(lines, parts))


class Voice:
    """`tell(kind, **facts)` hears about everything."""

    def __init__(self, language, tell):
        store.use("voice")
        import numpy  # pylint: disable=import-outside-toplevel
        import sherpa_onnx  # pylint: disable=import-outside-toplevel
        self.numpy, self.sherpa = numpy, sherpa_onnx
        self.german = language == "de"
        self.language = "de" if self.german else "en-us"
        self.tell = tell
        self.speech = None
        self.ears = None
        self.spotter = None
        self.player = None
        self.voice_dir = store.part_dir(store.VOICES["de" if self.german else "en"])
        self.lock = threading.Lock()

    # ------------------------------------------------------------ hearing
    def _hearing(self):
        if self.ears is None:
            folder = store.part_dir(store.EARS[0])
            self.ears = self.sherpa.OfflineRecognizer.from_transducer(
                encoder=f"{folder}/encoder.int8.onnx", decoder=f"{folder}/decoder.int8.onnx", joiner=f"{folder}/joiner.int8.onnx",
                tokens=f"{folder}/tokens.txt", model_type="nemo_transducer", num_threads=4)
        return self.ears

    def understand(self, samples):
        ears = self._hearing()
        stream = ears.create_stream()
        stream.accept_waveform(RATE, samples)
        ears.decode_stream(stream)
        return stream.result.text.strip()

    def _detector(self):
        config = self.sherpa.VadModelConfig()
        config.silero_vad.model = store.part_dir(store.EARS[1])
        config.silero_vad.threshold = 0.45
        config.silero_vad.min_silence_duration = 0.7
        config.silero_vad.min_speech_duration = 0.2
        config.silero_vad.max_speech_duration = LONGEST
        config.sample_rate = RATE
        return self.sherpa.VoiceActivityDetector(config, buffer_size_in_seconds=60)

    def _spotting(self, name):
        folder = store.part_dir(store.EARS[2])
        words = os.path.join(store.base(), "voice", "names.txt")
        with open(words, "w", encoding="utf-8") as file:
            file.writelines(f"{line} :1.5 #0.06 @{name}\n" for line in NAMES[name])
        part = f"{folder}/{{}}-epoch-12-avg-2-chunk-16-left-64{{}}.onnx"
        return self.sherpa.KeywordSpotter(tokens=f"{folder}/tokens.txt", encoder=part.format("encoder", ".int8"), decoder=part.format("decoder", ""),
                                          joiner=part.format("joiner", ".int8"), num_threads=1, keywords_file=words, provider="cpu")

    def one_order(self, microphone, stopped, before=()):
        """Listens until somebody has finished a sentence. The text, or nothing."""
        detector = self._detector()
        begin = time.monotonic()
        spoken = False
        shown = 0.0
        for block in before:
            detector.accept_waveform(block)
        while not stopped():
            block = microphone.read()
            if block is None:
                raise store.Trouble("microphone")
            detector.accept_waveform(block)
            shown = max(float(self.numpy.abs(block).max()), shown * 0.8)
            self.tell("level", value=round(min(1.0, shown * 2.2), 2))
            spoken = spoken or detector.is_speech_detected()
            if not detector.empty():
                samples = self.numpy.array(detector.front.samples, dtype=self.numpy.float32)
                self.tell("phase", name="understanding")
                return self.understand(samples)
            waited = time.monotonic() - begin
            if (not spoken and waited > PATIENCE) or waited > LONGEST + PATIENCE:
                return ""
        return ""

    def wait_for_name(self, microphone, name, stopped):
        """Until somebody calls. The sound since then comes along."""
        spotter = self._spotting(name)
        stream = spotter.create_stream()
        last = collections.deque(maxlen=6)
        while not stopped():
            block = microphone.read()
            if block is None:
                raise store.Trouble("microphone")
            last.append(block)
            stream.accept_waveform(RATE, block)
            while spotter.is_ready(stream):
                spotter.decode_stream(stream)
                if spotter.get_result(stream):
                    return list(last)
        return None

    # ----------------------------------------------------------- speaking
    def _speaking(self):
        if self.speech is None:
            folder = self.voice_dir
            name = next(f for f in os.listdir(folder) if f.endswith(".onnx"))
            vits = self.sherpa.OfflineTtsVitsModelConfig(model=f"{folder}/{name}", tokens=f"{folder}/tokens.txt")
            self.speech = self.sherpa.OfflineTts(self.sherpa.OfflineTtsConfig(model=self.sherpa.OfflineTtsModelConfig(vits=vits, num_threads=4)))
        return self.speech

    def sound(self, text):
        """Samples and their rate."""
        config = self.sherpa.GenerationConfig()
        config.speed = 1.0
        config.sid = 0
        config.phoneme_codepoints = [[ord(c) for c in phones(text, self.language)]]
        if not config.phoneme_codepoints[0]:
            return b"", 22050
        audio = self._speaking().generate(text, config)
        samples = self.numpy.array(audio.samples, dtype=self.numpy.float32)
        return (self.numpy.clip(samples, -1, 1) * 32767).astype(self.numpy.int16).tobytes(), audio.sample_rate

    def _open_player(self, rate):
        for command in _play(rate):
            process = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            time.sleep(0.05)
            if process.poll() is None:
                return process
        return None

    def speak(self, sentences, stopped):
        """Reads sentences as they come. Ends when they do, or is stopped."""
        ready = queue.Queue(maxsize=3)

        def prepare():
            for sentence in sentences:
                if stopped():
                    break
                text = words_for(sentence, self.german)
                if text:
                    ready.put(self.sound(text))
            ready.put(None)

        worker = threading.Thread(target=prepare, daemon=True)
        worker.start()
        try:
            while True:
                item = ready.get()
                if item is None or stopped():
                    break
                samples, rate = item
                if not samples:
                    continue
                if self.player is None:
                    self.player = self._open_player(rate)
                    if self.player is None:
                        break
                    self.tell("phase", name="speaking")
                pause = b"\0\0" * (rate // 6)
                self.player.stdin.write(samples + pause)
                self.player.stdin.flush()
            if self.player and not stopped():
                self.player.stdin.close()
                self.player.wait()
        except (BrokenPipeError, OSError):
            pass
        finally:
            self.hush()
            # Nobody may be left waiting for room in the queue.
            while worker.is_alive():
                try:
                    ready.get(timeout=0.05)
                except queue.Empty:
                    pass

    def rest(self):
        """Gives most of the memory back. What waits for the name stays."""
        self.ears = self.speech = None

    def hush(self):
        with self.lock:
            player, self.player = self.player, None
        if player and player.poll() is None:
            player.kill()
            player.wait()

    def chime(self, up=True):
        """A short sound that says: I am listening, or: I have heard you."""
        rate, tones = 22050, ((660, 880) if up else (880, 660))
        pieces = []
        for tone in tones:
            t = self.numpy.arange(int(rate * 0.09)) / rate
            pieces.append(self.numpy.sin(2 * self.numpy.pi * tone * t) * self.numpy.minimum(1, self.numpy.minimum(t, t[::-1]) / 0.015) * 0.2)
        samples = (self.numpy.concatenate(pieces) * 32767).astype(self.numpy.int16).tobytes()
        player = self._open_player(rate)
        if player:
            try:
                player.stdin.write(samples)
                player.stdin.close()
            except (BrokenPipeError, OSError):
                pass


class PretendedVoice:
    """For the simulation."""

    def __init__(self, language, tell):
        self.tell = tell
        self.german = language == "de"

    def one_order(self, _microphone, stopped, before=()):
        for level in (0.1, 0.4, 0.8, 0.6, 0.9, 0.3, 0.1):
            if stopped():
                return ""
            self.tell("level", value=level)
            time.sleep(0.05)
        self.tell("phase", name="understanding")
        return "Wie warm ist es?" if self.german else "How warm is it?"

    def wait_for_name(self, _microphone, _name, stopped):
        while not stopped():
            time.sleep(0.05)

    def speak(self, sentences, stopped):
        for number, _ in enumerate(sentences):
            if number == 0:
                self.tell("phase", name="speaking")
            if stopped():
                break
            time.sleep(0.2)

    def hush(self):
        pass

    def rest(self):
        pass

    def chime(self, up=True):
        pass


class PretendedMicrophone:
    def open(self):
        pass

    def hold(self):
        pass

    def resume(self):
        pass

    def close(self):
        pass
