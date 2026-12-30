#include "speed.h"

#include "session.h"

#include <QCoreApplication>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlEngine>
#include <QStandardPaths>
#include <QThreadPool>

using namespace Qt::StringLiterals;

Speed *Speed::create(QQmlEngine *, QJSEngine *)
{
    static auto *speed = new Speed(QCoreApplication::instance());
    QJSEngine::setObjectOwnership(speed, QJSEngine::CppOwnership);
    return speed;
}

Speed::Speed(QObject *parent)
    : QObject(parent)
{
    connect(&m_process, &QProcess::stateChanged, this, &Speed::changed);
    connect(&m_process, &QProcess::readyReadStandardOutput, this, &Speed::read);
    connect(&m_process, &QProcess::finished, this, [this] {
        read();
        m_step.clear();
        Q_EMIT changed();
        if (!m_done && !m_stopped) {
            Q_EMIT failed(QString::fromUtf8(m_process.readAllStandardError()).trimmed().section(u'\n', -1));
        }
    });
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            Q_EMIT failed(m_process.errorString());
        }
    });
    if (Session::isSimulated()) {
        // What somebody would have measured before.
        m_results << QVariantMap{{u"arm_mhz"_s, 2400}, {u"gpu_mhz"_s, 960}, {u"clock_mhz"_s, 2400}, {u"held_mhz"_s, 2400},
                                 {u"single"_s, 1000.0}, {u"multi"_s, 3650.0}, {u"memory"_s, 9400.0}, {u"latency"_s, 118.0},
                                 {u"read"_s, 841.0}, {u"write"_s, 702.0}, {u"temp_c"_s, 61.0}, {u"errors"_s, 0}};
        return;
    }
    const auto file = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/pideck/speed.json"_s;
    QThreadPool::globalInstance()->start([this, file] {
        QFile saved(file);
        if (!saved.open(QIODevice::ReadOnly)) {
            return;
        }
        const auto all = QJsonDocument::fromJson(saved.readAll()).array().toVariantList();
        QMetaObject::invokeMethod(this, [this, all] {
            // Somebody may have been quicker.
            const auto newer = m_results;
            m_results = all;
            for (const auto &one : newer) {
                m_results = with(m_results, one.toMap());
            }
            Q_EMIT changed();
        });
    });
}

QVariantList Speed::with(QVariantList all, const QVariantMap &one)
{
    all.removeIf([&one](const QVariant &other) {
        const auto map = other.toMap();
        return map.value(u"arm_mhz"_s).toInt() == one.value(u"arm_mhz"_s).toInt()
            && map.value(u"gpu_mhz"_s).toInt() == one.value(u"gpu_mhz"_s).toInt();
    });
    all << one;
    return all;
}

QVariantMap Speed::of(int arm, int gpu) const
{
    for (const auto &one : m_results) {
        const auto map = one.toMap();
        if (map.value(u"arm_mhz"_s).toInt() == arm && map.value(u"gpu_mhz"_s).toInt() == gpu) {
            return map;
        }
    }
    return {};
}

void Speed::measure()
{
    if (running()) {
        return;
    }
    const auto near = QStandardPaths::findExecutable(u"pideckctl"_s, {QCoreApplication::applicationDirPath()});
    QStringList arguments{u"bench"_s, u"--json"_s};
    if (Session::isSimulated()) {
        arguments.prepend(u"--simulate"_s);
    }
    m_buffer.clear();
    m_done = m_stopped = false;
    m_process.start(near.isEmpty() ? u"pideckctl"_s : near, arguments, QIODevice::ReadOnly);
}

void Speed::stop()
{
    if (running()) {
        m_stopped = true;
        m_process.terminate();
    }
}

void Speed::read()
{
    m_buffer += m_process.readAllStandardOutput();
    for (qsizetype end = 0; (end = m_buffer.indexOf('\n')) >= 0;) {
        const auto line = QJsonDocument::fromJson(m_buffer.first(end)).object();
        m_buffer.remove(0, end + 1);
        if (line.contains("step"_L1)) {
            m_step = line["step"_L1].toString();
            Q_EMIT changed();
        } else if (line.contains("result"_L1)) {
            const auto result = line["result"_L1].toObject().toVariantMap();
            m_done = true;
            m_results = with(m_results, result);
            Q_EMIT changed();
            Q_EMIT finished(result);
        }
    }
}
