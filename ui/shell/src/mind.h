// The assistant that runs on the deck itself: a language model, hearing and
// speaking. The work is done by `mind/main.py` in a process of its own, which
// only exists while somebody wants something from it.
#pragma once

#include <QByteArray>
#include <QJsonObject>
#include <QObject>
#include <QProcess>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

class QJSEngine;
class QQmlEngine;

class Mind : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    /// `unknown` until it has answered, `missing` if this machine cannot do it,
    /// `empty` without a model, or `ready`.
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)
    /// Maps with `id`, `name`, `maker`, `licence`, `fit` (`best`, `quick` or
    /// `thorough`), `memory` in MB, `size` in bytes and `installed`.
    Q_PROPERTY(QVariantList models READ models NOTIFY stateChanged)
    /// `installed`, `possible` and the `size` of what is missing. `singers` are
    /// maps with `id`, `name`, `woman` and `installed`, all but the first one
    /// come with `choir`.
    Q_PROPERTY(QVariantMap voice READ voice NOTIFY stateChanged)
    /// What it has been asked to remember: `on`, and `all` with `id`, `text` and
    /// `day`, the newest first.
    Q_PROPERTY(QVariantMap memory READ memory NOTIFY stateChanged)
    /// The model in memory, or empty.
    Q_PROPERTY(QString loaded READ loaded NOTIFY stateChanged)
    /// `what` (`model` or `voice`), `model`, `done` and `total` while something
    /// is being fetched, otherwise empty.
    Q_PROPERTY(QVariantMap progress READ progress NOTIFY progressChanged)

    /// `idle`, `loading`, `opening` until the microphone is there, `listening`, `understanding`, `thinking` or
    /// `speaking`.
    Q_PROPERTY(QString phase READ phase NOTIFY phaseChanged)
    /// Occupied with a question.
    Q_PROPERTY(bool busy READ busy NOTIFY phaseChanged)
    /// Somebody talks to it, so the answer belongs on the screen wherever that
    /// is.
    Q_PROPERTY(bool spoken READ spoken NOTIFY phaseChanged)
    /// How loud it is around the microphone, 0 to 1.
    Q_PROPERTY(qreal level READ level NOTIFY levelChanged)
    /// The same as in Chat.
    Q_PROPERTY(QVariantList messages READ messages NOTIFY messagesChanged)
    Q_PROPERTY(QString answer READ answer NOTIFY answerChanged)
    Q_PROPERTY(QString tool READ tool NOTIFY toolChanged)
    Q_PROPERTY(QString question READ question NOTIFY answerChanged)
    /// Why nothing came of listening: `why` is `silent`, `quiet` or `unclear`,
    /// `loudest` in dB, `first` in seconds until the first sound, `wireless`.
    /// Empty if something did.
    Q_PROPERTY(QVariantMap missed READ missed NOTIFY answerChanged)

    /// The chosen model.
    Q_PROPERTY(QString model READ model WRITE setModel NOTIFY modelChanged)
    /// Its name while it listens for it: `deck`, `computer` or empty.
    Q_PROPERTY(QString name READ name WRITE setName NOTIFY modelChanged)
    /// What it answers in, `de` or `en`. Empty for the language of the interface.
    Q_PROPERTY(QString language READ language WRITE setLanguage NOTIFY modelChanged)
    /// What is spoken to it, `de` or `en`. Empty if it should find out itself.
    Q_PROPERTY(QString hears READ hears WRITE setHears NOTIFY modelChanged)
    /// Minutes after the last question until the model gives the memory back, 0
    /// for never.
    /// Whether a Bluetooth speaker closes its microphone before the answer,
    /// so that it does not sound like a telephone.
    Q_PROPERTY(bool clearSound READ clearSound WRITE setClearSound NOTIFY modelChanged)
    Q_PROPERTY(int keep READ keep WRITE setKeep NOTIFY modelChanged)
    /// It may look things up in the Wikipedia.
    Q_PROPERTY(bool looksUp READ looksUp WRITE setLooksUp NOTIFY modelChanged)
    /// Reads every answer aloud, not only those to spoken questions.
    Q_PROPERTY(bool aloud MEMBER m_aloud NOTIFY modelChanged)
    /// Who reads aloud, and how loud, see Prefs.
    Q_PROPERTY(QString singer READ singer WRITE setSinger NOTIFY modelChanged)
    Q_PROPERTY(QString strength READ strength WRITE setStrength NOTIFY modelChanged)
    /// What it should know, see `quick.py` and `main.py`.
    Q_PROPERTY(QVariantMap facts READ facts WRITE setFacts NOTIFY factsChanged)

public:
    static Mind *create(QQmlEngine *, QJSEngine *);
    ~Mind() override;

    QString state() const { return m_state; }
    QVariantList models() const { return m_models; }
    QVariantMap voice() const { return m_voice; }
    QVariantMap memory() const { return m_memory; }
    QString loaded() const { return m_loaded; }
    QVariantMap progress() const { return m_progress; }
    QString phase() const { return m_phase; }
    bool busy() const { return m_phase != u"idle" && !m_warming; }
    bool spoken() const { return m_spoken; }
    qreal level() const { return m_level; }
    QVariantList messages() const { return m_messages; }
    QString answer() const { return m_answer; }
    QString tool() const { return m_tool; }
    QString question() const { return m_question; }
    QVariantMap missed() const { return m_missed; }
    QString model() const { return m_model; }
    void setModel(const QString &model);
    QString name() const { return m_name; }
    void setName(const QString &name);
    QString language() const { return m_language; }
    void setLanguage(const QString &language);
    QString hears() const { return m_hears; }
    void setHears(const QString &hears);
    bool clearSound() const { return m_clearSound; }
    void setClearSound(bool on);
    int keep() const { return m_keep; }
    void setKeep(int minutes);
    bool looksUp() const { return m_looksUp; }
    void setLooksUp(bool looksUp);
    QString singer() const { return m_singer; }
    void setSinger(const QString &singer);
    QString strength() const { return m_strength; }
    void setStrength(const QString &strength);
    QVariantMap facts() const { return m_facts; }
    void setFacts(const QVariantMap &facts);

    /// Starts it if it is not there and asks what is installed.
    Q_INVOKABLE void refresh();
    /// Loads the chosen model already, somebody is about to ask.
    Q_INVOKABLE void warm();
    Q_INVOKABLE void send(const QString &text);
    /// Gives the memory back right now.
    Q_INVOKABLE void rest();
    Q_INVOKABLE void remember(const QString &text);
    /// Forgets one of `memory`, or everything with 0.
    Q_INVOKABLE void drop(int id);
    Q_INVOKABLE void setRemembers(bool on);
    /// Listens to one order.
    Q_INVOKABLE void listen();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void clear();
    Q_INVOKABLE void fetchModel(const QString &id);
    Q_INVOKABLE void fetchVoice();
    /// More voices to choose from.
    Q_INVOKABLE void fetchChoir();
    /// Lets one of `voice.singers` say something.
    Q_INVOKABLE void tryOut(const QString &singer);
    Q_INVOKABLE void stopFetching();
    Q_INVOKABLE void removeModel(const QString &id);
    Q_INVOKABLE void removeVoice();
    /// What has become of `wanted`: `ok`, or why not.
    Q_INVOKABLE void did(int id, const QString &result);

Q_SIGNALS:
    void stateChanged();
    void progressChanged();
    void phaseChanged();
    void levelChanged();
    void messagesChanged();
    void answerChanged();
    void toolChanged();
    void modelChanged();
    void factsChanged();
    /// It wants something only the interface can do.
    void wanted(int id, const QString &action, const QVariantMap &args);
    /// Something is there now, `model`, `voice` or `choir`.
    void fetched(const QString &what, const QString &model);
    /// `offline`, `disk`, `damaged`, `microphone`, `no-model`, `no-voice` or
    /// `broken`.
    void failed(const QString &kind, const QString &text);

private:
    explicit Mind(QObject *parent);
    bool start();
    /// The one it answers in, whatever has been chosen.
    QString spokenLanguage() const;
    void tellLanguage();
    void tellSinger();
    void order(const QString &what, const QJsonObject &facts = {});
    void read();
    void take(const QJsonObject &news);
    void setPhase(const QString &phase);
    void add(const QString &who, const QString &text);
    void ended();

    QProcess m_process;
    QByteArray m_buffer;
    /// Nobody has wanted anything for a while.
    QTimer m_rest;
    QString m_state = QStringLiteral("unknown");
    QVariantList m_models;
    QVariantMap m_voice;
    QString m_loaded;
    QVariantMap m_memory;
    QVariantMap m_missed;
    bool m_clearSound = true;
    int m_keep = 10;
    bool m_looksUp = false;
    QVariantMap m_progress;
    QString m_phase = QStringLiteral("idle");
    bool m_spoken = false;
    /// It is only getting ready, questions are welcome.
    bool m_warming = false;
    /// That did not work. Only a real question tries it again.
    bool m_stuck = false;
    qreal m_level = 0;
    QVariantList m_messages;
    QString m_answer;
    QString m_tool;
    QString m_question;
    QString m_model;
    QString m_name;
    QString m_language;
    QString m_hears;
    QString m_singer;
    QString m_strength = QStringLiteral("normal");
    bool m_aloud = false;
    QVariantMap m_facts;
};
