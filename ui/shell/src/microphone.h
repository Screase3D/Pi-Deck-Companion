// Listens to the microphone in use for a few seconds and plays it back, so
// that everybody can hear whether it works.
#pragma once

#include <QByteArray>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

class QJSEngine;
class QQmlEngine;

class Microphone : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    /// `idle`, `waiting` until the first sound arrives, `listening`, `pausing`
    /// until a wireless speaker is back in its better voice, or `playing`.
    Q_PROPERTY(QString state READ state NOTIFY changed)
    /// How much of the test is over, from 0 to 1.
    Q_PROPERTY(qreal progress READ progress NOTIFY changed)
    /// The loudest moments one after the other, each from 0 to 1.
    Q_PROPERTY(QVariantList levels READ levels NOTIFY changed)
    /// After a test: `good`, `quiet`, `nothing` (not even noise), `missing`
    /// (no microphone or no tool), otherwise empty.
    Q_PROPERTY(QString verdict READ verdict NOTIFY changed)
    /// How loud somebody has spoken, in decibels below the loudest there is.
    Q_PROPERTY(int decibels READ decibels NOTIFY changed)
    /// The volume of the microphone has to be this many times higher, so that a
    /// voice is as loud as it should be.
    Q_PROPERTY(qreal missing READ missing NOTIFY changed)
    /// There is something to play.
    Q_PROPERTY(bool recorded READ recorded NOTIFY changed)

public:
    static constexpr int rate = 16000;
    static constexpr int seconds = 5;
    /// Bars in the picture of a whole test.
    static constexpr int bars = 50;
    /// As loud as a voice should arrive.
    static constexpr qreal wanted = 0.5;

    static Microphone *create(QQmlEngine *, QJSEngine *);
    QString state() const { return m_state; }
    qreal progress() const;
    QVariantList levels() const { return m_levels; }
    QString verdict() const { return m_verdict; }
    int decibels() const;
    qreal missing() const;
    bool recorded() const { return m_state == u"idle" && !m_samples.isEmpty(); }
    /// Records and plays it back afterwards. `wireless` is a microphone over
    /// Bluetooth, which changes how the speaker sounds meanwhile.
    Q_INVOKABLE void test(bool wireless);
    Q_INVOKABLE void replay();
    Q_INVOKABLE void stop();

    /// The loudest sample, from 0 to 1.
    static qreal peak(const QByteArray &samples);
    /// How loud the voice in it is. Single cracks do not count, a microphone
    /// over Bluetooth begins with one.
    static qreal loudness(const QByteArray &samples);
    /// The same, so loud that everybody hears it.
    static QByteArray raised(QByteArray samples);
    /// A bar for this peak, from 0 to 1. The ear counts in decibels.
    static qreal bar(qreal peak);
    static QString judge(const QByteArray &samples);
    /// Samples with 16 bits as a file.
    static QByteArray wav(const QByteArray &samples, int rate, int channels);

Q_SIGNALS:
    void changed();

private:
    explicit Microphone(QObject *parent);
    void setState(const QString &state);
    void begin();
    void take();
    void enough();
    void play();

    QProcess m_ear;
    QProcess m_mouth;
    QTimer m_patience;
    QTimer m_pretend;
    QString m_state = QStringLiteral("idle");
    QString m_verdict;
    QByteArray m_samples;
    QVariantList m_levels;
    /// Newer versions want to hear that no file format is meant.
    bool m_raw = true;
    bool m_wireless = false;
    /// The simulation has been quiet once.
    bool m_told = false;
};
