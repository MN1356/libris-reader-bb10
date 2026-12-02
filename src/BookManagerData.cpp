#include "BookManager.hpp"
#include "RegexUtil.hpp"
#include "QuoteCardRenderer.hpp"
#include "DailyQuoteUtil.hpp"
#include "miniz.h"
#include <bb/cascades/Application>
#include <bb/multimedia/MediaKeyWatcher>
#include <bb/multimedia/MediaKey>
#include <bb/system/InvokeManager>
#include <bb/system/InvokeRequest>
#include <bb/system/InvokeTargetReply>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSettings>
#include <QSet>
#include <QDebug>
#include <QCoreApplication>
#include <QTime>
#include <QDate>
#include <QDateTime>
#include <QUrl>
#include <QRegExp>
#include <QScriptEngine>
#include <QTextStream>

extern QString escapeJsonString(const QString &str);
extern QStringList variantListToPaths(const QVariantList &filePaths);

// =============================================================================
// HIGHLIGHTS & NOTES IMPLEMENTATION
// =============================================================================

void BookManager::saveHighlights()
{
    m_cachedContentHtml.clear();
    QSettings settings("Libris", "Libris");
    settings.remove("highlights");
    settings.beginWriteArray("highlights");
    for (int i = 0; i < m_allHighlights.size(); ++i) {
        settings.setArrayIndex(i);
        const QVariantMap &hl = m_allHighlights.at(i);
        settings.setValue("id", hl.value("id"));
        settings.setValue("filePath", hl.value("filePath"));
        settings.setValue("bookTitle", hl.value("bookTitle"));
        settings.setValue("chapterIndex", hl.value("chapterIndex"));
        settings.setValue("chapterTitle", hl.value("chapterTitle"));
        settings.setValue("text", hl.value("text"));
        settings.setValue("note", hl.value("note"));
        settings.setValue("color", hl.value("color"));
        settings.setValue("createdAt", hl.value("createdAt"));
        settings.setValue("dateStr", hl.value("dateStr"));
    }
    settings.endArray();
    settings.sync();
    syncToPersistentStorage();
}

void BookManager::loadHighlights()
{
    m_allHighlights.clear();
    QSettings settings("Libris", "Libris");
    int size = settings.beginReadArray("highlights");
    for (int i = 0; i < size; ++i) {
        settings.setArrayIndex(i);
        QVariantMap hl;
        hl["id"] = settings.value("id").toString();
        hl["filePath"] = settings.value("filePath").toString();
        hl["bookTitle"] = settings.value("bookTitle").toString();
        hl["chapterIndex"] = settings.value("chapterIndex").toInt();
        hl["chapterTitle"] = settings.value("chapterTitle").toString();
        hl["text"] = settings.value("text").toString();
        hl["note"] = settings.value("note").toString();
        hl["color"] = settings.value("color", "yellow").toString();
        hl["createdAt"] = settings.value("createdAt").toLongLong();
        hl["dateStr"] = settings.value("dateStr").toString();
        if (!hl["id"].toString().isEmpty() && !hl["text"].toString().isEmpty()) {
            m_allHighlights.append(hl);
        }
    }
    settings.endArray();

    // Fallback: restore from external persistent highlights JSON if sandbox highlights are empty
    if (m_allHighlights.isEmpty()) {
        QFile hlFile(persistentHighlightsPath());
        if (hlFile.exists() && hlFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
            QString content = QString::fromUtf8(hlFile.readAll());
            hlFile.close();
            QScriptEngine engine;
            QScriptValue root = engine.evaluate("(" + content + ")");
            if (root.isArray()) {
                int len = root.property("length").toInt32();
                for (int i = 0; i < len; ++i) {
                    QScriptValue item = root.property(i);
                    QVariantMap hl;
                    hl["id"] = item.property("id").toString();
                    hl["filePath"] = item.property("filePath").toString();
                    hl["bookTitle"] = item.property("bookTitle").toString();
                    hl["chapterIndex"] = item.property("chapterIndex").toInt32();
                    hl["chapterTitle"] = item.property("chapterTitle").toString();
                    hl["text"] = item.property("text").toString();
                    hl["note"] = item.property("note").toString();
                    hl["color"] = item.property("color").toString();
                    if (hl["color"].toString().isEmpty()) hl["color"] = "yellow";
                    hl["createdAt"] = (qlonglong)item.property("createdAt").toNumber();
                    hl["dateStr"] = item.property("dateStr").toString();
                    if (!hl["id"].toString().isEmpty() && !hl["text"].toString().isEmpty()) {
                        m_allHighlights.append(hl);
                    }
                }
            }
        }
    }

    emit highlightsChanged();
}

QString BookManager::addHighlight(const QString &text, const QString &note, const QString &color, int chapter, const QString &chapterTitle)
{
    if (text.trimmed().isEmpty()) return QString();

    int chap = (chapter >= 0) ? chapter : m_currentChapterIndex;
    QString chapTitle = !chapterTitle.isEmpty() ? chapterTitle : currentChapterTitle();
    if (chapTitle.trimmed().isEmpty()) {
        chapTitle = QString(tr("Chương %1")).arg(chap + 1);
    }

    QString hid = QString("hl_%1_%2").arg(QDateTime::currentMSecsSinceEpoch()).arg(qrand() % 1000);
    QString clr = color.isEmpty() ? "yellow" : color;

    QVariantMap hl;
    hl["id"] = hid;
    hl["filePath"] = m_currentFilePath;
    hl["bookTitle"] = m_currentBookTitle.isEmpty() ? QFileInfo(m_currentFilePath).baseName() : m_currentBookTitle;
    hl["chapterIndex"] = chap;
    hl["chapterTitle"] = chapTitle;
    hl["text"] = text.trimmed();
    hl["note"] = note.trimmed();
    hl["color"] = clr;
    hl["createdAt"] = (qlonglong)QDateTime::currentDateTime().toMSecsSinceEpoch();
    hl["dateStr"] = QDateTime::currentDateTime().toString("dd/MM/yyyy hh:mm");

    m_allHighlights.prepend(hl);
    m_lastAddedHighlightId = hid;
    saveHighlights();
    emit highlightsChanged();
    return hid;
}

bool BookManager::updateHighlight(const QString &id, const QString &note, const QString &color)
{
    for (int i = 0; i < m_allHighlights.size(); ++i) {
        if (m_allHighlights[i].value("id").toString() == id) {
            m_allHighlights[i]["note"] = note.trimmed();
            if (!color.isEmpty()) {
                m_allHighlights[i]["color"] = color;
            }
            saveHighlights();
            emit highlightsChanged();
            return true;
        }
    }
    return false;
}

bool BookManager::updateHighlightNote(const QString &id, const QString &note)
{
    return updateHighlight(id, note, QString());
}

bool BookManager::updateHighlightColor(const QString &id, const QString &color)
{
    return updateHighlight(id, getHighlight(id).value("note").toString(), color);
}

bool BookManager::removeHighlight(const QString &id)
{
    for (int i = 0; i < m_allHighlights.size(); ++i) {
        if (m_allHighlights[i].value("id").toString() == id) {
            m_allHighlights.removeAt(i);
            saveHighlights();
            emit highlightsChanged();
            return true;
        }
    }
    return false;
}

void BookManager::clearHighlights(const QString &filePath)
{
    if (filePath.isEmpty()) {
        m_allHighlights.clear();
    } else {
        for (int i = m_allHighlights.size() - 1; i >= 0; --i) {
            if (m_allHighlights[i].value("filePath").toString() == filePath) {
                m_allHighlights.removeAt(i);
            }
        }
    }
    saveHighlights();
    emit highlightsChanged();
}

QVariantMap BookManager::getHighlight(const QString &id) const
{
    for (int i = 0; i < m_allHighlights.size(); ++i) {
        if (m_allHighlights[i].value("id").toString() == id) {
            return m_allHighlights[i];
        }
    }
    return QVariantMap();
}

void BookManager::jumpToHighlight(const QString &id)
{
    QVariantMap hl = getHighlight(id);
    if (hl.isEmpty()) return;

    QString bookPath = hl.value("filePath").toString();
    int targetChapter = hl.value("chapterIndex").toInt();

    m_pendingHighlightId = id;

    bool switchedBook = (bookPath != m_currentFilePath && !bookPath.isEmpty());
    if (switchedBook && !openBook(bookPath)) {
        m_pendingHighlightId.clear();
        return;
    }

    if (isPdf() && (switchedBook ? (m_totalChapters < targetChapter || m_isLoadingBook) : false)) {
        m_pendingHighlightId.clear();
        m_pendingJumpPageAfterPdfOpen = targetChapter;
    } else if (isPdf()) {
        m_pendingHighlightId.clear();
        goToChapter(targetChapter);
    } else if (targetChapter == m_currentChapterIndex) {
        emit requestScrollToHighlight(id);
    } else {
        goToChapter(targetChapter);
    }
}

void BookManager::refreshHighlights()
{
    emit highlightsChanged();
}

QVariantList BookManager::currentBookHighlights() const
{
    QVariantList list;
    if (m_currentFilePath.isEmpty()) return list;
    for (int i = 0; i < m_allHighlights.size(); ++i) {
        if (m_allHighlights[i].value("filePath").toString() == m_currentFilePath) {
            list.append(m_allHighlights[i]);
        }
    }
    return list;
}


QVariantList BookManager::allHighlights() const
{
    QVariantList list;
    for (int i = 0; i < m_allHighlights.size(); ++i) {
        list.append(m_allHighlights[i]);
    }
    return list;
}


int BookManager::currentBookHighlightCount() const
{
    int count = 0;
    if (m_currentFilePath.isEmpty()) return 0;
    for (int i = 0; i < m_allHighlights.size(); ++i) {
        if (m_allHighlights[i].value("filePath").toString() == m_currentFilePath) {
            count++;
        }
    }
    return count;
}

int BookManager::totalHighlightCount() const
{
    return m_allHighlights.size();
}

QString BookManager::getHighlightsJsonForCurrentChapter() const
{
    QString json = "[";
    bool first = true;
    for (int i = 0; i < m_allHighlights.size(); ++i) {
        const QVariantMap &hl = m_allHighlights.at(i);
        if (hl.value("filePath").toString() == m_currentFilePath &&
            hl.value("chapterIndex").toInt() == m_currentChapterIndex) {
            if (!first) json += ",";
            first = false;
            QString idEsc = escapeJsonString(hl.value("id").toString());
            QString textEsc = escapeJsonString(hl.value("text").toString());
            QString colorEsc = escapeJsonString(hl.value("color").toString());
            QString noteEsc = escapeJsonString(hl.value("note").toString());
            idEsc.replace("</script", "<\\/script", Qt::CaseInsensitive);
            textEsc.replace("</script", "<\\/script", Qt::CaseInsensitive);
            colorEsc.replace("</script", "<\\/script", Qt::CaseInsensitive);
            noteEsc.replace("</script", "<\\/script", Qt::CaseInsensitive);
            json += QString("{\"id\":\"%1\",\"text\":\"%2\",\"color\":\"%3\",\"note\":\"%4\"}")
                    .arg(idEsc, textEsc, colorEsc, noteEsc);
        }
    }
    json += "]";
    return json;
}

// =============================================================================
// BOOKMARK FUNCTIONS
// =============================================================================

void BookManager::saveBookmarks()
{
    QSettings settings("Libris", "Libris");
    settings.remove("bookmarks");
    settings.beginWriteArray("bookmarks");
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        settings.setArrayIndex(i);
        const QVariantMap &bm = m_allBookmarks.at(i);
        settings.setValue("id", bm.value("id"));
        settings.setValue("filePath", bm.value("filePath"));
        settings.setValue("bookTitle", bm.value("bookTitle"));
        settings.setValue("chapterIndex", bm.value("chapterIndex"));
        settings.setValue("chapterTitle", bm.value("chapterTitle"));
        settings.setValue("progress", bm.value("progress"));
        settings.setValue("snippet", bm.value("snippet"));
        settings.setValue("note", bm.value("note"));
        settings.setValue("createdAt", bm.value("createdAt"));
        settings.setValue("dateStr", bm.value("dateStr"));
    }
    settings.endArray();
    settings.sync();
    syncToPersistentStorage();
}

void BookManager::loadBookmarks()
{
    m_allBookmarks.clear();
    QSettings settings("Libris", "Libris");
    int size = settings.beginReadArray("bookmarks");
    for (int i = 0; i < size; ++i) {
        settings.setArrayIndex(i);
        QVariantMap bm;
        bm["id"] = settings.value("id").toString();
        bm["filePath"] = settings.value("filePath").toString();
        bm["bookTitle"] = settings.value("bookTitle").toString();
        bm["chapterIndex"] = settings.value("chapterIndex").toInt();
        bm["chapterTitle"] = settings.value("chapterTitle").toString();
        bm["progress"] = settings.value("progress").toInt();
        bm["snippet"] = settings.value("snippet").toString();
        bm["note"] = settings.value("note").toString();
        bm["createdAt"] = settings.value("createdAt").toLongLong();
        bm["dateStr"] = settings.value("dateStr").toString();
        if (!bm["id"].toString().isEmpty() && !bm["filePath"].toString().isEmpty()) {
            m_allBookmarks.append(bm);
        }
    }
    settings.endArray();

    // Fallback: restore from external persistent bookmarks JSON if sandbox is empty
    if (m_allBookmarks.isEmpty()) {
        QFile bmFile(persistentBookmarksPath());
        if (bmFile.exists() && bmFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
            QString content = QString::fromUtf8(bmFile.readAll());
            bmFile.close();
            QScriptEngine engine;
            QScriptValue root = engine.evaluate("(" + content + ")");
            if (root.isArray()) {
                int len = root.property("length").toInt32();
                for (int i = 0; i < len; ++i) {
                    QScriptValue item = root.property(i);
                    QVariantMap bm;
                    bm["id"] = item.property("id").toString();
                    bm["filePath"] = item.property("filePath").toString();
                    bm["bookTitle"] = item.property("bookTitle").toString();
                    bm["chapterIndex"] = item.property("chapterIndex").toInt32();
                    bm["chapterTitle"] = item.property("chapterTitle").toString();
                    bm["progress"] = item.property("progress").toInt32();
                    bm["snippet"] = item.property("snippet").toString();
                    bm["note"] = item.property("note").toString();
                    bm["createdAt"] = (qlonglong)item.property("createdAt").toNumber();
                    bm["dateStr"] = item.property("dateStr").toString();
                    if (!bm["id"].toString().isEmpty() && !bm["filePath"].toString().isEmpty()) {
                        m_allBookmarks.append(bm);
                    }
                }
            }
        }
    }

    emit bookmarksChanged();
}

QString BookManager::addBookmark(int chapter, const QString &chapterTitle, const QString &snippet, const QString &note)
{
    if (m_currentFilePath.isEmpty()) return QString();

    int chap = (chapter >= 0) ? chapter : m_currentChapterIndex;
    QString chapTitle = !chapterTitle.isEmpty() ? chapterTitle : currentChapterTitle();
    if (chapTitle.trimmed().isEmpty()) {
        chapTitle = isPdf() ? QString(tr("Trang %1")).arg(chap) : QString(tr("Chương %1")).arg(chap + 1);
    }

    // Check if bookmark already exists for this file and chapter
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        if (m_allBookmarks[i].value("filePath").toString() == m_currentFilePath &&
            m_allBookmarks[i].value("chapterIndex").toInt() == chap) {
            return m_allBookmarks[i].value("id").toString();
        }
    }

    QString bmid = QString("bm_%1_%2").arg(QDateTime::currentMSecsSinceEpoch()).arg(qrand() % 1000);

    QString snip = snippet;
    if (snip.isEmpty()) {
        if (isPdf()) {
            snip = m_currentPdfText.trimmed().left(140);
        } else {
            QString raw = currentContent();
            raw.remove(minimalRx("<style[^>]*>[\\s\\S]*</style>", Qt::CaseInsensitive));
            raw.remove(minimalRx("<script[^>]*>[\\s\\S]*</script>", Qt::CaseInsensitive));
            raw.remove(minimalRx("<!--[\\s\\S]*-->"));
            QRegExp tagRx("<[^>]*>");
            raw.remove(tagRx);
            raw.replace("&nbsp;", " ").replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"");
            raw = raw.simplified();
            snip = raw.left(140);
        }
    }

    QVariantMap bm;
    bm["id"] = bmid;
    bm["filePath"] = m_currentFilePath;
    bm["bookTitle"] = m_currentBookTitle.isEmpty() ? QFileInfo(m_currentFilePath).baseName() : m_currentBookTitle;
    bm["chapterIndex"] = chap;
    bm["chapterTitle"] = chapTitle;
    bm["progress"] = readingProgress();
    bm["snippet"] = snip;
    bm["note"] = note.trimmed();
    bm["createdAt"] = (qlonglong)QDateTime::currentDateTime().toMSecsSinceEpoch();
    bm["dateStr"] = QDateTime::currentDateTime().toString("dd/MM/yyyy hh:mm");

    m_allBookmarks.prepend(bm);
    saveBookmarks();
    emit bookmarksChanged();
    return bmid;
}

bool BookManager::removeBookmark(const QString &id)
{
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        if (m_allBookmarks[i].value("id").toString() == id) {
            m_allBookmarks.removeAt(i);
            saveBookmarks();
            emit bookmarksChanged();
            return true;
        }
    }
    return false;
}

bool BookManager::removeBookmarkAtChapter(const QString &filePath, int chapter)
{
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        if (m_allBookmarks[i].value("filePath").toString() == filePath &&
            m_allBookmarks[i].value("chapterIndex").toInt() == chapter) {
            m_allBookmarks.removeAt(i);
            saveBookmarks();
            emit bookmarksChanged();
            return true;
        }
    }
    return false;
}

bool BookManager::toggleBookmarkCurrentPosition()
{
    if (m_currentFilePath.isEmpty()) return false;

    int chap = m_currentChapterIndex;
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        if (m_allBookmarks[i].value("filePath").toString() == m_currentFilePath &&
            m_allBookmarks[i].value("chapterIndex").toInt() == chap) {
            m_allBookmarks.removeAt(i);
            saveBookmarks();
            emit bookmarksChanged();
            return false; // Removed
        }
    }

    addBookmark(chap);
    return true; // Added
}

bool BookManager::isBookmark(const QString &filePath, int chapter) const
{
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        if (m_allBookmarks[i].value("filePath").toString() == filePath &&
            m_allBookmarks[i].value("chapterIndex").toInt() == chapter) {
            return true;
        }
    }
    return false;
}

bool BookManager::isCurrentChapterBookmarked() const
{
    if (m_currentFilePath.isEmpty()) return false;
    return isBookmark(m_currentFilePath, m_currentChapterIndex);
}

void BookManager::jumpToBookmark(const QString &id)
{
    QVariantMap bm = getBookmark(id);
    if (bm.isEmpty()) return;

    QString bookPath = bm.value("filePath").toString();
    int targetChapter = bm.value("chapterIndex").toInt();

    bool switchedBook = (bookPath != m_currentFilePath && !bookPath.isEmpty());
    if (switchedBook && !openBook(bookPath)) {
        return;
    }

    if (switchedBook && isPdf() && (m_totalChapters < targetChapter || m_isLoadingBook)) {
        m_pendingJumpPageAfterPdfOpen = targetChapter;
    } else {
        goToChapter(targetChapter);
    }
}

void BookManager::clearBookmarks(const QString &filePath)
{
    if (filePath.isEmpty()) {
        m_allBookmarks.clear();
    } else {
        for (int i = m_allBookmarks.size() - 1; i >= 0; --i) {
            if (m_allBookmarks[i].value("filePath").toString() == filePath) {
                m_allBookmarks.removeAt(i);
            }
        }
    }
    saveBookmarks();
    emit bookmarksChanged();
}

QVariantMap BookManager::getBookmark(const QString &id) const
{
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        if (m_allBookmarks[i].value("id").toString() == id) {
            return m_allBookmarks[i];
        }
    }
    return QVariantMap();
}

bool BookManager::updateBookmarkNote(const QString &id, const QString &note)
{
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        if (m_allBookmarks[i].value("id").toString() == id) {
            m_allBookmarks[i]["note"] = note.trimmed();
            saveBookmarks();
            emit bookmarksChanged();
            return true;
        }
    }
    return false;
}

void BookManager::refreshBookmarks()
{
    emit bookmarksChanged();
}

QVariantList BookManager::currentBookBookmarks() const
{
    QVariantList list;
    if (m_currentFilePath.isEmpty()) return list;

    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        if (m_allBookmarks[i].value("filePath").toString() == m_currentFilePath) {
            list.append(m_allBookmarks[i]);
        }
    }
    return list;
}

QVariantList BookManager::allBookmarks() const
{
    QVariantList list;
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        list.append(m_allBookmarks[i]);
    }
    return list;
}

int BookManager::currentBookBookmarkCount() const
{
    int count = 0;
    if (m_currentFilePath.isEmpty()) return 0;
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        if (m_allBookmarks[i].value("filePath").toString() == m_currentFilePath) {
            count++;
        }
    }
    return count;
}

int BookManager::totalBookmarkCount() const
{
    return m_allBookmarks.size();
}

QString BookManager::persistentBookmarksPath() const
{
    return persistentDataDir() + "/libris_bookmarks.json";
}

// =============================================================================
// REMOTE DIAGNOSTIC & SENDLOG SYSTEM
// =============================================================================

bool BookManager::isSendingLog() const
{
    return m_isSendingLog;
}

QString BookManager::lastLogStatus() const
{
    return m_lastLogStatus;
}

QString BookManager::devServerIp() const
{
    return m_devServerIp;
}

void BookManager::setDevServerIp(const QString &ip)
{
    QString clean = ip.trimmed();
    if (!clean.isEmpty() && m_devServerIp != clean) {
        m_devServerIp = clean;
        saveSettings();
        emit devServerIpChanged();
    }
}

void BookManager::sendLog(const QString &targetIp)
{
    Q_UNUSED(targetIp);
    qDebug() << "[BookManager::sendLog] Send log feature disabled.";
}

bool BookManager::sendBugReportEmail(const QString &category, const QString &subject, const QString &description, bool includeLog)
{
    QString catClean = category.trimmed();
    if (catClean.isEmpty()) catClean = "Bug";
    QString subjClean = subject.trimmed();
    if (subjClean.isEmpty()) subjClean = "Bug Report";

    QString fullSubject = QString("[Libris v%1 Build %2][%3] %4")
                              .arg(appVersion())
                              .arg(buildNumber())
                              .arg(catClean)
                              .arg(subjClean);

    QString fullBody;
    QString descClean = description.trimmed();
    if (!descClean.isEmpty()) {
        fullBody += descClean + "\n\n";
    }
    fullBody += "--- Device & App Info ---\n";
    fullBody += QString("App: Libris v%1 (Build %2)\n").arg(appVersion()).arg(buildNumber());
    fullBody += QString("Screen: %1x%2 | Theme: %3 | Lang: %4\n")
                    .arg(m_screenWidth).arg(m_screenHeight).arg(m_appTheme).arg(m_language);
    if (!m_currentFormat.isEmpty()) {
        fullBody += QString("Current Format: %1\n").arg(m_currentFormat);
    }

    if (includeLog) {
        QStringList logCandidates;
        logCandidates << "/accounts/1000/shared/documents/libris.log" << (QDir::homePath() + "/data/libris.log");
        QString logTail;
        for (int i = 0; i < logCandidates.size(); ++i) {
            QFile f(logCandidates.at(i));
            if (f.exists() && f.open(QIODevice::ReadOnly | QIODevice::Text)) {
                qint64 sz = f.size();
                if (sz > 4096) {
                    f.seek(sz - 4096);
                }
                QString raw = QString::fromUtf8(f.readAll());
                f.close();
                QStringList lines = raw.split('\n');
                if (lines.size() > 60) {
                    lines = lines.mid(lines.size() - 60);
                }
                logTail = lines.join("\n").trimmed();
                if (!logTail.isEmpty()) break;
            }
        }
        if (!logTail.isEmpty()) {
            fullBody += "\n--- Technical Log (Optional) ---\n" + logTail;
        }
    }

    if (fullBody.length() > 6000) {
        fullBody = fullBody.left(6000) + "\n...[truncated]";
    }

    QString mailto = QString("mailto:nhatlm0910@gmail.com?subject=%1&body=%2")
                         .arg(QString::fromUtf8(QUrl::toPercentEncoding(fullSubject)))
                         .arg(QString::fromUtf8(QUrl::toPercentEncoding(fullBody)));

    bb::system::InvokeManager invokeManager;
    bb::system::InvokeRequest request;
    request.setTarget("sys.pim.uib.email.hybridcomposer");
    request.setAction("bb.action.SENDEMAIL");
    request.setUri(QUrl::fromEncoded(mailto.toUtf8()));
    bb::system::InvokeTargetReply *reply = invokeManager.invoke(request);
    return (reply != NULL);
}

// =============================================================================
// PERSISTENT SHARED STORAGE (SURVIVES APP REINSTALLATION)
// =============================================================================

QString BookManager::persistentDataDir() const
{
    QString baseDir;
    if (QDir("/accounts/1000/shared/documents").exists() || QDir("/accounts/1000/shared").exists()) {
        baseDir = "/accounts/1000/shared/documents/Libris";
    } else {
        baseDir = QDir::homePath() + "/.libris";
    }
    QDir dir(baseDir);
    if (!dir.exists()) {
        dir.mkpath(".");
    }
    return baseDir;
}

QString BookManager::persistentDataFilePath() const
{
    return persistentDataDir() + "/libris_userdata.ini";
}

QString BookManager::persistentJsonFilePath() const
{
    return persistentDataDir() + "/libris_userdata.json";
}

QString BookManager::persistentHighlightsPath() const
{
    return persistentDataDir() + "/libris_highlights.json";
}

QString BookManager::persistentStorageStatus() const
{
    if (m_persistentStorageStatus.isEmpty()) {
        return tr("Bộ nhớ ngoài sẵn sàng: ") + persistentDataDir();
    }
    return m_persistentStorageStatus;
}

void BookManager::schedulePersistentSync()
{
    m_persistSyncTimer.start(3000);
}

void BookManager::onPersistentSyncTimeout()
{
    if (!m_suppressPersistentSync) {
        syncToPersistentStorage();
    }
}

void BookManager::syncToPersistentStorage()
{
    static bool s_isSyncing = false;
    if (s_isSyncing) return;
    s_isSyncing = true;

    QString dirPath = persistentDataDir();
    QDir().mkpath(dirPath);

    QSettings settings("Libris", "Libris");
    QString iniPath = persistentDataFilePath();
    QSettings persistentSettings(iniPath, QSettings::IniFormat);
    persistentSettings.clear();

    QStringList allKeys = settings.allKeys();
    QHash<QString, QVariant> kv;
    kv.reserve(allKeys.size());
    foreach (const QString &k, allKeys) {
        QVariant val = settings.value(k);
        kv.insert(k, val);
        persistentSettings.setValue(k, val);
    }
    persistentSettings.setValue("meta/lastSyncTime", (qlonglong)QDateTime::currentDateTime().toMSecsSinceEpoch());
    persistentSettings.setValue("meta/syncTimestamp", QDateTime::currentDateTime().toString(Qt::ISODate));
    persistentSettings.setValue("meta/appVersion", "2.0.0");
    persistentSettings.sync();

    // Export libris_userdata.json (atomic write via .tmp + rename)
    QString jsonPath = persistentJsonFilePath();
    QString jsonTmpPath = jsonPath + ".tmp";
    QFile jsonFile(jsonTmpPath);
    if (jsonFile.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        QTextStream out(&jsonFile);
        out.setCodec("UTF-8");

        out << "{\n";
        out << "  \"app\": \"Libris\",\n";
        out << "  \"version\": \"2.0.0\",\n";
        out << "  \"lastSync\": \"" << QDateTime::currentDateTime().toString(Qt::ISODate) << "\",\n";

        // lastBook
        out << "  \"lastBook\": {\n";
        out << "    \"filePath\": \"" << escapeJsonString(m_lastBookPath) << "\",\n";
        out << "    \"title\": \"" << escapeJsonString(m_lastBookTitle) << "\",\n";
        out << "    \"author\": \"" << escapeJsonString(m_lastBookAuthor) << "\",\n";
        out << "    \"cover\": \"" << escapeJsonString(m_lastBookCover) << "\",\n";
        out << "    \"format\": \"" << escapeJsonString(m_lastBookFormat) << "\",\n";
        out << "    \"progress\": " << m_lastBookProgress << "\n";
        out << "  },\n";

        // readingStatistics
        out << "  \"readingStatistics\": {\n";
        out << "    \"totalReadingSeconds\": " << m_totalReadingSeconds << ",\n";
        out << "    \"todayReadingSeconds\": " << m_todayReadingSeconds << ",\n";
        out << "    \"todayDate\": \"" << escapeJsonString(m_todayDate) << "\"\n";
        out << "  },\n";

        // reading progress & books
        out << "  \"books\": [\n";
        QSet<QString> bookPaths;
        foreach (const QString &k, allKeys) {
            if (k.startsWith("progressPct/")) {
                bookPaths.insert(k.mid(12));
            } else if (k.startsWith("progress/")) {
                bookPaths.insert(k.mid(9));
            } else if (k.startsWith("lastReadTime/")) {
                bookPaths.insert(k.mid(13));
            }
        }
        if (!m_lastBookPath.isEmpty()) bookPaths.insert(m_lastBookPath);
        if (!m_currentFilePath.isEmpty()) bookPaths.insert(m_currentFilePath);

        QList<QString> pathList = bookPaths.toList();
        bool firstBook = true;
        for (int i = 0; i < pathList.size(); ++i) {
            const QString &p = pathList.at(i);
            if (p.isEmpty()) continue;
            if (!firstBook) out << ",\n";
            firstBook = false;

            int pct = kv.value(QString("progressPct/%1").arg(p), 0).toInt();
            int chap = kv.value(QString("progress/%1").arg(p), 0).toInt();
            int page = kv.value(QString("pageInChapter/%1").arg(p), 1).toInt();
            int totPages = kv.value(QString("totalPagesInChapter/%1").arg(p), 1).toInt();
            int scroll = kv.value(QString("scrollPos/%1").arg(p), 0).toInt();
            qlonglong lastRead = kv.value(QString("lastReadTime/%1").arg(p), 0).toLongLong();
            bool isFav = kv.value(QString("favorites/%1").arg(p), false).toBool();
            bool isRList = kv.value(QString("readingList/%1").arg(p), false).toBool();
            bool isComp = (pct >= 100);

            out << "    {\n";
            out << "      \"filePath\": \"" << escapeJsonString(p) << "\",\n";
            out << "      \"progress\": " << pct << ",\n";
            out << "      \"chapterIndex\": " << chap << ",\n";
            out << "      \"pageInChapter\": " << page << ",\n";
            out << "      \"totalPagesInChapter\": " << totPages << ",\n";
            out << "      \"scrollPos\": " << scroll << ",\n";
            out << "      \"lastReadTime\": " << lastRead << ",\n";
            out << "      \"isFavorite\": " << (isFav ? "true" : "false") << ",\n";
            out << "      \"isReadingList\": " << (isRList ? "true" : "false") << ",\n";
            out << "      \"isCompleted\": " << (isComp ? "true" : "false") << "\n";
            out << "    }";
        }
        out << "\n  ],\n";

        // highlights
        out << "  \"highlights\": [\n";
        for (int i = 0; i < m_allHighlights.size(); ++i) {
            const QVariantMap &hl = m_allHighlights.at(i);
            if (i > 0) out << ",\n";
            out << "    {\n";
            out << "      \"id\": \"" << escapeJsonString(hl.value("id").toString()) << "\",\n";
            out << "      \"filePath\": \"" << escapeJsonString(hl.value("filePath").toString()) << "\",\n";
            out << "      \"bookTitle\": \"" << escapeJsonString(hl.value("bookTitle").toString()) << "\",\n";
            out << "      \"chapterIndex\": " << hl.value("chapterIndex").toInt() << ",\n";
            out << "      \"chapterTitle\": \"" << escapeJsonString(hl.value("chapterTitle").toString()) << "\",\n";
            out << "      \"text\": \"" << escapeJsonString(hl.value("text").toString()) << "\",\n";
            out << "      \"note\": \"" << escapeJsonString(hl.value("note").toString()) << "\",\n";
            out << "      \"color\": \"" << escapeJsonString(hl.value("color", "yellow").toString()) << "\",\n";
            out << "      \"createdAt\": " << hl.value("createdAt").toLongLong() << ",\n";
            out << "      \"dateStr\": \"" << escapeJsonString(hl.value("dateStr").toString()) << "\"\n";
            out << "    }";
        }
        out << "\n  ],\n";

        // bookmarks
        out << "  \"bookmarks\": [\n";
        for (int i = 0; i < m_allBookmarks.size(); ++i) {
            const QVariantMap &bm = m_allBookmarks.at(i);
            if (i > 0) out << ",\n";
            out << "    {\n";
            out << "      \"id\": \"" << escapeJsonString(bm.value("id").toString()) << "\",\n";
            out << "      \"filePath\": \"" << escapeJsonString(bm.value("filePath").toString()) << "\",\n";
            out << "      \"bookTitle\": \"" << escapeJsonString(bm.value("bookTitle").toString()) << "\",\n";
            out << "      \"chapterIndex\": " << bm.value("chapterIndex").toInt() << ",\n";
            out << "      \"chapterTitle\": \"" << escapeJsonString(bm.value("chapterTitle").toString()) << "\",\n";
            out << "      \"progress\": " << bm.value("progress").toInt() << ",\n";
            out << "      \"snippet\": \"" << escapeJsonString(bm.value("snippet").toString()) << "\",\n";
            out << "      \"note\": \"" << escapeJsonString(bm.value("note").toString()) << "\",\n";
            out << "      \"createdAt\": " << bm.value("createdAt").toLongLong() << ",\n";
            out << "      \"dateStr\": \"" << escapeJsonString(bm.value("dateStr").toString()) << "\"\n";
            out << "    }";
        }
        out << "\n  ]\n";
        out << "}\n";
        out.flush();
        jsonFile.close();
        QFile::remove(jsonPath);
        QFile::rename(jsonTmpPath, jsonPath);
    }

    // Export libris_highlights.json (atomic write via .tmp + rename)
    QString hlPath = persistentHighlightsPath();
    QString hlTmpPath = hlPath + ".tmp";
    QFile hlFile(hlTmpPath);
    if (hlFile.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        QTextStream out(&hlFile);
        out.setCodec("UTF-8");
        out << "[\n";
        for (int i = 0; i < m_allHighlights.size(); ++i) {
            const QVariantMap &hl = m_allHighlights.at(i);
            if (i > 0) out << ",\n";
            out << "  {\n";
            out << "    \"id\": \"" << escapeJsonString(hl.value("id").toString()) << "\",\n";
            out << "    \"filePath\": \"" << escapeJsonString(hl.value("filePath").toString()) << "\",\n";
            out << "    \"bookTitle\": \"" << escapeJsonString(hl.value("bookTitle").toString()) << "\",\n";
            out << "    \"chapterIndex\": " << hl.value("chapterIndex").toInt() << ",\n";
            out << "    \"chapterTitle\": \"" << escapeJsonString(hl.value("chapterTitle").toString()) << "\",\n";
            out << "    \"text\": \"" << escapeJsonString(hl.value("text").toString()) << "\",\n";
            out << "    \"note\": \"" << escapeJsonString(hl.value("note").toString()) << "\",\n";
            out << "    \"color\": \"" << escapeJsonString(hl.value("color", "yellow").toString()) << "\",\n";
            out << "    \"createdAt\": " << hl.value("createdAt").toLongLong() << ",\n";
            out << "    \"dateStr\": \"" << escapeJsonString(hl.value("dateStr").toString()) << "\"\n";
            out << "  }";
        }
        out << "\n]\n";
        out.flush();
        hlFile.close();
        QFile::remove(hlPath);
        QFile::rename(hlTmpPath, hlPath);
    }

    // Export libris_bookmarks.json (atomic write via .tmp + rename)
    QString bmPath = persistentBookmarksPath();
    QString bmTmpPath = bmPath + ".tmp";
    QFile bmFile(bmTmpPath);
    if (bmFile.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        QTextStream out(&bmFile);
        out.setCodec("UTF-8");
        out << "[\n";
        for (int i = 0; i < m_allBookmarks.size(); ++i) {
            const QVariantMap &bm = m_allBookmarks.at(i);
            if (i > 0) out << ",\n";
            out << "  {\n";
            out << "    \"id\": \"" << escapeJsonString(bm.value("id").toString()) << "\",\n";
            out << "    \"filePath\": \"" << escapeJsonString(bm.value("filePath").toString()) << "\",\n";
            out << "    \"bookTitle\": \"" << escapeJsonString(bm.value("bookTitle").toString()) << "\",\n";
            out << "    \"chapterIndex\": " << bm.value("chapterIndex").toInt() << ",\n";
            out << "    \"chapterTitle\": \"" << escapeJsonString(bm.value("chapterTitle").toString()) << "\",\n";
            out << "    \"progress\": " << bm.value("progress").toInt() << ",\n";
            out << "    \"snippet\": \"" << escapeJsonString(bm.value("snippet").toString()) << "\",\n";
            out << "    \"note\": \"" << escapeJsonString(bm.value("note").toString()) << "\",\n";
            out << "    \"createdAt\": " << bm.value("createdAt").toLongLong() << ",\n";
            out << "    \"dateStr\": \"" << escapeJsonString(bm.value("dateStr").toString()) << "\"\n";
            out << "  }";
        }
        out << "\n]\n";
        out.flush();
        bmFile.close();
        QFile::remove(bmPath);
        QFile::rename(bmTmpPath, bmPath);
    }

    m_persistentStorageStatus = tr("Đã đồng bộ dữ liệu vào ") + dirPath;
    emit persistentStorageStatusChanged();

    s_isSyncing = false;
}

void BookManager::restoreFromPersistentStorage()
{
    restoreFromPersistentStorageInternal(true, true);
}

void BookManager::restoreFromPersistentStorageInternal(bool forceOverwrite, bool reloadState)
{
    QString iniPath = persistentDataFilePath();
    QString jsonPath = persistentJsonFilePath();
    QFileInfo iniFi(iniPath);
    QFileInfo jsonFi(jsonPath);

    QSettings settings("Libris", "Libris");
    bool isSandboxEmpty = settings.allKeys().isEmpty() || !settings.contains("stats/totalReadingSeconds");

    if (iniFi.exists()) {
        QSettings persistentSettings(iniPath, QSettings::IniFormat);
        QStringList pKeys = persistentSettings.allKeys();
        if (!pKeys.isEmpty()) {
            if (forceOverwrite || isSandboxEmpty) {
                qDebug() << "[BookManager] Restoring settings from persistent INI:" << iniPath << "(Keys count:" << pKeys.size() << ", forceOverwrite:" << forceOverwrite << ")";
                foreach (const QString &k, pKeys) {
                    if (k == "meta/lastSyncTime" || k == "meta/syncTimestamp" || k == "meta/appVersion") continue;
                    settings.setValue(k, persistentSettings.value(k));
                }
                settings.sync();
                m_persistentStorageStatus = tr("Đã khôi phục toàn bộ dữ liệu từ bộ nhớ ngoài.");
            } else {
                int restoredCount = 0;
                foreach (const QString &k, pKeys) {
                    if (k == "meta/lastSyncTime" || k == "meta/syncTimestamp" || k == "meta/appVersion") continue;
                    if (!settings.contains(k)) {
                        settings.setValue(k, persistentSettings.value(k));
                        restoredCount++;
                    } else if (k.startsWith("lastReadTime/")) {
                        qlonglong sandTime = settings.value(k, 0).toLongLong();
                        qlonglong persTime = persistentSettings.value(k, 0).toLongLong();
                        if (persTime > sandTime) {
                            QString bookPath = k.mid(13);
                            settings.setValue(k, persTime);
                            if (persistentSettings.contains("progress/" + bookPath))
                                settings.setValue("progress/" + bookPath, persistentSettings.value("progress/" + bookPath));
                            if (persistentSettings.contains("progressPct/" + bookPath))
                                settings.setValue("progressPct/" + bookPath, persistentSettings.value("progressPct/" + bookPath));
                            if (persistentSettings.contains("pageInChapter/" + bookPath))
                                settings.setValue("pageInChapter/" + bookPath, persistentSettings.value("pageInChapter/" + bookPath));
                            if (persistentSettings.contains("scrollPos/" + bookPath))
                                settings.setValue("scrollPos/" + bookPath, persistentSettings.value("scrollPos/" + bookPath));
                            if (persistentSettings.contains("completed/" + bookPath))
                                settings.setValue("completed/" + bookPath, persistentSettings.value("completed/" + bookPath));
                            if (persistentSettings.contains("opened/" + bookPath))
                                settings.setValue("opened/" + bookPath, persistentSettings.value("opened/" + bookPath));
                            restoredCount++;
                        }
                    }
                }
                if (restoredCount > 0) {
                    settings.sync();
                    qDebug() << "[BookManager] Merged" << restoredCount << "keys from persistent storage.";
                }
                m_persistentStorageStatus = tr("Dữ liệu đã được đồng bộ với bộ nhớ ngoài.");
            }
        }
    } else if (jsonFi.exists() && (forceOverwrite || isSandboxEmpty)) {
        qDebug() << "[BookManager] Persistent INI missing, restoring from JSON fallback:" << jsonPath;
        QFile jFile(jsonPath);
        if (jFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
            QString content = QString::fromUtf8(jFile.readAll());
            jFile.close();
            QScriptEngine engine;
            QScriptValue root = engine.evaluate("(" + content + ")");
            if (root.isObject()) {
                QScriptValue lb = root.property("lastBook");
                if (lb.isObject()) {
                    QString lbPath = lb.property("filePath").toString();
                    if (!lbPath.isEmpty()) {
                        settings.setValue("lastBook/filePath", lbPath);
                        settings.setValue("lastBook/title", lb.property("title").toString());
                        settings.setValue("lastBook/author", lb.property("author").toString());
                        settings.setValue("lastBook/cover", lb.property("cover").toString());
                        settings.setValue("lastBook/format", lb.property("format").toString());
                        settings.setValue("lastBook/progress", lb.property("progress").toInt32());
                    }
                }
                QScriptValue st = root.property("readingStatistics");
                if (st.isObject()) {
                    settings.setValue("stats/totalReadingSeconds", st.property("totalReadingSeconds").toInt32());
                    settings.setValue("stats/todayReadingSeconds", st.property("todayReadingSeconds").toInt32());
                    settings.setValue("stats/todayDate", st.property("todayDate").toString());
                }
                QScriptValue booksVal = root.property("books");
                if (booksVal.isArray()) {
                    int bLen = booksVal.property("length").toInt32();
                    for (int i = 0; i < bLen; ++i) {
                        QScriptValue b = booksVal.property(i);
                        QString bPath = b.property("filePath").toString();
                        if (!bPath.isEmpty()) {
                            settings.setValue(QString("progress/%1").arg(bPath), b.property("chapterIndex").toInt32());
                            settings.setValue(QString("pageInChapter/%1").arg(bPath), b.property("pageInChapter").toInt32());
                            settings.setValue(QString("totalPagesInChapter/%1").arg(bPath), b.property("totalPagesInChapter").toInt32());
                            settings.setValue(QString("scrollPos/%1").arg(bPath), b.property("scrollPos").toInt32());
                            settings.setValue(QString("progressPct/%1").arg(bPath), b.property("progress").toInt32());
                            settings.setValue(QString("lastReadTime/%1").arg(bPath), (qlonglong)b.property("lastReadTime").toNumber());
                            if (b.property("isFavorite").toBool()) settings.setValue(QString("favorites/%1").arg(bPath), true);
                            if (b.property("isReadingList").toBool()) settings.setValue(QString("readingList/%1").arg(bPath), true);
                            if (b.property("isCompleted").toBool()) settings.setValue(QString("completed/%1").arg(bPath), true);
                        }
                    }
                }
                settings.sync();
                m_persistentStorageStatus = tr("Đã khôi phục dữ liệu từ tệp JSON.");
            }
        }
    } else {
        m_persistentStorageStatus = tr("Bộ nhớ ngoài sẵn sàng: ") + persistentDataDir();
    }

    if (reloadState) {
        loadSettingsFromQSettings(settings);
        loadLibraryCache();
        reconcileLibraryWithSettings(settings);
        loadHighlights();
        loadBookmarks();
        applyFilterAndSort();
        updateReadingHistoryModel();
        refreshStats();

        emit highlightsChanged();
        emit bookmarksChanged();
        emit customShelvesChanged();
        emit languageChanged();
        emit fontSizeChanged();
        emit fontFamilyChanged();
        emit themeChanged();
        emit appThemeChanged();
        emit readingModeChanged();
        emit columnLayoutChanged();
        emit mangaRtlModeChanged();
        emit lineSpacingChanged();
        emit marginsChanged();
        emit footerSettingsChanged();
        emit ttsAutoAdvanceChanged(m_ttsAutoAdvance);
        emit mainViewModeChanged();
        emit libraryViewModeChanged();
        emit libraryBrowseModeChanged();
        emit sortByChanged();
        emit groupByChanged();
        emit formatFilterChanged();
        emit lastBookChanged();
        emit statsChanged();
        emit dailyStatsChanged();
        emit persistentStorageStatusChanged();
        return;
    }

    m_lastBookPath = settings.value("lastBook/filePath", m_lastBookPath).toString();
    m_lastBookTitle = settings.value("lastBook/title", m_lastBookTitle).toString();
    m_lastBookAuthor = settings.value("lastBook/author", m_lastBookAuthor).toString();
    m_lastBookCover = settings.value("lastBook/cover", m_lastBookCover).toString();
    m_lastBookFormat = settings.value("lastBook/format", m_lastBookFormat).toString();
    m_lastBookProgress = settings.value("lastBook/progress", m_lastBookProgress).toInt();

    m_totalReadingSeconds = settings.value("stats/totalReadingSeconds", m_totalReadingSeconds).toInt();
    m_todayReadingSeconds = settings.value("stats/todayReadingSeconds", m_todayReadingSeconds).toInt();

    loadHighlights();
    loadBookmarks();
    updateReadingHistoryModel();
    emit lastBookChanged();
    emit statsChanged();
    emit dailyStatsChanged();
    emit persistentStorageStatusChanged();
}

void BookManager::promptExit()
{
    qDebug() << "[BookManager] promptExit called";
    emit promptExitRequested();
}

void BookManager::exitApp()
{
    qDebug() << "[BookManager] exitApp: Saving current progress and shutting down...";
    saveForShutdown();
    pauseTimersForSleep(false);
    if (m_tts && m_tts->isActive()) {
        m_tts->stop();
    }
    cancelWorkers();
    if (bb::cascades::Application::instance()) {
        bb::cascades::Application::instance()->requestExit();
    }
}

QString BookManager::exportBookHighlightsToMarkdown(const QString &filePath)
{
    QString targetPath = filePath.isEmpty() ? m_currentFilePath : filePath;
    if (targetPath.isEmpty()) return QString();

    QString targetTitle = m_currentBookTitle;
    QString targetAuthor = m_currentBookAuthor;
    if (targetPath != m_currentFilePath) {
        targetTitle = QFileInfo(targetPath).baseName();
        targetAuthor.clear();
        for (int i = 0; i < m_allBooks.size(); ++i) {
            if (m_allBooks.at(i).value("filePath").toString() == targetPath) {
                QString t = m_allBooks.at(i).value("title").toString().trimmed();
                if (!t.isEmpty()) targetTitle = t;
                targetAuthor = m_allBooks.at(i).value("author").toString().trimmed();
                break;
            }
        }
    }

    // Filter highlights and bookmarks for this book
    QList<QVariantMap> bookHls;
    for (int i = 0; i < m_allHighlights.size(); ++i) {
        const QVariantMap &h = m_allHighlights.at(i);
        if (h.value("filePath").toString() == targetPath) {
            bookHls.append(h);
        }
    }

    QList<QVariantMap> bookBms;
    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        const QVariantMap &b = m_allBookmarks.at(i);
        if (b.value("filePath").toString() == targetPath) {
            bookBms.append(b);
        }
    }

    if (bookHls.isEmpty() && bookBms.isEmpty()) {
        return QString();
    }

    // Build Markdown string
    QString md;
    md += QString("# Ghi chú & Trích dẫn: %1\n\n").arg(targetTitle.isEmpty() ? QFileInfo(targetPath).baseName() : targetTitle);
    if (!targetAuthor.isEmpty()) {
        md += QString("- **Tác giả:** %1\n").arg(targetAuthor);
    }
    md += QString("- **Tài liệu:** `%1`\n").arg(QFileInfo(targetPath).fileName());
    md += QString("- **Ngày xuất:** %1\n").arg(QDateTime::currentDateTime().toString("dd/MM/yyyy hh:mm"));
    md += QString("- **Tổng số trích dẫn:** %1 | **Dấu trang:** %2\n\n").arg(bookHls.size()).arg(bookBms.size());
    md += "---\n\n";

    if (!bookHls.isEmpty()) {
        md += "## 📌 Danh sách Trích dẫn & Ghi chú\n\n";
        for (int i = 0; i < bookHls.size(); ++i) {
            const QVariantMap &h = bookHls.at(i);
            QString chTitle = h.value("chapterTitle").toString();
            QString text = h.value("text").toString();
            QString note = h.value("note").toString();
            QString color = h.value("color", "yellow").toString();
            QString dateStr = h.value("dateStr").toString();

            if (!chTitle.isEmpty()) {
                md += QString("### %1\n\n").arg(chTitle);
            }
            md += QString("> %1\n\n").arg(text);
            if (!note.isEmpty()) {
                md += QString("*📝 Ghi chú:* %1\n\n").arg(note);
            }
            md += QString("*(Màu: %1 | %2)*\n\n---\n\n").arg(color, dateStr);
        }
    }

    if (!bookBms.isEmpty()) {
        md += "## 🔖 Danh sách Dấu trang\n\n";
        for (int i = 0; i < bookBms.size(); ++i) {
            const QVariantMap &b = bookBms.at(i);
            QString chTitle = b.value("chapterTitle").toString();
            QString snippet = b.value("snippet").toString();
            QString note = b.value("note").toString();
            int progress = b.value("progress", 0).toInt();
            QString dateStr = b.value("dateStr").toString();

            md += QString("### Dấu trang: %1 (Tiến độ: %2%)\n\n").arg(chTitle.isEmpty() ? QString("Chương %1").arg(b.value("chapterIndex").toInt() + 1) : chTitle).arg(progress);
            if (!snippet.isEmpty()) {
                md += QString("> %1\n\n").arg(snippet);
            }
            if (!note.isEmpty()) {
                md += QString("*📝 Ghi chú:* %1\n\n").arg(note);
            }
            md += QString("*(Ngày tạo: %1)*\n\n---\n\n").arg(dateStr);
        }
    }

    // Save to shared documents folder
    QString outDir = persistentDataDir();
    QDir().mkpath(outDir);
    QString cleanTitle = (targetTitle.isEmpty() ? QFileInfo(targetPath).baseName() : targetTitle);
    cleanTitle.replace(QRegExp("[\\\\/:*?\"<>|]"), "_");
    QString outPath = outDir + QString("/Libris_%1_Notes.md").arg(cleanTitle);

    QFile outFile(outPath);
    if (outFile.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        QTextStream outStream(&outFile);
        outStream.setCodec("UTF-8");
        outStream << md;
        outFile.close();
        return outPath;
    }
    return QString();
}


QString BookManager::exportAllHighlightsToMarkdown()
{
    if (m_allHighlights.isEmpty() && m_allBookmarks.isEmpty()) {
        return QString();
    }

    QString md;
    md += "# Libris - Toàn bộ Trích dẫn & Dấu trang Thư viện\n\n";
    md += QString("- **Ngày xuất:** %1\n").arg(QDateTime::currentDateTime().toString("dd/MM/yyyy hh:mm"));
    md += QString("- **Tổng trích dẫn:** %1 | **Tổng dấu trang:** %2\n\n").arg(m_allHighlights.size()).arg(m_allBookmarks.size());
    md += "---\n\n";

    // Group highlights and bookmarks by book (keyed by filePath when present to avoid title collisions)
    QMap<QString, QString> bookDisplayTitle;
    QMap<QString, QList<QVariantMap> > highlightsByBook;
    QMap<QString, QList<QVariantMap> > bookmarksByBook;
    QList<QString> bookOrder;

    for (int i = 0; i < m_allHighlights.size(); ++i) {
        const QVariantMap &h = m_allHighlights.at(i);
        QString bPath = h.value("filePath").toString();
        QString bTitle = h.value("bookTitle").toString();
        if (bTitle.isEmpty()) bTitle = QFileInfo(bPath).baseName();
        QString key = !bPath.isEmpty() ? bPath : bTitle;
        if (!bookDisplayTitle.contains(key)) {
            bookDisplayTitle[key] = bTitle;
            bookOrder.append(key);
        }
        highlightsByBook[key].append(h);
    }

    for (int i = 0; i < m_allBookmarks.size(); ++i) {
        const QVariantMap &b = m_allBookmarks.at(i);
        QString bPath = b.value("filePath").toString();
        QString bTitle = b.value("bookTitle").toString();
        if (bTitle.isEmpty()) bTitle = QFileInfo(bPath).baseName();
        QString key = !bPath.isEmpty() ? bPath : bTitle;
        if (!bookDisplayTitle.contains(key)) {
            bookDisplayTitle[key] = bTitle;
            bookOrder.append(key);
        }
        bookmarksByBook[key].append(b);
    }

    foreach (const QString &key, bookOrder) {
        QString bookTitle = bookDisplayTitle.value(key);
        md += QString("## 📚 %1\n\n").arg(bookTitle.isEmpty() ? key : bookTitle);

        QList<QVariantMap> hls = highlightsByBook.value(key);
        if (!hls.isEmpty()) {
            md += "### 📌 Trích dẫn & Ghi chú\n\n";
            for (int i = 0; i < hls.size(); ++i) {
                const QVariantMap &h = hls.at(i);
                QString chTitle = h.value("chapterTitle").toString();
                QString text = h.value("text").toString();
                QString note = h.value("note").toString();
                QString color = h.value("color", "yellow").toString();
                QString dateStr = h.value("dateStr").toString();

                if (!chTitle.isEmpty()) {
                    md += QString("#### %1\n\n").arg(chTitle);
                }
                md += QString("> %1\n\n").arg(text);
                if (!note.isEmpty()) {
                    md += QString("*📝 Ghi chú:* %1\n\n").arg(note);
                }
                md += QString("*(Màu: %1 | %2)*\n\n").arg(color, dateStr);
            }
        }

        QList<QVariantMap> bms = bookmarksByBook.value(key);
        if (!bms.isEmpty()) {
            md += "### 🔖 Dấu trang (Bookmarks)\n\n";
            for (int i = 0; i < bms.size(); ++i) {
                const QVariantMap &bm = bms.at(i);
                QString chTitle = bm.value("chapterTitle").toString();
                QString snippet = bm.value("snippet").toString();
                QString note = bm.value("note").toString();
                int progress = bm.value("progress", 0).toInt();
                QString dateStr = bm.value("dateStr").toString();

                md += QString("#### Dấu trang: %1 (Tiến độ: %2%)\n\n")
                      .arg(chTitle.isEmpty() ? QString("Chương %1").arg(bm.value("chapterIndex").toInt() + 1) : chTitle)
                      .arg(progress);
                if (!snippet.isEmpty()) {
                    md += QString("> %1\n\n").arg(snippet);
                }
                if (!note.isEmpty()) {
                    md += QString("*📝 Ghi chú:* %1\n\n").arg(note);
                }
                md += QString("*(Ngày tạo: %1)*\n\n").arg(dateStr);
            }
        }
        md += "---\n\n";
    }

    QString outDir = persistentDataDir();
    QDir().mkpath(outDir);
    QString outPath = outDir + "/Libris_All_Notes.md";

    QFile outFile(outPath);
    if (outFile.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        QTextStream outStream(&outFile);
        outStream.setCodec("UTF-8");
        outStream << md;
        outFile.close();
        return outPath;
    }
    return QString();
}

QString BookManager::exportQuoteCardPng(const QString &quoteText, const QString &bookTitle, const QString &author, const QString &colorName)
{
    QColor accent("#D9AB60");
    if (colorName == "green") accent = QColor("#5FA876");
    else if (colorName == "blue") accent = QColor("#5B9BD5");
    else if (colorName == "pink") accent = QColor("#D6729B");
    else if (colorName == "orange") accent = QColor("#F97316");
    else if (colorName == "purple") accent = QColor("#A855F7");
    else if (colorName == "red") accent = QColor("#EF4444");

    LibrisQuoteCard::QuoteCardOptions opts;
    opts.quoteText = quoteText;
    opts.bookTitle = bookTitle;
    opts.author = author;
    opts.accent = accent;
    opts.darkObsidianStyle = false;
    return LibrisQuoteCard::renderQuoteCardToPng(opts, persistentDataDir());
}

void BookManager::onBookUploadedFromWifi(const QString &filePath, const QString &fileName, qint64 fileSize)
{
    qDebug() << "[BookManager] Book received via WiFi Drop:" << fileName << "(" << fileSize << "bytes) at" << filePath;
    enqueueBookRegistration(filePath);
}

// =============================================================================
// CUSTOM SHELVES / COLLECTIONS
// =============================================================================

void BookManager::loadCustomShelvesFromSettings(QSettings &settings)
{
    m_customShelves = settings.value("shelves/list").toStringList();
    m_shelfBooks.clear();
    settings.beginGroup("shelvesBooks");
    for (int i = 0; i < m_customShelves.size(); ++i) {
        const QString &s = m_customShelves.at(i);
        m_shelfBooks[s] = settings.value(s).toStringList();
    }
    settings.endGroup();
}

void BookManager::saveCustomShelvesToSettings(QSettings &settings)
{
    settings.setValue("shelves/list", m_customShelves);
    settings.remove("shelvesBooks");
    settings.beginGroup("shelvesBooks");
    for (int i = 0; i < m_customShelves.size(); ++i) {
        const QString &s = m_customShelves.at(i);
        settings.setValue(s, m_shelfBooks.value(s));
    }
    settings.endGroup();
}

QStringList BookManager::customShelves() const
{
    return m_customShelves;
}

bool BookManager::createShelf(const QString &name)
{
    QString trimmed = name.trimmed();
    if (trimmed.isEmpty() || m_customShelves.contains(trimmed)) {
        return false;
    }
    m_customShelves.append(trimmed);
    m_shelfBooks[trimmed] = QStringList();
    emit customShelvesChanged();
    saveSettings();
    return true;
}

bool BookManager::deleteShelf(const QString &name)
{
    if (!m_customShelves.contains(name)) {
        return false;
    }
    m_customShelves.removeAll(name);
    m_shelfBooks.remove(name);
    if (m_categoryFilter == ("shelf:" + name)) {
        m_categoryFilter = "all";
        emit categoryFilterChanged();
        applyFilterAndSort();
    }
    emit customShelvesChanged();
    saveSettings();
    return true;
}

bool BookManager::renameShelf(const QString &oldName, const QString &newName)
{
    QString trimmed = newName.trimmed();
    if (trimmed.isEmpty() || !m_customShelves.contains(oldName) || m_customShelves.contains(trimmed)) {
        return false;
    }
    int idx = m_customShelves.indexOf(oldName);
    m_customShelves[idx] = trimmed;
    QStringList books = m_shelfBooks.take(oldName);
    m_shelfBooks[trimmed] = books;
    if (m_categoryFilter == ("shelf:" + oldName)) {
        m_categoryFilter = "shelf:" + trimmed;
        emit categoryFilterChanged();
    }
    emit customShelvesChanged();
    saveSettings();
    return true;
}

bool BookManager::toggleBookInShelf(const QString &filePath, const QString &shelfName)
{
    if (filePath.isEmpty() || !m_customShelves.contains(shelfName)) {
        return false;
    }
    QStringList books = m_shelfBooks.value(shelfName);
    bool added = false;
    if (books.contains(filePath)) {
        books.removeAll(filePath);
        added = false;
    } else {
        books.append(filePath);
        added = true;
    }
    m_shelfBooks[shelfName] = books;
    emit customShelvesChanged();
    if (m_categoryFilter == ("shelf:" + shelfName)) {
        applyFilterAndSort();
    }
    saveSettings();
    return added;
}

bool BookManager::isBookInShelf(const QString &filePath, const QString &shelfName) const
{
    return m_shelfBooks.value(shelfName).contains(filePath);
}

QStringList BookManager::getBookShelves(const QString &filePath) const
{
    QStringList res;
    for (int i = 0; i < m_customShelves.size(); ++i) {
        const QString &s = m_customShelves.at(i);
        if (m_shelfBooks.value(s).contains(filePath)) {
            res.append(s);
        }
    }
    return res;
}

int BookManager::getShelfBookCount(const QString &shelfName) const
{
    return m_shelfBooks.value(shelfName).size();
}

bool BookManager::areAllBooksInShelf(const QVariantList &filePaths, const QString &shelfName) const
{
    QStringList paths = variantListToPaths(filePaths);
    if (paths.isEmpty() || !m_customShelves.contains(shelfName)) {
        return false;
    }
    const QStringList &books = m_shelfBooks.value(shelfName);
    for (int i = 0; i < paths.size(); ++i) {
        if (!books.contains(paths.at(i))) {
            return false;
        }
    }
    return true;
}

int BookManager::batchSetShelfMembership(const QVariantList &filePaths, const QString &shelfName, bool add)
{
    QStringList paths = variantListToPaths(filePaths);
    if (paths.isEmpty() || !m_customShelves.contains(shelfName)) {
        return 0;
    }
    QStringList books = m_shelfBooks.value(shelfName);
    int changed = 0;
    for (int i = 0; i < paths.size(); ++i) {
        const QString &fp = paths.at(i);
        if (add) {
            if (!books.contains(fp)) {
                books.append(fp);
                ++changed;
            }
        } else {
            if (books.removeAll(fp) > 0) {
                ++changed;
            }
        }
    }
    if (changed > 0) {
        m_shelfBooks[shelfName] = books;
        emit customShelvesChanged();
        if (m_categoryFilter == ("shelf:" + shelfName)) {
            applyFilterAndSort();
        }
        saveSettings();
    }
    return changed;
}

int BookManager::batchAddToShelf(const QVariantList &filePaths, const QString &shelfName)
{
    return batchSetShelfMembership(filePaths, shelfName, true);
}

int BookManager::batchRemoveFromShelf(const QVariantList &filePaths, const QString &shelfName)
{
    return batchSetShelfMembership(filePaths, shelfName, false);
}

// =============================================================================
// CUSTOM .TTF / .OTF FONTS
// =============================================================================

QVariantList BookManager::customFonts() const
{
    return m_customFonts;
}

void BookManager::refreshCustomFonts()
{
    m_customFonts.clear();
    QStringList searchDirs;
    searchDirs << "/accounts/1000/shared/documents/fonts"
               << "/accounts/1000/shared/books/fonts"
               << "/accounts/1000/removable/sdcard/fonts"
               << "/accounts/1000/removable/sdcard2/fonts";

    QSet<QString> seenNames;
    QStringList filters;
    filters << "*.ttf" << "*.TTF" << "*.otf" << "*.OTF";

    for (int i = 0; i < searchDirs.size(); ++i) {
        QDir dir(searchDirs.at(i));
        if (!dir.exists()) continue;
        QFileInfoList files = dir.entryInfoList(filters, QDir::Files | QDir::Readable, QDir::Name);
        for (int j = 0; j < files.size(); ++j) {
            const QFileInfo &fi = files.at(j);
            QString baseName = fi.completeBaseName();
            QString lowerKey = baseName.toLower();
            if (seenNames.contains(lowerKey)) continue;
            seenNames.insert(lowerKey);

            QVariantMap entry;
            entry["name"] = baseName;
            entry["filePath"] = fi.absoluteFilePath();
            entry["value"] = QString("custom:%1").arg(fi.absoluteFilePath());
            entry["format"] = fi.suffix().toLower() == "otf" ? "opentype" : "truetype";
            m_customFonts.append(entry);
        }
    }
    emit customFontsChanged();
}

bool BookManager::importCustomFont(const QString &sourcePath)
{
    QFileInfo srcInfo(sourcePath);
    QString suffix = srcInfo.suffix().toLower();
    if (!srcInfo.exists() || !srcInfo.isFile() || (suffix != "ttf" && suffix != "otf")) {
        return false;
    }

    QString targetDir = "/accounts/1000/shared/documents/fonts";
    QDir().mkpath(targetDir);
    QString destPath = targetDir + "/" + srcInfo.fileName();
    QString absSrc = srcInfo.absoluteFilePath();
    QString absDest = QFileInfo(destPath).absoluteFilePath();
    if (absSrc != absDest) {
        if (QFile::exists(destPath)) {
            QFile::remove(destPath);
        }
        if (!QFile::copy(sourcePath, destPath)) {
            qWarning() << "[BookManager] Failed to copy font:" << sourcePath << "->" << destPath;
            return false;
        }
    }

    refreshCustomFonts();
    setFontFamily(QString("custom:%1").arg(absDest));
    return true;
}

QString BookManager::currentFontFaceCss() const
{
    if (!m_fontFamily.startsWith("custom:")) {
        return QString();
    }
    QString fontPath = m_fontFamily.mid(7);
    QFileInfo fi(fontPath);
    if (!fi.exists() || !fi.isFile()) {
        return QString();
    }
    QString fmt = fi.suffix().toLower() == "otf" ? "opentype" : "truetype";
    QString fileUrl = QString::fromUtf8(QUrl::fromLocalFile(fi.absoluteFilePath()).toEncoded());
    return QString("@font-face { font-family: 'LibrisCustomFont'; src: url('%1') format('%2'); } ").arg(fileUrl, fmt);
}

QString BookManager::currentFontCss() const
{
    if (m_fontFamily.startsWith("custom:")) {
        QString fontPath = m_fontFamily.mid(7);
        if (QFile::exists(fontPath)) {
            return "font-family: 'LibrisCustomFont', serif !important; ";
        }
    }
    if (m_fontFamily == "serif") {
        return "font-family: Georgia, 'Palatino Linotype', 'Book Antiqua', Palatino, serif !important; ";
    } else if (m_fontFamily == "times") {
        return "font-family: 'Times New Roman', Times, serif !important; ";
    } else if (m_fontFamily == "garamond") {
        return "font-family: Garamond, Baskerville, 'Baskerville Old Face', 'Hoefler Text', serif !important; ";
    } else if (m_fontFamily == "monospace") {
        return "font-family: 'Courier New', Courier, Menlo, Consolas, monospace !important; ";
    } else if (m_fontFamily == "original") {
        return "";
    }
    return "font-family: 'Slate Pro', -apple-system, 'Helvetica Neue', 'Segoe UI', Arial, sans-serif !important; ";
}

QString BookManager::currentFontDisplayName() const
{
    if (m_fontFamily.startsWith("custom:")) {
        return QFileInfo(m_fontFamily.mid(7)).completeBaseName();
    }
    if (m_fontFamily == "serif") return "Serif";
    if (m_fontFamily == "garamond") return "Garamond";
    if (m_fontFamily == "times") return "Times";
    if (m_fontFamily == "monospace") return "Mono";
    if (m_fontFamily == "original") return "EPUB";
    return "Sans";
}

// =============================================================================
// WARM AMBER NIGHT FILTER & AUTO-NIGHT THEME
// =============================================================================

bool BookManager::warmFilterEnabled() const
{
    return m_warmFilterEnabled;
}

void BookManager::setWarmFilterEnabled(bool enabled)
{
    if (m_warmFilterEnabled != enabled) {
        m_warmFilterEnabled = enabled;
        emit warmFilterChanged();
        scheduleSaveSettings();
    }
}

int BookManager::warmFilterIntensity() const
{
    return m_warmFilterIntensity;
}

void BookManager::setWarmFilterIntensity(int intensity)
{
    int clamped = qMax(10, qMin(60, intensity));
    if (m_warmFilterIntensity != clamped) {
        m_warmFilterIntensity = clamped;
        emit warmFilterChanged();
        scheduleSaveSettings();
    }
}

void BookManager::toggleWarmFilter()
{
    setWarmFilterEnabled(!m_warmFilterEnabled);
}

QString BookManager::normalizedBrightnessFormat() const
{
    QString f = m_currentFormat.trimmed().toLower();
    if (f == "azw" || f == "azw3" || f == "kf8" || f == "prc") return "mobi";
    if (f == "djv") return "djvu";
    if (f.isEmpty()) return "epub";
    return f;
}

int BookManager::readerBrightness() const
{
    return m_formatBrightness.value(normalizedBrightnessFormat(), 100);
}

void BookManager::setReaderBrightness(int brightness)
{
    int clamped = qMax(20, qMin(100, brightness));
    QString fmt = normalizedBrightnessFormat();
    if (m_formatBrightness.value(fmt, 100) != clamped) {
        m_formatBrightness.insert(fmt, clamped);
        emit readerBrightnessChanged();
        scheduleSaveSettings();
    }
}

bool BookManager::autoNightTheme() const
{
    return m_autoNightTheme;
}

void BookManager::setAutoNightTheme(bool enabled)
{
    if (m_autoNightTheme != enabled) {
        m_autoNightTheme = enabled;
        emit autoNightThemeChanged();
        if (m_autoNightTheme) {
            checkAutoNightTheme();
        }
        scheduleSaveSettings();
    }
}

int BookManager::autoNightStartHour() const
{
    return m_autoNightStartHour;
}

void BookManager::setAutoNightStartHour(int hour)
{
    int clamped = qBound(0, hour, 23);
    if (m_autoNightStartHour != clamped) {
        m_autoNightStartHour = clamped;
        emit autoNightScheduleChanged();
        if (m_autoNightTheme) {
            checkAutoNightTheme();
        }
        scheduleSaveSettings();
    }
}

int BookManager::autoNightEndHour() const
{
    return m_autoNightEndHour;
}

void BookManager::setAutoNightEndHour(int hour)
{
    int clamped = qBound(0, hour, 23);
    if (m_autoNightEndHour != clamped) {
        m_autoNightEndHour = clamped;
        emit autoNightScheduleChanged();
        if (m_autoNightTheme) {
            checkAutoNightTheme();
        }
        scheduleSaveSettings();
    }
}

void BookManager::checkAutoNightTheme()
{
    if (!m_autoNightTheme) return;
    int h = QTime::currentTime().hour();
    bool isNight = false;
    if (m_autoNightStartHour > m_autoNightEndHour) {
        isNight = (h >= m_autoNightStartHour || h < m_autoNightEndHour);
    } else if (m_autoNightStartHour < m_autoNightEndHour) {
        isNight = (h >= m_autoNightStartHour && h < m_autoNightEndHour);
    }
    if (isNight) {
        if (m_theme != "dark") {
            setTheme("dark");
        }
    } else {
        if (m_theme == "dark") {
            setTheme("sepia");
        }
    }
}

// =============================================================================
// DAILY HIGHLIGHT RECALL & SHAREABLE QUOTE CARD PNG EXPORT
// =============================================================================

void BookManager::rebuildDailyRecallQuotesModel()
{
    if (!m_dailyRecallQuotesModel) {
        return;
    }
    m_dailyRecallQuotesModel->clear();
    QList<QVariantMap> selected = LibrisQuoteRecall::selectHomeRecallQuotes(m_allHighlights, 4);
    for (int i = 0; i < selected.size(); ++i) {
        m_dailyRecallQuotesModel->append(selected.at(i));
    }
}

void BookManager::onHighlightsUpdated()
{
    rebuildDailyRecallQuotesModel();
    rebuildHomeFeedFromHistory();
}

bb::cascades::DataModel* BookManager::dailyRecallQuotesModel() const
{
    return m_dailyRecallQuotesModel;
}

int BookManager::dailyRecallQuoteCount() const
{
    return m_dailyRecallQuotesModel ? m_dailyRecallQuotesModel->size() : 0;
}

QVariantMap BookManager::dailyRecallQuote() const
{
    QList<QVariantMap> selected = LibrisQuoteRecall::selectHomeRecallQuotes(m_allHighlights, 4);
    if (selected.isEmpty()) {
        return QVariantMap();
    }
    return selected.first();
}

QString BookManager::exportQuoteCardImage(const QString &quoteText, const QString &bookTitle, const QString &author, const QString &note)
{
    LibrisQuoteCard::QuoteCardOptions opts;
    opts.quoteText = quoteText;
    opts.bookTitle = bookTitle;
    opts.author = author;
    opts.note = note;
    opts.accent = QColor(212, 163, 89);
    opts.darkObsidianStyle = true;
    return LibrisQuoteCard::renderQuoteCardToPng(opts, persistentDataDir());
}


// =============================================================================
// LIFECYCLE-SAFE VOLUME KEY PAGE TURN
// =============================================================================

bool BookManager::volumeKeyTurnEnabled() const
{
    return m_volumeKeyTurnEnabled;
}

void BookManager::setVolumeKeyTurnEnabled(bool enabled)
{
    if (m_volumeKeyTurnEnabled != enabled) {
        m_volumeKeyTurnEnabled = enabled;
        emit volumeKeyTurnEnabledChanged();
        updateVolumeKeyWatchers();
        scheduleSaveSettings();
    }
}

void BookManager::updateVolumeKeyWatchers()
{
    bool shouldWatch = m_volumeKeyTurnEnabled && m_isReaderActive && !m_isAppSleeping && (!m_tts || !m_tts->isActive());
    if (shouldWatch) {
        if (!m_volUpWatcher) {
            m_volUpWatcher = new bb::multimedia::MediaKeyWatcher(bb::multimedia::MediaKey::VolumeUp, this);
            connect(m_volUpWatcher, SIGNAL(shortPress(bb::multimedia::MediaKey::Type)),
                    this, SLOT(onVolumeUpPressed(bb::multimedia::MediaKey::Type)));
        }
        if (!m_volDownWatcher) {
            m_volDownWatcher = new bb::multimedia::MediaKeyWatcher(bb::multimedia::MediaKey::VolumeDown, this);
            connect(m_volDownWatcher, SIGNAL(shortPress(bb::multimedia::MediaKey::Type)),
                    this, SLOT(onVolumeDownPressed(bb::multimedia::MediaKey::Type)));
        }
    } else {
        if (m_volUpWatcher) {
            disconnect(m_volUpWatcher, 0, this, 0);
            delete m_volUpWatcher;
            m_volUpWatcher = NULL;
        }
        if (m_volDownWatcher) {
            disconnect(m_volDownWatcher, 0, this, 0);
            delete m_volDownWatcher;
            m_volDownWatcher = NULL;
        }
    }
}

void BookManager::onVolumeUpPressed(bb::multimedia::MediaKey::Type key)
{
    Q_UNUSED(key);
    if (m_isReaderActive && !m_isAppSleeping && m_volumeKeyTurnEnabled) {
        if (m_invertVolumeKeys) emit volumePageNextRequested();
        else emit volumePagePrevRequested();
    }
}

void BookManager::onVolumeDownPressed(bb::multimedia::MediaKey::Type key)
{
    Q_UNUSED(key);
    if (m_isReaderActive && !m_isAppSleeping && m_volumeKeyTurnEnabled) {
        if (m_invertVolumeKeys) emit volumePagePrevRequested();
        else emit volumePageNextRequested();
    }
}

void BookManager::onTtsActiveChangedForVolume(bool active)
{
    Q_UNUSED(active);
    updateVolumeKeyWatchers();
}

bool BookManager::focusModeEnabled() const
{
    return m_focusModeEnabled;
}

void BookManager::setFocusModeEnabled(bool enabled)
{
    if (m_focusModeEnabled != enabled) {
        m_focusModeEnabled = enabled;
        emit focusModeChanged();
        scheduleSaveSettings();
    }
}

void BookManager::toggleFocusMode()
{
    setFocusModeEnabled(!m_focusModeEnabled);
}

static bool seriesBookLessThan(const QVariantMap &a, const QVariantMap &b)
{
    int ia = a.value("seriesIndex").toInt();
    int ib = b.value("seriesIndex").toInt();
    if (ia > 0 && ib > 0 && ia != ib) return ia < ib;
    if (ia > 0 && ib <= 0) return true;
    if (ia <= 0 && ib > 0) return false;
    return a.value("title").toString().compare(b.value("title").toString(), Qt::CaseInsensitive) < 0;
}

QVariantMap BookManager::nextSeriesBook(const QString &filePath) const
{
    QString targetPath = filePath.trimmed().isEmpty() ? m_currentFilePath : filePath.trimmed();
    if (targetPath.isEmpty()) return QVariantMap();

    QString targetSeries;
    int targetSeriesIdx = 0;

    for (int i = 0; i < m_allBooks.size(); ++i) {
        const QVariantMap &b = m_allBooks.at(i);
        if (b.value("filePath").toString() == targetPath) {
            targetSeries = b.value("series").toString().trimmed();
            targetSeriesIdx = b.value("seriesIndex").toInt();
            break;
        }
    }
    if (targetSeries.isEmpty() && targetPath == m_currentFilePath) {
        targetSeries = m_currentBookSeries.trimmed();
        targetSeriesIdx = m_currentBookSeriesIndex;
    }
    if (targetSeries.isEmpty()) return QVariantMap();

    QList<QVariantMap> sameSeries;
    for (int i = 0; i < m_allBooks.size(); ++i) {
        const QVariantMap &b = m_allBooks.at(i);
        if (b.value("series").toString().trimmed().compare(targetSeries, Qt::CaseInsensitive) == 0) {
            sameSeries.append(b);
        }
    }
    if (sameSeries.size() < 2) return QVariantMap();

    qSort(sameSeries.begin(), sameSeries.end(), seriesBookLessThan);

    int curPos = -1;
    for (int i = 0; i < sameSeries.size(); ++i) {
        if (sameSeries.at(i).value("filePath").toString() == targetPath) {
            curPos = i;
            break;
        }
    }
    if (curPos >= 0 && curPos + 1 < sameSeries.size()) {
        return sameSeries.at(curPos + 1);
    }
    if (curPos < 0 && targetSeriesIdx > 0) {
        for (int i = 0; i < sameSeries.size(); ++i) {
            if (sameSeries.at(i).value("seriesIndex").toInt() > targetSeriesIdx) {
                return sameSeries.at(i);
            }
        }
    }
    return QVariantMap();
}

QVariantList BookManager::allBooksSnapshot() const
{
    QVariantList out;
    for (int i = 0; i < m_allBooks.size(); ++i) {
        out.append(m_allBooks.at(i));
    }
    return out;
}

static bool isSensitiveBackupKey(const QString &key)
{
    return (key == "reader/geminiApiKey" ||
            key == "reader/zaloApiKey" ||
            key == "reader/fptApiKey" ||
            key == "reader/voiceRssApiKey" ||
            key == "reader/customApiKey" ||
            key == "opds/catalogs" ||
            key == "opdsCatalogs");
}

QString BookManager::createBackupArchive(bool redactSensitiveSettings)
{
    syncToPersistentStorage();

    QString dirPath = persistentDataDir();
    QDir().mkpath(dirPath);
    QString stamp = QDateTime::currentDateTime().toString("yyyyMMdd_HHmmss");
    QString outPath = dirPath + QString("/libris_backup_%1.librisbackup").arg(stamp);

    QString redactedIniPath;
    if (redactSensitiveSettings) {
        QString srcIni = persistentDataFilePath();
        if (QFile::exists(srcIni)) {
            redactedIniPath = dirPath + QString("/.libris_userdata_redacted_%1.ini").arg(stamp);
            QSettings src(srcIni, QSettings::IniFormat);
            QSettings dst(redactedIniPath, QSettings::IniFormat);
            dst.clear();
            foreach (const QString &k, src.allKeys()) {
                if (!isSensitiveBackupKey(k)) {
                    dst.setValue(k, src.value(k));
                }
            }
            dst.sync();
        }
    }

    mz_zip_archive zip;
    memset(&zip, 0, sizeof(zip));
    QByteArray outUtf8 = outPath.toUtf8();
    if (!mz_zip_writer_init_file(&zip, outUtf8.constData(), 0)) {
        if (!redactedIniPath.isEmpty()) QFile::remove(redactedIniPath);
        return QString();
    }

    QStringList files;
    files << "libris_userdata.ini"
          << "libris_userdata.json"
          << "libris_highlights.json"
          << "libris_bookmarks.json"
          << "libris_vocab.json"
          << "library_books.dat";

    int addedCount = 0;
    for (int i = 0; i < files.size(); ++i) {
        QString full = (i == 0 && !redactedIniPath.isEmpty()) ? redactedIniPath : (dirPath + "/" + files.at(i));
        if (QFile::exists(full)) {
            QByteArray nameUtf8 = files.at(i).toUtf8();
            QByteArray fullUtf8 = full.toUtf8();
            if (mz_zip_writer_add_file(&zip, nameUtf8.constData(), fullUtf8.constData(), NULL, 0, MZ_BEST_COMPRESSION)) {
                addedCount++;
            }
        }
    }

    if (!redactedIniPath.isEmpty()) {
        QFile::remove(redactedIniPath);
    }

    if (!mz_zip_writer_finalize_archive(&zip)) {
        mz_zip_writer_end(&zip);
        QFile::remove(outPath);
        return QString();
    }
    mz_zip_writer_end(&zip);

    if (addedCount == 0) {
        QFile::remove(outPath);
        return QString();
    }
    return outPath;
}

bool BookManager::restoreBackupArchive(const QString &archivePath)
{
    QString cleanPath = archivePath.trimmed();
    if (cleanPath.startsWith("file://")) {
        cleanPath = QUrl(cleanPath).toLocalFile();
    }
    if (cleanPath.isEmpty() || !QFile::exists(cleanPath)) {
        return false;
    }

    mz_zip_archive zip;
    memset(&zip, 0, sizeof(zip));
    QByteArray inUtf8 = cleanPath.toUtf8();
    if (!mz_zip_reader_init_file(&zip, inUtf8.constData(), 0)) {
        return false;
    }

    QString dirPath = persistentDataDir();
    QDir().mkpath(dirPath);

    QStringList allowed;
    allowed << "libris_userdata.ini"
            << "libris_userdata.json"
            << "libris_highlights.json"
            << "libris_bookmarks.json"
            << "libris_vocab.json"
            << "library_books.dat";

    int extracted = 0;
    mz_uint numFiles = mz_zip_reader_get_num_files(&zip);
    for (mz_uint i = 0; i < numFiles; ++i) {
        mz_zip_archive_file_stat st;
        if (!mz_zip_reader_file_stat(&zip, i, &st)) continue;
        QString fname = QFileInfo(QString::fromUtf8(st.m_filename)).fileName();
        if (!allowed.contains(fname)) continue;

        QString dest = dirPath + "/" + fname;
        QByteArray destUtf8 = dest.toUtf8();
        if (mz_zip_reader_extract_to_file(&zip, i, destUtf8.constData(), 0)) {
            extracted++;
        }
    }
    mz_zip_reader_end(&zip);

    if (extracted == 0) {
        return false;
    }

    restoreFromPersistentStorage();
    m_dictManager.reloadVocab();
    return true;
}

// ============================================================================
// GitHub Releases Auto-Update & BarInstaller Handoff
// ============================================================================

bool BookManager::updateChecking() const { return m_updateChecking; }
bool BookManager::updateDownloading() const { return m_updateDownloading; }
int BookManager::updateProgress() const { return m_updateProgress; }
bool BookManager::updateAvailable() const { return m_updateAvailable; }
QString BookManager::updateLatestVersion() const { return m_updateLatestVersion; }
QString BookManager::updateReleaseNotes() const { return m_updateReleaseNotes; }
QString BookManager::updateAssetName() const { return m_updateAssetName; }
QString BookManager::updateAssetSizeStr() const { return m_updateAssetSizeStr; }
QString BookManager::updateDownloadUrl() const { return m_updateDownloadUrl; }
QString BookManager::updateStatusText() const { return m_updateStatusText; }
bool BookManager::updateReadyToInstall() const { return m_updateReadyToInstall; }
QString BookManager::updateTargetBarPath() const { return m_updateTargetBarPath; }

static bool isRemoteVersionNewer(const QString &remoteTag, const QString &localVerStr, const QString &localBuildStr)
{
    QRegExp rx("(\\d+)\\.(\\d+)\\.(\\d+)(?:[\\.\\-bB]+(\\d+))?");
    int rMaj = 0, rMin = 0, rPat = 0, rBld = 0;
    if (rx.indexIn(remoteTag) != -1) {
        rMaj = rx.cap(1).toInt();
        rMin = rx.cap(2).toInt();
        rPat = rx.cap(3).toInt();
        rBld = rx.cap(4).isEmpty() ? 0 : rx.cap(4).toInt();
    } else {
        return false;
    }

    int cMaj = 0, cMin = 0, cPat = 0;
    QRegExp lrx("(\\d+)\\.(\\d+)\\.(\\d+)");
    if (lrx.indexIn(localVerStr) != -1) {
        cMaj = lrx.cap(1).toInt();
        cMin = lrx.cap(2).toInt();
        cPat = lrx.cap(3).toInt();
    }
    int cBld = localBuildStr.toInt();

    if (rMaj != cMaj) return rMaj > cMaj;
    if (rMin != cMin) return rMin > cMin;
    if (rPat != cPat) return rPat > cPat;
    if (rBld > 0 && cBld > 0) return rBld > cBld;
    return false;
}

QString BookManager::resolveBarInstallerDir() const
{
    if (QDir("/accounts/1000/shared/barinstaller").exists()) {
        return "/accounts/1000/shared/barinstaller";
    }
    if (QDir("/accounts/1000/shared/misc/barinstaller").exists()) {
        return "/accounts/1000/shared/misc/barinstaller";
    }
    if (QDir("/accounts/1000/shared").exists()) {
        QString created = "/accounts/1000/shared/barinstaller";
        if (QDir().mkpath(created)) {
            return created;
        }
    }
    QString homeBar = QDir::homePath() + "/barinstaller";
    QDir().mkpath(homeBar);
    return homeBar;
}

void BookManager::checkForAppUpdate()
{
    if (m_updateChecking || m_updateDownloading) return;

    if (m_updateCheckWorker) {
        m_updateCheckWorker->disconnect(this);
        m_updateCheckWorker->requestCancel();
        m_updateCheckWorker->wait(1500);
        m_updateCheckWorker->deleteLater();
        m_updateCheckWorker = NULL;
    }

    m_updateChecking = true;
    m_updateAvailable = false;
    m_updateReadyToInstall = false;
    m_updateStatusText = tr("Đang kiểm tra bản cập nhật trên GitHub...");
    emit updateStateChanged();

    m_updateCheckWorker = new TlsHttpWorker(
        "https://api.github.com/repos/MN1356/libris-reader-bb10/releases/latest",
        "application/vnd.github+json",
        QString(),
        this);
    connect(m_updateCheckWorker, SIGNAL(requestFinished(bool,int,QByteArray,QString)),
            this, SLOT(onUpdateCheckFinished(bool,int,QByteArray,QString)),
            Qt::QueuedConnection);
    m_updateCheckWorker->start();
}

void BookManager::onUpdateCheckFinished(bool ok, int httpStatus, const QByteArray &body, const QString &errorString)
{
    if (m_updateCheckWorker) {
        m_updateCheckWorker->deleteLater();
        m_updateCheckWorker = NULL;
    }

    m_updateChecking = false;

    if (httpStatus == 404) {
        m_updateStatusText = tr("Hiện chưa có bản phát hành (Release) nào trên GitHub.");
        emit updateStateChanged();
        return;
    }
    if (!ok) {
        m_updateStatusText = tr("Không kiểm tra được cập nhật: ") + errorString;
        emit updateStateChanged();
        emit updateErrorOccurred(m_updateStatusText);
        return;
    }

    QScriptEngine engine;
    QScriptValue root = engine.evaluate("(" + QString::fromUtf8(body.constData(), body.size()) + ")");
    if (engine.hasUncaughtException() || !root.isObject()) {
        m_updateStatusText = tr("Phản hồi từ GitHub không hợp lệ.");
        emit updateStateChanged();
        emit updateErrorOccurred(m_updateStatusText);
        return;
    }

    QString tagName = root.property("tag_name").toString().trimmed();
    QString relName = root.property("name").toString().trimmed();
    QString notes = root.property("body").toString().trimmed();
    QString verDisplay = !tagName.isEmpty() ? tagName : relName;

    QString bestUrl;
    QString bestName;
    qint64 bestSize = 0;

    QScriptValue assets = root.property("assets");
    if (assets.isArray()) {
        int len = assets.property("length").toInt32();
        for (int i = 0; i < len; ++i) {
            QScriptValue item = assets.property(i);
            QString aName = item.property("name").toString().trimmed();
            QString aUrl = item.property("browser_download_url").toString().trimmed();
            qint64 aSize = (qint64)item.property("size").toNumber();
            if (!aName.endsWith(".bar", Qt::CaseInsensitive) || aUrl.isEmpty()) continue;

            if (bestUrl.isEmpty() || (bestName.contains("simulator", Qt::CaseInsensitive) && !aName.contains("simulator", Qt::CaseInsensitive))) {
                bestUrl = aUrl;
                bestName = aName;
                bestSize = aSize;
            }
        }
    }

    m_updateLatestVersion = verDisplay;
    m_updateReleaseNotes = notes;
    m_updateAssetName = bestName;
    m_updateDownloadUrl = bestUrl;
    if (bestSize > 0) {
        m_updateAssetSizeStr = QString("%1 MB").arg(QString::number(bestSize / (1024.0 * 1024.0), 'f', 1));
    } else {
        m_updateAssetSizeStr.clear();
    }

    bool newer = isRemoteVersionNewer(verDisplay, appVersion(), buildNumber());
    if (!newer && !relName.isEmpty() && relName != verDisplay) {
        newer = isRemoteVersionNewer(relName, appVersion(), buildNumber());
    }

    if (bestUrl.isEmpty()) {
        m_updateAvailable = false;
        m_updateStatusText = tr("Release mới nhất (%1) chưa đính kèm tệp .bar.").arg(verDisplay);
    } else if (newer) {
        m_updateAvailable = true;
        m_updateStatusText = tr("Đã có phiên bản mới: %1").arg(verDisplay);
    } else {
        m_updateAvailable = false;
        m_updateStatusText = tr("Bạn đang dùng phiên bản mới nhất (%1).").arg(appVersion() + " Build " + buildNumber());
    }

    emit updateStateChanged();
}

void BookManager::downloadAppUpdate()
{
    if (m_updateDownloading || m_updateDownloadUrl.isEmpty() || m_updateAssetName.isEmpty()) {
        return;
    }

    QString destDir = resolveBarInstallerDir();
    QString cleanFileName = QFileInfo(m_updateAssetName).fileName();
    if (cleanFileName.isEmpty() || !cleanFileName.endsWith(".bar", Qt::CaseInsensitive)) {
        cleanFileName = "Libris-update.bar";
    }
    m_updateTargetBarPath = destDir + "/" + cleanFileName;
    m_updatePartPath = m_updateTargetBarPath + ".part";

    if (QFile::exists(m_updatePartPath)) {
        QFile::remove(m_updatePartPath);
    }

    // Quick writability check in target barinstaller folder
    QFile testFile(m_updatePartPath);
    if (!testFile.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        m_updateStatusText = tr("Không thể ghi tệp vào thư mục BarInstaller.");
        emit updateStateChanged();
        emit updateErrorOccurred(m_updateStatusText);
        return;
    }
    testFile.close();

    if (m_updateDownloadWorker) {
        m_updateDownloadWorker->disconnect(this);
        m_updateDownloadWorker->requestCancel();
        m_updateDownloadWorker->wait(2000);
        m_updateDownloadWorker->deleteLater();
        m_updateDownloadWorker = NULL;
    }

    m_updateDownloading = true;
    m_updateReadyToInstall = false;
    m_updateProgress = 0;
    m_updateStatusText = tr("Đang tải bản cập nhật...");
    emit updateStateChanged();

    m_updateDownloadWorker = new TlsHttpWorker(
        m_updateDownloadUrl,
        "application/octet-stream",
        m_updatePartPath,
        this);
    connect(m_updateDownloadWorker, SIGNAL(progressChanged(qint64,qint64)),
            this, SLOT(onUpdateDownloadProgress(qint64,qint64)),
            Qt::QueuedConnection);
    connect(m_updateDownloadWorker, SIGNAL(requestFinished(bool,int,QByteArray,QString)),
            this, SLOT(onUpdateDownloadFinished(bool,int,QByteArray,QString)),
            Qt::QueuedConnection);
    m_updateDownloadWorker->start();
}

void BookManager::onUpdateDownloadProgress(qint64 bytesReceived, qint64 bytesTotal)
{
    if (bytesTotal <= 0) return;
    int pct = qBound(0, (int)((bytesReceived * 100) / bytesTotal), 100);
    if (pct != m_updateProgress) {
        m_updateProgress = pct;
        m_updateStatusText = tr("Đang tải: %1%").arg(pct);
        emit updateStateChanged();
    }
}

void BookManager::onUpdateDownloadFinished(bool ok, int httpStatus, const QByteArray &body, const QString &errorString)
{
    Q_UNUSED(httpStatus);
    Q_UNUSED(body);
    if (m_updateDownloadWorker) {
        m_updateDownloadWorker->deleteLater();
        m_updateDownloadWorker = NULL;
    }

    m_updateDownloading = false;

    if (!ok) {
        if (!m_updatePartPath.isEmpty() && QFile::exists(m_updatePartPath)) {
            QFile::remove(m_updatePartPath);
        }
        m_updateStatusText = tr("Tải bản cập nhật thất bại: ") + errorString;
        emit updateStateChanged();
        emit updateErrorOccurred(m_updateStatusText);
        return;
    }

    // Verify downloaded BAR file is a valid non-empty ZIP/BAR archive ("PK")
    bool validBar = false;
    QFile verifyFile(m_updatePartPath);
    if (verifyFile.exists() && verifyFile.size() > 100 * 1024 && verifyFile.open(QIODevice::ReadOnly)) {
        QByteArray magic = verifyFile.read(2);
        verifyFile.close();
        validBar = (magic.size() == 2 && magic.at(0) == 'P' && magic.at(1) == 'K');
    }

    if (!validBar) {
        if (QFile::exists(m_updatePartPath)) {
            QFile::remove(m_updatePartPath);
        }
        m_updateReadyToInstall = false;
        m_updateStatusText = tr("Tệp .bar tải về không hợp lệ hoặc bị hỏng.");
        emit updateStateChanged();
        emit updateErrorOccurred(m_updateStatusText);
        return;
    }

    m_updateProgress = 100;
    m_updateReadyToInstall = true;
    m_updateStatusText = tr("Đã tải xong! Sẵn sàng đưa vào BarInstaller.");
    emit updateStateChanged();
    emit updateReadyForRestartDialog(m_updateLatestVersion, m_updateTargetBarPath);
}

void BookManager::cancelAppUpdateDownload()
{
    if (m_updateDownloadWorker) {
        m_updateDownloadWorker->disconnect(this);
        m_updateDownloadWorker->requestCancel();
        m_updateDownloadWorker->wait(2500);
        m_updateDownloadWorker->deleteLater();
        m_updateDownloadWorker = NULL;
    }
    if (!m_updatePartPath.isEmpty() && QFile::exists(m_updatePartPath)) {
        QFile::remove(m_updatePartPath);
    }
    if (m_updateDownloading) {
        m_updateDownloading = false;
        m_updateProgress = 0;
        m_updateStatusText = tr("Đã hủy tải bản cập nhật.");
        emit updateStateChanged();
    }
}

void BookManager::finalizeBarInstallAndQuit()
{
    if (!m_updateReadyToInstall || m_updatePartPath.isEmpty() || m_updateTargetBarPath.isEmpty()) {
        return;
    }

    if (QFile::exists(m_updateTargetBarPath)) {
        QFile::remove(m_updateTargetBarPath);
    }
    if (!QFile::rename(m_updatePartPath, m_updateTargetBarPath)) {
        m_updateStatusText = tr("Không thể chuyển tệp .bar vào thư mục BarInstaller.");
        emit updateStateChanged();
        emit updateErrorOccurred(m_updateStatusText);
        return;
    }

    // Persist reading state & release resources cleanly before BarInstaller installs over app
    stopTts();
    saveCurrentProgress();
    saveSettings();
    saveLibraryCache();
    syncToPersistentStorage();
    cancelWorkers();
    m_shutdownSaved = true;

    qDebug() << "[UpdateManager] Placed update BAR into BarInstaller:" << m_updateTargetBarPath << "-> quitting app";
    QTimer::singleShot(350, QCoreApplication::instance(), SLOT(quit()));
}



