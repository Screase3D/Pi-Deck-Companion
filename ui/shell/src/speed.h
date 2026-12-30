// How fast the deck is, measured by `pideckctl bench`.
#pragma once

#include <QByteArray>
#include <QObject>
#include <QProcess>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

class QJSEngine;
class QQmlEngine;

class Speed : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool running READ running NOTIFY changed)
    /// `clock`, `single`, `multi`, `memory` or `disk` while it is running.
    Q_PROPERTY(QString step READ step NOTIFY changed)
    /// One for every setting of the clock, the newest last. See `Measured` in
    /// crates/pideckctl/src/bench.rs.
    Q_PROPERTY(QVariantList results READ results NOTIFY changed)

public:
    static Speed *create(QQmlEngine *, QJSEngine *);
    bool running() const { return m_process.state() != QProcess::NotRunning; }
    QString step() const { return m_step; }
    QVariantList results() const { return m_results; }
    /// The one with these settings, or an empty map.
    Q_INVOKABLE QVariantMap of(int arm, int gpu) const;
    Q_INVOKABLE void measure();
    Q_INVOKABLE void stop();

    /// Puts a new result into a list, in place of the one with its settings.
    static QVariantList with(QVariantList all, const QVariantMap &one);

Q_SIGNALS:
    void changed();
    void finished(const QVariantMap &result);
    void failed(const QString &reason);

private:
    explicit Speed(QObject *parent);
    void read();

    QProcess m_process;
    QByteArray m_buffer;
    QString m_step;
    QVariantList m_results;
    bool m_done = false;
    bool m_stopped = false;
};
