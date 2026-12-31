#include "pictures.h"

#include <QColor>
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QImageReader>
#include <QQmlEngine>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QThreadPool>
#include <algorithm>
#include <array>
#include <cmath>
#include <vector>

using namespace Qt::StringLiterals;

namespace {

// Enough for a screen with full HD.
constexpr int wide = 1920;
constexpr qsizetype most = 150;
constexpr int depth = 3;

QString directory()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/pideck/backgrounds"_s;
}

/// May be deleted at any time.
QString calmDirectory()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/pideck/calm"_s;
}

QStringList endings()
{
    QStringList all;
    const auto formats = QImageReader::supportedImageFormats();
    for (const auto &format : {"jpg", "jpeg", "png", "webp"}) {
        if (formats.contains(format)) {
            all << u"*."_s + QLatin1StringView(format);
        }
    }
    return all;
}

void collect(const QString &path, const QStringList &filters, int levels, QFileInfoList &into)
{
    const QDir dir(path);
    into += dir.entryInfoList(filters, QDir::Files | QDir::Readable);
    if (levels > 0) {
        const auto below = dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks | QDir::Readable);
        for (const auto &one : below) {
            collect(one.filePath(), filters, levels - 1, into);
        }
    }
}

QStringList places()
{
    QStringList all;
    for (const auto place :
         {QStandardPaths::PicturesLocation, QStandardPaths::DownloadLocation, QStandardPaths::DesktopLocation}) {
        const auto path = QStandardPaths::writableLocation(place);
        if (path != QDir::homePath() && !all.contains(path)) {
            all << path;
        }
    }
    const auto volumes = QStorageInfo::mountedVolumes();
    for (const auto &volume : volumes) {
        if (volume.rootPath().startsWith("/media/"_L1) || volume.rootPath().startsWith("/run/media/"_L1)) {
            all << volume.rootPath();
        }
    }
    return all;
}

/// As large as needed. Tall ones lose their upper and lower part.
QImage fitting(const QString &file)
{
    QImageReader reader(file);
    reader.setAutoTransform(true);
    // The size on disk, before a phone's rotation is applied.
    const auto size = reader.size();
    const bool turned = reader.transformation() & QImageIOHandler::TransformationRotate90;
    const int across = turned ? size.height() : size.width();
    if (across > wide) {
        reader.setScaledSize(size * (qreal(wide) / across));
    }
    auto image = reader.read();
    if (image.height() > image.width()) {
        image = image.copy(0, (image.height() - image.width()) / 2, image.width(), image.width());
    }
    return image;
}

} // namespace

QImage pictures::blurred(const QImage &image)
{
    constexpr int across = 320;
    auto soft = image.scaledToWidth(across, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    const int w = soft.width(), h = soft.height();
    // Three passes with a box are close to a real blur.
    constexpr int reach = 9;
    std::vector<QRgb> line(size_t(std::max(w, h)));
    const auto pass = [&](int length, const auto &at) {
        for (int i = 0; i < length; ++i) {
            line[size_t(i)] = *at(i);
        }
        int r = 0, g = 0, b = 0;
        const auto take = [&](int i, int sign) {
            const auto c = line[size_t(std::clamp(i, 0, length - 1))];
            r += sign * qRed(c);
            g += sign * qGreen(c);
            b += sign * qBlue(c);
        };
        for (int i = -reach; i <= reach; ++i) {
            take(i, 1);
        }
        constexpr int many = 2 * reach + 1;
        for (int i = 0; i < length; ++i) {
            *at(i) = qRgb((r + many / 2) / many, (g + many / 2) / many, (b + many / 2) / many);
            take(i + reach + 1, 1);
            take(i - reach, -1);
        }
    };
    auto *bits = reinterpret_cast<QRgb *>(soft.bits());
    const int stride = int(soft.bytesPerLine() / qsizetype(sizeof(QRgb)));
    for (int round = 0; round < 3; ++round) {
        for (int y = 0; y < h; ++y) {
            pass(w, [&](int i) { return bits + y * stride + i; });
        }
        for (int x = 0; x < w; ++x) {
            pass(h, [&](int i) { return bits + i * stride + x; });
        }
    }
    return soft;
}

QString pictures::tint(const QImage &image)
{
    // The hues of `Theme.colours`.
    static const std::array<std::pair<QLatin1StringView, int>, 8> known{{{"ember"_L1, 12},
                                                                         {"orange"_L1, 22},
                                                                         {"amber"_L1, 36},
                                                                         {"moss"_L1, 95},
                                                                         {"teal"_L1, 168},
                                                                         {"sky"_L1, 209},
                                                                         {"violet"_L1, 255},
                                                                         {"rose"_L1, 337}}};
    const auto small = image.scaledToWidth(96, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    std::array<double, known.size()> votes{};
    double all = 0;
    for (int y = 0; y < small.height(); ++y) {
        for (int x = 0; x < small.width(); ++x) {
            const QColor colour(small.pixel(x, y));
            // Bright and strong colours count, a dark sea does not.
            const double weight = std::pow(colour.hsvSaturationF(), 2) * std::pow(colour.valueF(), 1.5);
            if (weight < 0.02) {
                continue;
            }
            const int hue = colour.hsvHue();
            size_t best = 0;
            int closest = 360;
            for (size_t i = 0; i < known.size(); ++i) {
                const int apart = std::abs(hue - known[i].second);
                if (std::min(apart, 360 - apart) < closest) {
                    closest = std::min(apart, 360 - apart);
                    best = i;
                }
            }
            votes[best] += weight;
            all += weight;
        }
    }
    if (all < 0.01 * small.width() * small.height()) {
        return u"orange"_s;
    }
    return known[size_t(std::max_element(votes.begin(), votes.end()) - votes.begin())].first;
}

QString pictures::shade(const QImage &icon)
{
    if (icon.isNull()) {
        return {};
    }
    const auto small = icon.scaled(48, 48, Qt::KeepAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_ARGB32);
    // Votes for 24 hues, neighbours help each other.
    constexpr int steps = 24;
    std::array<double, steps> votes{};
    double strong = 0;
    double all = 0;
    for (int y = 0; y < small.height(); ++y) {
        for (int x = 0; x < small.width(); ++x) {
            const QColor colour = QColor::fromRgba(small.pixel(x, y));
            all += colour.alphaF();
            const double weight = colour.alphaF() * std::pow(colour.hsvSaturationF(), 1.5) * colour.valueF();
            if (colour.hsvHue() < 0 || weight < 0.05) {
                continue;
            }
            votes[size_t(colour.hsvHue() * steps / 360) % steps] += weight;
            strong += weight;
        }
    }
    if (strong < 0.06 * all) {
        return {};
    }
    const auto around = [&](size_t i) { return votes[i] + 0.6 * (votes[(i + 1) % steps] + votes[(i + steps - 1) % steps]); };
    size_t best = 0;
    for (size_t i = 1; i < steps; ++i) {
        if (around(i) > around(best)) {
            best = i;
        }
    }
    const int hue = int((double(best) + 0.5) * 360 / steps);
    // Yellow and green look brighter than blue at the same numbers.
    const bool loud = hue > 40 && hue < 190;
    return QColor::fromHslF(float(hue) / 360, loud ? 0.44F : 0.48F, loud ? 0.25F : 0.33F).name();
}

Pictures *Pictures::create(QQmlEngine *, QJSEngine *)
{
    static auto *pictures = new Pictures(QCoreApplication::instance());
    QJSEngine::setObjectOwnership(pictures, QJSEngine::CppOwnership);
    return pictures;
}

Pictures::Pictures(QObject *parent)
    : QObject(parent)
{
    readOwn();
}

QUrl Pictures::url(const QString &name)
{
    return QUrl::fromLocalFile(directory() + u'/' + name);
}

QUrl Pictures::calm(const QString &name)
{
    return QUrl::fromLocalFile(calmDirectory() + u'/' + name);
}

void Pictures::soften(const QStringList &names)
{
    QThreadPool::globalInstance()->start([this, names] {
        QDir().mkpath(calmDirectory());
        for (const auto &name : names) {
            const auto file = calmDirectory() + u'/' + name;
            QImage calm(file);
            if (calm.isNull()) {
                QImageReader reader(directory() + u'/' + name);
                const auto size = reader.size();
                if (size.width() > 640) {
                    reader.setScaledSize(size.scaled(640, 640 * size.height() / size.width(), Qt::KeepAspectRatio));
                }
                const auto image = reader.read();
                if (image.isNull()) {
                    continue;
                }
                calm = pictures::blurred(image);
                calm.save(file, "JPG", 92);
            }
            const auto tint = pictures::tint(calm);
            QMetaObject::invokeMethod(this, [this, name, tint] {
                m_tints.insert(name, tint);
                Q_EMIT tintsChanged();
            });
        }
    });
}

void Pictures::readOwn()
{
    QThreadPool::globalInstance()->start([this] {
        const auto names = QDir(directory()).entryList({u"*.jpg"_s}, QDir::Files, QDir::Name | QDir::Reversed);
        QMetaObject::invokeMethod(this, [this, names] {
            m_own = names;
            Q_EMIT ownChanged();
            soften(names);
        });
    });
}

void Pictures::look()
{
    if (m_looking) {
        return;
    }
    m_looking = true;
    Q_EMIT foundChanged();
    QThreadPool::globalInstance()->start([this] {
        QFileInfoList files;
        const auto filters = endings();
        for (const auto &place : places()) {
            collect(place, filters, depth, files);
        }
        std::sort(files.begin(), files.end(),
                  [](const QFileInfo &a, const QFileInfo &b) { return a.lastModified() > b.lastModified(); });
        QVariantList found;
        for (const auto &file : std::as_const(files)) {
            if (found.size() == most) {
                break;
            }
            // Icons and the like would only look blurred.
            const auto size = QImageReader(file.filePath()).size();
            if (size.width() >= 600 && size.height() >= 300) {
                found << QVariantMap{{u"url"_s, QUrl::fromLocalFile(file.filePath())},
                                     {u"name"_s, file.completeBaseName()},
                                     {u"folder"_s, file.dir().dirName()}};
            }
        }
        QMetaObject::invokeMethod(this, [this, found] {
            m_found = found;
            m_looking = false;
            Q_EMIT foundChanged();
        });
    });
}

void Pictures::add(const QUrl &picture)
{
    QThreadPool::globalInstance()->start([this, file = picture.toLocalFile()] {
        const auto image = fitting(file);
        // Sorts by age and is no old name again.
        const auto name = QDateTime::currentDateTime().toString(u"yyyyMMdd-HHmmss-zzz"_s) + u".jpg"_s;
        const bool done = !image.isNull() && QDir().mkpath(directory())
            && image.convertToFormat(QImage::Format_RGB32).save(directory() + u'/' + name, "JPG", 88);
        QMetaObject::invokeMethod(this, [this, done, name] {
            if (!done) {
                Q_EMIT failed();
                return;
            }
            m_own.prepend(name);
            Q_EMIT ownChanged();
            Q_EMIT added(name);
            soften({name});
        });
    });
}

void Pictures::remove(const QString &name)
{
    if (m_own.removeOne(name)) {
        QThreadPool::globalInstance()->start([name] {
            QFile::remove(directory() + u'/' + name);
            QFile::remove(calmDirectory() + u'/' + name);
        });
        m_tints.remove(name);
        Q_EMIT ownChanged();
    }
}
