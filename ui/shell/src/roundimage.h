// A picture with round corners. The scene graph has none that every graphics
// driver and the software renderer can draw, so it is painted.
#pragma once

#include <QImage>
#include <QQuickPaintedItem>
#include <QUrl>
#include <QtQml/qqmlregistration.h>

class RoundImage : public QQuickPaintedItem
{
    Q_OBJECT
    QML_ELEMENT
    /// A file or something from the resources.
    Q_PROPERTY(QUrl source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY radiusChanged)
    /// Shows everything and leaves the rest empty instead of cutting it off.
    Q_PROPERTY(bool whole READ whole WRITE setWhole NOTIFY wholeChanged)
    /// Which part of a cut picture remains, 0 is the top or the left.
    Q_PROPERTY(qreal cut READ cut WRITE setCut NOTIFY cutChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    /// Size of the picture itself, empty until it is there.
    Q_PROPERTY(QSize original READ original NOTIFY readyChanged)

public:
    explicit RoundImage(QQuickItem *parent = nullptr);
    QUrl source() const { return m_source; }
    void setSource(const QUrl &source);
    qreal radius() const { return m_radius; }
    void setRadius(qreal radius);
    bool whole() const { return m_whole; }
    void setWhole(bool whole);
    qreal cut() const { return m_cut; }
    void setCut(qreal cut);
    bool ready() const { return !m_image.isNull(); }
    QSize original() const { return m_original; }
    void paint(QPainter *painter) override;

    /// Where the whole picture lies when it fills `room`.
    static QRectF place(const QSizeF &picture, const QSizeF &room, bool whole, qreal cut);

Q_SIGNALS:
    void sourceChanged();
    void radiusChanged();
    void wholeChanged();
    void cutChanged();
    void readyChanged();

protected:
    void geometryChange(const QRectF &now, const QRectF &before) override;

private:
    void read();

    QUrl m_source;
    qreal m_radius = 0;
    bool m_whole = false;
    qreal m_cut = 0.5;
    QImage m_image;
    QSize m_original;
    // The width that was asked for. A picture that grows is read again.
    int m_across = 0;
    // Counts the readings, only the last one matters.
    int m_turn = 0;
};
