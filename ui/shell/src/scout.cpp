#include "scout.h"

#include "session.h"

#include <QCoreApplication>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlEngine>
#include <QStandardPaths>
#include <QtMath>
#include <cmath>

using namespace Qt::StringLiterals;

namespace
{
constexpr int Strengths = 150;

/// 0 for barely there, 1 for right next to it.
qreal nearnessOf(double signal)
{
    return qBound(0.02, (signal + 98) / 58, 1.0);
}
}

Scout *Scout::create(QQmlEngine *, QJSEngine *)
{
    static auto *scout = new Scout(QCoreApplication::instance());
    QJSEngine::setObjectOwnership(scout, QJSEngine::CppOwnership);
    return scout;
}

Scout::Scout(QObject *parent)
    : QObject(parent)
{
    m_process.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(&m_process, &QProcess::readyReadStandardOutput, this, [this] {
        m_buffer += m_process.readAllStandardOutput();
        for (auto end = m_buffer.indexOf('\n'); end >= 0; end = m_buffer.indexOf('\n')) {
            take(m_buffer.first(end));
            m_buffer.remove(0, end + 1);
        }
    });
    m_again.setSingleShot(true);
    m_again.setInterval(3000);
    connect(&m_again, &QTimer::timeout, this, [this] {
        if (!m_told.isEmpty()) {
            start();
        }
    });
    connect(&m_process, &QProcess::finished, this, [this] {
        m_progress = -1;
        Q_EMIT lanChanged();
        if (!m_told.isEmpty()) {
            m_again.start();
        }
    });
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_faults = {{u"air"_s, u"missing"_s}, {u"link"_s, u"missing"_s}, {u"blue"_s, u"missing"_s}, {u"lan"_s, u"missing"_s}, {u"path"_s, u"missing"_s}};
            Q_EMIT faultsChanged();
        }
    });
    m_idle.setSingleShot(true);
    m_idle.setInterval(60'000);
    connect(&m_idle, &QTimer::timeout, this, [this] { m_process.closeWriteChannel(); });
    m_silence.setSingleShot(true);
    m_silence.setInterval(12'000);
    connect(&m_silence, &QTimer::timeout, this, [this] {
        m_nearness = 0;
        Q_EMIT nearChanged();
    });
    m_beat.setInterval(1000);
    connect(&m_beat, &QTimer::timeout, this, &Scout::tick);
}

Scout::~Scout()
{
    m_process.disconnect(this);
    m_process.closeWriteChannel();
    m_sound.kill();
    if (m_process.state() != QProcess::NotRunning && !m_process.waitForFinished(1500)) {
        m_process.kill();
        m_process.waitForFinished(500);
    }
    m_sound.waitForFinished(300);
}

void Scout::start()
{
    if (m_process.state() != QProcess::NotRunning) {
        return;
    }
    m_buffer.clear();
    const auto near = QStandardPaths::findExecutable(u"pideck-session"_s, {QCoreApplication::applicationDirPath()});
    QStringList arguments{u"scout"_s};
    if (Session::isSimulated()) {
        arguments << u"--simulate"_s;
    }
    m_process.start(near.isEmpty() ? u"pideck-session"_s : near, arguments);
    send(QJsonObject{{u"watch"_s, QJsonArray::fromStringList(m_told)}});
    if (!m_sought.isEmpty()) {
        send(QJsonObject{{u"seek"_s, m_sought}});
    }
}

void Scout::send(const QJsonValue &order)
{
    if (m_process.state() == QProcess::NotRunning) {
        return;
    }
    // A single word has no document of its own.
    const auto list = QJsonDocument(QJsonArray{order}).toJson(QJsonDocument::Compact);
    m_process.write(list.mid(1, list.size() - 2) + '\n');
}

void Scout::want(const QString &who, const QStringList &topics)
{
    topics.isEmpty() ? void(m_wants.remove(who)) : void(m_wants.insert(who, topics));
    // One page goes and the next one comes, with the same wish.
    QTimer::singleShot(0, this, &Scout::tellWants);
}

void Scout::tellWants()
{
    QStringList all;
    for (const auto &topics : std::as_const(m_wants)) {
        all += topics;
    }
    all.removeDuplicates();
    all.sort();
    if (all == m_told) {
        return;
    }
    m_told = all;
    if (all.isEmpty()) {
        m_idle.start();
    } else {
        m_idle.stop();
        if (m_process.state() == QProcess::NotRunning) {
            start();
            return;
        }
    }
    send(QJsonObject{{u"watch"_s, QJsonArray::fromStringList(all)}});
}

void Scout::search()
{
    send(u"search"_s);
}

void Scout::askPorts(const QString &ip)
{
    m_ports.insert(ip, {{u"open"_s, QVariantList()}, {u"done"_s, false}});
    Q_EMIT portsChanged(ip);
    send(QJsonObject{{u"ports"_s, ip}});
}

void Scout::name(const QString &mac, const QString &name)
{
    send(QJsonObject{{u"name"_s, QJsonObject{{u"mac"_s, mac}, {u"name"_s, name}}}});
}

void Scout::look(const QString &id)
{
    m_inside = {{u"id"_s, id}, {u"phase"_s, u"connecting"_s}, {u"services"_s, QVariantList()}};
    Q_EMIT insideChanged();
    send(QJsonObject{{u"look"_s, id}});
}

void Scout::closeLook()
{
    if (!m_inside.isEmpty()) {
        m_inside.clear();
        Q_EMIT insideChanged();
    }
}

void Scout::measure()
{
    const auto phase = m_speed.value(u"phase"_s).toString();
    if (phase != u"down"_s && phase != u"up"_s) {
        send(u"speed"_s);
    }
}

void Scout::seek(const QString &id)
{
    if (id != m_sought) {
        m_sought = id;
        m_nearness = 0;
        m_silence.stop();
        send(QJsonObject{{u"seek"_s, id}});
        Q_EMIT nearChanged();
    }
}

void Scout::setTicking(bool on)
{
    if (on != m_ticking) {
        m_ticking = on;
        on ? m_beat.start() : m_beat.stop();
        Q_EMIT tickingChanged();
        if (on) {
            tick();
        }
    }
}

QByteArray Scout::ticks(int count)
{
    constexpr int Rate = 24'000;
    QByteArray sound;
    const auto put = [&sound](quint32 value, int bytes) {
        for (int i = 0; i < bytes; ++i) {
            sound.append(char(value >> (8 * i)));
        }
    };
    sound += "RIFF";
    put(36 + 2 * Rate, 4);
    sound += "WAVEfmt ";
    put(16, 4);
    put(1, 2);
    put(1, 2);
    put(Rate, 4);
    put(2 * Rate, 4);
    put(2, 2);
    put(16, 2);
    sound += "data";
    put(2 * Rate, 4);
    QList<qreal> wave(Rate, 0);
    for (int i = 0; i < count; ++i) {
        const int begin = i * Rate / count;
        // Higher when it is close, and gone after a hundredth of a second.
        const qreal pitch = 900 + 90 * count;
        for (int at = 0; at < Rate / 60 && begin + at < Rate; ++at) {
            wave[begin + at] += std::sin(2 * M_PI * pitch * at / Rate) * std::exp(-at / 70.0) * qMin(1.0, at / 12.0);
        }
    }
    for (const auto value : std::as_const(wave)) {
        put(quint16(qint16(qBound(-1.0, value, 1.0) * 24'000)), 2);
    }
    return sound;
}

void Scout::tick()
{
    if (m_sought.isEmpty() || m_nearness <= 0 || Session::isSimulated() || m_sound.state() != QProcess::NotRunning) {
        return;
    }
    const int count = qRound(1 + 11 * m_nearness);
    const auto dir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/pideck/ticks"_s;
    const auto file = dir + u"/%1.wav"_s.arg(count);
    if (!QFile::exists(file)) {
        QDir().mkpath(dir);
        QFile sound(file);
        if (sound.open(QFile::WriteOnly)) {
            sound.write(ticks(count));
        }
    }
    m_sound.start(u"pw-play"_s, {file});
}

void Scout::take(const QByteArray &line)
{
    const auto news = QJsonDocument::fromJson(line).object();
    if (news.isEmpty()) {
        return;
    }
    const auto topic = news.begin().key();
    const auto value = news.begin().value();
    if (topic != "fault"_L1 && m_faults.contains(topic)) {
        m_faults.remove(topic);
        Q_EMIT faultsChanged();
    }
    if (topic == "air"_L1) {
        m_nets = value["nets"_L1].toArray().toVariantList();
        m_channels = value["channels"_L1].toArray().toVariantList();
        m_remarks = value["remarks"_L1].toArray().toVariantList();
        m_own.clear();
        for (const auto &one : std::as_const(m_nets)) {
            if (one.toMap().value(u"mine"_s).toBool()) {
                m_own = one.toMap();
            }
        }
        Q_EMIT airChanged();
    } else if (topic == "link"_L1) {
        m_link = value.toObject().toVariantMap();
        m_strengths << (m_link.value(u"connected"_s).toBool() ? m_link.value(u"signal"_s) : QVariant());
        if (m_strengths.size() > Strengths) {
            m_strengths.removeFirst();
        }
        Q_EMIT linkChanged();
    } else if (topic == "blue"_L1) {
        m_things = value["things"_L1].toArray().toVariantList();
        Q_EMIT thingsChanged();
    } else if (topic == "near"_L1) {
        if (value["id"_L1].toString() == m_sought) {
            const auto now = nearnessOf(value["signal"_L1].toDouble());
            // A signal jumps, somebody who walks does not.
            m_nearness = m_nearness > 0 ? m_nearness + 0.4 * (now - m_nearness) : now;
            m_silence.start();
            Q_EMIT nearChanged();
        }
    } else if (topic == "inside"_L1) {
        // Closed in the meantime.
        if (value["id"_L1].toString() == m_inside.value(u"id"_s).toString()) {
            m_inside = value.toObject().toVariantMap();
            Q_EMIT insideChanged();
        }
    } else if (topic == "lan"_L1) {
        m_devices = value["devices"_L1].toArray().toVariantList();
        m_network = value["network"_L1].toString();
        m_progress = value["progress"_L1].toDouble(-1);
        Q_EMIT lanChanged();
    } else if (topic == "ports"_L1) {
        const auto ip = value["ip"_L1].toString();
        m_ports.insert(ip, value.toObject().toVariantMap());
        Q_EMIT portsChanged(ip);
    } else if (topic == "path"_L1) {
        m_way = value.toObject().toVariantMap();
        Q_EMIT wayChanged();
    } else if (topic == "speed"_L1) {
        m_speed = value.toObject().toVariantMap();
        Q_EMIT speedChanged();
    } else if (topic == "fault"_L1) {
        m_faults.insert(value["topic"_L1].toString(), value["reason"_L1].toString());
        Q_EMIT faultsChanged();
    }
}
