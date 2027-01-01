// Operates the real interface with keys and the mouse. The daemon has to run
// as a simulation on the session bus, see tests/interface.sh.
#include "audio.h"
#include "chat.h"
#include "microphone.h"
#include "games.h"
#include "mind.h"
#include "mixer.h"
#include "daemon.h"
#include "exam.h"
#include "film.h"
#include "idle.h"
#include "network.h"
#include "prefs.h"
#include "keyedlist.h"
#include "remote.h"
#include "scout.h"
#include "session.h"
#include "speed.h"
#include "shell.h"
#include "store.h"
#include "timers.h"

#include <QAccessible>
#include <QImage>
#include <QJSValue>
#include <QPainter>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlExpression>
#include <QQmlComponent>
#include <QQmlListReference>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QTranslator>

using namespace Qt::StringLiterals;

class ShellTest : public QObject
{
    Q_OBJECT

    QQmlApplicationEngine m_engine;
    QQuickWindow *m_window = nullptr;

    QString route() const { return m_window->property("route").toString(); }
    QObject *item(const char *name) const { return m_window->findChild<QObject *>(QString::fromLatin1(name)); }
    QQuickItem *page() const { return item("host")->property("page").value<QQuickItem *>(); }
    QQuickItem *focus() const { return m_window->activeFocusItem(); }
    /// Finds by name what a loader has built.
    static QQuickItem *below(QQuickItem *item, const char *name)
    {
        if (item->objectName() == QLatin1StringView(name)) {
            return item;
        }
        const auto children = item->childItems();
        for (auto *child : children) {
            if (auto *found = below(child, name)) {
                return found;
            }
        }
        return nullptr;
    }
    /// What of the item can be seen, nothing if it has been scrolled away.
    static QRectF seenPart(const QQuickItem *item)
    {
        QRectF rect = item->mapRectToScene(QRectF(0, 0, item->width(), item->height()));
        for (auto *above = item->parentItem(); above; above = above->parentItem()) {
            if (above->clip()) {
                rect &= above->mapRectToScene(QRectF(0, 0, above->width(), above->height()));
            }
        }
        return rect;
    }
    static void collect(QQuickItem *item, QList<QQuickItem *> &found)
    {
        if (!item->isVisible() || item->opacity() == 0) {
            return;
        }
        if (item->activeFocusOnTab() && item->width() > 0) {
            found << item;
        }
        const auto children = item->childItems();
        for (auto *child : children) {
            collect(child, found);
        }
    }
    /// Two things to touch that lie on top of each other, or nothing.
    QString covered() const
    {
        QList<QQuickItem *> all;
        collect(page(), all);
        // Pages put things of their own next to the title.
        collect(qobject_cast<QQuickItem *>(item("header")), all);
        for (qsizetype i = 0; i < all.size(); ++i) {
            for (qsizetype j = i + 1; j < all.size(); ++j) {
                const auto both = seenPart(all[i]) & seenPart(all[j]);
                if (both.width() > 3 && both.height() > 3 && !all[i]->isAncestorOf(all[j])) {
                    const auto name = [](QQuickItem *item) {
                        const auto text = item->property("text").toString() + item->property("label").toString();
                        return QString::fromLatin1(item->metaObject()->className()) + u" \""_s + text + u'"';
                    };
                    return u"%1: %2 and %3"_s.arg(route(), name(all[i]), name(all[j]));
                }
            }
        }
        return {};
    }
    void truncated(QQuickItem *item, QStringList &found) const
    {
        if (!item->isVisible() || item->opacity() == 0) {
            return;
        }
        if (item->property("truncated").toBool()) {
            found << item->property("text").toString();
        }
        const auto children = item->childItems();
        for (auto *child : children) {
            truncated(child, found);
        }
    }
    static QPoint middle(const QQuickItem *item) { return item->mapToScene(QPointF(item->width() / 2, item->height() / 2)).toPoint(); }
    /// The focus is on something of the open page.
    bool focusOnPage() const { return focus() && focus()->activeFocusOnTab() && page()->isAncestorOf(focus()); }
    bool focusIn(QObject *box) const { return focus() && qobject_cast<QQuickItem *>(box)->isAncestorOf(focus()); }
    void key(Qt::Key key, int times = 1)
    {
        for (int i = 0; i < times; ++i) {
            QTest::keyClick(m_window, key);
            QTest::qWait(30);
        }
    }
    void type(const char *text)
    {
        for (const char *c = text; *c; ++c) {
            QTest::keyClick(m_window, *c);
        }
    }
    void open(const char *name)
    {
        QMetaObject::invokeMethod(m_window, "open", Q_ARG(QString, QString::fromLatin1(name)));
        QTRY_COMPARE(route(), QString::fromLatin1(qstrcmp(name, "selftest") == 0 ? "check" : name));
        QTest::qWait(400);
    }
    static QVariantMap config() { return Daemon::instance()->settings().value(u"config"_s).toMap(); }

private Q_SLOTS:
    void initTestCase()
    {
        Session::setSimulated();
        Daemon::useSessionBus();
        m_window = shell::open(m_engine);
        QVERIFY(m_window);
        m_window->show();
        m_window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(m_window));
        QTRY_VERIFY(Daemon::instance()->connected());
        QTRY_VERIFY(!config().isEmpty());
    }

    /// A page with a mistake is not good enough, even if it works.
    void init() { QTest::failOnWarning(QRegularExpression(u"qrc:/qt/qml/PiDeck"_s)); }

    void setupEndsWithEnter()
    {
        QVERIFY(item("setup")->property("active").toBool());
        // The arrow keys must not reach the page behind it.
        key(Qt::Key_Up, 3);
        key(Qt::Key_Down, 3);
        QCOMPARE(route(), u"start"_s);
        auto *setup = item("setup")->property("item").value<QObject *>();
        const auto steps = setup->property("steps").toList().size();
        QVERIFY(steps > 4);
        for (int i = 0; i < steps; ++i) {
            QMetaObject::invokeMethod(setup, "go", Q_ARG(int, i + 1));
        }
        QTRY_VERIFY(!item("setup")->property("active").toBool());
        QTRY_VERIFY(focusOnPage());
    }

    void tabGoesThroughEveryPage()
    {
        open("start");
        const auto pages = m_window->property("pages").toMap().keys();
        QStringList seen;
        for (qsizetype i = 0; i < pages.size(); ++i) {
            seen << route();
            // The monitor only shows, there is nothing to choose.
            if (route() != "monitor"_L1 && route() != "history"_L1) {
                QTRY_VERIFY2(focusOnPage(), qPrintable(route() + (focus() ? u" but on "_s + QString::fromLatin1(focus()->metaObject()->className()) + u" "_s + focus()->objectName() : u" but nowhere"_s)));
            }
            if (route() == "files"_L1) {
                // Leads to the other side there.
                auto *before = focus();
                key(Qt::Key_Tab);
                QTRY_VERIFY(focus() != before && focusOnPage());
                QCOMPARE(route(), u"files"_s);
                QMetaObject::invokeMethod(m_window, "step", Q_ARG(int, 1));
            } else {
                key(Qt::Key_Tab);
            }
            QTest::qWait(350);
        }
        QCOMPARE(route(), u"start"_s);
        seen.sort();
        QCOMPARE(seen, pages);
        key(Qt::Key_Backtab);
        QVERIFY(route() != "start"_L1);
        key(Qt::Key_Escape);
        // The last page belongs to the settings and leads there first.
        QCOMPARE(route(), u"settings"_s);
        key(Qt::Key_Escape);
        QCOMPARE(route(), u"start"_s);
    }

    void filesGoFromOneSideToTheOther()
    {
        QTemporaryDir dir;
        const auto write = [&dir](const QString &name) {
            QFile file(dir.filePath(name));
            QVERIFY(file.open(QIODevice::WriteOnly));
            file.write("text");
        };
        QDir(dir.path()).mkpath(u"a/inner"_s);
        QDir(dir.path()).mkpath(u"b"_s);
        QDir(dir.path()).mkpath(u"c"_s);
        write(u"a/one.txt"_s);
        write(u"a/two.txt"_s);
        open("files");
        auto *left = below(page(), "leftPane");
        auto *right = below(page(), "rightPane");
        QVERIFY(left && right);
        // Somebody was on the right, in a folder without a row to stand in. It
        // may not take the focus once there is one.
        page()->setProperty("rightSide", true);
        QMetaObject::invokeMethod(right, "enter", Q_ARG(QString, dir.filePath(u"b"_s)), Q_ARG(QVariant, QString()));
        QMetaObject::invokeMethod(left, "enter", Q_ARG(QString, dir.filePath(u"a"_s)), Q_ARG(QVariant, u"one.txt"_s));
        const auto count = [](QQuickItem *pane) { return pane->property("folder").value<QObject *>()->property("count").toInt(); };
        QTRY_COMPARE(count(left), 3);
        QTRY_COMPARE(left->property("entry").value<QQuickItem *>()->property("name").toString(), u"one.txt"_s);
        left->property("entry").value<QQuickItem *>()->forceActiveFocus();
        key(Qt::Key_Down);
        key(Qt::Key_Up);
        QTRY_COMPARE(focus()->property("name").toString(), u"one.txt"_s);
        // The row with the focus, or what was chosen.
        key(Qt::Key_F5);
        QTRY_COMPARE(count(right), 1);
        // While a menu closes, nobody has the focus for a moment.
        page()->forceActiveFocus();
        QMetaObject::invokeMethod(right, "reach");
        QVERIFY(!right->isAncestorOf(focus()));
        QTRY_COMPARE(focus()->property("name").toString(), u"one.txt"_s);
        key(Qt::Key_Space);
        key(Qt::Key_Down);
        key(Qt::Key_Space);
        key(Qt::Key_F6);
        auto *menu = item("menuBox");
        QTRY_VERIFY(menu->property("shown").toBool());
        // Keeps both of them.
        key(Qt::Key_Return);
        QTRY_COMPARE(count(left), 1);
        QTRY_COMPARE(count(right), 3);
        QVERIFY(QFile::exists(dir.filePath(u"b/one (2).txt"_s)));

        // The menu gives the focus back, and the rows have changed. Nobody is
        // as quick as this test.
        // For whoever reads the log: where the focus is.
        const auto place = [](QQuickItem *at) {
            QStringList way;
            for (; at; at = at->parentItem()) {
                way << (at->objectName().isEmpty() ? QString::fromLatin1(at->metaObject()->className()).section(u'_', 0, 0) : at->objectName());
            }
            return way.mid(0, 8).join(u" < "_s);
        };
        QTRY_VERIFY2(left->isAncestorOf(focus()), qPrintable(place(focus())));
        const auto before = place(focus());
        key(Qt::Key_Tab);
        // The rows of a folder that has just been read again take a moment.
        const auto inRow = [&] { return right->isAncestorOf(focus()) && focus()->property("name").isValid() && focus()->property("index").toInt() >= 0; };
        QTRY_VERIFY2(inRow(), qPrintable(u"%1 -> %2"_s.arg(before, place(focus()))));
        // The folder is read again while somebody stands in it.
        for (int i = 0; i < 3; ++i) {
            QVERIFY(QMetaObject::invokeMethod(right->property("folder").value<QObject *>(), "refresh"));
            QTest::qWait(120);
            QTRY_VERIFY(inRow());
        }
        key(Qt::Key_F2);
        QTRY_VERIFY(item("input")->property("shown").toBool());
        type("new.txt");
        key(Qt::Key_Return);
        QTRY_VERIFY(QFile::exists(dir.filePath(u"b/new.txt"_s)));
        // Still on this side, although the row has gone.
        QTRY_VERIFY(right->isAncestorOf(focus()) && focus()->property("name").isValid());
        // As tiles, with pictures of the pictures. The arrows go in both
        // directions then.
        QImage photo(300, 200, QImage::Format_RGB32);
        photo.fill(Qt::red);
        for (int i = 0; i < 6; ++i) {
            QVERIFY(photo.save(dir.filePath(u"c/photo %1.png"_s.arg(i))));
        }
        Prefs::create(nullptr, nullptr)->setProperty("fileTiles", true);
        QMetaObject::invokeMethod(right, "enter", Q_ARG(QString, dir.filePath(u"c"_s)), Q_ARG(QVariant, QString()));
        QTRY_COMPARE(count(right), 6);
        // Whoever comes in is in the first one.
        QTRY_COMPARE(focus()->property("name").toString(), u"photo 0.png"_s);
        QTRY_VERIFY(focus()->property("pictured").toBool());
        key(Qt::Key_Right);
        QTRY_COMPARE(focus()->property("name").toString(), u"photo 1.png"_s);
        key(Qt::Key_Down);
        QTRY_COMPARE(focus()->property("name").toString(), u"photo 4.png"_s);
        Prefs::create(nullptr, nullptr)->setProperty("fileTiles", false);
        QMetaObject::invokeMethod(right, "enter", Q_ARG(QString, dir.filePath(u"b"_s)), Q_ARG(QVariant, QString()));
        QTRY_COMPARE(count(right), 3);
        QTRY_COMPARE(focus()->property("name").toString(), u"new.txt"_s);
        QCOMPARE(focus()->property("index").toInt(), 0);
        // Up again, and the focus is where it came from.
        key(Qt::Key_Backspace);
        QTRY_COMPARE(right->property("path").toString(), dir.path());
        QTRY_COMPARE(focus()->property("name").toString(), u"b"_s);
        QMetaObject::invokeMethod(left, "enter", Q_ARG(QString, QDir::homePath()), Q_ARG(QVariant, QString()));
        QMetaObject::invokeMethod(right, "enter", Q_ARG(QString, QDir::homePath()), Q_ARG(QVariant, QString()));
    }

    void theClockSpeaks()
    {
        QQmlComponent component(qmlEngine(m_window));
        component.setData("import QtQuick\nimport PiDeck\nQtObject { function say(h: int, m: int): string { return Fmt.spokenTime(new Date(2026, 0, 1, h, m)).join(\" \"); } }", {});
        const std::unique_ptr<QObject> speaker(component.create());
        QVERIFY2(speaker, qPrintable(component.errorString()));
        const auto say = [&](int hours, int minutes) {
            QString text;
            QMetaObject::invokeMethod(speaker.get(), "say", Q_RETURN_ARG(QString, text), Q_ARG(int, hours), Q_ARG(int, minutes));
            return text;
        };
        const bool german = QLocale().name().startsWith("de"_L1);
        QCOMPARE(say(9, 22), german ? u"Es ist zwanzig nach neun"_s : u"It is twenty past nine"_s);
        QCOMPARE(say(12, 58), german ? u"Es ist ein Uhr"_s : u"It is one o’clock"_s);
        QCOMPARE(say(23, 45), german ? u"Es ist Viertel vor zwölf"_s : u"It is a quarter to twelve"_s);
        QCOMPARE(say(8, 25), german ? u"Es ist fünf vor halb neun"_s : u"It is twenty-five past eight"_s);
        QCOMPARE(say(0, 32), german ? u"Es ist halb eins"_s : u"It is half past twelve"_s);
        QCOMPARE(say(8, 35), german ? u"Es ist fünf nach halb neun"_s : u"It is twenty-five to nine"_s);
    }

    void aSharedFolderIsConnected()
    {
        open("files");
        QMetaObject::invokeMethod(page(), "askForShare", Q_ARG(QVariant, QVariantMap()), Q_ARG(QString, QString()));
        auto *form = item("form");
        QTRY_VERIFY(form->property("shown").toBool());
        type("missing");
        key(Qt::Key_Return);
        type("Games");
        key(Qt::Key_Return, 3);
        // Comes back with what was typed in and says what is wrong.
        QTRY_VERIFY(!form->property("problem").toString().isEmpty());
        QVERIFY(form->property("shown").toBool());
        type("nas");
        key(Qt::Key_Return, 4);
        QTRY_VERIFY(page()->property("here").value<QQuickItem *>()->property("path").toString().endsWith("/games"_L1));
        QTRY_VERIFY(page()->property("folder").value<QObject *>()->property("count").toInt() > 0);
        QVERIFY(!form->property("shown").toBool());
    }

    void pagesRememberTheFocus()
    {
        open("power");
        key(Qt::Key_Right);
        auto *before = focus();
        QVERIFY(focusOnPage());
        open("fan");
        QVERIFY(focus() != before);
        open("power");
        QTRY_COMPARE(focus(), before);
    }

    void curveIsEditedAndTakenBack()
    {
        open("fan");
        key(Qt::Key_Right);
        key(Qt::Key_Return);
        key(Qt::Key_Up);
        key(Qt::Key_Return);
        QVERIFY(page()->property("dirty").toBool());
        // An unsaved curve survives a look at another page.
        open("monitor");
        open("fan");
        QVERIFY(page()->property("dirty").toBool());
        QMetaObject::invokeMethod(page(), "apply");
        QTRY_COMPARE(config().value(u"fan"_s).toMap().value(u"mode"_s).toString(), u"custom"_s);
        QVERIFY(!page()->property("dirty").toBool());

        open("history");
        QTRY_VERIFY(focusOnPage());
        key(Qt::Key_Return);
        QTRY_COMPARE(config().value(u"fan"_s).toMap().value(u"mode"_s).toString(), u"follow-profile"_s);
        // The entry can be taken back again without looking for it.
        QTRY_VERIFY(focusOnPage());
    }

    void theClockIsChanged()
    {
        open("clock");
        QTRY_VERIFY(!Daemon::instance()->boot().isEmpty());
        auto *change = below(page(), "change");
        QVERIFY(!change->isVisible());
        const auto mv = [this] { return page()->property("millivolts").toInt(); };
        // The voltage follows until somebody else decides about it.
        QMetaObject::invokeMethod(page(), "clock", Q_ARG(int, 2800));
        QCOMPARE(mv(), 20);
        QMetaObject::invokeMethod(page(), "clock", Q_ARG(int, 3000));
        QCOMPARE(mv(), 50);
        QTRY_VERIFY(change->isVisible());
        // It asks first.
        QMetaObject::invokeMethod(change, "clicked");
        auto *box = item("confirm");
        QTRY_VERIFY(box->property("shown").toBool());
        key(Qt::Key_Escape);
        QTRY_VERIFY(!box->property("shown").toBool());
        QMetaObject::invokeMethod(below(page(), "undo"), "clicked");
        QCOMPARE(page()->property("arm").toInt(), 2400);
        QCOMPARE(mv(), 0);
        QTRY_VERIFY(!change->isVisible());

        QSignalSpy finished(Speed::create(nullptr, nullptr), &Speed::finished);
        QMetaObject::invokeMethod(below(page(), "measure"), "clicked");
        QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 10000);
        QCOMPARE(finished.first().first().toMap().value(u"arm_mhz"_s).toInt(), 2400);
    }

    void everyQuickTapCounts()
    {
        open("clock");
        QTRY_VERIFY(!Daemon::instance()->boot().isEmpty());
        QTest::qWait(400);
        const int before = page()->property("arm").toInt();
        const QPoint plus = middle(below(page(), "more"));
        for (int i = 0; i < 6; ++i) {
            QTest::mouseClick(m_window, Qt::LeftButton, {}, plus);
        }
        QCOMPARE(page()->property("arm").toInt(), before + 6 * 50);
        QVERIFY(page()->property("different").toBool());
        // The deck reports once a second and must not overwrite that.
        QTest::qWait(1500);
        QCOMPARE(page()->property("arm").toInt(), before + 6 * 50);
        for (int i = 0; i < 6; ++i) {
            QTest::mouseClick(m_window, Qt::LeftButton, {}, middle(below(page(), "less")));
        }
        QVERIFY(!page()->property("different").toBool());
    }

    void programsComeAndGo()
    {
        const auto installed = [](const QString &id) {
            const auto apps = Daemon::instance()->apps();
            return std::any_of(apps.cbegin(), apps.cend(), [&id](const QVariant &app) {
                return app.toMap().value(u"id"_s) == id && app.toMap().value(u"installed"_s).toBool();
            });
        };
        const auto phase = [] { return Daemon::instance()->appStatus().value(u"phase"_s).toString(); };
        auto *box = item("confirm");

        open("catalog");
        QTRY_VERIFY(!Daemon::instance()->apps().isEmpty());
        QVERIFY(!installed(u"ppsspp"_s));
        page()->setProperty("group", u"games"_s);
        auto *sheet = below(page(), "sheet");
        const auto press = [this, sheet](const char *name) {
            auto *button = below(sheet, name);
            QTRY_VERIFY(button->isEnabled());
            button->forceActiveFocus();
            key(Qt::Key_Return);
        };
        const QPoint first{300, 220};
        QTRY_COMPARE(page()->property("rows").toList().value(1).toMap().value(u"cards"_s).toList().value(0).toMap().value(u"app"_s).toString(), u"ppsspp"_s);
        QTest::mouseClick(m_window, Qt::LeftButton, {}, first);
        QTRY_VERIFY(sheet->property("shown").toBool());
        QCOMPARE(sheet->property("wanted").toString(), u"ppsspp"_s);
        // The button has the focus, so Enter is enough.
        auto *action = below(sheet, "action");
        QTRY_VERIFY(action->hasActiveFocus());
        key(Qt::Key_Return);
        QTRY_COMPARE(phase(), u"installing"_s);
        // The way back leads to the card, then to the start page.
        key(Qt::Key_Escape);
        QTRY_VERIFY(!sheet->property("shown").toBool());
        QCOMPARE(route(), u"catalog"_s);
        // One job at a time: the next one waits, and all goes on behind other
        // pages.
        QTRY_VERIFY(sheet->property("opacity").toDouble() == 0);
        QTest::mouseClick(m_window, Qt::LeftButton, {}, {560, 220});
        QTRY_VERIFY(sheet->property("shown").toBool());
        press("action");
        QTRY_COMPARE(m_window->property("queue").toList().size(), 1);
        QVERIFY(!installed(u"retroarch"_s));
        open("monitor");
        QVERIFY(!m_window->property("jobNote").toString().isEmpty());
        QTRY_VERIFY_WITH_TIMEOUT(installed(u"ppsspp"_s), 10000);
        QTRY_VERIFY_WITH_TIMEOUT(installed(u"retroarch"_s), 15000);
        QVERIFY(m_window->property("queue").toList().isEmpty());
        QTRY_VERIFY(m_window->property("jobNote").toString().isEmpty());

        // Removing starts at "Cancel".
        open("catalog");
        QTRY_VERIFY(sheet->property("installed").toBool());
        press("remove");
        QTRY_VERIFY(box->property("shown").toBool());
        key(Qt::Key_Return);
        QTRY_VERIFY(!box->property("shown").toBool());
        QTest::qWait(200);
        QCOMPARE(phase(), u"idle"_s);
        key(Qt::Key_Escape);
        QTRY_VERIFY(!sheet->property("shown").toBool());
    }

    void findsProgramsBeyondTheCatalogue()
    {
        const auto phase = [] { return Daemon::instance()->appStatus().value(u"phase"_s).toString(); };
        const auto store = Store::create(nullptr, nullptr);
        auto *box = item("confirm");
        open("catalog");
        auto *sheet = below(page(), "sheet");
        const auto press = [this, sheet](const char *name) {
            auto *button = below(sheet, name);
            QTRY_VERIFY(button->isEnabled());
            button->forceActiveFocus();
            key(Qt::Key_Return);
        };
        // The same key as everywhere, but here it searches among programs.
        key(Qt::Key_Slash);
        type("sternw");
        QTRY_COMPARE(store->found().size(), 1);
        key(Qt::Key_Return);
        QTest::qWait(100);
        key(Qt::Key_Return);
        QTRY_VERIFY(sheet->property("shown").toBool());
        // Both have it, Debian comes first.
        QCOMPARE(sheet->property("sources").toList().size(), 2);
        QCOMPARE(sheet->property("wanted").toString(), u"apt:sternwarte"_s);
        QTRY_COMPARE(sheet->property("plan").toMap().value(u"disk"_s).toDouble(), 87e6);
        press("action");
        QTRY_COMPARE(phase(), u"installing"_s);
        QCOMPARE(m_window->property("jobNote").toString().contains("Sternwarte"_L1), true);
        QTRY_VERIFY_WITH_TIMEOUT(sheet->property("installed").toBool(), 10000);
        press("remove");
        QTRY_VERIFY(box->property("shown").toBool());
        key(Qt::Key_Right);
        key(Qt::Key_Return);
        QTRY_VERIFY_WITH_TIMEOUT(!sheet->property("installed").toBool() && phase() == u"idle"_s, 10000);
        key(Qt::Key_Escape);
        QTRY_VERIFY(!sheet->property("shown").toBool());
        // First out of the words, then out of the page.
        key(Qt::Key_Escape);
        QTRY_VERIFY(store->words().isEmpty());
        QCOMPARE(route(), u"catalog"_s);
        key(Qt::Key_Escape);
        QTRY_COMPARE(route(), u"start"_s);
    }

    void clearsOutWhatIsHardlyNeeded()
    {
        const auto daemon = Daemon::instance();
        const auto has = [daemon](const QString &id) {
            const auto all = daemon->programs();
            return std::any_of(all.cbegin(), all.cend(), [&id](const QVariant &p) { return p.toMap().value(u"id"_s) == id; });
        };
        const auto idle = [daemon] { return daemon->appStatus().value(u"phase"_s) == u"idle"_s; };
        const auto press = [this](const char *name) {
            auto *button = below(page(), name);
            button->forceActiveFocus();
            key(Qt::Key_Return);
        };
        auto *box = item("confirm");
        QTRY_VERIFY_WITH_TIMEOUT(idle(), 10000);
        open("tidy");
        QTRY_VERIFY(has(u"group:libreoffice"_s));
        QTRY_VERIFY(focusOnPage());
        QVERIFY(!below(page(), "uninstall")->isEnabled());
        // The largest is on top, a touch ticks it.
        QTest::mouseClick(m_window, Qt::LeftButton, {}, {200, 158});
        QTRY_COMPARE(page()->property("picked").toList().size(), 1);
        press("uninstall");
        QTRY_VERIFY(box->property("shown").toBool());
        // The keyboard starts at "Cancel".
        key(Qt::Key_Return);
        QTRY_VERIFY(!box->property("shown").toBool());
        QVERIFY(idle());
        press("uninstall");
        QTRY_VERIFY(box->property("shown").toBool());
        key(Qt::Key_Right);
        key(Qt::Key_Return);
        QTRY_VERIFY(!idle());
        QVERIFY(!m_window->property("jobNote").toString().isEmpty());
        QTRY_VERIFY_WITH_TIMEOUT(!has(u"group:libreoffice"_s), 10000);
        QTRY_VERIFY(focusOnPage());
        QVERIFY(page()->property("picked").toList().isEmpty());

        // The history brings it back.
        const auto change = daemon->journal().first().toMap();
        QCOMPARE(change.value(u"after"_s).toMap().value(u"key"_s).toString(), u"programs"_s);
        daemon->undo(change.value(u"id"_s).toLongLong());
        QTRY_VERIFY_WITH_TIMEOUT(has(u"group:libreoffice"_s), 10000);

        // What the deck needs stays, and it says so.
        QMetaObject::invokeMethod(page(), "toggle", Q_ARG(QString, u"apt:simulated-shell"_s));
        press("uninstall");
        QTRY_VERIFY(!page()->property("asking").toBool());
        QTest::qWait(100);
        QVERIFY(!box->property("shown").toBool());
        press("all");
        QTRY_VERIFY(page()->property("picked").toList().isEmpty());
        open("start");
    }

    void theSelfTestGoesThroughEverything()
    {
        auto *exam = item("exam");
        const auto answer = [exam](const char *text) {
            QMetaObject::invokeMethod(exam, "finish", Q_ARG(QVariant, QString::fromLatin1(text)));
        };
        const auto kind = [exam] { return exam->property("shown").toBool() ? exam->property("kind").toString() : QString(); };
        const auto outcome = [this](const QString &id) {
            return page()->property("answers").value<QJSValue>().property(id).property(u"outcome"_s).toString();
        };
        open("selftest");
        QTRY_VERIFY(focusOnPage());
        const auto profile = config().value(u"profile"_s);
        // Enter begins. The fan has no wire for its speed in the simulation.
        key(Qt::Key_Return);
        QTRY_VERIFY(page()->property("working").toBool());
        QTRY_COMPARE_WITH_TIMEOUT(kind(), u"question"_s, 30000);
        answer("yes");
        QTRY_COMPARE(outcome(u"fan"_s), u"passed"_s);
        QTRY_COMPARE_WITH_TIMEOUT(kind(), u"edges"_s, 60000);
        QCOMPARE(outcome(u"undo"_s), u"passed"_s);
        QCOMPARE(outcome(u"gamepad"_s), u"passed"_s);
        answer("no");

        // Five circles, then two fingers.
        QTRY_COMPARE(kind(), u"touch"_s);
        QTest::qWait(300);
        for (const QPoint &spot : {QPoint{72, 72}, {950, 74}, {952, 528}, {66, 530}, {512, 152}}) {
            QTest::mouseClick(m_window, Qt::LeftButton, {}, spot);
        }
        QTRY_VERIFY(exam->property("several").toBool());
        static auto *screen = QTest::createTouchDevice();
        QTest::touchEvent(m_window, screen).press(0, QPoint(300, 300), m_window).press(1, QPoint(600, 300), m_window);
        QTRY_COMPARE_WITH_TIMEOUT(outcome(u"touch"_s), u"passed"_s, 3000);
        QTest::touchEvent(m_window, screen).release(0, QPoint(300, 300), m_window).release(1, QPoint(600, 300), m_window);

        QTRY_COMPARE(kind(), u"keys"_s);
        QTest::qWait(200);
        for (const auto one : {Qt::Key_Up, Qt::Key_Down, Qt::Key_Left, Qt::Key_Right, Qt::Key_Return, Qt::Key_Space}) {
            key(one);
        }
        QTRY_COMPARE(outcome(u"keys"_s), u"passed"_s);
        QTRY_COMPARE(kind(), u"question"_s);
        answer("skip");
        QTRY_COMPARE(outcome(u"sound"_s), u"skipped"_s);
        QTRY_COMPARE(kind(), u"question"_s);
        answer("yes");
        // Five seconds of listening and as many of playing.
        QTRY_COMPARE_WITH_TIMEOUT(outcome(u"microphone"_s), u"passed"_s, 20000);
        QCOMPARE(outcome(u"speed"_s), u"passed"_s);
        QCOMPARE(outcome(u"mind"_s), u"passed"_s);
        QTRY_COMPARE(kind(), u"question"_s);
        answer("yes");
        QTRY_VERIFY(page()->property("finished").toBool());
        QCOMPARE(outcome(u"edges"_s), u"failed"_s);
        // Everything is the way it was.
        QTRY_COMPARE(config().value(u"profile"_s), profile);
        QVERIFY(!m_window->property("padShown").toBool());

        QSignalSpy reported(Exam::create(nullptr, nullptr), &Exam::reported);
        below(page(), "copy")->forceActiveFocus();
        key(Qt::Key_Return);
        QTRY_COMPARE(reported.size(), 1);
        const auto text = reported.first().at(1).toString();
        QVERIFY(text.contains("MHz, CPU "_L1));
        QVERIFY(text.count(u'\n') > 33);
        QFile::remove(reported.first().first().toString());

        // Leaving ends it.
        QVERIFY(QMetaObject::invokeMethod(below(page(), "selfTest"), "begin", Q_ARG(QVariant, QVariantList({u"time"_s, u"edges"_s}))));
        open("start");
        QTest::qWait(300);
        QVERIFY(!exam->property("shown").toBool());
    }

    void programsCanBeFiltered()
    {
        open("apps");
        const auto found = [this] { return page()->property("found").toList().size(); };
        QTRY_VERIFY(found() >= 4);
        page()->setProperty("kind", u"games"_s);
        QCOMPARE(found(), 0);
        auto *search = page()->findChild<QObject *>(u"programSearch"_s);
        QVERIFY(search);
        search->setProperty("text", u"gam"_s);
        QCOMPARE(found(), 1);
        search->setProperty("text", u"no such program"_s);
        QCOMPARE(found(), 0);
        search->setProperty("text", QString());
        page()->setProperty("kind", QString());
        QTRY_VERIFY(found() >= 4);
        open("start");
    }

    void programsLeadToWhereTheyGo()
    {
        open("apps");
        QTRY_VERIFY(focusOnPage());
        key(Qt::Key_F);
        auto *menu = item("menuBox");
        QTRY_VERIFY(menu->property("shown").toBool());
        key(Qt::Key_Down);
        key(Qt::Key_Return);
        QTRY_COMPARE(route(), u"tidy"_s);
        // These come from the test and not from a package.
        QTRY_VERIFY(page()->property("wanted").toString().isEmpty());
        QVERIFY(page()->property("picked").toList().isEmpty());
        open("start");
    }

    void servicesCanBeSwitched()
    {
        const auto on = [](const QString &unit) {
            const auto all = Daemon::instance()->services();
            for (const auto &one : all) {
                if (one.toMap().value(u"unit"_s) == unit) {
                    return one.toMap().value(u"enabled"_s).toBool();
                }
            }
            return false;
        };
        open("services");
        QTRY_VERIFY(on(u"docker.service"_s));
        QTRY_VERIFY(focusOnPage());
        QTRY_VERIFY(focus()->property("on").isValid());
        // The first one is useful, but off.
        QVERIFY(!on(u"fstrim.timer"_s));
        key(Qt::Key_Return);
        QTRY_VERIFY(on(u"fstrim.timer"_s));
        QTRY_VERIFY(focusOnPage());
        open("start");
    }

    void areasOpenWhereTheUserLeftThem()
    {
        const QPoint start = middle(below(m_window->contentItem(), "tab-start"));
        const QPoint games = middle(below(m_window->contentItem(), "tab-games"));
        const QPoint system = middle(below(m_window->contentItem(), "tab-system"));
        open("stream");
        QTest::mouseClick(m_window, Qt::LeftButton, {}, start);
        QTRY_COMPARE(route(), u"start"_s);
        QTest::qWait(400);
        QTest::mouseClick(m_window, Qt::LeftButton, {}, games);
        QTRY_COMPARE(route(), u"stream"_s);
        QTest::qWait(400);
        QTest::mouseClick(m_window, Qt::LeftButton, {}, games);
        QTRY_COMPARE(route(), u"games"_s);
        // The overview is the way to everything about the system, and back.
        open("history");
        QTest::qWait(400);
        QTest::mouseClick(m_window, Qt::LeftButton, {}, system);
        QTRY_COMPARE(route(), u"system"_s);
        open("fan");
        QTest::qWait(400);
        key(Qt::Key_Escape);
        QTRY_COMPARE(route(), u"system"_s);
        QTest::qWait(500);
        auto *back = below(m_window->contentItem(), "backButton");
        QVERIFY(!back->isVisible());
        open("power");
        QTest::qWait(500);
        QVERIFY(back->isVisible());
        QTest::mouseClick(m_window, Qt::LeftButton, {}, middle(back));
        QTRY_COMPARE(route(), u"system"_s);
    }

    void quickMenuKeepsTheKeysToItself()
    {
        open("apps");
        QTRY_VERIFY(focusOnPage() || page()->findChild<QObject *>(u"none"_s) == nullptr);
        auto *before = focus();
        key(Qt::Key_M);
        auto *menu = item("quickMenu");
        QTRY_COMPARE(menu->property("progress").toReal(), 1.0);
        key(Qt::Key_Down, 12);
        QVERIFY(qobject_cast<QQuickItem *>(menu)->isAncestorOf(focus()));
        key(Qt::Key_Escape);
        QTRY_COMPARE(menu->property("progress").toReal(), 0.0);
        QCOMPARE(route(), u"apps"_s);
        QTRY_COMPARE(focus(), before);
    }

    void whatIsCoveredCannotBeTouched()
    {
        open("clock");
        QTest::qWait(400);
        const auto arm = [this] { return page()->property("arm").toInt(); };
        const int before = arm();
        const QPoint plus = middle(below(page(), "more"));
        auto *menu = item("quickMenu");
        QMetaObject::invokeMethod(menu, "open");
        QTRY_COMPARE(menu->property("progress").toReal(), 1.0);
        QTest::mouseClick(m_window, Qt::LeftButton, {}, plus);
        QTest::qWait(100);
        QCOMPARE(arm(), before);
        QMetaObject::invokeMethod(menu, "close");
        QTRY_COMPARE(menu->property("progress").toReal(), 0.0);

        auto *box = item("confirm");
        QMetaObject::invokeMethod(box, "ask", Q_ARG(QString, u"?"_s), Q_ARG(QString, u"?"_s), Q_ARG(QString, u"!"_s),
                                  Q_ARG(QVariant, QVariant()), Q_ARG(QVariant, true));
        QTRY_COMPARE(box->property("opacity").toReal(), 1.0);
        QTest::mouseClick(m_window, Qt::LeftButton, {}, plus);
        QTRY_VERIFY(!box->property("shown").toBool());
        QCOMPARE(arm(), before);
    }

    void quickMenuFollowsTheFinger()
    {
        auto *menu = item("quickMenu");
        QTest::mousePress(m_window, Qt::LeftButton, {}, {1020, 300});
        for (int x = 1000; x >= 700; x -= 20) {
            QTest::mouseMove(m_window, {x, 300}, 10);
        }
        QVERIFY(menu->property("progress").toReal() > 0.5);
        QTest::mouseRelease(m_window, Qt::LeftButton, {}, {700, 300});
        QTRY_VERIFY(menu->property("shown").toBool());
        // Everything beside the sheet closes it.
        QTest::mouseClick(m_window, Qt::LeftButton, {}, {200, 300});
        QTRY_COMPARE(menu->property("progress").toReal(), 0.0);
    }

    void findingsCanBeFixed()
    {
        auto *daemon = Daemon::instance();
        const auto found = [daemon](const QString &kind) {
            const auto findings = daemon->assistant().value(u"report"_s).toMap().value(u"findings"_s).toList();
            return std::any_of(findings.cbegin(), findings.cend(),
                               [&kind](const QVariant &f) { return f.toMap().value(u"kind"_s) == kind; });
        };
        open("check");
        QTRY_VERIFY(found(u"unit-failed"_s));
        // The button of the first finding.
        QTRY_VERIFY(!daemon->checking());
        QTest::qWait(100);
        auto *fix = below(page(), "fix");
        QVERIFY(fix);
        fix->forceActiveFocus();
        key(Qt::Key_Return);
        QTRY_VERIFY(item("confirm")->property("shown").toBool());
        key(Qt::Key_Return);
        QTRY_VERIFY(!found(u"unit-failed"_s));
    }

    void theAssistantAsksBeforeItChanges()
    {
        auto *chat = Chat::create(nullptr, nullptr);
        QTRY_COMPARE(chat->state(), u"ready"_s);
        const auto fan = [] { return config().value(u"fan"_s).toMap().value(u"mode"_s).toString(); };
        const auto last = [chat] { return chat->messages().constLast().toMap(); };
        QCOMPARE(fan(), u"follow-profile"_s);
        open("chat");
        // Letters are letters here, M does not open the menu.
        QTRY_VERIFY(focusOnPage());
        for (const auto letter : {Qt::Key_H, Qt::Key_M}) {
            QTest::keyClick(m_window, letter);
        }
        QVERIFY(!item("quickMenu")->property("shown").toBool());
        QCOMPARE(focus()->property("text").toString(), u"hm"_s);
        key(Qt::Key_Return);
        QVERIFY(chat->busy());
        QCOMPARE(focus()->property("text").toString(), QString());

        // The suggestion shows up on every page.
        const auto waiting = [] {
            const auto all = Daemon::instance()->assistant().value(u"proposals"_s).toList();
            return !all.isEmpty() && all.constLast().toMap().value(u"state"_s) == u"waiting"_s;
        };
        QTRY_VERIFY_WITH_TIMEOUT(waiting(), 15000);
        open("monitor");
        QCOMPARE(fan(), u"follow-profile"_s);
        // Back where the button to stop would be below.
        open("chat");
        QTest::mouseClick(m_window, Qt::LeftButton, {}, {940, 517});
        QTRY_COMPARE(fan(), u"custom"_s);
        QTRY_VERIFY_WITH_TIMEOUT(!chat->busy(), 15000);
        QCOMPARE(last().value(u"who"_s).toString(), u"assistant"_s);
        QVERIFY(last().value(u"text"_s).toString().contains(u"Erledigt"_s));

        // The conversation goes on, and answers bring no pictures or HTML.
        chat->send(u"again"_s);
        QTRY_VERIFY_WITH_TIMEOUT(!chat->busy(), 15000);
        const auto text = last().value(u"text"_s).toString();
        QVERIFY2(text.contains(u"**gut**"_s) && !text.contains(u"!["_s) && !text.contains(u"<b>"_s), qPrintable(text));
    }

    void theDeckHasAnAssistantOfItsOwn()
    {
        auto *mind = Mind::create(nullptr, nullptr);
        auto *prefs = Prefs::create(nullptr, nullptr);
        const auto last = [mind] { return mind->messages().isEmpty() ? QVariantMap() : mind->messages().constLast().toMap(); };
        open("mind");
        QTRY_COMPARE_WITH_TIMEOUT(mind->state(), u"ready"_s, 15000);
        QTRY_VERIFY(focusOnPage());
        // It gets ready while the user is still typing.
        QTRY_COMPARE_WITH_TIMEOUT(mind->loaded(), u"gemma-4-e2b"_s, 15000);
        QTRY_COMPARE(mind->phase(), u"idle"_s);
        for (const auto letter : {Qt::Key_H, Qt::Key_M}) {
            QTest::keyClick(m_window, letter);
        }
        QVERIFY(!item("quickMenu")->property("shown").toBool());
        key(Qt::Key_Return);
        QVERIFY(mind->busy());
        QTRY_VERIFY_WITH_TIMEOUT(!mind->busy() && last().value(u"who"_s) == u"assistant"_s, 15000);
        QVERIFY(last().value(u"text"_s).toString().contains(u"hm"_s));

        // Plain orders are carried out by the interface.
        auto *audio = Audio::create(nullptr, nullptr);
        QTRY_VERIFY(audio->available());
        for (const int percent : {40, 70}) {
            mind->send(u"volume to %1 percent"_s.arg(percent));
            QTRY_VERIFY_WITH_TIMEOUT(!mind->busy(), 15000);
            QTRY_COMPARE(qRound(audio->volume() * 100), percent);
        }
        // It knows the names of the games as well, and each of them has one.
        auto *games = Games::create(nullptr, nullptr);
        QTRY_VERIFY(!games->list().isEmpty());
        const auto title = games->list().constFirst().toMap().value(u"title"_s).toString();
        const auto names = mind->facts().value(u"programs"_s).toList();
        QVERIFY(names.contains(title));
        QVERIFY(std::ranges::none_of(names, [](const QVariant &name) { return name.toString().isEmpty(); }));
        mind->send(u"open the settings"_s);
        QTRY_COMPARE_WITH_TIMEOUT(route(), u"settings"_s, 15000);
        QTRY_VERIFY(!mind->busy());
        // Nothing dangerous happens without a question on the screen.
        mind->send(u"power off"_s);
        QTRY_VERIFY_WITH_TIMEOUT(item("confirm")->property("shown").toBool(), 15000);
        key(Qt::Key_Escape);
        QTRY_VERIFY(!mind->busy());

        // Talking works everywhere, the answer comes up from below.
        open("monitor");
        QMetaObject::invokeMethod(m_window, "talk");
        QCOMPARE(mind->phase(), u"opening"_s);
        QVERIFY(mind->spoken());
        QTRY_VERIFY_WITH_TIMEOUT(!mind->busy(), 15000);
        // It speaks the language of the system.
        const bool german = QLocale().language() == QLocale::German;
        QCOMPARE(mind->question(), german ? u"Wie warm ist es?"_s : u"How warm is it?"_s);
        QVERIFY(last().value(u"text"_s).toString().contains(german ? u"Grad"_s : u"degrees"_s));

        // Another model is fetched, chosen and removed.
        open("mind");
        QMetaObject::invokeMethod(below(page(), "arrange"), "clicked");
        auto *use = below(page(), "use-lfm2.5-1.2b");
        QVERIFY(use);
        QMetaObject::invokeMethod(use, "clicked");
        QTRY_COMPARE_WITH_TIMEOUT(prefs->property("mindModel").toString(), u"lfm2.5-1.2b"_s, 15000);
        QTRY_COMPARE(mind->model(), u"lfm2.5-1.2b"_s);
        key(Qt::Key_Escape);
        QVERIFY(!page()->property("arranging").toBool());
        QCOMPARE(route(), u"mind"_s);

        // It speaks another language than the interface, if somebody wants that.
        const bool english = !german;
        prefs->setProperty("mindLanguage", english ? u"de"_s : u"en"_s);
        prefs->setProperty("mindHears", u"de"_s);
        QTRY_COMPARE(mind->language(), english ? u"de"_s : u"en"_s);
        mind->send(u"Wie warm ist es?"_s);
        QTRY_VERIFY_WITH_TIMEOUT(!mind->busy() && last().value(u"who"_s) == u"assistant"_s, 15000);
        QVERIFY2(last().value(u"text"_s).toString().contains(english ? u"Grad"_s : u"degrees"_s), qPrintable(last().value(u"text"_s).toString()));
        prefs->setProperty("mindLanguage", QString());
        prefs->setProperty("mindHears", QString());

        // It remembers what it is told, and the list belongs to the user.
        const auto remembered = [mind] { return mind->memory().value(u"all"_s).toList(); };
        const auto had = remembered().size();
        QVERIFY(had > 1);
        mind->send(u"Remember that I like tea"_s);
        QTRY_COMPARE_WITH_TIMEOUT(remembered().size(), had + 1, 15000);
        QTRY_VERIFY(!mind->busy());
        QCOMPARE(remembered().constFirst().toMap().value(u"text"_s).toString(), u"I like tea"_s);
        open("mind");
        page()->setProperty("part", u"memory"_s);
        page()->setProperty("arranging", true);
        mind->drop(remembered().constFirst().toMap().value(u"id"_s).toInt());
        QTRY_COMPARE(remembered().size(), had);
        QMetaObject::invokeMethod(below(page(), "remembers"), "toggled");
        QTRY_VERIFY(!mind->memory().value(u"on"_s).toBool());
        QMetaObject::invokeMethod(below(page(), "remembers"), "toggled");
        QTRY_VERIFY(mind->memory().value(u"on"_s).toBool());
        key(Qt::Key_Escape);

        // What the quick menu can switch, it can switch as well.
        prefs->setProperty("nightLight", u"off"_s);
        mind->send(u"night light on"_s);
        QTRY_COMPARE_WITH_TIMEOUT(prefs->property("nightLight").toString(), u"evening"_s, 15000);
        QTRY_VERIFY(!mind->busy());
        mind->send(u"wake me at 7:30"_s);
        auto *timers = Timers::create(nullptr, nullptr);
        QTRY_COMPARE_WITH_TIMEOUT(timers->alarm().value(u"time"_s).toString(), u"07:30"_s, 15000);
        QTRY_VERIFY(!mind->busy());
        mind->send(u"alarm off"_s);
        QTRY_VERIFY_WITH_TIMEOUT(!timers->alarm().value(u"on"_s).toBool(), 15000);
        QTRY_VERIFY(!mind->busy());
        // Letting others in still takes a finger.
        mind->send(u"remote access on"_s);
        QTRY_COMPARE_WITH_TIMEOUT(route(), u"remote"_s, 15000);
        QVERIFY(!prefs->property("remote").toBool());
        QTRY_VERIFY(!mind->busy());
        prefs->setProperty("nightLight", u"off"_s);

        // The start page says whether it is awake, and leads to it.
        open("start");
        prefs->setProperty("mindModel", u"gemma-4-e2b"_s);
        QTRY_VERIFY(below(page(), "line-assistant"));
        auto *line = below(page(), "line-assistant");
        mind->send(u"hm"_s);
        QTRY_VERIFY_WITH_TIMEOUT(!mind->busy() && !mind->loaded().isEmpty(), 15000);
        QTRY_VERIFY2(line->property("value").toString().contains(u"1"_s) && line->property("lively").toBool(), qPrintable(line->property("value").toString()));
        mind->rest();
        QTRY_VERIFY(mind->loaded().isEmpty());
        QTRY_VERIFY(!line->property("lively").toBool());
        QMetaObject::invokeMethod(line, "opened");
        QTRY_COMPARE(route(), u"mind"_s);

        // Whoever does not want an assistant has none.
        auto *daemon = Daemon::instance();
        daemon->change(u"assistant"_s, u"off"_s);
        QTRY_COMPARE(daemon->assistant().value(u"level"_s).toString(), u"off"_s);
        const auto before = mind->messages().size();
        QMetaObject::invokeMethod(m_window, "talk");
        QCOMPARE(mind->phase(), u"idle"_s);
        QCOMPARE(mind->messages().size(), before);
        daemon->change(u"assistant"_s, u"ask"_s);
        QTRY_COMPARE(daemon->assistant().value(u"level"_s).toString(), u"ask"_s);
        mind->clear();
        prefs->setProperty("mindModel", QString());
    }

    /// Cheap touchscreens report a finger that rolls and one that stays.
    void aFingerIsNotAMouse()
    {
        static auto *screen = QTest::createTouchDevice();
        const auto touch = [this](QPoint at, QPoint drift, int held) {
            QTest::touchEvent(m_window, screen).press(0, at, m_window);
            QTest::qWait(held / 2);
            QTest::touchEvent(m_window, screen).move(0, at + drift, m_window);
            QTest::qWait(held / 2);
            QTest::touchEvent(m_window, screen).release(0, at + drift, m_window);
            QTest::qWait(400);
        };
        const QPoint start = middle(below(m_window->contentItem(), "tab-start"));
        const QPoint system = middle(below(m_window->contentItem(), "tab-system"));
        open("start");
        QTest::qWait(400);
        touch(system, {18, 12}, 60);
        QCOMPARE(route(), u"system"_s);
        touch(start, {0, 0}, 1200);
        QCOMPARE(route(), u"start"_s);
        // At the very edge and between two signs.
        touch({3, system.y()}, {0, 0}, 40);
        QCOMPARE(route(), u"system"_s);
        // Sliding away takes it back.
        touch(start, {200, 0}, 60);
        QCOMPARE(route(), u"system"_s);
        // In a list it scrolls.
        open("settings");
        QTest::qWait(400);
        const QString group = page()->property("group").toString();
        auto *list = below(page(), "groups");
        QVERIFY(list);
        touch(list->mapToScene(QPointF(100, 400)).toPoint(), {0, -120}, 120);
        QCOMPARE(page()->property("group").toString(), group);
        open("start");
    }

    void aPageComesOutOfItsTile()
    {
        auto *host = qobject_cast<QQuickItem *>(item("host"));
        auto *back = below(m_window->contentItem(), "backButton");
        // Neither what is asleep nor the other pages may be left behind visible.
        const auto alone = [&] {
            if (host->property("moving").toBool() || page()->opacity() < 0.999 || page()->scale() != 1) {
                return false;
            }
            const auto children = host->childItems();
            return std::count_if(children.cbegin(), children.cend(), [](const QQuickItem *child) { return child->isVisible() && child->property("item").isValid(); }) == 1;
        };
        open("system");
        QTRY_VERIFY(alone());
        const QString pictures = qEnvironmentVariable("PIDECK_MOTION");
        const auto film = [&](const QString &name) {
            for (int i = 0; !pictures.isEmpty() && i < 9; ++i) {
                m_window->grabWindow().save(u"%1/%2-%3.png"_s.arg(pictures, name).arg(i));
                QTest::qWait(5);
            }
        };
        const QPoint tile = middle(below(page(), "tile-storage"));
        QTest::mouseClick(m_window, Qt::LeftButton, {}, tile);
        QTRY_COMPARE(route(), u"storage"_s);
        QVERIFY(host->property("moving").toBool());
        film(u"in"_s);
        QTRY_VERIFY(alone());
        QVERIFY(focusOnPage());
        QTest::mouseClick(m_window, Qt::LeftButton, {}, middle(back));
        QTRY_COMPARE(route(), u"system"_s);
        QVERIFY(host->property("moving").toBool());
        film(u"out"_s);
        QTRY_VERIFY(alone());
        // In a hurry, before the way back has ended.
        QTest::mouseClick(m_window, Qt::LeftButton, {}, tile);
        QTRY_COMPARE(route(), u"storage"_s);
        key(Qt::Key_Escape);
        QTRY_COMPARE(route(), u"system"_s);
        open("fan");
        open("start");
        QTRY_VERIFY(alone());
    }

    void theTouchThatWakesDoesNothingElse()
    {
        open("power");
        auto *idle = Idle::create(nullptr, nullptr);
        const int before = idle->after();
        idle->setAfter(1);
        QTRY_VERIFY(idle->asleep());
        const QPoint start = middle(below(m_window->contentItem(), "tab-start"));
        QTest::mouseClick(m_window, Qt::LeftButton, {}, start);
        QVERIFY(!idle->asleep());
        QTest::qWait(400);
        QCOMPARE(route(), u"power"_s);
        QTest::mouseClick(m_window, Qt::LeftButton, {}, start);
        QTRY_COMPARE(route(), u"start"_s);
        QTRY_VERIFY(idle->asleep());
        key(Qt::Key_Tab);
        QCOMPARE(route(), u"start"_s);
        idle->setAfter(before);
        QTest::qWait(400);
        key(Qt::Key_Tab);
        QTRY_VERIFY(route() != "start"_L1);
    }

    void aWrongPasswordIsAskedForAgain()
    {
        auto *network = Network::create(nullptr, nullptr);
        open("network");
        QTRY_VERIFY(!network->scanning());
        const auto target = network->networks().at(1).toMap();
        QVERIFY(!target.value(u"known"_s).toBool());
        QMetaObject::invokeMethod(below(page(), "wifiList"), "choose", Q_ARG(QVariant, target));
        auto *input = item("input");
        QTRY_VERIFY(input->property("shown").toBool());
        type("short");
        key(Qt::Key_Return);
        QVERIFY(input->property("shown").toBool());
        QVERIFY(!input->property("problem").toString().isEmpty());
        key(Qt::Key_Escape);
        QTRY_VERIFY(!input->property("shown").toBool());
        // The simulation refuses exactly one password.
        network->connectTo(target.value(u"name"_s).toString(), u"wrong"_s);
        QTRY_VERIFY(input->property("shown").toBool());
        type("long enough");
        key(Qt::Key_Return);
        QTRY_COMPARE(network->name(), target.value(u"name"_s).toString());
        QVERIFY(!input->property("shown").toBool());
    }

    void pinnedProgramsComeFirst()
    {
        auto *prefs = Prefs::create(nullptr, nullptr);
        open("start");
        const auto ids = [this] {
            QStringList all;
            const auto programs = page()->property("programs").toList();
            for (const auto &program : programs) {
                all << program.toMap().value(u"id"_s).toString();
            }
            return all;
        };
        // What was played comes before what was never used.
        QTRY_VERIFY(ids().first().startsWith("game:"_L1));
        prefs->setProperty("startGames", false);
        prefs->used(u"Beta"_s);
        QTRY_COMPARE(ids().first(), u"Beta"_s);
        prefs->pin(u"Gamma"_s, true);
        QTRY_COMPARE(ids().mid(0, 2), (QStringList{u"Gamma"_s, u"Beta"_s}));
        prefs->setProperty("startOrder", u"name"_s);
        QTRY_COMPARE(ids(), (QStringList{u"Gamma"_s, u"Alpha"_s, u"Beta"_s, u"Delta"_s}));
        prefs->pin(u"Gamma"_s, false);
        QTRY_COMPARE(ids().first(), u"Alpha"_s);
    }

    void theDesktopCanBeLeftOut()
    {
        open("settings");
        page()->setProperty("group", u"deck"_s);
        QTRY_COMPARE(Daemon::instance()->host().value(u"session"_s).toString(), u"plasma"_s);
        auto *choice = below(page(), "desktopSwitch");
        QVERIFY(choice);
        choice->forceActiveFocus();
        key(Qt::Key_Return);
        QTRY_COMPARE(Daemon::instance()->host().value(u"session"_s).toString(), u"pideck"_s);
        // Only counts from the next start on, so it offers one.
        QTRY_VERIFY(item("confirm")->property("shown").toBool());
        key(Qt::Key_Escape);
        QTRY_VERIFY(!item("confirm")->property("shown").toBool());
        choice->forceActiveFocus();
        key(Qt::Key_Return);
        QTRY_COMPARE(Daemon::instance()->host().value(u"session"_s).toString(), u"plasma"_s);
        QTRY_VERIFY(item("confirm")->property("shown").toBool());
        key(Qt::Key_Escape);
    }

    void theSearchLeadsEverywhere()
    {
        open("start");
        auto *search = item("search");
        const auto first = [search] {
            return search->property("entries").value<QJSValue>().property(0).property(u"label"_s).toString();
        };
        key(Qt::Key_F3);
        QVERIFY(search->property("shown").toBool());
        // Letters that mean something elsewhere only write here.
        type("monitor");
        QTRY_COMPARE(first(), u"Monitor"_s);
        QCOMPARE(route(), u"start"_s);
        key(Qt::Key_Return);
        QTRY_COMPARE(route(), u"monitor"_s);
        QVERIFY(!search->property("shown").toBool());

        key(Qt::Key_F3);
        type("6*7");
        QTRY_COMPARE(first(), u"= 42"_s);
        key(Qt::Key_Escape);
        QCOMPARE(route(), u"monitor"_s);

        // A setting is found by what it is good for.
        key(Qt::Key_F3);
        type("headphones");
        QTRY_VERIFY(!first().isEmpty());
        while (search->property("entries").value<QJSValue>().property(search->property("at").toInt()).property(u"kind"_s).toString()
               != "settings"_L1) {
            key(Qt::Key_Down);
        }
        key(Qt::Key_Return);
        QTRY_COMPARE(route(), u"settings"_s);
        QTRY_VERIFY(focusOnPage());
        open("start");
    }

    void theSearchStartsTimers()
    {
        auto *timers = Timers::create(nullptr, nullptr);
        auto *search = item("search");
        const auto first = [search](const QString &name) { return search->property("entries").value<QJSValue>().property(0).property(name).toVariant(); };
        key(Qt::Key_F3);
        type("timer 10 pizza");
        QTRY_COMPARE(first(u"kind"_s).toString(), u"timer"_s);
        QCOMPARE(first(u"value"_s).toMap().value(u"seconds"_s).toInt(), 600);
        key(Qt::Key_Return);
        QTRY_COMPARE(timers->list().size(), 1);
        QCOMPARE(timers->list().first().toMap().value(u"label"_s).toString(), u"pizza"_s);
        timers->stop(timers->list().first().toMap().value(u"id"_s).toInt());

        const QList<std::pair<const char *, int>> lengths{{"timer 1:30", 90}, {"timer 45s", 45}, {"timer 2h", 7200}, {"timer 20 min", 1200}};
        for (const auto &[text, seconds] : lengths) {
            key(Qt::Key_F3);
            type(text);
            QTRY_COMPARE(first(u"value"_s).toMap().value(u"seconds"_s).toInt(), seconds);
            key(Qt::Key_Escape);
        }
        key(Qt::Key_F3);
        type("alarm 7:15");
        QTRY_COMPARE(first(u"value"_s).toString(), u"07:15"_s);
        key(Qt::Key_Escape);
        key(Qt::Key_F3);
        type("alarm 25");
        QTest::qWait(100);
        QVERIFY(first(u"kind"_s).toString() != "alarm"_L1);
        key(Qt::Key_Escape);
        QVERIFY(!timers->alarm().value(u"on"_s).toBool());
    }

    void tilesCanBeChosen()
    {
        auto *prefs = Prefs::create(nullptr, nullptr);
        const auto tiles = [prefs] { return prefs->property("tiles").toStringList(); };
        open("settings");
        page()->setProperty("group", u"tiles"_s);
        QTRY_VERIFY(below(page(), "tile-wifi"));
        QVERIFY(tiles().isEmpty());
        below(page(), "tile-wifi")->forceActiveFocus();
        key(Qt::Key_Return);
        QTRY_COMPARE(tiles().size(), 8);
        QVERIFY(!tiles().contains(u"wifi"_s));
        QTRY_VERIFY(focusOnPage());
        below(page(), "tile-today")->forceActiveFocus();
        key(Qt::Key_Return);
        QTRY_COMPARE(tiles().value(8), u"today"_s);
        prefs->setProperty("tiles", QStringList());
        open("start");
    }

    void oneButtonSwitchesOnWhatMakesSense()
    {
        open("tweaks");
        QTRY_VERIFY(!Daemon::instance()->tweaks().isEmpty());
        QTRY_VERIFY(focusOnPage());
        const auto off = [] {
            int count = 0;
            const auto all = Daemon::instance()->tweaks().value(u"tweaks"_s).toList();
            for (const auto &one : all) {
                // The start screen is a matter of taste and has its place in the
                // settings. The firewall is only opened for those who ask.
                const auto tweak = one.toMap();
                const QStringList others{u"boot-logo"_s, u"login-screen"_s, u"phone-door"_s};
                count += tweak.value(u"on"_s).toBool() || others.contains(tweak.value(u"id"_s).toString()) ? 0 : 1;
            }
            return count;
        };
        QVERIFY(off() > 1);
        auto *button = below(page(), "optimise");
        QVERIFY(button && button->isVisible());
        button->forceActiveFocus();
        key(Qt::Key_Return);
        QTRY_COMPARE(off(), 0);
        const auto services = [] { return Daemon::instance()->tweaks().value(u"services"_s).toList(); };
        // Two programs that wait for the network, one switch for both.
        QCOMPARE(services().size(), 2);
        QTRY_VERIFY(!services().first().toMap().value(u"enabled"_s).toBool());
        QTRY_VERIFY(!services().last().toMap().value(u"enabled"_s).toBool());
        QTRY_VERIFY(!button->isVisible());
        // The button is gone, but the focus is not lost.
        QTRY_VERIFY(focusOnPage());
        open("start");
    }

    void switchingOffAsksFirst()
    {
        auto *menu = item("powerMenu");
        QSignalSpy refused(Session::create(nullptr, nullptr), &Session::failed);
        QMetaObject::invokeMethod(item("quickMenu"), "powerRequested");
        QTRY_VERIFY(menu->property("shown").toBool());
        key(Qt::Key_Escape);
        QTRY_VERIFY(!menu->property("shown").toBool());
        QCOMPARE(refused.size(), 0);
        QMetaObject::invokeMethod(item("quickMenu"), "powerRequested");
        QTRY_VERIFY(menu->property("shown").toBool());
        key(Qt::Key_Return);
        // The simulation does not switch anything off.
        QTRY_COMPARE(refused.size(), 1);
        QVERIFY(!menu->property("shown").toBool());
    }

    void doesNotLeaveInTheMiddleOfAnInstallation()
    {
        auto *daemon = Daemon::instance();
        auto *session = Session::create(nullptr, nullptr);
        auto *confirm = item("confirm");
        QSignalSpy refused(session, &Session::failed);
        QSignalSpy finished(daemon, &Daemon::appFinished);
        daemon->installApp(u"btop"_s);
        QTRY_VERIFY(session->property("held").toBool());
        session->powerOff();
        QTRY_VERIFY(confirm->property("shown").toBool());
        key(Qt::Key_Return);
        QTRY_VERIFY(!confirm->property("shown").toBool());
        QCOMPARE(m_window->property("wayOut").toString(), u"off"_s);
        QCOMPARE(refused.size(), 0);
        // The simulation does not switch anything off, but it tries to.
        QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 20'000);
        QTRY_COMPARE_WITH_TIMEOUT(refused.size(), 1, 5000);
        QCOMPARE(m_window->property("wayOut").toString(), QString());
    }

    void rowsKeepTheirPlace()
    {
        KeyedList list;
        list.setProperty("rank", u"signal"_s);
        list.setProperty("slack", 5);
        list.setProperty("first", u"mine"_s);
        const auto row = [](const char *id, QVariant signal, bool mine = false) {
            return QVariant(QVariantMap{{u"id"_s, QString::fromLatin1(id)}, {u"signal"_s, signal}, {u"mine"_s, mine}});
        };
        const auto order = [&list] {
            QString all;
            for (int i = 0; i < list.rowCount(); ++i) {
                all += list.data(list.index(i), Qt::UserRole).toMap().value(u"id"_s).toString();
            }
            return all;
        };
        list.setRows({row("a", -70), row("b", -50), row("c", -60, true)});
        QCOMPARE(order(), u"cba"_s);
        // A little louder is not enough to overtake somebody.
        QSignalSpy moved(&list, &QAbstractItemModel::rowsMoved);
        list.setRows({row("a", -48), row("b", -50), row("c", -60, true)});
        QCOMPARE(order(), u"cba"_s);
        QCOMPARE(moved.size(), 0);
        list.setRows({row("a", -40), row("b", -50), row("c", -60, true)});
        QCOMPARE(order(), u"cab"_s);
        QCOMPARE(moved.size(), 1);
        // Who is new finds the right place, who is silent goes to the end.
        list.setRows({row("a", {}), row("b", -50), row("d", -49), row("c", -60, true)});
        QCOMPARE(order(), u"cdba"_s);
        QCOMPARE(list.find(u"b"_s), 2);
        list.setRows({row("d", -49)});
        QCOMPARE(order(), u"d"_s);
        QCOMPARE(list.find(u"b"_s), -1);
    }

    void toolsListenToTheAir()
    {
        auto *scout = Scout::create(nullptr, nullptr);
        const auto press = [this](const QString &name) {
            QQuickItem *button = nullptr;
            const bool there = QTest::qWaitFor([&] { return (button = below(page(), qPrintable(name))) && button->isVisible() && button->isEnabled(); }, 8000);
            if (there) {
                button->forceActiveFocus();
                key(Qt::Key_Return);
            }
            return there;
        };
        const auto text = [this](const char *name) {
            auto *label = below(page(), name);
            return label ? label->property("text").toString() : QString();
        };
        open("tools");
        QTRY_VERIFY_WITH_TIMEOUT(scout->nets().size() > 5 && scout->things().size() > 5, 15000);
        QTRY_VERIFY_WITH_TIMEOUT(scout->link().value(u"connected"_s).toBool(), 5000);
        QCOMPARE(scout->own().value(u"name"_s).toString(), u"Werkstatt"_s);

        // From the overview into a tool and back.
        QVERIFY(press(u"tile-air"_s));
        QTRY_COMPARE(route(), u"air"_s);
        QVERIFY(press(u"net-"_s + scout->own().value(u"bssid"_s).toString()));
        QCOMPARE(page()->property("chosen").toString(), scout->own().value(u"bssid"_s).toString());
        QMetaObject::invokeMethod(m_window, "goBack");
        QTRY_COMPARE(route(), u"tools"_s);

        open("channels");
        QTRY_VERIFY(!text("advice").isEmpty());
        open("guard");
        QTRY_COMPARE(text("guardWord"), u"Almost perfect"_s);
        QCOMPARE(scout->remarks().value(0).toMap().value(u"kind"_s).toString(), u"wps"_s);

        // A place in the home.
        open("signal");
        QVERIFY(press(u"markPlace"_s));
        QTRY_VERIFY(item("input")->property("shown").toBool());
        for (const char letter : {'h', 'a', 'l', 'l'}) {
            QTest::keyClick(m_window, letter);
        }
        key(Qt::Key_Return);
        QTRY_COMPARE(page()->property("places").toList().size(), 1);
        QCOMPARE(page()->property("places").toList().value(0).toMap().value(u"name"_s).toString(), u"hall"_s);
        Prefs::create(nullptr, nullptr)->setProperty("walkPlaces", QStringList());
        QTRY_VERIFY(page()->property("places").toList().isEmpty());
    }

    void toolsFindBluetoothDevices()
    {
        auto *scout = Scout::create(nullptr, nullptr);
        const auto of = [scout](const char *field, const QVariant &value) {
            const auto things = scout->things();
            for (const auto &thing : things) {
                if (thing.toMap().value(QString::fromLatin1(field)) == value) {
                    return thing.toMap();
                }
            }
            return QVariantMap();
        };
        const auto press = [this](const QString &name) {
            QQuickItem *button = nullptr;
            const bool there = QTest::qWaitFor([&] { return (button = below(page(), qPrintable(name))) && button->isVisible() && button->isEnabled(); }, 8000);
            if (there) {
                button->forceActiveFocus();
                key(Qt::Key_Return);
            }
            return there;
        };
        open("blue");
        QTRY_VERIFY_WITH_TIMEOUT(!of("name", u"esp-werkbank"_s).isEmpty(), 15000);
        QVERIFY(press("thing-"_L1 + of("name", u"esp-werkbank"_s).value(u"address"_s).toString()));
        QTRY_COMPARE(below(page(), "thingName")->property("text").toString(), u"esp-werkbank"_s);
        // Nothing is connected without asking.
        QVERIFY(press(u"lookInside"_s));
        QTRY_VERIFY(item("confirm")->property("shown").toBool());
        QVERIFY(scout->inside().isEmpty());
        key(Qt::Key_Return);
        QTRY_COMPARE_WITH_TIMEOUT(scout->inside().value(u"phase"_s).toString(), u"done"_s, 8000);
        QVERIFY(scout->inside().value(u"services"_s).toList().size() > 1);
        QVERIFY(press(u"seekThing"_s));
        QTRY_COMPARE(route(), u"seek"_s);
        QTRY_VERIFY_WITH_TIMEOUT(scout->nearness() > 0.3, 8000);
        QVERIFY(press(u"seekSound"_s));
        QVERIFY(scout->ticking());
        QVERIFY(press(u"seekOther"_s));
        QTRY_VERIFY(scout->sought().isEmpty());
        open("trackers");
        QVERIFY(!scout->ticking());
        const auto tag = of("kind", u"tracker"_s);
        QVERIFY(tag.value(u"alone"_s).toBool());
        QVERIFY(press("tracker-"_L1 + tag.value(u"address"_s).toString()));
        QTRY_COMPARE(route(), u"seek"_s);
        QCOMPARE(scout->sought(), tag.value(u"id"_s).toString());
        scout->seek({});

        open("sensors");
        QTRY_VERIFY(below(page(), "sensors")->property("count").toInt() == 2);

        // Two that say nothing at all and one that is louder.
        QVERIFY(Scout::ticks(1).size() == Scout::ticks(12).size());
        QVERIFY(Scout::ticks(1) != Scout::ticks(12));
        QVERIFY(Scout::ticks(4).startsWith("RIFF"));

        // Without a chip there is a reason instead of an empty page.
        scout->take(R"({"fault":{"topic":"blue","reason":"off"}})");
        QCOMPARE(scout->faults().value(u"blue"_s).toString(), u"off"_s);
        QTRY_VERIFY(!scout->faults().contains(u"blue"_s));
    }

    void toolsKnowTheHomeNetwork()
    {
        auto *scout = Scout::create(nullptr, nullptr);
        const auto press = [this](const QString &name) {
            QQuickItem *button = nullptr;
            const bool there = QTest::qWaitFor([&] { return (button = below(page(), qPrintable(name))) && button->isVisible() && button->isEnabled(); }, 8000);
            if (there) {
                button->forceActiveFocus();
                key(Qt::Key_Return);
            }
            return there;
        };
        open("lan");
        QTRY_VERIFY_WITH_TIMEOUT(scout->devices().size() > 8 && scout->progress() < 0, 15000);
        // What needs a look is open by itself.
        QTRY_COMPARE(below(page(), "deviceName")->property("text").toString(), u"drucker"_s);
        QVERIFY(press(u"device-192.0.2.5"_s));
        QTRY_COMPARE(below(page(), "deviceName")->property("text").toString(), u"proxmox"_s);
        QVERIFY(press(u"askPorts"_s));
        QTRY_VERIFY_WITH_TIMEOUT(below(page(), "port-8006"), 5000);
        QVERIFY(press(u"renameDevice"_s));
        QTRY_VERIFY(item("input")->property("shown").toBool());
        for (const char letter : {'n', 'a', 's'}) {
            QTest::keyClick(m_window, letter);
        }
        key(Qt::Key_Return);
        QTRY_COMPARE_WITH_TIMEOUT(below(page(), "deviceName")->property("text").toString(), u"nas"_s, 5000);

        open("route");
        QTRY_COMPARE_WITH_TIMEOUT(scout->way().value(u"verdict"_s).toString(), u"good"_s, 10000);
        QTRY_COMPARE(below(page(), "routeWord")->property("text").toString(), u"All good"_s);
        QVERIFY(press(u"measureSpeed"_s));
        QTRY_COMPARE_WITH_TIMEOUT(scout->speed().value(u"phase"_s).toString(), u"done"_s, 8000);
        QVERIFY(scout->speed().value(u"down"_s).toDouble() > scout->speed().value(u"up"_s).toDouble());
        open("start");
    }

    void letsOtherDevicesIn()
    {
        auto *remote = Remote::create(nullptr, nullptr);
        auto *prefs = Prefs::create(nullptr, nullptr);
        open("remote");
        QVERIFY(!remote->ready() && remote->link().isEmpty());
        below(page(), "remote")->forceActiveFocus();
        key(Qt::Key_Return);
        QTRY_VERIFY(remote->ready());
        QCOMPARE(remote->address(), u"https://192.0.2.10:8476"_s);
        QVERIFY(remote->link().contains("/#k="_L1));
        auto *code = below(page(), "remoteCode");
        QTRY_VERIFY(code && code->isVisible());
        QCOMPARE(code->property("text").toString(), u"482 913"_s);

        // How fine the picture is, chosen here or in a browser.
        const auto lit = [this](const QString &size) {
            auto *button = below(page(), qPrintable("quality-"_L1 + size));
            return button && button->property("selected").toBool();
        };
        QTRY_VERIFY(lit({}));
        QMetaObject::invokeMethod(below(page(), "quality-2048x1200"), "clicked");
        QTRY_VERIFY(lit(u"2048x1200"_s) && !lit({}));
        QCOMPARE(prefs->property("remotePicture").toString(), u"2048x1200"_s);
        remote->take(R"({"picture":{"size":[1920,1080],"whole":true,"sizes":[[1024,600],[1536,900],[2048,1200]],"monitor":[1920,1080],"refused":false}})");
        QTRY_VERIFY(lit(u"1920x1080&whole"_s));
        QCOMPARE(prefs->property("remotePicture").toString(), u"2048x1200"_s);
        remote->take(R"({"picture":{"size":[1536,900],"whole":false,"sizes":[[1024,600],[1536,900],[2048,1200]],"monitor":null,"refused":false}})");
        QTRY_VERIFY(lit(u"1536x900"_s));
        QCOMPARE(prefs->property("remotePicture").toString(), u"1536x900"_s);
        QVERIFY(!below(page(), "quality-none")->property("enabled").toBool());
        remote->choose({});
        QTRY_COMPARE(prefs->property("remotePicture").toString(), QString());

        // Whoever sits here is told, and it stays to be seen.
        QSignalSpy arrived(remote, &Remote::arrived);
        remote->take(R"({"visitors":[{"name":"Firefox - Linux","kind":"screen"}]})");
        QCOMPARE(arrived.size(), 1);
        QTRY_VERIFY(remote->watched());
        remote->take(R"({"visitors":[]})");
        QTRY_VERIFY(!remote->watched());
        remote->take(R"({"locked":30})");
        QCOMPARE(remote->locked(), 30);

        const auto before = remote->known().size();
        auto *forget = below(page(), "forget");
        QVERIFY(forget);
        forget->forceActiveFocus();
        key(Qt::Key_Return);
        QTRY_VERIFY(item("confirm")->property("shown").toBool());
        key(Qt::Key_Return);
        QTRY_COMPARE(remote->known().size(), before - 1);

        prefs->setProperty("remote", false);
        QTRY_VERIFY(!remote->ready() && remote->code().isEmpty());
    }

    void offersToRepairThePackages()
    {
        auto *daemon = Daemon::instance();
        auto *confirm = item("confirm");
        QSignalSpy repaired(daemon, &Daemon::repaired);
        Q_EMIT daemon->failed(u"upgrade"_s, u"Disorder"_s, u"packages are left unfinished"_s);
        QTRY_VERIFY(confirm->property("shown").toBool());
        QVERIFY(confirm->property("text").toString().contains("man-db"_L1));
        key(Qt::Key_Return);
        QTRY_COMPARE_WITH_TIMEOUT(repaired.size(), 1, 20'000);
        QCOMPARE(repaired.first().first().toString(), QString());
    }

    void tellsWhatIsNew()
    {
        const auto text = u"# Changes\n\nIntro.\n\n## 0.10.0\n\nTen.\n\n**First** part\n\n- one\n- `two` **three**\n\n## 0.9.0\n\nNine.\n\n- old\n"_s;
        const auto all = Session::news(text, {});
        QCOMPARE(all.size(), 2);
        QCOMPARE(all.first().toMap().value(u"title"_s).toString(), u"Ten"_s);
        const auto point = [&all](int at) { return all.first().toMap().value(u"points"_s).toList().value(at).toMap(); };
        QCOMPARE(point(0), (QVariantMap{{u"text"_s, u"First part"_s}, {u"head"_s, true}}));
        QCOMPARE(point(2), (QVariantMap{{u"text"_s, u"two three"_s}, {u"head"_s, false}}));
        QCOMPARE(Session::news(text, u"0.9.0"_s).size(), 1);
        QCOMPARE(Session::news(text, u"0.10.0"_s).size(), 0);
        // The real one belongs to this version.
        QCOMPARE(Session::news({}).first().toMap().value(u"version"_s).toString(), QStringLiteral(PIDECK_VERSION));

        open("updates");
        auto *button = below(page(), "showNews");
        QTRY_VERIFY(button && button->isVisible());
        button->forceActiveFocus();
        key(Qt::Key_Return);
        auto *news = below(m_window->contentItem(), "news");
        QTRY_VERIFY(news && news->property("shown").toBool());
        key(Qt::Key_Down);
        key(Qt::Key_Escape);
        QTRY_VERIFY(!news->property("shown").toBool());
        QTRY_VERIFY(focusOnPage());
    }

    /// Installing what is missing asks for the password while the news are
    /// still open. The box on top has to take the finger, not the one below.
    void theBoxOnTopTakesTheFinger()
    {
        // The one that lies higher counts first, for every pair.
        const QQmlListReference layers(m_window, "layers");
        QVERIFY(layers.count() > 20);
        for (qsizetype i = 1; i < layers.count(); ++i) {
            auto *upper = qobject_cast<QQuickItem *>(layers.at(i - 1)), *lower = qobject_cast<QQuickItem *>(layers.at(i));
            const auto all = upper->parentItem()->childItems();
            QVERIFY2(upper->z() == lower->z() && all.indexOf(upper) > all.indexOf(lower), qPrintable(upper->objectName() + u" and "_s + lower->objectName()));
        }

        auto *news = below(m_window->contentItem(), "news");
        QMetaObject::invokeMethod(news, "open", Q_ARG(QString, QString()));
        QTRY_VERIFY(news->property("shown").toBool());
        QQmlExpression ask(qmlContext(m_window), m_window, u"password.ask({ title: 'Password', action: 'Allow', secret: true }, () => {})"_s);
        ask.evaluate();
        QVERIFY2(!ask.hasError(), qPrintable(ask.error().toString()));
        auto *password = qobject_cast<QQuickItem *>(item("password"));
        QTRY_VERIFY(password->property("shown").toBool() && focusIn(password));
        QTRY_COMPARE(password->opacity(), 1.0);
        type("abc");
        QQuickItem *allow = nullptr;
        QTRY_VERIFY((allow = below(password, "inputSend")) && allow->isEnabled());
        QTest::mouseClick(m_window, Qt::LeftButton, {}, allow->mapToScene(QPointF(allow->width() / 2, allow->height() / 2)).toPoint());
        QTRY_VERIFY(!password->property("shown").toBool());
        QVERIFY(news->property("shown").toBool());
        QTRY_VERIFY(focusIn(news));
        key(Qt::Key_Escape);
        QTRY_VERIFY(!news->property("shown").toBool());
        QTRY_VERIFY(focusOnPage());
    }

    void aQuietMicrophoneIsTurnedUpWithOneTouch()
    {
        QMetaObject::invokeMethod(m_window, "openSettings", Q_ARG(QString, u"sound"_s));
        QTRY_VERIFY(below(page(), "record"));
        auto *microphone = Microphone::create(nullptr, nullptr);
        auto *mixer = Mixer::create(nullptr, nullptr);
        const auto volume = [mixer] { return mixer->inputs().constFirst().toMap().value(u"volume"_s).toReal(); };
        qputenv("PIDECK_QUIET_MICROPHONE", "1");
        QMetaObject::invokeMethod(below(page(), "record"), "clicked");
        QTRY_COMPARE_WITH_TIMEOUT(microphone->verdict(), u"quiet"_s, 9000);
        QCOMPARE(microphone->decibels(), -42);
        auto *raise = below(page(), "raise");
        QTRY_VERIFY(raise->isVisible());
        m_window->grabWindow().save(QDir::tempPath() + u"/quiet.png"_s);
        const auto before = volume();
        QMetaObject::invokeMethod(raise, "clicked");
        // As a volume counts, 36 dB are four times as much.
        QVERIFY2(qAbs(volume() - qMin(3.0, before * 4.0)) < 0.1, qPrintable(QString::number(volume())));
        QTRY_COMPARE_WITH_TIMEOUT(microphone->verdict(), u"good"_s, 9000);
        QTRY_VERIFY(!raise->isVisible());
        qunsetenv("PIDECK_QUIET_MICROPHONE");
        mixer->setVolume(mixer->inputs().constFirst().toMap().value(u"id"_s).toInt(), before);
        open("start");
    }

    void showsTheLicences()
    {
        QMetaObject::invokeMethod(m_window, "openSettings", Q_ARG(QString, u"about"_s));
        auto *button = below(page(), "showLicences");
        QTRY_VERIFY(button && button->isVisible());
        button->forceActiveFocus();
        key(Qt::Key_Return);
        auto *box = below(m_window->contentItem(), "licences");
        QTRY_VERIFY(box && box->property("shown").toBool());
        auto *text = below(box, "licenceText");
        QTRY_VERIFY(text && text->property("count").toInt() > 2);
        // Every file that is named is there, down to the libraries.
        const auto parts = box->property("parts").value<QJSValue>().toVariant().toList();
        QVERIFY(parts.size() > 6);
        for (const auto &part : parts) {
            const auto file = part.toMap().value(u"file"_s).toString();
            QVERIFY2(file.isEmpty() || Session::licence(file).size() > 2, qPrintable(file));
        }
        key(Qt::Key_Down);
        QTRY_COMPARE(box->property("chosen").toInt(), 1);
        key(Qt::Key_PageDown);
        QTRY_VERIFY(text->property("contentY").toReal() > 0);
        key(Qt::Key_Escape);
        QTRY_VERIFY(!box->property("shown").toBool());
        QTRY_VERIFY(focusOnPage());
    }

    void hidesWhatTheUserKnows()
    {
        open("check");
        auto *daemon = Daemon::create(nullptr, nullptr);
        QTRY_VERIFY(!daemon->findings().isEmpty());
        const auto count = daemon->findings().size();
        const auto first = daemon->findings().first().toMap();
        QTRY_VERIFY(below(page(), "hide"));
        daemon->hideFinding(first, true);
        QTRY_COMPARE(daemon->findings().size(), count - 1);
        QCOMPARE(daemon->hiddenFindings().size(), 1);
        auto *other = below(page(), "hiddenOnes");
        QTRY_VERIFY(other && other->isVisible());
        other->forceActiveFocus();
        key(Qt::Key_Return);
        QTRY_VERIFY(page()->property("hiddenOnes").toBool());
        daemon->hideFinding(first, false);
        QTRY_COMPARE(daemon->findings().size(), count);
        QTRY_VERIFY(!page()->property("hiddenOnes").toBool());

        // Deleted, it only comes back if it happens again.
        auto *clear = below(page(), "clear");
        QVERIFY(clear && clear->isVisible());
        QMetaObject::invokeMethod(clear, "clicked");
        QTRY_COMPARE(daemon->findings().size(), count - 1);
        QVERIFY(daemon->hiddenFindings().isEmpty());
        QTRY_VERIFY(!daemon->checking());
        daemon->checkHealth();
        QTRY_VERIFY(!daemon->checking());
        QCOMPARE(daemon->findings().size(), count - 1);
        // The journal brings it back with the next look.
        QMetaObject::invokeMethod(below(page(), "clearAll"), "clicked");
        QTRY_VERIFY(daemon->findings().isEmpty());
    }

    void aDeletedWarningIsGoneEverywhere()
    {
        // The firmware remembers low voltage until the next start.
        const QVariantMap seen{{u"under_voltage"_s, false}, {u"under_voltage_seen"_s, true}, {u"throttled_seen"_s, true}};
        const auto deleted = [](double time) { return QVariantMap{{u"under-voltage"_s, QVariantMap{{u"time"_s, time}}}}; };
        const auto voltage = [&](const QVariantMap &gone, const QVariantList &findings) {
            return Daemon::withoutDeleted(seen, gone, findings, 1000).value(u"under_voltage_seen"_s).toBool();
        };
        QVERIFY(voltage({}, {}));
        QVERIFY(!voltage(deleted(2000), {}));
        // Deleted before this start, or it has happened again.
        QVERIFY(voltage(deleted(500), {}));
        QVERIFY(voltage(deleted(2000), {QVariantMap{{u"id"_s, u"under-voltage"_s}}}));
        QVERIFY(Daemon::withoutDeleted(seen, deleted(2000), {}, 1000).value(u"throttled_seen"_s).toBool());
        QVERIFY(Daemon::withoutDeleted({}, {}, {}, 0).isEmpty());
    }

    void projectsCanBeHidden()
    {
        open("projects");
        QMetaObject::invokeMethod(page(), "hideRequested");
        QTRY_COMPARE(route(), u"apps"_s);
        auto *prefs = Prefs::create(nullptr, nullptr);
        QVERIFY(!prefs->property("projectsPage").toBool());
        // The area does not lead to a page that is not there.
        open("start");
        QMetaObject::invokeMethod(m_window, "openArea", Q_ARG(QString, u"apps"_s));
        QTRY_COMPARE(route(), u"apps"_s);
        // Whoever opens it by a key or finds it with the search has it back.
        open("projects");
        QTRY_COMPARE(route(), u"projects"_s);
        QVERIFY(prefs->property("projectsPage").toBool());
    }

    void theStartScreenIsChosen()
    {
        open("settings");
        const auto group = page()->property("group");
        page()->setProperty("group", u"look"_s);
        auto *daemon = Daemon::create(nullptr, nullptr);
        const auto style = [&] { return daemon->tweaks().value(u"start_screen"_s).toMap().value(u"style"_s).toString(); };
        QTRY_COMPARE(style(), u"off"_s);
        auto *tile = below(page(), "splash-terminal");
        QVERIFY(tile);
        QMetaObject::invokeMethod(tile, "chosen");
        QTRY_COMPARE(style(), u"terminal"_s);
        // The kernel of this deck does not know about it, so it asks for a
        // trial by itself, and only once.
        auto *box = item("confirm");
        QTRY_VERIFY(box->property("shown").toBool());
        key(Qt::Key_Escape);
        QTRY_VERIFY(!box->property("shown").toBool());
        auto *action = below(page(), "startScreenAction");
        QTRY_VERIFY(action->isVisible());
        QMetaObject::invokeMethod(action, "clicked");
        QTRY_VERIFY(box->property("shown").toBool());
        key(Qt::Key_Escape);
        QTRY_VERIFY(!box->property("shown").toBool());
        // A film of the user goes to the service as plain pictures.
        QTemporaryDir directory;
        const auto film = directory.filePath(u"film.gif"_s);
        if (QProcess::execute(u"ffmpeg"_s, {u"-v"_s, u"error"_s, u"-f"_s, u"lavfi"_s, u"-i"_s, u"testsrc2=size=200x100:rate=12:duration=1"_s, film}) == 0) {
            Film::create(nullptr, nullptr)->make(QUrl::fromLocalFile(film));
            QTRY_COMPARE_WITH_TIMEOUT(style(), u"own"_s, 20000);
            QTRY_VERIFY(box->property("shown").toBool());
            key(Qt::Key_Escape);
            QTRY_VERIFY(!box->property("shown").toBool());
        }
        QMetaObject::invokeMethod(below(page(), "splash-off"), "chosen");
        QTRY_COMPARE(style(), u"off"_s);
        page()->setProperty("group", group);
    }

    void theLoginScreenLooksTheSame()
    {
        auto *daemon = Daemon::create(nullptr, nullptr);
        auto *prefs = Prefs::create(nullptr, nullptr);
        const auto look = [&] { return daemon->settings().value(u"config"_s).toMap().value(u"login"_s).toMap(); };
        QTRY_VERIFY(!look().isEmpty());
        const auto before = prefs->property("background");
        prefs->setProperty("background", u"fjord"_s);
        m_window->setProperty("tellsLogin", true);
        QTRY_COMPARE_WITH_TIMEOUT(look().value(u"scene"_s).toString(), u"fjord"_s, 9000);
        m_window->setProperty("tellsLogin", false);
        prefs->setProperty("background", before);
    }

    void findingsAndSelfTestShareAPage()
    {
        open("selftest");
        QCOMPARE(route(), u"check"_s);
        QCOMPARE(page()->property("part").toString(), u"selftest"_s);
        QTRY_VERIFY(focusOnPage());
        open("start");
        open("check");
        QCOMPARE(page()->property("part").toString(), u"findings"_s);
    }

    void theAiSaysWhatItDoes()
    {
        open("mind");
        auto *mind = Mind::create(nullptr, nullptr);
        QTRY_COMPARE_WITH_TIMEOUT(mind->state(), u"ready"_s, 15000);
        QTRY_VERIFY(!mind->busy());
        auto *status = below(page(), "status");
        QVERIFY(status && status->isVisible());
        const auto name = [status] { return QAccessible::queryAccessibleInterface(status)->text(QAccessible::Name); };
        QStringList seen;
        for (const auto *phase : {"idle", "loading", "opening", "listening", "understanding", "thinking", "speaking"}) {
            status->setProperty("phase", QString::fromLatin1(phase));
            QVERIFY2(!name().startsWith(u','), phase);
            QVERIFY2(!seen.contains(name()), phase);
            seen << name();
        }

        // Another voice, and louder.
        auto *prefs = Prefs::create(nullptr, nullptr);
        const auto installed = [mind] {
            const auto all = mind->voice().value(u"singers"_s).toList();
            return std::ranges::count_if(all, [](const QVariant &one) { return one.toMap().value(u"installed"_s).toBool(); });
        };
        QCOMPARE(installed(), 1);
        QMetaObject::invokeMethod(m_window, "arrangeMind", Q_ARG(QString, u"voice"_s));
        QMetaObject::invokeMethod(below(page(), "fetchChoir"), "clicked");
        QTRY_COMPARE_WITH_TIMEOUT(installed(), 11, 15000);
        QTRY_VERIFY(below(page(), "singer-ben"));
        QMetaObject::invokeMethod(below(page(), "singer-ben"), "clicked");
        QCOMPARE(prefs->property("mindSinger").toString(), u"ben"_s);
        QCOMPARE(mind->singer(), u"ben"_s);
        QTRY_COMPARE_WITH_TIMEOUT(mind->phase(), u"speaking"_s, 5000);
        QTRY_VERIFY(!mind->busy());

        // What it may do is said here, and not next to the diagnosis.
        QMetaObject::invokeMethod(m_window, "arrangeMind", Q_ARG(QString, u"rights"_s));
        auto *daemon = Daemon::create(nullptr, nullptr);
        QMetaObject::invokeMethod(below(page(), "right-read"), "choose");
        QTRY_COMPARE(daemon->assistant().value(u"level"_s).toString(), u"read"_s);
        QMetaObject::invokeMethod(below(page(), "right-ask"), "choose");
        QTRY_COMPARE(daemon->assistant().value(u"level"_s).toString(), u"ask"_s);
        page()->setProperty("arranging", false);
    }

    void theLookChanges()
    {
        auto *prefs = Prefs::create(nullptr, nullptr);
        const auto ground = [this] { return m_window->color().lightnessF(); };
        const auto was = prefs->property("background");
        open("start");
        QVERIFY(ground() < 0.2);
        // Another picture for the bright look, and letters that fit it.
        prefs->setProperty("background", u"daily"_s);
        for (const auto &look : {u"bright"_s, u"dark"_s}) {
            const bool bright = look == u"bright"_s;
            prefs->setProperty("look", look);
            QTRY_COMPARE(ground() > 0.8, bright);
            auto *ink = page()->property("ink").value<QObject *>();
            QVERIFY(ink);
            QCOMPARE(ink->property("text").value<QColor>().lightnessF() < 0.3, bright);
        }
        prefs->setProperty("background", was);
    }

    void questionsLieOnTopOfWhoAsks()
    {
        open("start");
        auto *today = qobject_cast<QQuickItem *>(item("today"));
        QMetaObject::invokeMethod(today, "open");
        auto *pencil = below(today, "placeButton");
        QTRY_VERIFY(pencil->isVisible() && today->opacity() > 0.99);
        const auto all = today->parentItem()->childItems();
        for (const auto *name : {"confirm", "menuBox", "form", "picker", "input", "timeBox", "search"}) {
            QVERIFY2(all.indexOf(qobject_cast<QQuickItem *>(item(name))) > all.indexOf(today), name);
        }
        QTest::mouseClick(m_window, Qt::LeftButton, {}, pencil->mapToScene(QPointF(pencil->width() / 2, pencil->height() / 2)).toPoint());
        QTRY_VERIFY(item("input")->property("shown").toBool());
        QTest::qWait(300);
        // The first only ends the question, the second leads back.
        key(Qt::Key_Escape);
        QVERIFY(!item("input")->property("shown").toBool() && today->property("shown").toBool());
        key(Qt::Key_Escape);
        QTRY_VERIFY(!today->property("shown").toBool());

        // The same question is among the settings.
        open("settings");
        page()->setProperty("group", u"deck"_s);
        QTRY_VERIFY(below(page(), "placeRow"));
        QMetaObject::invokeMethod(below(page(), "placeRow"), "requested");
        QTRY_VERIFY(item("input")->property("shown").toBool());
        key(Qt::Key_Escape);
        open("start");
    }

    void theExchangeSaysWhatKeepsThePhoneOut()
    {
        open("transfer");
        QTRY_VERIFY(page()->property("closed").toBool());
        auto *hurdle = below(page(), "hurdle");
        QTRY_VERIFY(hurdle->isVisible());
        QMetaObject::invokeMethod(below(page(), "remedy"), "clicked");
        QTRY_VERIFY(!page()->property("closed").toBool());
        QTRY_VERIFY(!hurdle->isVisible());
        open("start");
    }

    void buttonsOfAControllerCanBeChanged()
    {
        auto *prefs = Prefs::create(nullptr, nullptr);
        QQmlComponent peephole(&m_engine);
        peephole.setData("import QtQuick\nimport PiDeck\nQtObject { property var maps: ControllerMaps }", QUrl());
        const std::unique_ptr<QObject> view(peephole.create());
        auto *maps = view ? view->property("maps").value<QObject *>() : nullptr;
        QVERIFY(maps);
        const auto wanted = [maps](const QString &program, bool playing) {
            QVariant answer;
            QMetaObject::invokeMethod(maps, "wanted", Q_RETURN_ARG(QVariant, answer), Q_ARG(QString, program), Q_ARG(bool, playing));
            return (answer.canConvert<QJSValue>() ? answer.value<QJSValue>().toVariant() : answer).toMap();
        };
        // Nobody has changed anything: a mouse where there is no game.
        QCOMPARE(wanted(u"Alpha"_s, false).value(u"left"_s).toString(), u"pointer"_s);
        QVERIFY(wanted(u"Alpha"_s, true).isEmpty());
        QVERIFY(wanted(u"something.exe"_s, false).isEmpty());
        QVERIFY(wanted(QString(), false).isEmpty());

        open("settings");
        page()->setProperty("group", u"controller"_s);
        QTRY_VERIFY(below(page(), "gamesMap"));
        QMetaObject::invokeMethod(below(page(), "gamesMap"), "requested");
        auto *box = qobject_cast<QQuickItem *>(item("controllerBox"));
        QTRY_VERIFY(box->property("shown").toBool());
        QMetaObject::invokeMethod(box, "select", Q_ARG(QString, u"south"_s));
        QTRY_VERIFY(below(box, "choose")->isVisible());
        QMetaObject::invokeMethod(below(box, "choose"), "clicked");
        QTRY_VERIFY(item("picker")->property("shown").toBool());
        key(Qt::Key_Escape);
        QVERIFY(!item("picker")->property("shown").toBool() && box->property("shown").toBool());

        // The next key of the keyboard, whatever it usually does.
        QMetaObject::invokeMethod(below(box, "catch"), "clicked");
        QTRY_VERIFY(box->property("catching").toBool());
        QTest::keyClick(m_window, Qt::Key_C, Qt::ControlModifier);
        QTRY_VERIFY(!box->property("catching").toBool());
        QMetaObject::invokeMethod(box, "select", Q_ARG(QString, u"stick-right"_s));
        QMetaObject::invokeMethod(box, "assign", Q_ARG(QString, u"wheel"_s));
        const auto games = wanted(u"something.exe"_s, false);
        QCOMPARE(games.value(u"buttons"_s).toMap().value(u"south"_s).toString(), u"ctrl+c"_s);
        QCOMPARE(games.value(u"right"_s).toString(), u"wheel"_s);
        QCOMPARE(games.value(u"left"_s).toString(), u"same"_s);
        key(Qt::Key_Escape);
        QTRY_VERIFY(!box->property("shown").toBool());

        prefs->setProperty("controllerMouse", false);
        QVERIFY(wanted(u"Alpha"_s, false).isEmpty());
        prefs->setProperty("controllerMouse", true);
        prefs->setProperty("controllerMaps", QString());
        open("start");
    }

    void theSearchHandsOverToTheStore()
    {
        const auto store = Store::create(nullptr, nullptr);
        open("start");
        QMetaObject::invokeMethod(item("search"), "open");
        QTRY_VERIFY(item("search")->property("shown").toBool());
        type("sternw");
        QTest::qWait(300);
        key(Qt::Key_Return);
        QTRY_COMPARE(route(), u"catalog"_s);
        QTest::qWait(600);
        // Still in the field, so that Enter leads to the first one.
        QVERIFY(focus() && focus()->inherits("QQuickTextInput"));
        key(Qt::Key_Return);
        QTest::qWait(200);
        QCOMPARE(store->found().size(), 1);
        key(Qt::Key_Return);
        QTRY_VERIFY(below(page(), "sheet")->property("shown").toBool());
        key(Qt::Key_Escape, 2);
        QTRY_VERIFY(!below(page(), "sheet")->property("shown").toBool());
        open("start");
    }

    void signsAreFoundAndPutIn()
    {
        auto *box = item("signsBox");
        const auto prefs = Prefs::create(nullptr, nullptr);
        open("catalog");
        key(Qt::Key_Slash);
        QTRY_VERIFY(focus() && focus()->inherits("QQuickTextInput"));
        auto *writing = focus();
        type("ab");
        QMetaObject::invokeMethod(box, "open", Q_ARG(int, 0), Q_ARG(QQuickItem *, writing));
        QTRY_VERIFY(box->property("shown").toBool());
        QVERIFY(focus() != writing);
        type("unicorn");
        QTRY_COMPARE(box->property("signs").toList().size(), 1);
        key(Qt::Key_Return);
        QTRY_VERIFY(!box->property("shown").toBool());
        QTRY_COMPARE(writing->property("text").toString(), u"ab🦄"_s);
        QTest::qWait(300);
        QCOMPARE(focus(), writing);
        QCOMPARE(prefs->property("signs").toStringList(), QStringList{u"🦄"_s});

        // The last ones come first, Tab leads to the next group and the arrows
        // from sign to sign.
        QMetaObject::invokeMethod(box, "open", Q_ARG(int, 0), Q_ARG(QQuickItem *, writing));
        QCOMPARE(box->property("group").toString(), u"last"_s);
        key(Qt::Key_Tab);
        QCOMPARE(box->property("group").toString(), u"smileys"_s);
        key(Qt::Key_Down);
        key(Qt::Key_Right);
        QCOMPARE(box->property("at").toInt(), box->property("columns").toInt() + 1);
        key(Qt::Key_Escape);
        QTRY_VERIFY(!box->property("shown").toBool());
        QCOMPARE(writing->property("text").toString(), u"ab🦄"_s);
        prefs->setProperty("signs", QStringList());
        key(Qt::Key_Escape, 2);
        open("start");
    }

    void aPictureIsCutAndDrawnOn()
    {
        const QTemporaryDir directory;
        const auto path = directory.filePath(u"one.png"_s);
        QImage picture(800, 400, QImage::Format_RGB32);
        picture.fill(Qt::black);
        {
            // Lines as fine as writing.
            QPainter painter(&picture);
            for (int x = 400; x < 800; x += 4) {
                painter.fillRect(x, 0, 2, 400, Qt::white);
            }
        }
        QVERIFY(picture.save(path));

        open("start");
        auto *box = item("sketchBox");
        QMetaObject::invokeMethod(box, "open", Q_ARG(QString, path), Q_ARG(int, 0), Q_ARG(QVariant, false));
        auto *sketch = item("sketch");
        QTRY_VERIFY(sketch->property("ready").toBool());
        QTest::qWait(400);
        // Drags in the pixels of the picture.
        const auto drag = [&](QPointF from, QPointF to) {
            auto *view = qobject_cast<QQuickItem *>(sketch);
            const auto size = sketch->property("size").toSizeF();
            const qreal scale = std::min({view->width() / size.width(), view->height() / size.height(), 3.0});
            const QPointF corner((view->width() - size.width() * scale) / 2, (view->height() - size.height() * scale) / 2);
            const auto at = [&](QPointF point) { return view->mapToScene(corner + point * scale).toPoint(); };
            QTest::mousePress(m_window, Qt::LeftButton, {}, at(from));
            QTest::mouseMove(m_window, at((from + to) / 2));
            QTest::mouseMove(m_window, at(to));
            QTest::mouseRelease(m_window, Qt::LeftButton, {}, at(to));
        };
        sketch->setProperty("tool", u"hide"_s);
        drag({500, 100}, {700, 300});
        QTRY_COMPARE(sketch->property("steps").toInt(), 1);
        sketch->setProperty("tool", u"pen"_s);
        sketch->setProperty("ink", QColor(Qt::red));
        drag({100, 200}, {300, 200});
        QTRY_COMPARE(sketch->property("steps").toInt(), 2);
        // A tap cuts nothing off.
        sketch->setProperty("tool", u"cut"_s);
        drag({50, 50}, {52, 52});
        QCOMPARE(sketch->property("steps").toInt(), 2);
        drag({50, 50}, {750, 350});
        QTRY_COMPARE(sketch->property("steps").toInt(), 3);
        const auto cut = sketch->property("size").toSize();
        QVERIFY(qAbs(cut.width() - 700) <= 4 && qAbs(cut.height() - 300) <= 4);
        QMetaObject::invokeMethod(sketch, "undo");
        QCOMPARE(sketch->property("size").toSize(), QSize(800, 400));
        drag({50, 50}, {750, 350});

        QTRY_VERIFY(focusIn(box));
        key(Qt::Key_Return);
        QTRY_VERIFY(!box->property("shown").toBool());
        const QImage saved(path);
        QCOMPARE(saved.size(), cut);
        QVERIFY(saved.pixelColor(150, 150).red() > 200 && saved.pixelColor(150, 150).green() < 60);
        // What has been hidden cannot be told from grey any more.
        for (int x = 480; x < 620; ++x) {
            const int grey = saved.pixelColor(x, 150).red();
            QVERIFY2(grey > 90 && grey < 165, qPrintable(QString::number(grey)));
        }
        QCOMPARE(saved.pixelColor(400, 20).red() % 255, 0);
        QTRY_VERIFY(focusOnPage());

        // A photo of the user stays as it is.
        const auto photo = directory.filePath(u"photo.jpg"_s);
        QVERIFY(picture.save(photo));
        QMetaObject::invokeMethod(box, "open", Q_ARG(QString, photo), Q_ARG(int, 0), Q_ARG(QVariant, true));
        QTRY_VERIFY(sketch->property("ready").toBool());
        QTest::qWait(400);
        drag({50, 50}, {750, 350});
        QTRY_COMPARE(sketch->property("steps").toInt(), 1);
        key(Qt::Key_Return);
        QTRY_VERIFY(!box->property("shown").toBool());
        QCOMPARE(QImage(photo).size(), QSize(800, 400));
        QCOMPARE(QImage(directory.filePath(u"photo-2.png"_s)).size(), cut);
        QTRY_VERIFY(focusOnPage());
    }

    void everythingHasItsRoom()
    {
        QTranslator translator;
        QStringList faults;
        const auto look = [&](const QString &where) {
            QTest::qWait(300);
            QString two = covered();
            // Rows that change places pass each other.
            for (int i = 0; i < 5 && !two.isEmpty(); ++i) {
                QTest::qWait(400);
                two = covered();
            }
            if (!two.isEmpty()) {
                faults << where + u' ' + two;
            }
            // What names and findings need is not up to us.
            if (!QStringList{u"files"_s, u"processes"_s, u"check"_s, u"catalog"_s}.contains(route())) {
                QStringList cut;
                truncated(page(), cut);
                for (const auto &text : std::as_const(cut)) {
                    faults << where + u' ' + route() + u" is cut: "_s + text;
                }
            }
        };
        const auto pages = m_window->property("pages").toMap().keys();
        for (const auto &language : {u"en"_s, u"de"_s}) {
            if (language == "de"_L1) {
                QVERIFY(translator.load(u":/i18n/pideck_de.qm"_s));
                QCoreApplication::installTranslator(&translator);
                m_engine.retranslate();
            }
            for (const auto &name : pages) {
                open(name.toLatin1().constData());
                look(language);
                if (name == "settings"_L1) {
                    const auto groups = page()->property("groups").toList();
                    for (const auto &group : groups) {
                        const auto id = group.toMap().value(u"id"_s).toString();
                        page()->setProperty("group", id);
                        look(language + u' ' + id);
                    }
                }
            }
            const auto poses = m_window->property("poses").toMap();
            for (const auto &pose : poses.keys()) {
                open(poses.value(pose).toString().toLatin1().constData());
                QTest::qWait(1500);
                QMetaObject::invokeMethod(page(), "showForScreenshot", Q_ARG(QString, pose));
                QTest::qWait(900);
                look(language + u' ' + pose);
            }
            Scout::create(nullptr, nullptr)->seek({});
            open("start");
            for (const char *name : {"keysBox", "today", "signsBox"}) {
                auto *box = qobject_cast<QQuickItem *>(item(name));
                if (QLatin1StringView(name) == "signsBox"_L1) {
                    QMetaObject::invokeMethod(box, "open", Q_ARG(int, 0), Q_ARG(QQuickItem *, nullptr));
                } else {
                    QMetaObject::invokeMethod(box, "open");
                }
                QTest::qWait(300);
                QStringList cut;
                truncated(box, cut);
                for (const auto &text : std::as_const(cut)) {
                    faults << language + u' ' + QLatin1StringView(name) + u" is cut: "_s + text;
                }
                key(Qt::Key_Escape);
                QTest::qWait(300);
            }
        }
        QCoreApplication::removeTranslator(&translator);
        m_engine.retranslate();
        QVERIFY2(faults.isEmpty(), qPrintable(faults.join(u'\n')));
        open("start");
    }

    void windowsProgramsNeedAnotherKernel()
    {
        open("windows");
        QTRY_VERIFY(focusOnPage());
        QMetaObject::invokeMethod(below(page(), "kernel"), "clicked");
        QTRY_VERIFY(item("confirm")->property("shown").toBool());
        key(Qt::Key_Escape);
        QTRY_VERIFY(!item("confirm")->property("shown").toBool());
        open("start");
    }

    void everySettingHasItsPlace()
    {
        open("settings");
        const auto groups = page()->property("groups").toList();
        QVERIFY(groups.size() >= 8);
        for (const auto &group : groups) {
            page()->setProperty("group", group.toMap().value(u"id"_s));
            QTest::qWait(60);
            QVERIFY(focusOnPage() || !focus() || focus()->activeFocusOnTab());
        }
    }
};

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QGuiApplication::setApplicationName(u"pideck-shell"_s);
    ShellTest test;
    return QTest::qExec(&test, argc, argv);
}
#include "shell_test.moc"
