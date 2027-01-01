// What is going on in the air and in the network around the deck. The work is
// done by `pideck-session scout`, see crates/pideck-session/src/scout.
#pragma once

#include <QHash>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

class QJSEngine;
class QJsonValue;
class QQmlEngine;

class Scout : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    /// Networks in reach, see `Net` in wifi.rs.
    Q_PROPERTY(QVariantList nets READ nets NOTIFY airChanged)
    /// How crowded each channel is.
    Q_PROPERTY(QVariantList channels READ channels NOTIFY airChanged)
    /// How safe the own Wi-Fi is, the worst comes first.
    Q_PROPERTY(QVariantList remarks READ remarks NOTIFY airChanged)
    /// The one the deck is connected to, empty without one.
    Q_PROPERTY(QVariantMap own READ own NOTIFY airChanged)
    /// The connection right now, and how strong it was in the last minutes.
    Q_PROPERTY(QVariantMap link READ link NOTIFY linkChanged)
    Q_PROPERTY(QVariantList strengths READ strengths NOTIFY linkChanged)
    /// Bluetooth devices in reach, see `Thing` in blue.rs.
    Q_PROPERTY(QVariantList things READ things NOTIFY thingsChanged)
    /// Devices in the own network, see `Device` in lan.rs.
    Q_PROPERTY(QVariantList devices READ devices NOTIFY lanChanged)
    /// Such as `192.0.2.0/24`.
    Q_PROPERTY(QString network READ network NOTIFY lanChanged)
    /// 0 to 1 while it is looking for them, otherwise -1.
    Q_PROPERTY(qreal progress READ progress NOTIFY lanChanged)
    /// Where the connection gets stuck, see `Way` in path.rs.
    Q_PROPERTY(QVariantMap way READ way NOTIFY wayChanged)
    /// `phase`, `down` and `up` of the last measurement.
    Q_PROPERTY(QVariantMap speed READ speed NOTIFY speedChanged)
    /// What a device has said about itself: `id`, `phase` and `services`.
    Q_PROPERTY(QVariantMap inside READ inside NOTIFY insideChanged)
    /// Why something is missing, by its topic.
    Q_PROPERTY(QVariantMap faults READ faults NOTIFY faultsChanged)
    /// The Bluetooth device somebody is looking for, and how well it can be
    /// heard. 0 if nothing has come from it for a while.
    Q_PROPERTY(QString sought READ sought WRITE seek NOTIFY nearChanged)
    Q_PROPERTY(qreal nearness READ nearness NOTIFY nearChanged)
    /// Ticks faster the closer it is.
    Q_PROPERTY(bool ticking READ ticking WRITE setTicking NOTIFY tickingChanged)

public:
    static Scout *create(QQmlEngine *, QJSEngine *);
    ~Scout() override;

    QVariantList nets() const { return m_nets; }
    QVariantList channels() const { return m_channels; }
    QVariantList remarks() const { return m_remarks; }
    QVariantMap own() const { return m_own; }
    QVariantMap link() const { return m_link; }
    QVariantList strengths() const { return m_strengths; }
    QVariantList things() const { return m_things; }
    QVariantList devices() const { return m_devices; }
    QString network() const { return m_network; }
    qreal progress() const { return m_progress; }
    QVariantMap way() const { return m_way; }
    QVariantMap speed() const { return m_speed; }
    QVariantMap inside() const { return m_inside; }
    QVariantMap faults() const { return m_faults; }
    QString sought() const { return m_sought; }
    qreal nearness() const { return m_nearness; }
    bool ticking() const { return m_ticking; }
    void setTicking(bool on);

    /// `who` needs `topics` from now on: `air`, `link`, `blue`, `lan`, `path`.
    /// Nothing is measured that nobody looks at.
    Q_INVOKABLE void want(const QString &who, const QStringList &topics);
    /// Looks for the devices of the own network again.
    Q_INVOKABLE void search();
    /// Finds out which services a device of the own network has.
    Q_INVOKABLE void askPorts(const QString &ip);
    /// `open` and `done`, nothing if nobody has asked yet.
    Q_INVOKABLE QVariantMap ports(const QString &ip) const { return m_ports.value(ip); }
    /// A device with this hardware address shall be called like that.
    Q_INVOKABLE void name(const QString &mac, const QString &name);
    /// Connects to a device and reads what it says about itself.
    Q_INVOKABLE void look(const QString &id);
    Q_INVOKABLE void closeLook();
    Q_INVOKABLE void measure();
    void seek(const QString &id);

    /// One line of what the other side says. Only public for the test.
    void take(const QByteArray &line);
    /// One second of ticks as a file for pw-play.
    static QByteArray ticks(int count);

Q_SIGNALS:
    void airChanged();
    void linkChanged();
    void thingsChanged();
    void lanChanged();
    void wayChanged();
    void speedChanged();
    void insideChanged();
    void faultsChanged();
    void nearChanged();
    void tickingChanged();
    void portsChanged(const QString &ip);

private:
    explicit Scout(QObject *parent);
    void start();
    void send(const QJsonValue &order);
    void tellWants();
    void tick();

    QProcess m_process;
    QProcess m_sound;
    QByteArray m_buffer;
    QTimer m_again;
    /// Nobody has wanted anything for a while.
    QTimer m_idle;
    QTimer m_beat;
    QTimer m_silence;
    QHash<QString, QStringList> m_wants;
    QStringList m_told;

    QVariantList m_nets;
    QVariantList m_channels;
    QVariantList m_remarks;
    QVariantMap m_own;
    QVariantMap m_link;
    QVariantList m_strengths;
    QVariantList m_things;
    QVariantList m_devices;
    QString m_network;
    qreal m_progress = -1;
    QVariantMap m_way;
    QVariantMap m_speed;
    QVariantMap m_inside;
    QVariantMap m_faults;
    QHash<QString, QVariantMap> m_ports;
    QString m_sought;
    qreal m_nearness = 0;
    bool m_ticking = false;
};
