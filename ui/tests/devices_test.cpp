// What other tools and files say about devices.
#include "controllers.h"
#include "exam.h"
#include "film.h"
#include "layouts.h"
#include "microphone.h"
#include "mixer.h"
#include "regions.h"
#include "storage.h"
#include "wine.h"

#include <QDir>
#include <QFile>
#include <QImage>
#include <QProcess>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <QtEndian>

using namespace Qt::StringLiterals;

class DevicesTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void aFilmBecomesPictures()
    {
        if (QStandardPaths::findExecutable(u"ffmpeg"_s).isEmpty()) {
            QSKIP("needs ffmpeg");
        }
        // Sixty small pictures of an animation, four seconds of them are kept.
        QTemporaryDir directory;
        const auto path = directory.filePath(u"a film's 100%.gif"_s);
        QCOMPARE(QProcess::execute(u"ffmpeg"_s, {u"-v"_s, u"error"_s, u"-f"_s, u"lavfi"_s, u"-i"_s, u"testsrc2=size=200x100:rate=12:duration=5"_s, path}), 0);
        auto *film = Film::create(nullptr, nullptr);
        QSignalSpy made(film, &Film::made);
        film->make(QUrl::fromLocalFile(path));
        QTRY_COMPARE_WITH_TIMEOUT(made.size(), 1, 20000);
        const auto frames = made.first().at(1).value<QList<QByteArray>>();
        QCOMPARE(frames.size(), 48);
        const auto first = QImage::fromData(frames.first(), "PNG");
        QCOMPARE(first.size(), QSize(400, 200));
        QVERIFY(frames.first() != frames.last());

        QSignalSpy failed(film, &Film::failed);
        QFile broken(directory.filePath(u"broken.mp4"_s));
        QVERIFY(broken.open(QIODevice::WriteOnly) && broken.write("nothing") == 7);
        broken.close();
        film->make(QUrl::fromLocalFile(broken.fileName()));
        QTRY_COMPARE_WITH_TIMEOUT(failed.size(), 1, 20000);
        QCOMPARE(failed.first().first().toString(), u"unreadable"_s);
    }

    void readsWhatTheSoundServerSays()
    {
        // Shortened from pw-dump of PipeWire 1.0.
        const QByteArray dump = R"json([
            {"id": 30, "type": "PipeWire:Interface:Metadata", "props": {"metadata.name": "default"}, "metadata": [
                {"subject": 0, "key": "default.audio.sink", "type": "Spa:String:JSON", "value": {"name": "two"}},
                {"subject": 0, "key": "default.audio.source", "type": "Spa:String:JSON", "value": {"name": "mic"}}]},
            {"id": 32, "info": {"props": {"media.class": "Audio/Sink", "node.name": "alsa_output.platform-107c701400.hdmi.hdmi-stereo",
                "node.description": "Built-in Audio Digital Stereo (HDMI)"},
                "params": {"Props": [{"volume": 1.0, "mute": false, "channelVolumes": [1.0, 0.5]}, {"params": []}]}}},
            {"id": 34, "info": {"props": {"media.class": "Audio/Sink", "node.name": "two", "node.nick": "Stick"},
                "params": {"Props": [{"volume": 1.0, "mute": true, "channelVolumes": [0.064, 0.064]}]}}},
            {"id": 35, "info": {"props": {"media.class": "Stream/Output/Audio", "node.name": "pw-cat", "application.name": "Player"},
                "params": {"Props": [{"channelVolumes": []}]}}},
            {"id": 36, "info": {"props": {"media.class": "Audio/Source", "node.name": "mic", "device.form-factor": "headset"},
                "params": {}}},
            {"id": 37, "info": {"props": {"media.class": "Video/Source", "node.name": "camera"}}},
            {"id": 38, "info": null}
        ])json";
        const auto devices = Mixer::parse(dump);
        QCOMPARE(devices.outputs.size(), 2);
        const auto first = devices.outputs.first().toMap();
        QCOMPARE(first.value(u"id"_s).toInt(), 32);
        QCOMPARE(first.value(u"kind"_s), u"display"_s);
        QCOMPARE(first.value(u"volume"_s).toReal(), 1.0);
        QVERIFY(!first.value(u"chosen"_s).toBool());
        const auto second = devices.outputs.last().toMap();
        QCOMPARE(second.value(u"name"_s), u"Stick"_s);
        QCOMPARE(second.value(u"volume"_s).toReal(), 0.4);
        QVERIFY(second.value(u"muted"_s).toBool() && second.value(u"chosen"_s).toBool());
        QCOMPARE(devices.programs.size(), 1);
        QCOMPARE(devices.programs.first().toMap().value(u"name"_s), u"Player"_s);
        QCOMPARE(devices.programs.first().toMap().value(u"volume"_s).toReal(), 1.0);
        QCOMPARE(devices.inputs.size(), 1);
        QCOMPARE(devices.inputs.first().toMap().value(u"kind"_s), u"headphones"_s);
        QVERIFY(devices.inputs.first().toMap().value(u"chosen"_s).toBool());
        QVERIFY(Mixer::parse("nonsense").outputs.isEmpty());
    }

    void believesTheDeviceAboutItsVolume()
    {
        // A speaker over Bluetooth: turned up all the way, while its node
        // still says something else.
        const QByteArray dump = R"json([
            {"id": 70, "info": {"props": {"device.api": "bluez5"}, "params": {"Route": [
                {"index": 2, "direction": "Input", "device": 0, "props": {"mute": true, "channelVolumes": [0.125]}},
                {"index": 1, "direction": "Output", "device": 1, "props": {"mute": false, "channelVolumes": [1.0, 1.0]}},
                {"index": 3, "direction": "Output", "device": 4}]}}},
            {"id": 71, "info": {"props": {"media.class": "Audio/Sink", "node.name": "bluez_output.AA", "device.id": 70,
                "card.profile.device": 1, "device.form-factor": "portable"},
                "params": {"Props": [{"mute": true, "channelVolumes": [0.166375, 0.166375]}]}}},
            {"id": 72, "info": {"props": {"media.class": "Audio/Source", "node.name": "bluez_input.AA", "device.id": "70",
                "card.profile.device": "0", "device.form-factor": "portable"}, "params": {}}},
            {"id": 73, "info": {"props": {"media.class": "Audio/Sink", "node.name": "other", "device.id": 70,
                "card.profile.device": 9}, "params": {"Props": [{"channelVolumes": [0.125]}]}}}
        ])json";
        const auto devices = Mixer::parse(dump);
        QCOMPARE(devices.outputs.size(), 2);
        const auto speaker = devices.outputs.first().toMap();
        QCOMPARE(speaker.value(u"volume"_s).toReal(), 1.0);
        QVERIFY(!speaker.value(u"muted"_s).toBool());
        QCOMPARE(speaker.value(u"kind"_s), u"sound"_s);
        QCOMPARE(devices.outputs.last().toMap().value(u"volume"_s).toReal(), 0.5);
        const auto microphone = devices.inputs.first().toMap();
        QCOMPARE(microphone.value(u"volume"_s).toReal(), 0.5);
        QVERIFY(microphone.value(u"muted"_s).toBool());
        QCOMPARE(microphone.value(u"kind"_s), u"microphone"_s);
    }

    void readsKeyboardLayouts()
    {
        const auto all = Layouts::parse(u"! model\n  pc105  Generic\n\n! layout\n  us              English (US)\n"
                                        "  de              German\n  custom  A user-defined custom Layout\n\n! variant\n"
                                        "  nodeadkeys      de: German (no dead keys)\n  intl  us: English (US, intl.)\n"
                                        "! option\n  grp  Switching\n"_s);
        QCOMPARE(all.size(), 2);
        for (const auto &one : all) {
            const auto layout = one.toMap();
            const auto variants = layout.value(u"variants"_s).toList();
            QCOMPARE(variants.size(), 1);
            QCOMPARE(variants.first().toMap().value(u"id"_s), layout.value(u"id"_s) == u"de"_s ? u"nodeadkeys"_s : u"intl"_s);
        }
    }

    void measuresWhatProcessesNeed()
    {
        // The name may hold spaces and brackets.
        const QByteArray stat = "812 (pideck (shell) S 1 812 812 0 -1 4194304 1 0 0 0 300 100 0 0 20 0 9 0 1000 1 1";
        const auto load = Exam::load(stat, "Name:\tx\nRssAnon:\t  143360 kB\nRssFile:\t 9 kB\n", 110, 100);
        QCOMPARE(load.name, u"pideck (shell"_s);
        QCOMPARE(load.memory, 140);
        // Four seconds of work in a hundred.
        QCOMPARE(load.cpu, 4.0);

        const auto fine = Exam::judge({{u"pideckd"_s, 12, 0.4}, {u"pideck-shell"_s, 150, 30}});
        QCOMPARE(fine.value(u"outcome"_s).toString(), u"passed"_s);
        QCOMPARE(Exam::judge({{u"pideckd"_s, 12, 9}}).value(u"reason"_s).toString(), u"heavy"_s);
        QCOMPARE(Exam::judge({}).value(u"outcome"_s).toString(), u"failed"_s);

        const QByteArray devices = "I: Bus=0003\nN: Name=\"Pi-Deck touch buttons\"\nP: Phys=\n\nN: Name=\"rii \"X1\"\"\n";
        QCOMPARE(Exam::inputs(devices), (QStringList{u"Pi-Deck touch buttons"_s, u"rii \"X1\""_s}));
    }

    void judgesWhatTheMicrophoneHears()
    {
        const auto samples = [](qint16 value) {
            QByteArray bytes(400, 0);
            for (qsizetype at = 0; at < bytes.size(); at += 40) {
                qToLittleEndian(qint16(at % 80 ? -value : value), bytes.data() + at);
            }
            return bytes;
        };
        QCOMPARE(Microphone::judge(samples(0)), u"nothing"_s);
        QCOMPARE(Microphone::judge(samples(200)), u"quiet"_s);
        QCOMPARE(Microphone::judge(samples(9000)), u"good"_s);
        QCOMPARE(Microphone::peak(samples(-32768)), 1.0);
        QCOMPARE(Microphone::bar(0), 0.0);
        QCOMPARE(Microphone::bar(1), 1.0);
        QVERIFY(qAbs(Microphone::bar(0.0316) - 0.5) < 0.01);
        // What is played afterwards can be heard, and nothing gets distorted.
        QVERIFY(qAbs(Microphone::loudness(Microphone::raised(samples(200))) - Microphone::wanted) < 0.01);
        QCOMPARE(Microphone::raised(samples(20000)), samples(20000));
        // One crack in five seconds is no voice.
        QByteArray crack(Microphone::rate * Microphone::seconds * 2, 1);
        qToLittleEndian(qint16(30000), crack.data() + 40000);
        QCOMPARE(Microphone::judge(crack), u"quiet"_s);
        const auto file = Microphone::wav(samples(9000), 16000, 1);
        QCOMPARE(file.size(), 444);
        QCOMPARE(qFromLittleEndian<quint32>(file.constData() + 24), 16000u);
        QCOMPARE(qFromLittleEndian<quint32>(file.constData() + 28), 32000u);
    }

    /// Only where a sound server with a microphone runs, see tests/microphone.sh.
    void recordsFromTheMicrophone()
    {
        if (!qEnvironmentVariableIsSet("PIDECK_MICROPHONE")) {
            QSKIP("no microphone");
        }
        auto *microphone = Microphone::create(nullptr, nullptr);
        microphone->test(false);
        QCOMPARE(microphone->state(), u"waiting"_s);
        QTRY_COMPARE_WITH_TIMEOUT(microphone->state(), u"listening"_s, 6000);
        QTRY_COMPARE_WITH_TIMEOUT(microphone->state(), u"playing"_s, 9000);
        QCOMPARE(microphone->verdict(), u"good"_s);
        QCOMPARE(microphone->levels().size(), Microphone::bars);
        QVERIFY(microphone->levels().at(20).toReal() > 0.6);
        QTRY_COMPARE_WITH_TIMEOUT(microphone->state(), u"idle"_s, 9000);
        QVERIFY(microphone->recorded());
        // A second one right after stopping the first.
        microphone->test(false);
        QTRY_COMPARE_WITH_TIMEOUT(microphone->state(), u"listening"_s, 6000);
        microphone->stop();
        QVERIFY(!microphone->recorded());
        microphone->test(false);
        QTRY_COMPARE_WITH_TIMEOUT(microphone->state(), u"listening"_s, 6000);
        microphone->stop();
    }

    void playsTonesAndWritesTables()
    {
        const auto wav = Exam::tones();
        QVERIFY(wav.startsWith("RIFF"));
        // Three times 0.45 seconds, two sides with two bytes.
        QCOMPARE(wav.size(), 44 + 3 * 19845 * 4);
        QCOMPARE(qFromLittleEndian<quint32>(wav.constData() + 40), quint32(wav.size() - 44));
        QCOMPARE(qFromLittleEndian<quint32>(wav.constData() + 4), quint32(wav.size() - 8));

        const auto text = Exam::table({QVariantMap{{u"title"_s, u"Fan"_s}, {u"result"_s, u"ok"_s}, {u"facts"_s, u"a | b\nc"_s}}}, u"# Test"_s, u"| x |"_s);
        QVERIFY(text.startsWith("# Test\n\n| "_L1));
        QVERIFY(text.contains("\n| Fan | ok | a \\| b c |\n"_L1));
        QVERIFY(text.endsWith("| x |\n"_L1));
    }

    void knowsTheControllersOfAllMakers()
    {
        const auto cable = Controllers::shapeOf(0x045e, {ABS_X, ABS_Y, ABS_Z, ABS_RX, ABS_RY, ABS_RZ, ABS_HAT0X, ABS_HAT0Y});
        QCOMPARE(cable.family, u"xbox"_s);
        // The button with the X, at the left.
        QCOMPARE(Controllers::place(cable, BTN_NORTH), u"west"_s);
        QVERIFY(Controllers::place(cable, BTN_TL2).isEmpty());
        const auto air = Controllers::shapeOf(0x045e, {ABS_X, ABS_Y, ABS_Z, ABS_RZ, ABS_GAS, ABS_BRAKE});
        QCOMPARE(air.rightX, ABS_Z);
        QCOMPARE(air.triggerR, ABS_GAS);
        const auto sony = Controllers::shapeOf(0x054c, {ABS_X, ABS_Y, ABS_Z, ABS_RX, ABS_RY, ABS_RZ});
        QCOMPARE(sony.family, u"playstation"_s);
        QCOMPARE(Controllers::place(sony, BTN_NORTH), u"north"_s);
        const auto other = Controllers::shapeOf(0x057e, {ABS_X, ABS_Y, ABS_RX, ABS_RY});
        QCOMPARE(other.triggerL, -1);
        QCOMPARE(Controllers::place(other, BTN_TL2), u"l2"_s);

        auto *controllers = Controllers::instance();
        QSignalSpy pressed(controllers, &Controllers::pressed);
        controllers->observe(cable, EV_KEY, BTN_SOUTH, 1);
        QVERIFY(controllers->hands().value(u"buttons"_s).toStringList().isEmpty());
        controllers->setWatching(true);
        controllers->observe(cable, EV_KEY, BTN_SOUTH, 1);
        controllers->observe(cable, EV_ABS, ABS_HAT0Y, -1, -1, 1);
        controllers->observe(cable, EV_ABS, ABS_RZ, 200, 0, 255);
        controllers->observe(cable, EV_ABS, ABS_RX, 32767);
        const auto hands = controllers->hands();
        QCOMPARE(hands.value(u"buttons"_s).toStringList(), QStringList({u"south"_s, u"up"_s, u"r2"_s}));
        QCOMPARE(hands.value(u"right"_s).toMap().value(u"x"_s).toDouble(), 1.0);
        QVERIFY(hands.value(u"pull"_s).toList().value(1).toDouble() > 0.7);
        QCOMPARE(pressed.size(), 3);
        controllers->observe(cable, EV_KEY, BTN_SOUTH, 0);
        QVERIFY(!controllers->hands().value(u"buttons"_s).toStringList().contains(u"south"_s));
        controllers->setWatching(false);
        QVERIFY(controllers->hands().value(u"buttons"_s).toStringList().isEmpty());
    }

    void knowsWhatGoesWithACountry()
    {
        const auto of = [](const char *code) {
            const auto one = Regions::of(QString::fromLatin1(code));
            return QStringList{one.value(u"language"_s).toString(), one.value(u"timezone"_s).toString(), one.value(u"keyboard"_s).toString()};
        };
        QCOMPARE(of("DE"), QStringList({u"de_DE.UTF-8"_s, u"Europe/Berlin"_s, u"de"_s}));
        QCOMPARE(of("AT"), QStringList({u"de_AT.UTF-8"_s, u"Europe/Vienna"_s, u"at"_s}));
        QCOMPARE(of("GB"), QStringList({u"en_GB.UTF-8"_s, u"Europe/London"_s, u"gb"_s}));
        QCOMPARE(of("US"), QStringList({u"en_US.UTF-8"_s, u"America/New_York"_s, u"us"_s}));
        QCOMPARE(of("NO").first(), u"nb_NO.UTF-8"_s);
        QVERIFY(Regions::of(u"XX"_s).isEmpty());
        QCOMPARE(Regions::countryName(u"US"_s), u"United States"_s);
        QCOMPARE(Regions::countryName(u"CH"_s), u"Schweiz"_s);
        QCOMPARE(Regions::languageName(u"de_AT.UTF-8"_s), u"Deutsch (Österreich)"_s);
        QCOMPARE(Regions::languageName(u"en_GB.UTF-8"_s), u"English (United Kingdom)"_s);
    }

    void knowsWindowsPrograms()
    {
        QVERIFY(Wine::isFor(u"/home/me/Setup.EXE"_s) && Wine::isFor(u"/a/b.msi"_s));
        QVERIFY(!Wine::isFor(u"/home/me/exe"_s) && !Wine::isFor(u"/home/me/a.exe.txt"_s));
        // The name of a file stays one word, whatever is in it.
        QCOMPARE(Wine::command(u"/a b/$(x).exe"_s).size(), 3);
    }

    void countsWhatIsOnTheDisk()
    {
        QTemporaryDir dir;
        QDir(dir.path()).mkpath(u"a/b"_s);
        for (const auto &name : {u"one"_s, u"a/two"_s, u"a/b/three"_s}) {
            QFile file(dir.filePath(name));
            QVERIFY(file.open(QIODevice::WriteOnly));
            file.write(QByteArray(100'000, 'x'));
        }
        // Would never end if links were followed.
        QVERIFY(QFile::link(dir.path(), dir.filePath(u"a/loop"_s)));
        const auto size = Storage::sizeOf(dir.path());
        QVERIFY2(size >= 300'000 && size < 400'000, qPrintable(QString::number(size)));
        QCOMPARE(Storage::sizeOf(dir.filePath(u"missing"_s)), 0);
    }
};

QTEST_GUILESS_MAIN(DevicesTest)
#include "devices_test.moc"
