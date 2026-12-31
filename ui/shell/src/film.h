#pragma once

#include <QObject>
#include <QProcess>
#include <QQmlEngine>
#include <QTemporaryDir>
#include <QUrl>
#include <memory>

/// Makes the pictures of a start screen out of a film, an animation or a
/// picture. The service only takes plain ones, so all of the reading happens
/// here, without its rights.
class Film : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)

public:
    static Film *create(QQmlEngine *, QJSEngine *);

    static constexpr int rate = 12;

    bool busy() const { return m_process.state() != QProcess::NotRunning; }
    Q_INVOKABLE void make(const QUrl &file);
    /// Those files of `directory` in their order.
    static QList<QByteArray> gather(const QString &directory);

Q_SIGNALS:
    void busyChanged();
    /// PNG files, `rate` of them are a second.
    void made(int rate, const QList<QByteArray> &frames);
    /// `reason` is `missing` without ffmpeg, `large` or `unreadable`.
    void failed(const QString &reason);

private:
    explicit Film(QObject *parent);
    void begin(int width, int height);
    void ended();

    QProcess m_process;
    std::unique_ptr<QTemporaryDir> m_directory;
    QString m_file;
    int m_width = 0;
};
