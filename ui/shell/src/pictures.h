// Pictures of the user for the background of the start page.
#pragma once

#include <QImage>
#include <QObject>
#include <QStringList>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

class QJSEngine;
class QQmlEngine;

class Pictures : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    /// Names of the pictures that were added, the newest first.
    Q_PROPERTY(QStringList own READ own NOTIFY ownChanged)
    /// Maps with `url`, `name` and `folder`, the newest first.
    Q_PROPERTY(QVariantList found READ found NOTIFY foundChanged)
    Q_PROPERTY(bool looking READ looking NOTIFY foundChanged)
    /// The colour of `Theme.colours` that goes with each own picture. One is
    /// there as soon as its blurred copy is, see `calm`.
    Q_PROPERTY(QVariantMap tints READ tints NOTIFY tintsChanged)

public:
    static Pictures *create(QQmlEngine *, QJSEngine *);
    QStringList own() const { return m_own; }
    QVariantList found() const { return m_found; }
    bool looking() const { return m_looking; }
    QVariantMap tints() const { return m_tints; }

    Q_INVOKABLE static QUrl url(const QString &name);
    /// The blurred copy that lies behind the pages.
    Q_INVOKABLE static QUrl calm(const QString &name);
    /// Looks through the usual folders and connected storage.
    Q_INVOKABLE void look();
    /// Makes a copy in a fitting size, so that the original may go.
    Q_INVOKABLE void add(const QUrl &picture);
    Q_INVOKABLE void remove(const QString &name);

Q_SIGNALS:
    void ownChanged();
    void foundChanged();
    void added(const QString &name);
    void failed();
    void tintsChanged();

private:
    explicit Pictures(QObject *parent);
    void readOwn();
    /// Makes what is missing of the blurred copies.
    void soften(const QStringList &names);

    QStringList m_own;
    QVariantList m_found;
    bool m_looking = false;
    QVariantMap m_tints;
};

namespace pictures {

/// Small and blurred so much that text on it stays easy to read.
QImage blurred(const QImage &image);
/// Name of the colour in `Theme.colours` that is closest to the ones that
/// stand out in the picture. Orange if there are none.
QString tint(const QImage &image);
/// The colour of an icon, dark enough for bright letters on it. Empty if it has
/// none, such as one in grey.
QString shade(const QImage &icon);

} // namespace pictures
