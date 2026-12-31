#include "film.h"

#include "daemon.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>

using namespace Qt::StringLiterals;

namespace {

/// Four seconds, then it begins again.
constexpr int most = 48;
/// A little less than the service takes.
constexpr qsizetype room = 15 << 20;

} // namespace

Film *Film::create(QQmlEngine *, QJSEngine *)
{
    static Film *film = [] {
        auto *made = new Film(QCoreApplication::instance());
        // Lists of bytes are nothing for the interface.
        connect(made, &Film::made, Daemon::create(nullptr, nullptr), &Daemon::keepFrames);
        return made;
    }();
    QJSEngine::setObjectOwnership(film, QJSEngine::CppOwnership);
    return film;
}

Film::Film(QObject *parent)
    : QObject(parent)
{
    m_process.setStandardOutputFile(QProcess::nullDevice());
    m_process.setStandardErrorFile(QProcess::nullDevice());
    connect(&m_process, &QProcess::stateChanged, this, &Film::busyChanged);
    connect(&m_process, &QProcess::finished, this, &Film::ended);
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_directory.reset();
            Q_EMIT failed(u"missing"_s);
        }
    });
}

void Film::make(const QUrl &file)
{
    if (busy() || !file.isLocalFile()) {
        return;
    }
    m_file = file.toLocalFile();
    begin(1024, 600);
}

void Film::begin(int width, int height)
{
    m_width = width;
    m_directory = std::make_unique<QTemporaryDir>();
    // As large as the screen, but small ones do not get bigger than twice.
    const auto filter = u"fps=%1,scale=w='min(%2,2*iw)':h='min(%3,2*ih)':force_original_aspect_ratio=decrease:flags=lanczos,"
                        "split[a][b];[a]palettegen[p];[b][p]paletteuse"_s.arg(rate).arg(width).arg(height);
    m_process.start(u"ffmpeg"_s,
                    {u"-v"_s, u"error"_s, u"-nostdin"_s, u"-protocol_whitelist"_s, u"file"_s, u"-t"_s, u"6"_s, u"-i"_s, m_file, u"-an"_s, u"-filter_complex"_s,
                     filter, u"-frames:v"_s, QString::number(most), u"-start_number"_s, u"0"_s, m_directory->filePath(u"frame-%d.png"_s)});
}

QList<QByteArray> Film::gather(const QString &directory)
{
    QList<QByteArray> frames;
    for (int i = 0; i < most; ++i) {
        QFile file(QDir(directory).filePath(u"frame-%1.png"_s.arg(i)));
        if (!file.open(QIODevice::ReadOnly)) {
            break;
        }
        frames << file.readAll();
    }
    return frames;
}

void Film::ended()
{
    const auto frames = m_directory ? gather(m_directory->path()) : QList<QByteArray>();
    m_directory.reset();
    if (frames.isEmpty()) {
        Q_EMIT failed(u"unreadable"_s);
        return;
    }
    qsizetype size = 0;
    for (const auto &frame : frames) {
        size += frame.size();
    }
    if (size <= room) {
        Q_EMIT made(rate, frames);
    } else if (m_width > 512) {
        begin(512, 300);
    } else {
        Q_EMIT failed(u"large"_s);
    }
}
