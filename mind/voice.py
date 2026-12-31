"""Hearing and speaking, all of it on the deck."""

import collections
import os
import queue
import re
import subprocess
import threading
import time
import wave

import spell
import store
from speaker import SPEAKER

RATE = 16000
# 32 ms, what the detector for speech wants.
BLOCK = 512
# Nobody has said a word after the call.
PATIENCE = 6.0
# A Bluetooth speaker needs a moment until its microphone is open. Until then
# exactly nothing arrives, but some are that quiet afterwards as well.
OPENING = 1.5
SLOW = 9.0
# Longer orders than this are none.
LONGEST = 20.0
# What the name sounds like to a model that only knows English, and how sure it
# has to be. Tried out with German voices: it misses one of ten calls and feels
# addressed three times in ten minutes of somebody talking about the deck.
NAMES = {
    "deck": (0.03, ["▁HE Y ▁DE CK", "▁HI ▁DE CK", "▁HE Y ▁DE K", "▁HIGH ▁DE CK", "▁HE Y ▁DI CK", "▁HI ▁DI CK", "▁HE Y ▁DE AD", "▁HI ▁DE AD"]),
    "computer": (0.06, ["▁COMP U TER"]),
}


# How loud the loudest moment of a voice should be, and the noise of a room
# before anybody has said a word.
VOICE = 0.6
ROOM = 0.004
# Beyond that there is nothing left but noise.
MOST = 60.0


# What is said to a deck all the time, but rarely to anybody else.
WORDS = ["Deck", "Hey Deck", "Computer", "WLAN", "Bluetooth", "Timer", "Browser", "Starte", "Öffne", "Lüfter", "Lautstärke", "Bildschirm", "heller", "dunkler",
         "Updates", "Screenshot", "Turbo", "Merk dir", "Wi-Fi", "Volume", "Brightness", "Remember", "PPSSPP", "Steam", "RetroArch", "Chromium", "Firefox", "Moonlight",
         "YouTube"]


def expected(names, letters=None):
    """Those that can be said, the way the ears want them. A single one with
    letters they do not know would keep them from listening to the others."""
    known = [name for name in names if re.fullmatch(r"[\w .'+-]{3,30}", name)]
    return "/".join(name for name in known if letters is None or letters.issuperset(name.replace(" ", "")))


class Loudness:
    """Makes a quiet microphone as loud as the models know it from learning.
    The one in a Bluetooth speaker often arrives with a hundredth of that, and
    then nobody seems to speak at all."""

    def __init__(self, numpy):
        self.numpy = numpy
        # Lets through what is above 100 Hz: no hum of a power supply and no
        # offset of a cheap sound card, both are louder than a quiet voice.
        size, cut = 255, 100 / RATE
        at = numpy.arange(size) - size // 2
        low = 2 * cut * numpy.sinc(2 * cut * at) * numpy.hamming(size)
        self.filter = -low / low.sum()
        self.filter[size // 2] += 1
        self.before = numpy.zeros(size - 1, dtype=numpy.float32)
        self.rooms = collections.deque(maxlen=300)
        self.voice = 0.0
        self.gain = 1.0

    def hear(self, block):
        """The block without hum, and the same as loud as it should be."""
        numpy = self.numpy
        whole = numpy.concatenate([self.before, block])
        self.before = whole[-len(self.before):]
        clean = numpy.convolve(whole, self.filter, "valid").astype(numpy.float32)
        power = float(numpy.sqrt(numpy.mean(clean * clean)))
        if power < 1e-6:
            return clean, clean
        peak = float(numpy.abs(clean).max())
        self.rooms.append(power)
        room = float(numpy.percentile(numpy.array(self.rooms), 15))
        speaks = len(self.rooms) > 4 and power > 3 * room
        # Half of it is forgotten after three seconds, in case that was a door.
        self.voice = max(self.voice * 0.9926, peak if speaks else 0.0)
        wanted = max(1.0, min(MOST, VOICE / self.voice if speaks else ROOM / room))
        if wanted < self.gain:
            # At once, so that nothing gets distorted.
            self.gain = wanted if speaks else max(wanted, self.gain * 0.98)
        else:
            self.gain = min(wanted, self.gain * (1.5 if speaks else 1.2))
        return clean, clean * min(self.gain, 1.0 / peak)

    def even(self, samples):
        """A whole sentence, louder by the same amount from beginning to end."""
        peak = float(self.numpy.abs(samples).max()) if len(samples) else 0.0
        return samples * min(MOST, VOICE / peak) if peak > 0 else samples


# How loud the voice is on average, in dB below the loudest there is. What the
# models say is at about -22, and next to music that is a whisper.
STRENGTHS = {"soft": -21, "normal": -15, "loud": -11}


def louder(numpy, samples, rate, wanted):
    """As loud as `wanted`, without distortion. Quiet syllables come closer to
    the loud ones, what small speakers cannot play is left out, and the peaks
    are bent before they would be cut off."""
    if len(samples) < rate // 20 or not samples.any():
        return samples
    size, cut = 511, 110 / rate
    at = numpy.arange(size) - size // 2
    low = 2 * cut * numpy.sinc(2 * cut * at) * numpy.hamming(size)
    high = -low / low.sum()
    high[size // 2] += 1
    length = 1 << int(numpy.ceil(numpy.log2(len(samples) + size)))
    samples = numpy.fft.irfft(numpy.fft.rfft(samples, length) * numpy.fft.rfft(high, length), length)[size // 2:size // 2 + len(samples)]
    hop = rate // 100
    blocks = len(samples) // hop + 1
    middle, every = (numpy.arange(blocks) + 0.5) * hop, numpy.arange(len(samples))

    def cut_up():
        padded = numpy.zeros(blocks * hop)
        padded[:len(samples)] = samples
        return padded.reshape(blocks, hop)

    level = numpy.sqrt(numpy.mean(cut_up() ** 2, axis=1))
    window = numpy.hanning(9)[1:-1]
    smooth = numpy.convolve(level, window / window.sum(), "same")
    speaks = level > 0.05 * level.max()
    mean = numpy.sqrt(numpy.mean(level[speaks] ** 2))
    samples = samples * numpy.interp(every, middle, (numpy.maximum(smooth, 0.18 * mean) / mean) ** -0.45)
    spoken = numpy.interp(every, middle, speaks.astype(float)) > 0.5
    # Bending the peaks takes some of it away again.
    for _ in range(3):
        samples = samples * 10 ** (wanted / 20) / numpy.sqrt(numpy.mean(samples[spoken] ** 2))
        room = numpy.minimum(1, 0.94 / numpy.maximum(numpy.abs(cut_up()).max(axis=1), 1e-6))
        room = numpy.min(numpy.lib.stride_tricks.sliding_window_view(numpy.pad(room, 2, mode="edge"), 5), axis=1)
        room = numpy.convolve(numpy.pad(room, 1, mode="edge"), [0.25, 0.5, 0.25], "valid")
        samples = samples * numpy.interp(every, middle, room)
    return numpy.clip(samples, -0.98, 0.98).astype(numpy.float32)


SINK = "@DEFAULT_AUDIO_SINK@"


def _volume():
    """Of the speaker in use, or nothing."""
    try:
        done = subprocess.run(["wpctl", "get-volume", SINK], capture_output=True, text=True, timeout=3, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return None
    found = re.search(r"Volume: ([\d.]+)", done.stdout)
    return float(found.group(1)) if found else None


def keep_volume(before):
    """A Bluetooth speaker with an open microphone sounds like a telephone, and
    that has a volume of its own. Nobody has ever chosen it, so it becomes the
    one from before."""
    # Right after the change there may be nobody yet who listens to that.
    for _ in range(4):
        now = _volume()
        if before is None or now is None or now >= before - 0.02:
            return
        subprocess.run(["wpctl", "set-volume", SINK, f"{before:.2f}"], capture_output=True, timeout=3, check=False)
        time.sleep(0.3)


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
        self.volume = None
        self.heard = 0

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

    def pause(self):
        """After a question. A speaker that sounds like a telephone as long as
        its microphone is open gets time to change before the answer."""
        if SPEAKER.telephone():
            self.close()
            SPEAKER.to_music()
        else:
            self.hold()

    def resume(self):
        """Whether it had to be opened again."""
        if self.process is None:
            self.open()
            return True
        if self.rest:
            thread, over = self.rest
            over.set()
            thread.join(timeout=2)
            self.rest = None
        return False

    def open(self):
        SPEAKER.settle()
        self.volume, self.heard = _volume(), 0
        # It takes half a second until the speaker changes.
        threading.Thread(target=SPEAKER.notice, daemon=True).start()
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
        # Now the speaker has changed how it is connected. Before the user has
        # said anything, or this would take back «quieter».
        self.heard += any(data)
        if self.heard == 12 and self.volume is not None:
            threading.Thread(target=keep_volume, args=(self.volume,), daemon=True).start()
        return self.numpy.frombuffer(data, dtype=self.numpy.int16).astype(self.numpy.float32) / 32768.0

    def close(self):
        if self.rest:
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

    def __init__(self, language, hears, tell, singer="", strength="normal"):
        """It speaks `language`. If it knows what language it `hears`, it
        understands more, but it works without."""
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
        self.loudness = Loudness(numpy)
        self.lead = self._lead(hears) if hears else None
        # Names nobody would guess, such as those of the programs.
        self.names = []
        self.letters = None
        self.voice_dir = store.part_dir(store.VOICES["de" if self.german else "en"])
        self.lock = threading.Lock()
        self.singer, self.strength = singer, strength

    def sing_like(self, singer, strength):
        """Another voice, or another volume."""
        if singer != self.singer:
            self.speech = None
        self.singer, self.strength = singer, strength

    # ------------------------------------------------------------ hearing
    def _lead(self, language):
        """Somebody says a sentence in this language. Put in front of an order,
        the model expects it to go on like that and guesses less: German
        commands no longer turn into English nonsense."""
        with wave.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), f"lead-{language}.wav")) as file:
            samples = self.numpy.frombuffer(file.readframes(file.getnframes()), dtype=self.numpy.int16)
        return samples.astype(self.numpy.float32) / 32768

    def _hearing(self):
        if self.ears is None:
            folder = store.part_dir(store.EARS[0])
            words = os.path.join(store.base(), "voice", "words.txt")
            with open(words, "w", encoding="utf-8") as file:
                file.writelines(f"{word}\n" for word in WORDS)
            with open(f"{folder}/tokens.txt", encoding="utf-8") as file:
                self.letters = {line[0] for line in file if line[1:2] == " "}
            self.ears = self.sherpa.OfflineRecognizer.from_transducer(
                encoder=f"{folder}/encoder.int8.onnx", decoder=f"{folder}/decoder.int8.onnx", joiner=f"{folder}/joiner.int8.onnx",
                tokens=f"{folder}/tokens.txt", model_type="nemo_transducer", num_threads=4,
                decoding_method="modified_beam_search", max_active_paths=4, hotwords_file=words, hotwords_score=2.0,
                modeling_unit="bpe", bpe_vocab=f"{folder}/bpe.vocab")
        return self.ears

    def understand(self, samples):
        ears = self._hearing()
        names = expected(self.names, self.letters)
        stream = ears.create_stream(hotwords=names) if names else ears.create_stream()
        if self.lead is None:
            stream.accept_waveform(RATE, samples)
            ears.decode_stream(stream)
            return stream.result.text.strip()
        stream.accept_waveform(RATE, self.numpy.concatenate([self.lead, samples]))
        ears.decode_stream(stream)
        # The sentence in front ends with a third of a second of silence.
        begin = len(self.lead) / RATE - 0.3
        said = "".join(token for token, at in zip(stream.result.tokens, stream.result.timestamps) if at >= begin)
        return said.lstrip(" .,!?").strip()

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
            sure, sounds = NAMES[name]
            file.writelines(f"{line} :1.5 #{sure} @{name}\n" for line in sounds)
        part = f"{folder}/{{}}-epoch-12-avg-2-chunk-16-left-64{{}}.onnx"
        return self.sherpa.KeywordSpotter(tokens=f"{folder}/tokens.txt", encoder=part.format("encoder", ".int8"), decoder=part.format("decoder", ""),
                                          joiner=part.format("joiner", ".int8"), num_threads=1, max_active_paths=8, keywords_file=words, provider="cpu")

    def one_order(self, microphone, stopped, before=()):
        """Listens until somebody has finished a sentence. The text, or nothing.
        `before` is what `wait_for_name` has heard last."""
        numpy = self.numpy
        detector = self._detector()
        opened = time.monotonic()
        begin = None
        silent = not before
        spoken = False
        shown = 0.0
        # As it has arrived, the detector only gets it louder.
        whole = [clean for clean, _ in before]
        for _, loud in before:
            detector.accept_waveform(loud)
        while not stopped():
            block = microphone.read()
            if block is None:
                raise store.Trouble("microphone")
            clean, loud = self.loudness.hear(block)
            silent = silent and not block.any()
            if begin is None:
                if silent and time.monotonic() - opened < OPENING:
                    continue
                begin = time.monotonic()
                self.tell("phase", name="listening")
            whole.append(clean)
            detector.accept_waveform(loud)
            shown = max(float(numpy.abs(loud).max()), shown * 0.8)
            self.tell("level", value=round(min(1.0, shown * 1.6), 2))
            spoken = spoken or detector.is_speech_detected()
            if not detector.empty():
                first, length = detector.front.start, len(detector.front.samples)
                self.tell("phase", name="understanding")
                # A bit more on both sides, it is late with a soft «sch».
                sentence = numpy.concatenate(whole)[max(0, first - RATE // 4):first + length + RATE // 10]
                return self.understand(self.loudness.even(sentence))
            waited = time.monotonic() - begin
            if (not spoken and waited > (SLOW if silent else PATIENCE)) or waited > LONGEST + PATIENCE:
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
            clean, loud = self.loudness.hear(block)
            last.append((clean, loud))
            stream.accept_waveform(RATE, loud)
            while spotter.is_ready(stream):
                spotter.decode_stream(stream)
                if spotter.get_result(stream):
                    return list(last)
        return None

    # ----------------------------------------------------------- speaking
    def _speaking(self):
        if self.speech is None:
            if self.singer:
                folder = store.part_dir(store.CHOIR)
                part = self.sherpa.OfflineTtsSupertonicModelConfig(
                    duration_predictor=f"{folder}/duration_predictor.int8.onnx", text_encoder=f"{folder}/text_encoder.int8.onnx",
                    vector_estimator=f"{folder}/vector_estimator.int8.onnx", vocoder=f"{folder}/vocoder.int8.onnx", tts_json=f"{folder}/tts.json",
                    unicode_indexer=f"{folder}/unicode_indexer.bin", voice_style=f"{folder}/voice.bin")
                model = self.sherpa.OfflineTtsModelConfig(supertonic=part, num_threads=4)
            else:
                folder = self.voice_dir
                name = next(f for f in os.listdir(folder) if f.endswith(".onnx"))
                part = self.sherpa.OfflineTtsVitsModelConfig(model=f"{folder}/{name}", tokens=f"{folder}/tokens.txt")
                model = self.sherpa.OfflineTtsModelConfig(vits=part, num_threads=4)
            self.speech = self.sherpa.OfflineTts(self.sherpa.OfflineTtsConfig(model=model))
        return self.speech

    def sound(self, text):
        """Samples and their rate."""
        config = self.sherpa.GenerationConfig()
        if self.singer:
            text = spell.spell(text, self.german)
            if not re.search(r"\w", text):
                return b"", 22050
            config.sid = list(store.SINGERS).index(self.singer)
            config.speed = 1.05
            # More of them take longer and make no difference anybody could hear.
            config.num_steps = 5
            config.extra["lang"] = "de" if self.german else "en"
        else:
            config.sid = 0
            config.speed = 1.0
            config.phoneme_codepoints = [[ord(c) for c in phones(text, self.language)]]
            if not config.phoneme_codepoints[0]:
                return b"", 22050
        audio = self._speaking().generate(text, config)
        samples = louder(self.numpy, self.numpy.array(audio.samples, dtype=self.numpy.float32), audio.sample_rate, STRENGTHS[self.strength])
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

        if SPEAKER.change is None:
            threading.Thread(target=SPEAKER.notice, daemon=True).start()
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
                    SPEAKER.wait(stopped)
                    if stopped():
                        break
                    self.player = self._open_player(rate)
                    if self.player is None:
                        break
                    if SPEAKER.wireless:
                        # The first moment gets lost on the way.
                        self.player.stdin.write(b"\0\0" * (rate * 2 // 5))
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
            pieces.append(self.numpy.sin(2 * self.numpy.pi * tone * t) * self.numpy.minimum(1, self.numpy.minimum(t, t[::-1]) / 0.015) * 0.2 * 10 ** ((STRENGTHS[self.strength] + 15) / 20))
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

    def __init__(self, language, hears, tell, singer="", strength="normal"):
        self.singer, self.strength = singer, strength
        self.tell = tell
        self.german = (hears or language) == "de"
        self.names = []

    def sing_like(self, singer, strength):
        self.singer, self.strength = singer, strength

    def one_order(self, _microphone, stopped, before=()):
        self.tell("phase", name="listening")
        expected(self.names)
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

    def pause(self):
        pass

    def resume(self):
        pass

    def close(self):
        pass
