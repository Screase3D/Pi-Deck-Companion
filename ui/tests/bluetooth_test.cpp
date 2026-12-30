// Works against a stand-in for BlueZ, see tests/bluetooth.py.
#include "bluetooth.h"
#include "prefs.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;

class BluetoothTest : public QObject
{
    Q_OBJECT

    Bluetooth *m_bluetooth = nullptr;
    QTemporaryDir m_home;
    const QString speaker = u"/org/bluez/hci0/dev_AA_BB_CC_00_00_01"_s;

    static bool powered()
    {
        auto message = QDBusMessage::createMethodCall(u"org.bluez"_s, u"/org/bluez/hci0"_s, u"org.freedesktop.DBus.Properties"_s, u"Get"_s);
        message.setArguments({u"org.bluez.Adapter1"_s, u"Powered"_s});
        const QDBusReply<QVariant> reply = QDBusConnection::systemBus().call(message);
        return reply.value().toBool();
    }

    QVariantMap find(const QString &name) const
    {
        const auto all = m_bluetooth->devices();
        for (const auto &one : all) {
            if (one.toMap().value(u"name"_s) == name) {
                return one.toMap();
            }
        }
        return {};
    }

    /// Asks the interface the way BlueZ does.
    QDBusMessage ask(const QString &method, const QVariantList &arguments)
    {
        auto message = QDBusMessage::createMethodCall(QDBusConnection::systemBus().baseService(),
                                                      u"/io/github/screase3d/PiDeck/Pairing"_s, u"org.bluez.Agent1"_s, method);
        message.setArguments(arguments);
        return message;
    }

private Q_SLOTS:
    void initTestCase()
    {
        // BlueZ turns every adapter on when the deck starts, but it was
        // switched off here the last time.
        qputenv("XDG_CONFIG_HOME", m_home.path().toUtf8());
        QVERIFY(powered());
        QVERIFY(Prefs::create(nullptr, nullptr)->setProperty("bluetoothOff", true));
        Prefs::create(nullptr, nullptr)->setProperty("bluetoothSound", speaker);
        m_bluetooth = Bluetooth::create(nullptr, nullptr);
        QTRY_VERIFY(m_bluetooth->present());
        QTRY_VERIFY(!powered());
        QTRY_VERIFY(!m_bluetooth->on());
        m_bluetooth->setOn(true);
        QTRY_VERIFY(powered());
        QVERIFY(m_bluetooth->on());
        QVERIFY(!Prefs::create(nullptr, nullptr)->property("bluetoothOff").toBool());
        QTRY_COMPARE(m_bluetooth->devices().size(), 4);
    }

    void callsTheSpeakerOfTheLastTime()
    {
        QSignalSpy arrived(m_bluetooth, &Bluetooth::arrived);
        QSignalSpy failed(m_bluetooth, &Bluetooth::failed);
        QTRY_VERIFY_WITH_TIMEOUT(find(u"Speaker"_s).value(u"connected"_s).toBool(), 8000);
        QCOMPARE(arrived.size(), 1);
        QVERIFY(!find(u"Other speaker"_s).value(u"connected"_s).toBool());
        QVERIFY(failed.isEmpty());
        // Sent away by hand, so it is not called again.
        m_bluetooth->disconnectFrom(speaker);
        QTRY_VERIFY(!find(u"Speaker"_s).value(u"connected"_s).toBool());
        QCOMPARE(Prefs::create(nullptr, nullptr)->property("bluetoothSound").toString(), u"none"_s);
        // Whoever is connected by hand is the next one.
        m_bluetooth->connectTo(find(u"Other speaker"_s).value(u"path"_s).toString());
        QTRY_VERIFY(find(u"Other speaker"_s).value(u"connected"_s).toBool());
        QTRY_VERIFY(Prefs::create(nullptr, nullptr)->property("bluetoothSound").toString().endsWith("02"_L1));
        m_bluetooth->disconnectFrom(find(u"Other speaker"_s).value(u"path"_s).toString());
        QTRY_VERIFY(!find(u"Other speaker"_s).value(u"connected"_s).toBool());
    }

    void showsWhatIsKnownFirst()
    {
        QCOMPARE(m_bluetooth->devices().last().toMap().value(u"name"_s), u"Buds"_s);
        QVERIFY(!find(u"Buds"_s).value(u"known"_s).toBool());
        QVERIFY(find(u"Pad"_s).value(u"known"_s).toBool() && !find(u"Pad"_s).value(u"connected"_s).toBool());
    }

    void connectsWhatIsKnown()
    {
        QSignalSpy connected(m_bluetooth, &Bluetooth::connected);
        QSignalSpy arrived(m_bluetooth, &Bluetooth::arrived);
        QSignalSpy left(m_bluetooth, &Bluetooth::left);
        m_bluetooth->connectTo(find(u"Pad"_s).value(u"path"_s).toString());
        QTRY_COMPARE(connected.size(), 1);
        QTRY_VERIFY(find(u"Pad"_s).value(u"connected"_s).toBool());
        m_bluetooth->disconnectFrom(find(u"Pad"_s).value(u"path"_s).toString());
        QTRY_VERIFY(!find(u"Pad"_s).value(u"connected"_s).toBool());
        // Each of them only once.
        QCOMPARE(arrived.size(), 1);
        QCOMPARE(arrived.first().first().toMap().value(u"name"_s), u"Pad"_s);
        QCOMPARE(left.size(), 1);
    }

    void pairsWhatIsNew()
    {
        QSignalSpy connected(m_bluetooth, &Bluetooth::connected);
        m_bluetooth->connectTo(find(u"Buds"_s).value(u"path"_s).toString());
        QTRY_VERIFY(find(u"Buds"_s).value(u"busy"_s).toBool() || !connected.isEmpty());
        QTRY_COMPARE(connected.size(), 1);
        QTRY_VERIFY(find(u"Buds"_s).value(u"known"_s).toBool());
        QTRY_VERIFY(find(u"Buds"_s).value(u"connected"_s).toBool());
    }

    void asksForTheNumber()
    {
        const auto path = QVariant::fromValue(QDBusObjectPath(find(u"Buds"_s).value(u"path"_s).toString()));
        auto other = QDBusConnection::connectToBus(QDBusConnection::SystemBus, u"other"_s);
        auto call = other.asyncCall(ask(u"RequestConfirmation"_s, {path, 1234u}));
        QTRY_COMPARE(m_bluetooth->question().value(u"code"_s), u"001234"_s);
        QVERIFY(m_bluetooth->question().value(u"confirm"_s).toBool());
        m_bluetooth->answer(true);
        QTRY_VERIFY(call.isFinished());
        QVERIFY(!call.isError());
        QVERIFY(m_bluetooth->question().isEmpty());

        call = other.asyncCall(ask(u"RequestConfirmation"_s, {path, 1234u}));
        QTRY_VERIFY(!m_bluetooth->question().isEmpty());
        m_bluetooth->answer(false);
        QTRY_VERIFY(call.isFinished());
        QCOMPARE(call.error().name(), u"org.bluez.Error.Rejected"_s);
    }

    void refusesStrangers()
    {
        const auto path = QVariant::fromValue(QDBusObjectPath(u"/org/bluez/hci0/dev_99_99_99_99_99_99"_s));
        auto other = QDBusConnection::connectToBus(QDBusConnection::SystemBus, u"stranger"_s);
        auto call = other.asyncCall(ask(u"RequestAuthorization"_s, {path}));
        QTRY_VERIFY(call.isFinished());
        QVERIFY(call.isError());
    }

    void forgets()
    {
        m_bluetooth->forget(find(u"Buds"_s).value(u"path"_s).toString());
        QTRY_VERIFY(find(u"Buds"_s).isEmpty());
    }
};

QTEST_GUILESS_MAIN(BluetoothTest)
#include "bluetooth_test.moc"
