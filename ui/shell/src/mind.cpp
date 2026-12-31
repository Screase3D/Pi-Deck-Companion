#include "mind.h"

#include "session.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QQmlEngine>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

namespace {

/// Next to the program while it is being developed, otherwise from the package.
QString script()
{
    const auto own = qEnvironmentVariable("PIDECK_MIND");
    return own.isEmpty() ? u"/usr/share/pideck/mind/main.py"_s : own;
}

/// The answer is shown as Markdown, without pictures from anywhere.
QString harmless(QString text)
{
    return text.replace(u"!["_s, u"["_s).replace(u'<', u"&lt;"_s);
}

} // namespace

Mind *Mind::create(QQmlEngine *, QJSEngine *)
{
    static auto *mind = new Mind(QCoreApplication::instance());
    QJSEngine::setObjectOwnership(mind, QJSEngine::CppOwnership);
    return mind;
}

Mind::Mind(QObject *parent)
    : QObject(parent)
{
    connect(&m_process, &QProcess::readyReadStandardOutput, this, &Mind::read);
    connect(&m_process, &QProcess::finished, this, &Mind::ended);
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_state = u"missing"_s;
            Q_EMIT stateChanged();
        }
    });
    // It gives the memory of the model back by itself, this ends the rest too.
    m_rest.setSingleShot(true);
    m_rest.setInterval(2 * m_keep * 60 * 1000);
    connect(&m_rest, &QTimer::timeout, this, [this] {
        if (m_keep > 0 && m_name.isEmpty() && !busy() && m_progress.isEmpty()) {
            m_process.closeWriteChannel();
        }
    });
}

Mind::~Mind()
{
    m_process.disconnect(this);
    if (m_process.state() != QProcess::NotRunning) {
        m_process.closeWriteChannel();
        if (!m_process.waitForFinished(1500)) {
            m_process.kill();
            m_process.waitForFinished(1000);
        }
    }
}

bool Mind::start()
{
    m_rest.start();
    if (m_process.state() != QProcess::NotRunning) {
        return true;
    }
    if (m_state == "missing"_L1 || !QFileInfo::exists(script())) {
        m_state = u"missing"_s;
        Q_EMIT stateChanged();
        return false;
    }
    QStringList arguments{u"-B"_s, script(), u"--language"_s, spokenLanguage(), u"--hears"_s, m_hears};
    if (Session::isSimulated()) {
        arguments << u"--simulate"_s;
    }
    auto environment = QProcessEnvironment::systemEnvironment();
    const auto near = QStandardPaths::findExecutable(u"pideckctl"_s, {QCoreApplication::applicationDirPath()});
    if (!near.isEmpty()) {
        environment.insert(u"PIDECKCTL"_s, near);
    }
    m_process.setProcessEnvironment(environment);
    m_process.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    m_buffer.clear();
    m_process.start(u"python3"_s, arguments);
    if (m_looksUp) {
        order(u"look-up"_s, {{u"on"_s, true}});
    }
    if (!m_clearSound) {
        order(u"speaker"_s, {{u"clear"_s, false}});
    }
    if (m_keep != 10) {
        order(u"keep"_s, {{u"seconds"_s, m_keep * 60}});
    }
    if (!m_singer.isEmpty() || m_strength != "normal"_L1) {
        tellSinger();
    }
    if (!m_facts.isEmpty()) {
        order(u"context"_s, {{u"facts"_s, QJsonObject::fromVariantMap(m_facts)}});
    }
    if (!m_model.isEmpty()) {
        order(u"model"_s, {{u"id"_s, m_model}});
    }
    if (!m_name.isEmpty()) {
        order(u"name"_s, {{u"name"_s, m_name}});
    }
    return true;
}

void Mind::order(const QString &what, const QJsonObject &facts)
{
    auto line = facts;
    line.insert(u"do"_s, what);
    m_process.write(QJsonDocument(line).toJson(QJsonDocument::Compact) + '\n');
}

void Mind::refresh()
{
    if (m_state == "missing"_L1 && QFileInfo::exists(script())) {
        m_state = u"unknown"_s;
    }
    if (start()) {
        order(u"state"_s);
    }
}

void Mind::warm()
{
    if (!busy() && !m_warming && !m_stuck && m_loaded.isEmpty() && m_state == "ready"_L1 && start()) {
        m_warming = true;
        // What was said before is over.
        m_spoken = false;
        m_answer.clear();
        Q_EMIT answerChanged();
        order(u"warm"_s);
    }
}

void Mind::send(const QString &text)
{
    const auto question = text.trimmed();
    if (question.isEmpty() || busy() || !start()) {
        return;
    }
    m_spoken = m_warming = m_stuck = false;
    setPhase(u"thinking"_s);
    order(u"ask"_s, {{u"text"_s, question}, {u"aloud"_s, m_aloud && m_voice.value(u"installed"_s).toBool()}});
}

void Mind::listen()
{
    if (busy()) {
        stop();
        return;
    }
    if (start()) {
        m_spoken = true;
        m_warming = false;
        m_question.clear();
        m_missed.clear();
        m_answer.clear();
        Q_EMIT answerChanged();
        setPhase(u"opening"_s);
        order(u"listen"_s, {{u"aloud"_s, true}});
    }
}

void Mind::stop()
{
    if (m_process.state() != QProcess::NotRunning) {
        order(u"stop"_s);
    }
}

void Mind::clear()
{
    if (busy()) {
        return;
    }
    m_messages.clear();
    Q_EMIT messagesChanged();
    if (m_process.state() != QProcess::NotRunning) {
        order(u"clear"_s);
    }
}

void Mind::rest()
{
    if (!busy() && m_process.state() != QProcess::NotRunning) {
        order(u"forget"_s);
    }
}

void Mind::remember(const QString &text)
{
    if (!text.trimmed().isEmpty() && start()) {
        order(u"remember"_s, {{u"text"_s, text.trimmed()}});
    }
}

void Mind::drop(int id)
{
    if (start()) {
        id > 0 ? order(u"drop"_s, {{u"id"_s, id}}) : order(u"drop-all"_s);
    }
}

void Mind::setRemembers(bool on)
{
    if (start()) {
        order(u"memory"_s, {{u"on"_s, on}});
    }
}

void Mind::setLooksUp(bool looksUp)
{
    if (looksUp != m_looksUp) {
        m_looksUp = looksUp;
        Q_EMIT modelChanged();
        if (m_process.state() != QProcess::NotRunning) {
            order(u"look-up"_s, {{u"on"_s, looksUp}});
        }
    }
}

void Mind::setClearSound(bool on)
{
    if (on != m_clearSound) {
        m_clearSound = on;
        Q_EMIT modelChanged();
        if (m_process.state() != QProcess::NotRunning) {
            order(u"speaker"_s, {{u"clear"_s, on}});
        }
    }
}

void Mind::setKeep(int minutes)
{
    if (minutes == m_keep) {
        return;
    }
    m_keep = minutes;
    if (minutes > 0) {
        m_rest.setInterval(2 * minutes * 60 * 1000);
    }
    Q_EMIT modelChanged();
    if (m_process.state() != QProcess::NotRunning) {
        order(u"keep"_s, {{u"seconds"_s, minutes * 60}});
    }
}

void Mind::fetchModel(const QString &id)
{
    if (m_progress.isEmpty() && start()) {
        m_progress = {{u"what"_s, u"model"_s}, {u"model"_s, id}, {u"done"_s, 0}, {u"total"_s, 0}};
        Q_EMIT progressChanged();
        order(u"fetch"_s, {{u"what"_s, u"model"_s}, {u"model"_s, id}});
    }
}

void Mind::fetchVoice()
{
    if (m_progress.isEmpty() && start()) {
        m_progress = {{u"what"_s, u"voice"_s}, {u"model"_s, QString()}, {u"done"_s, 0}, {u"total"_s, 0}};
        Q_EMIT progressChanged();
        order(u"fetch"_s, {{u"what"_s, u"voice"_s}});
    }
}

void Mind::stopFetching()
{
    if (!m_progress.isEmpty()) {
        order(u"unfetch"_s);
    }
}

void Mind::removeModel(const QString &id)
{
    if (start()) {
        order(u"remove"_s, {{u"what"_s, u"model"_s}, {u"model"_s, id}});
    }
}

void Mind::removeVoice()
{
    setName({});
    if (start()) {
        order(u"remove"_s, {{u"what"_s, u"voice"_s}});
    }
}

void Mind::did(int id, const QString &result)
{
    if (m_process.state() != QProcess::NotRunning) {
        order(u"did"_s, {{u"id"_s, id}, {u"text"_s, result}});
    }
}

void Mind::setModel(const QString &model)
{
    if (model != m_model) {
        m_model = model;
        m_stuck = false;
        Q_EMIT modelChanged();
        if (m_process.state() != QProcess::NotRunning) {
            order(u"model"_s, {{u"id"_s, model}});
        }
    }
}

void Mind::setName(const QString &name)
{
    if (name == m_name) {
        return;
    }
    m_name = name;
    Q_EMIT modelChanged();
    if (m_process.state() != QProcess::NotRunning) {
        order(u"name"_s, {{u"name"_s, name}});
    } else if (!name.isEmpty()) {
        start();
    }
}

QString Mind::spokenLanguage() const
{
    return !m_language.isEmpty() ? m_language : QLocale().language() == QLocale::German ? u"de"_s : u"en"_s;
}

void Mind::tellLanguage()
{
    Q_EMIT modelChanged();
    if (m_process.state() != QProcess::NotRunning) {
        order(u"language"_s, {{u"answers"_s, spokenLanguage()}, {u"hears"_s, m_hears}});
    }
}

void Mind::setLanguage(const QString &language)
{
    if (language != m_language) {
        m_language = language;
        tellLanguage();
    }
}

void Mind::setHears(const QString &hears)
{
    if (hears != m_hears) {
        m_hears = hears;
        tellLanguage();
    }
}

void Mind::tellSinger()
{
    order(u"singer"_s, {{u"id"_s, m_singer}, {u"strength"_s, m_strength}});
}

void Mind::setSinger(const QString &singer)
{
    if (singer != m_singer) {
        m_singer = singer;
        Q_EMIT modelChanged();
        if (m_process.state() != QProcess::NotRunning) {
            tellSinger();
        }
    }
}

void Mind::setStrength(const QString &strength)
{
    if (strength != m_strength) {
        m_strength = strength;
        Q_EMIT modelChanged();
        if (m_process.state() != QProcess::NotRunning) {
            tellSinger();
        }
    }
}

void Mind::tryOut(const QString &singer)
{
    if (!start()) {
        return;
    }
    // The one before does not have to finish.
    order(u"stop"_s);
    order(u"try"_s, {{u"id"_s, singer}});
}

void Mind::fetchChoir()
{
    if (m_progress.isEmpty() && start()) {
        order(u"fetch"_s, {{u"what"_s, u"choir"_s}});
    }
}

void Mind::setFacts(const QVariantMap &facts)
{
    if (facts != m_facts) {
        m_facts = facts;
        Q_EMIT factsChanged();
        if (m_process.state() != QProcess::NotRunning) {
            order(u"context"_s, {{u"facts"_s, QJsonObject::fromVariantMap(facts)}});
        }
    }
}

void Mind::setPhase(const QString &phase)
{
    if (phase != m_phase) {
        m_phase = phase;
        if (phase != "listening"_L1 && m_level > 0) {
            m_level = 0;
            Q_EMIT levelChanged();
        }
        Q_EMIT phaseChanged();
    }
}

void Mind::add(const QString &who, const QString &text)
{
    m_messages << QVariantMap{{u"who"_s, who}, {u"text"_s, text}};
    Q_EMIT messagesChanged();
}

void Mind::read()
{
    m_buffer += m_process.readAllStandardOutput();
    for (qsizetype end = 0; (end = m_buffer.indexOf('\n')) >= 0;) {
        const auto news = QJsonDocument::fromJson(m_buffer.first(end)).object();
        m_buffer.remove(0, end + 1);
        take(news);
    }
}

void Mind::take(const QJsonObject &news)
{
    const auto kind = news["say"_L1].toString();
    const auto text = news["text"_L1].toString();
    if (kind == "level"_L1) {
        m_level = news["value"_L1].toDouble();
        Q_EMIT levelChanged();
        return;
    }
    m_rest.start();
    if (kind == "state"_L1) {
        m_models = news["models"_L1].toArray().toVariantList();
        m_voice = news["voice"_L1].toObject().toVariantMap();
        m_loaded = news["loaded"_L1].toString();
        m_memory = news["memory"_L1].toObject().toVariantMap();
        const bool any = std::any_of(m_models.cbegin(), m_models.cend(), [](const QVariant &m) { return m.toMap().value(u"installed"_s).toBool(); });
        m_state = !news["possible"_L1].toBool() ? u"missing"_s : any ? u"ready"_s : u"empty"_s;
        Q_EMIT stateChanged();
    } else if (kind == "phase"_L1) {
        const auto name = news["name"_L1].toString();
        // Called by its name, nobody has touched anything.
        if ((name == "listening"_L1 || name == "opening"_L1) && m_phase == "idle"_L1) {
            m_spoken = true;
            m_question.clear();
            m_missed.clear();
            m_answer.clear();
            Q_EMIT answerChanged();
        }
        if (name == "idle"_L1) {
            m_warming = false;
        }
        setPhase(name);
    } else if (kind == "question"_L1) {
        m_question = text;
        m_missed.clear();
        m_answer.clear();
        Q_EMIT answerChanged();
        add(u"user"_s, text);
    } else if (kind == "missed"_L1) {
        m_missed = news.toVariantMap();
        Q_EMIT answerChanged();
    } else if (kind == "piece"_L1) {
        m_answer += harmless(text);
        if (!m_tool.isEmpty()) {
            m_tool.clear();
            Q_EMIT toolChanged();
        }
        Q_EMIT answerChanged();
    } else if (kind == "answered"_L1) {
        if (!text.isEmpty()) {
            add(u"assistant"_s, harmless(text));
        }
        if (news["stopped"_L1].toBool()) {
            add(u"error"_s, tr("Stopped."));
        }
        // It stays on the screen while it is being read aloud.
        if (!m_spoken) {
            m_answer.clear();
            Q_EMIT answerChanged();
        }
        m_tool.clear();
        Q_EMIT toolChanged();
    } else if (kind == "tool"_L1) {
        m_tool = news["name"_L1].toString();
        Q_EMIT toolChanged();
    } else if (kind == "act"_L1) {
        Q_EMIT wanted(news["id"_L1].toInt(), news["action"_L1].toString(), news["args"_L1].toObject().toVariantMap());
    } else if (kind == "progress"_L1) {
        m_progress = {{u"what"_s, news["what"_L1].toString()}, {u"model"_s, news["model"_L1].toString()},
                      {u"done"_s, news["done"_L1].toDouble()}, {u"total"_s, news["total"_L1].toDouble()}};
        Q_EMIT progressChanged();
    } else if (kind == "fetched"_L1) {
        m_progress.clear();
        Q_EMIT progressChanged();
        if (const auto what = news["what"_L1].toString(); !what.isEmpty()) {
            Q_EMIT fetched(what, news["model"_L1].toString());
        }
    } else if (kind == "trouble"_L1) {
        const auto why = news["kind"_L1].toString();
        m_stuck = m_stuck || m_warming;
        if (!m_progress.isEmpty() && (why == "offline"_L1 || why == "disk"_L1 || why == "damaged"_L1)) {
            m_progress.clear();
            Q_EMIT progressChanged();
        }
        Q_EMIT failed(why, text);
    }
}

void Mind::ended()
{
    read();
    m_loaded.clear();
    m_tool.clear();
    m_answer.clear();
    if (!m_progress.isEmpty()) {
        m_progress.clear();
        Q_EMIT progressChanged();
    }
    const bool cut = busy();
    m_stuck = m_stuck || m_warming;
    m_warming = false;
    setPhase(u"idle"_s);
    Q_EMIT toolChanged();
    Q_EMIT answerChanged();
    Q_EMIT stateChanged();
    if (cut || m_process.exitStatus() == QProcess::CrashExit) {
        Q_EMIT failed(u"broken"_s, {});
    }
}
