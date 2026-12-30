#include "microphone.h"

#include "session.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QQmlEngine>
#include <QStandardPaths>
#include <QtEndian>
#include <QtMath>
#include <algorithm>
#include <cmath>
#include <functional>
#include <utility>

using namespace Qt::StringLiterals;

namespace {

constexpr qsizetype whole = Microphone::rate * Microphone::seconds * 2;
/// Bytes behind one bar.
constexpr qsizetype slice = whole / Microphone::bars;
/// A Bluetooth speaker has to change its mode first, that takes a moment.
constexpr int patience = 7000;
/// And another one until it is back.
constexpr int wayBack = 3500;

QString recording()
{
    auto dir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (dir.isEmpty()) {
        dir = QDir::tempPath();
    }
    return dir + u"/pideck-microphone.wav"_s;
}

} // namespace

Microphone *Microphone::create(QQmlEngine *, QJSEngine *)
{
    static auto *microphone = new Microphone(QCoreApplication::instance());
    QJSEngine::setObjectOwnership(microphone, QJSEngine::CppOwnership);
    return microphone;
}

Microphone::Microphone(QObject *parent)
    : QObject(parent)
{
    m_patience.setSingleShot(true);
    connect(&m_patience, &QTimer::timeout, this, [this] { m_state == "pausing"_L1 ? play() : enough(); });
    connect(&m_ear, &QProcess::readyReadStandardOutput, this, &Microphone::take);
    connect(&m_ear, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_verdict = u"missing"_s;
            setState(u"idle"_s);
        }
    });
    connect(&m_ear, &QProcess::finished, this, [this] {
        if (m_state != "waiting"_L1 && m_state != "listening"_L1) {
            return;
        }
        if (m_raw && m_samples.isEmpty() && m_ear.exitCode() != 0) {
            m_raw = false;
            begin();
            return;
        }
        m_patience.stop();
        m_verdict = u"missing"_s;
        m_samples.clear();
        setState(u"idle"_s);
    });
    connect(&m_mouth, &QProcess::finished, this, [this] {
        QFile::remove(recording());
        if (m_state == "playing"_L1) {
            setState(u"idle"_s);
        }
    });
    connect(&m_mouth, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            setState(u"idle"_s);
        }
    });
    m_pretend.setInterval(100);
    connect(&m_pretend, &QTimer::timeout, this, [this] {
        m_levels << 0.15 + 0.75 * qAbs(qSin(m_levels.size() * 0.7)) * qAbs(qSin(m_levels.size() * 0.13));
        if (m_levels.size() < bars) {
            setState(u"listening"_s);
            return;
        }
        m_pretend.stop();
        // The first one is too quiet, the next ones are fine.
        const bool quiet = qEnvironmentVariableIsSet("PIDECK_QUIET_MICROPHONE") && !m_wireless && !std::exchange(m_told, true);
        m_samples = QByteArray(whole, quiet ? 1 : 0x33);
        m_verdict = judge(m_samples);
        setState(u"idle"_s);
    });
}

void Microphone::setState(const QString &state)
{
    m_state = state;
    Q_EMIT changed();
}

qreal Microphone::progress() const
{
    return qMin(1.0, m_levels.size() / qreal(bars));
}

void Microphone::test(bool wireless)
{
    if (m_state != "idle"_L1) {
        return;
    }
    // The last one may have been stopped a moment ago.
    m_ear.kill();
    m_ear.waitForFinished(300);
    m_wireless = wireless;
    m_samples.clear();
    m_levels.clear();
    m_verdict.clear();
    setState(u"waiting"_s);
    if (Session::isSimulated()) {
        m_pretend.start();
        return;
    }
    m_patience.start(patience);
    begin();
}

void Microphone::begin()
{
    QStringList arguments{u"--rate"_s, QString::number(rate), u"--channels"_s, u"1"_s, u"--format"_s, u"s16"_s, u"-"_s};
    if (m_raw) {
        arguments.prepend(u"--raw"_s);
    }
    m_ear.start(u"pw-record"_s, arguments, QIODevice::ReadOnly);
}

void Microphone::take()
{
    const auto heard = m_ear.readAllStandardOutput();
    if (m_state == "waiting"_L1) {
        // Exactly nothing means that the way is not open yet. A microphone
        // that works always has some noise.
        if (peak(heard) == 0) {
            return;
        }
        m_patience.stop();
        m_state = u"listening"_s;
    }
    if (m_state != "listening"_L1) {
        return;
    }
    m_samples += heard;
    while (m_levels.size() < bars && m_samples.size() >= (m_levels.size() + 1) * slice) {
        m_levels << bar(peak(m_samples.mid(m_levels.size() * slice, slice)));
    }
    if (m_samples.size() >= whole) {
        m_samples.truncate(whole);
        enough();
    } else {
        Q_EMIT changed();
    }
}

/// The recording is over, on time or because nothing has arrived.
void Microphone::enough()
{
    const bool heard = m_state == "listening"_L1;
    m_verdict = heard ? judge(m_samples) : u"nothing"_s;
    m_state = u"idle"_s;
    m_ear.terminate();
    if (!heard) {
        m_samples.clear();
        Q_EMIT changed();
        return;
    }
    if (m_wireless) {
        m_patience.start(wayBack);
        setState(u"pausing"_s);
    } else {
        play();
    }
}

void Microphone::replay()
{
    if (recorded()) {
        play();
    }
}

void Microphone::play()
{
    if (Session::isSimulated()) {
        setState(u"idle"_s);
        return;
    }
    QFile file(recording());
    if (!file.open(QIODevice::WriteOnly) || file.write(wav(raised(m_samples), rate, 1)) < 0) {
        setState(u"idle"_s);
        return;
    }
    // A voice is nobody else's business.
    file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    file.close();
    setState(u"playing"_s);
    m_mouth.start(u"pw-play"_s, {file.fileName()});
}

void Microphone::stop()
{
    const auto before = m_state;
    m_patience.stop();
    m_pretend.stop();
    m_state = u"idle"_s;
    m_ear.terminate();
    m_mouth.terminate();
    if (before == "waiting"_L1 || before == "listening"_L1) {
        m_samples.clear();
        m_levels.clear();
    }
    Q_EMIT changed();
}

qreal Microphone::peak(const QByteArray &samples)
{
    int most = 0;
    for (qsizetype at = 0; at + 1 < samples.size(); at += 2) {
        most = qMax(most, qAbs(int(qFromLittleEndian<qint16>(samples.constData() + at))));
    }
    return most / 32768.0;
}

qreal Microphone::bar(qreal peak)
{
    // From silence at -60 dB to the loudest.
    return peak <= 0 ? 0 : qBound(0.0, 1 + 20 * std::log10(peak) / 60, 1.0);
}

qreal Microphone::loudness(const QByteArray &samples)
{
    QList<qreal> all;
    for (qsizetype at = 0; at < samples.size(); at += slice) {
        all << peak(samples.mid(at, slice));
    }
    std::ranges::sort(all, std::greater());
    return all.isEmpty() ? 0 : all.at(qMin(all.size() - 1, 4));
}

QByteArray Microphone::raised(QByteArray samples)
{
    const auto now = loudness(samples);
    if (now <= 0 || now >= wanted) {
        return samples;
    }
    // Beyond that it is only noise.
    const auto factor = qMin(wanted / now, 100.0);
    for (qsizetype at = 0; at + 1 < samples.size(); at += 2) {
        const auto value = qFromLittleEndian<qint16>(samples.constData() + at) * factor;
        qToLittleEndian(qint16(qBound(-32768.0, value, 32767.0)), samples.data() + at);
    }
    return samples;
}

int Microphone::decibels() const
{
    const auto now = loudness(m_samples);
    return now <= 0 ? -96 : qRound(20 * std::log10(now));
}

qreal Microphone::missing() const
{
    const auto now = loudness(m_samples);
    // What a volume says is the cube root of what arrives.
    return now <= 0 ? 1 : std::cbrt(wanted / now);
}

QString Microphone::judge(const QByteArray &samples)
{
    if (peak(samples) == 0) {
        return u"nothing"_s;
    }
    // A voice in front of a good microphone gets far above -20 dB.
    return loudness(samples) < 0.1 ? u"quiet"_s : u"good"_s;
}

QByteArray Microphone::wav(const QByteArray &samples, int rate, int channels)
{
    QByteArray head;
    const auto number = [&head](auto value) {
        const auto bytes = qToLittleEndian(value);
        head.append(reinterpret_cast<const char *>(&bytes), sizeof(bytes));
    };
    head += "RIFF";
    number(quint32(36 + samples.size()));
    head += "WAVEfmt ";
    number(quint32(16));
    number(quint16(1));
    number(quint16(channels));
    number(quint32(rate));
    number(quint32(rate * channels * 2));
    number(quint16(channels * 2));
    number(quint16(16));
    head += "data";
    number(quint32(samples.size()));
    return head + samples;
}
