#include "roundimage.h"

#include <QImageReader>
#include <QPainter>
#include <QPointer>
#include <QThreadPool>
#include <algorithm>
#include <cmath>

RoundImage::RoundImage(QQuickItem *parent)
    : QQuickPaintedItem(parent)
{
    setAntialiasing(true);
    setOpaquePainting(false);
}

void RoundImage::setSource(const QUrl &source)
{
    if (source == m_source) {
        return;
    }
    m_source = source;
    Q_EMIT sourceChanged();
    m_across = 0;
    ++m_turn;
    if (!m_image.isNull()) {
        m_image = {};
        m_original = {};
        Q_EMIT readyChanged();
        update();
    }
    read();
}

void RoundImage::setRadius(qreal radius)
{
    if (!qFuzzyCompare(1 + radius, 1 + m_radius)) {
        m_radius = radius;
        Q_EMIT radiusChanged();
        update();
    }
}

void RoundImage::setWhole(bool whole)
{
    if (whole != m_whole) {
        m_whole = whole;
        Q_EMIT wholeChanged();
        update();
    }
}

void RoundImage::setCut(qreal cut)
{
    if (!qFuzzyCompare(1 + cut, 1 + m_cut)) {
        m_cut = cut;
        Q_EMIT cutChanged();
        update();
    }
}

void RoundImage::geometryChange(const QRectF &now, const QRectF &before)
{
    QQuickPaintedItem::geometryChange(now, before);
    read();
}

void RoundImage::read()
{
    // Twice as large as it is shown, for bigger screens and while it grows.
    const int across = int(std::ceil(std::max(width(), height()) * 2));
    if (m_source.isEmpty() || width() < 1 || height() < 1 || across <= m_across * 1.3) {
        return;
    }
    m_across = across;
    const auto path = m_source.scheme() == QLatin1StringView("qrc") ? QLatin1Char(':') + m_source.path() : m_source.toLocalFile();
    QThreadPool::globalInstance()->start([here = QPointer(this), path, across, turn = ++m_turn] {
        QImageReader reader(path);
        reader.setAutoTransform(true);
        const auto whole = reader.size();
        const int shorter = std::min(whole.width(), whole.height());
        if (shorter > across) {
            reader.setScaledSize(whole * (qreal(across) / shorter));
        }
        auto image = reader.read().convertToFormat(QImage::Format_ARGB32_Premultiplied);
        QMetaObject::invokeMethod(QCoreApplication::instance(), [here, image, whole, turn] {
            if (!here || here->m_turn != turn || image.isNull()) {
                return;
            }
            here->m_image = image;
            here->m_original = whole;
            Q_EMIT here->readyChanged();
            here->update();
        });
    });
}

QRectF RoundImage::place(const QSizeF &picture, const QSizeF &room, bool whole, qreal cut)
{
    const auto size = picture.scaled(room, whole ? Qt::KeepAspectRatio : Qt::KeepAspectRatioByExpanding);
    const auto share = whole ? 0.5 : cut;
    return {(room.width() - size.width()) * share, (room.height() - size.height()) * share, size.width(), size.height()};
}

void RoundImage::paint(QPainter *painter)
{
    if (m_image.isNull()) {
        return;
    }
    const auto at = place(m_image.size(), size(), m_whole, m_cut);
    QBrush brush(m_image);
    QTransform transform;
    transform.translate(at.x(), at.y());
    transform.scale(at.width() / m_image.width(), at.height() / m_image.height());
    brush.setTransform(transform);
    painter->setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
    painter->setPen(Qt::NoPen);
    painter->setBrush(brush);
    painter->drawRoundedRect(boundingRect().intersected(at), m_radius, m_radius);
}
