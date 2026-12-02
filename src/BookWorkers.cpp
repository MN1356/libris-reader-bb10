#include "BookWorkers.hpp"
#include "RegexUtil.hpp"
#include "ImageUriUtil.hpp"
#include <QDebug>
#include <QRegExp>

// ============================================================================
// SearchWorker Implementation
// ============================================================================

SearchWorker::SearchWorker(const SearchParams &params, QObject *parent)
    : QThread(parent)
    , m_params(params)
    , m_cancelled(0)
{
}

SearchWorker::~SearchWorker()
{
    cancel();
    wait();
}

void SearchWorker::cancel()
{
    m_cancelled.fetchAndStoreOrdered(1);
}

static QString escapeHtmlSnippet(const QString &str)
{
    QString res;
    res.reserve(str.length() + 16);
    for (int i = 0; i < str.length(); ++i) {
        const QChar c = str.at(i);
        if (c == QLatin1Char('&')) res += QLatin1String("&amp;");
        else if (c == QLatin1Char('<')) res += QLatin1String("&lt;");
        else if (c == QLatin1Char('>')) res += QLatin1String("&gt;");
        else if (c == QLatin1Char('"')) res += QLatin1String("&quot;");
        else res += c;
    }
    return res;
}

static bool matchAsciiTagCI(const QChar *buf, int len, int pos, const char *tagLower, int tagLen)
{
    if (pos + tagLen > len) return false;
    for (int i = 0; i < tagLen; ++i) {
        if (buf[pos + i].toLower().unicode() != (ushort)tagLower[i]) return false;
    }
    if (pos + tagLen < len) {
        QChar next = buf[pos + tagLen];
        if (next.isLetterOrNumber()) return false;
    }
    return true;
}

static int findClosingTagCI(const QChar *buf, int len, int startPos, const char *closeTagLower, int tagLen)
{
    for (int i = startPos; i + tagLen <= len; ++i) {
        bool eq = true;
        for (int j = 0; j < tagLen; ++j) {
            if (buf[i + j].toLower().unicode() != (ushort)closeTagLower[j]) {
                eq = false;
                break;
            }
        }
        if (eq) {
            int gt = i + tagLen;
            while (gt < len && buf[gt] != QLatin1Char('>')) ++gt;
            return (gt < len) ? (gt + 1) : len;
        }
    }
    return len;
}

static void appendSpaceIfNeeded(QString &out)
{
    if (!out.isEmpty() && !out.at(out.length() - 1).isSpace()) {
        out.append(QLatin1Char(' '));
    }
}

static QString fastStripHtmlForSearch(const QString &html, bool stripScriptsAndStyles)
{
    const int len = html.length();
    if (len == 0) return QString();

    QString out;
    out.reserve(len);
    const QChar *buf = html.constData();

    for (int i = 0; i < len; ++i) {
        const QChar c = buf[i];
        if (c == QLatin1Char('<')) {
            if (stripScriptsAndStyles) {
                if (matchAsciiTagCI(buf, len, i + 1, "style", 5)) {
                    i = findClosingTagCI(buf, len, i + 6, "</style", 7) - 1;
                    continue;
                }
                if (matchAsciiTagCI(buf, len, i + 1, "script", 6)) {
                    i = findClosingTagCI(buf, len, i + 7, "</script", 8) - 1;
                    continue;
                }
            }
            // Add spacing across block boundaries while keeping inline formatting (e.g. <b>) joined
            bool isBlock = false;
            int t = i + 1;
            if (t < len && buf[t] == QLatin1Char('/')) ++t;
            if (t < len) {
                ushort u = buf[t].toLower().unicode();
                if (u == 'p' && (t + 1 >= len || !buf[t + 1].isLetterOrNumber())) {
                    isBlock = true;
                } else if (u == 'd' || u == 'l' || u == 'h' || u == 't' || u == 'b') {
                    if (matchAsciiTagCI(buf, len, t, "div", 3) ||
                        matchAsciiTagCI(buf, len, t, "br", 2) ||
                        matchAsciiTagCI(buf, len, t, "li", 2) ||
                        matchAsciiTagCI(buf, len, t, "tr", 2) ||
                        matchAsciiTagCI(buf, len, t, "td", 2) ||
                        matchAsciiTagCI(buf, len, t, "th", 2) ||
                        matchAsciiTagCI(buf, len, t, "hr", 2) ||
                        matchAsciiTagCI(buf, len, t, "blockquote", 10) ||
                        (u == 'h' && t + 1 < len && buf[t + 1] >= QLatin1Char('1') && buf[t + 1] <= QLatin1Char('6'))) {
                        isBlock = true;
                    }
                }
            }
            while (i + 1 < len && buf[i + 1] != QLatin1Char('>')) {
                ++i;
            }
            if (i + 1 < len && buf[i + 1] == QLatin1Char('>')) {
                ++i;
            }
            if (isBlock) appendSpaceIfNeeded(out);
        } else if (c == QLatin1Char('&')) {
            int rem = len - i;
            if (rem >= 6 && html.midRef(i, 6) == QLatin1String("&nbsp;")) {
                out.append(QLatin1Char(' '));
                i += 5;
            } else if (rem >= 5 && html.midRef(i, 5) == QLatin1String("&amp;")) {
                out.append(QLatin1Char('&'));
                i += 4;
            } else if (rem >= 4 && html.midRef(i, 4) == QLatin1String("&lt;")) {
                out.append(QLatin1Char('<'));
                i += 3;
            } else if (rem >= 4 && html.midRef(i, 4) == QLatin1String("&gt;")) {
                out.append(QLatin1Char('>'));
                i += 3;
            } else if (rem >= 6 && html.midRef(i, 6) == QLatin1String("&quot;")) {
                out.append(QLatin1Char('"'));
                i += 5;
            } else if (rem >= 6 && html.midRef(i, 6) == QLatin1String("&apos;")) {
                out.append(QLatin1Char('\''));
                i += 5;
            } else {
                out.append(c);
            }
        } else {
            out.append(c);
        }
    }
    return out;
}

QString SearchWorker::extractSnippet(const QString &text, int matchPos, int matchLen, const QString &query)
{
    const int snippetContext = 55;
    int start = qMax(0, matchPos - snippetContext);
    int end = qMin(text.length(), matchPos + matchLen + snippetContext);

    while (start > 0 && !text.at(start).isSpace()) {
        start--;
    }
    while (end < text.length() && !text.at(end).isSpace()) {
        end++;
    }

    QString raw = text.mid(start, end - start).trimmed();
    QString rawSnippet;
    rawSnippet.reserve(raw.length());
    bool prevSpace = false;
    for (int i = 0; i < raw.length(); ++i) {
        const QChar c = raw.at(i);
        if (c == QLatin1Char('\r') || c == QLatin1Char('\n') || c == QLatin1Char('\t')) {
            if (!prevSpace) {
                rawSnippet.append(QLatin1Char(' '));
                prevSpace = true;
            }
        } else {
            rawSnippet.append(c);
            prevSpace = false;
        }
    }

    QString needle = query.trimmed();
    if (needle.isEmpty() && matchLen > 0) {
        needle = text.mid(matchPos, matchLen);
    }
    QString snippet;
    if (!needle.isEmpty()) {
        snippet.reserve(rawSnippet.length() + 24);
        int pos = 0, last = 0;
        const int nLen = needle.length();
        while ((pos = rawSnippet.indexOf(needle, last, Qt::CaseInsensitive)) != -1) {
            snippet += escapeHtmlSnippet(rawSnippet.mid(last, pos - last));
            snippet += QLatin1String("<b>") + escapeHtmlSnippet(rawSnippet.mid(pos, nLen)) + QLatin1String("</b>");
            last = pos + nLen;
        }
        snippet += escapeHtmlSnippet(rawSnippet.mid(last));
    } else {
        snippet = escapeHtmlSnippet(rawSnippet);
    }

    if (start > 0) {
        snippet.prepend(QString::fromUtf8("… "));
    }
    if (end < text.length()) {
        snippet.append(QString::fromUtf8(" …"));
    }

    return snippet;
}

static void collectMatchesInPlainText(
    const QString &plain,
    const QString &q,
    int chapterIndex,
    const QString &chapterTitle,
    const QString &chapterScopedLabel,
    bool isChapterScope,
    int maxPerChapterFullBook,
    int maxTotalResults,
    int &totalFound,
    QVariantList &results,
    const QAtomicInt &cancelled)
{
    int pos = 0;
    int foundInChapter = 0;
    const int qLen = q.length();
    const int totalApproxPages = (plain.length() > 0) ? qMax(1, (plain.length() + 1399) / 1400) : 1;
    while ((pos = plain.indexOf(q, pos, Qt::CaseInsensitive)) != -1 && totalFound < maxTotalResults) {
        if (cancelled) break;
        foundInChapter++;
        if (isChapterScope || foundInChapter <= maxPerChapterFullBook) {
            int approxPage = qBound(1, (pos / 1400) + 1, totalApproxPages);
            QVariantMap res;
            res["chapterIndex"] = chapterIndex;
            res["matchIndex"] = foundInChapter - 1;
            res["matchNum"] = foundInChapter;
            res["approxPage"] = approxPage;
            res["approxTotalPages"] = totalApproxPages;
            res["chapterTitle"] = isChapterScope ? chapterScopedLabel.arg(foundInChapter) : chapterTitle;
            res["snippet"] = SearchWorker::extractSnippet(plain, pos, qLen, q);
            res["matchWord"] = plain.mid(pos, qLen);
            results.append(res);
            totalFound++;
        }
        pos += qLen;
    }
}

void SearchWorker::run()
{
    QVariantList results;
    QString q = m_params.query.trimmed();
    if (q.isEmpty() || m_cancelled) {
        emit searchCompleted(results);
        return;
    }

    int totalFound = 0;
    const int maxTotalResults = m_params.maxTotalResults > 0 ? m_params.maxTotalResults : 150;
    bool isChapterScope = (m_params.scope == "chapter");

    if (m_params.format == "epub") {
        EpubParser ep;
        if (ep.open(m_params.filePath)) {
            int startChapter = (isChapterScope && ep.chapterCount() > 0) ? qBound(0, m_params.currentChapterIndex, ep.chapterCount() - 1) : 0;
            int endChapter = isChapterScope ? (startChapter + 1) : ep.chapterCount();
            const QList<BookChapter> chaps = ep.chapters();

            for (int i = startChapter; i < endChapter && totalFound < maxTotalResults; ++i) {
                if (m_cancelled) break;
                QString plain = fastStripHtmlForSearch(ep.getChapterContent(i), false);
                QString chTitle = (i < chaps.size()) ? chaps[i].title : QString("Chương %1").arg(i + 1);
                collectMatchesInPlainText(plain, q, i, chTitle, QString("Kết quả %1 trong chương"),
                                          isChapterScope, 10, maxTotalResults, totalFound, results, m_cancelled);
            }
            ep.close();
        }
    } else if (m_params.format == "fb2") {
        Fb2Parser fb;
        if (fb.open(m_params.filePath)) {
            int startChapter = (isChapterScope && fb.chapterCount() > 0) ? qBound(0, m_params.currentChapterIndex, fb.chapterCount() - 1) : 0;
            int endChapter = isChapterScope ? (startChapter + 1) : fb.chapterCount();
            const QList<BookChapter> chaps = fb.chapters();

            for (int i = startChapter; i < endChapter && totalFound < maxTotalResults; ++i) {
                if (m_cancelled) break;
                QString plain = fastStripHtmlForSearch(fb.getChapterContent(i), false);
                QString chTitle = (i < chaps.size()) ? chaps[i].title : QString("Phần %1").arg(i + 1);
                collectMatchesInPlainText(plain, q, i, chTitle, QString("Kết quả %1 trong chương"),
                                          isChapterScope, 10, maxTotalResults, totalFound, results, m_cancelled);
            }
            fb.close();
        }
    } else if (m_params.format == "txt" || m_params.format == "md" || m_params.format == "markdown" || m_params.format == "html" || m_params.format == "htm") {
        TxtParser tp;
        if (tp.open(m_params.filePath)) {
            int startChapter = (isChapterScope && tp.chapterCount() > 0) ? qBound(0, m_params.currentChapterIndex, tp.chapterCount() - 1) : 0;
            int endChapter = isChapterScope ? (startChapter + 1) : tp.chapterCount();
            const QList<BookChapter> chaps = tp.chapters();

            for (int i = startChapter; i < endChapter && totalFound < maxTotalResults; ++i) {
                if (m_cancelled) break;
                QString plain = fastStripHtmlForSearch(tp.getChapterContent(i), true);
                QString chTitle = (i < chaps.size()) ? chaps[i].title : QString("Chương %1").arg(i + 1);
                collectMatchesInPlainText(plain, q, i, chTitle, QString("Kết quả %1 trong chương"),
                                          isChapterScope, 10, maxTotalResults, totalFound, results, m_cancelled);
            }
            tp.close();
        }
    } else if (m_params.format == "mobi" || m_params.format == "azw" || m_params.format == "azw3" || m_params.format == "kf8" || m_params.format == "prc") {
        MobiParser mp;
        if (mp.open(m_params.filePath)) {
            int startChapter = (isChapterScope && mp.chapterCount() > 0) ? qBound(0, m_params.currentChapterIndex, mp.chapterCount() - 1) : 0;
            int endChapter = isChapterScope ? (startChapter + 1) : mp.chapterCount();
            const QList<BookChapter> chaps = mp.chapters();

            for (int i = startChapter; i < endChapter && totalFound < maxTotalResults; ++i) {
                if (m_cancelled) break;
                QString plain = fastStripHtmlForSearch(mp.getChapterContent(i), false);
                QString chTitle = (i < chaps.size()) ? chaps[i].title : QString("Chương %1").arg(i + 1);
                collectMatchesInPlainText(plain, q, i, chTitle, QString("Kết quả %1 trong chương"),
                                          isChapterScope, 10, maxTotalResults, totalFound, results, m_cancelled);
            }
            mp.close();
        }
    } else if (!m_params.currentPdfText.isEmpty()) {
        collectMatchesInPlainText(m_params.currentPdfText, q, m_params.currentChapterIndex,
                                  QString("Trang %1").arg(m_params.currentChapterIndex),
                                  QString("Kết quả %1 (Trang %2)").arg("%1").arg(m_params.currentChapterIndex),
                                  isChapterScope, 15, maxTotalResults, totalFound, results, m_cancelled);
        for (int ri = 0; ri < results.size(); ++ri) {
            QVariantMap rm = results[ri].toMap();
            rm["approxPage"] = m_params.currentChapterIndex;
            rm["approxTotalPages"] = 1;
            results[ri] = rm;
        }
    }

    if (!m_cancelled) {
        emit searchCompleted(results);
    }
}

// ============================================================================
// ScanWorker Implementation
// ============================================================================

ScanWorker::ScanWorker(const QStringList &searchRoots, const QString &cacheDir, QObject *parent)
    : QThread(parent)
    , m_searchRoots(searchRoots)
    , m_cacheDir(cacheDir)
    , m_cancelled(0)
    , m_emitPartial(0)
{
}

ScanWorker::~ScanWorker()
{
    cancel();
    wait();
}

void ScanWorker::setPrefsSnapshot(const ScanPrefsSnapshot &prefs)
{
    m_prefs = prefs;
}

void ScanWorker::cancel(bool emitPartial)
{
    if (emitPartial) {
        m_emitPartial.fetchAndStoreOrdered(1);
    }
    m_cancelled.fetchAndStoreOrdered(1);
}

void ScanWorker::extractSeriesFromTitleOrFile(const QString &title, const QString &fileName, QString &outSeries, int &outIndex)
{
    if (!outSeries.isEmpty()) return;

    QRegExp reBrackets = minimalRx("^\\[([^\\]#]+)(?:[\\s_\\-–#]+|[\\s_\\-–#]+(?:Tập|Quyển|Book|Vol|Volume|Part|Phần|#)\\s*)(\\d+)\\]", Qt::CaseInsensitive);
    if (reBrackets.indexIn(title) != -1 || reBrackets.indexIn(fileName) != -1) {
        outSeries = reBrackets.cap(1).trimmed();
        outIndex = reBrackets.cap(2).toInt();
        return;
    }

    QRegExp reParens = minimalRx("\\(([^\\)#]+)(?:[\\s_\\-–#,]+|[\\s_\\-–#,]+(?:Tập|Quyển|Book|Vol|Volume|Part|Phần|#)\\s*)(\\d+)\\)", Qt::CaseInsensitive);
    if (reParens.indexIn(title) != -1 || reParens.indexIn(fileName) != -1) {
        outSeries = reParens.cap(1).trimmed();
        outIndex = reParens.cap(2).toInt();
        return;
    }

    QRegExp reDash("^(.*)\\s*[-–]\\s*(?:Tập|Quyển|Book|Vol|Volume|Part|Phần|#)\\s*(\\d+)\\s*[-–]", Qt::CaseInsensitive);
    if (reDash.indexIn(title) != -1 || reDash.indexIn(fileName) != -1) {
        outSeries = reDash.cap(1).trimmed();
        outIndex = reDash.cap(2).toInt();
        return;
    }
}

static QString defaultAuthorLabelForExt(const QString &ext)
{
    if (ext == "epub") return QString("EPUB eBook");
    if (ext == "txt") return QString::fromUtf8("Văn bản TXT");
    if (ext == "md" || ext == "markdown") return QString("Markdown");
    if (ext == "html" || ext == "htm") return QString("Web / HTML");
    if (ext == "fb2") return QString("FB2 FictionBook");
    if (ext == "pdf") return QString::fromUtf8("Tài liệu PDF");
    if (ext == "djvu" || ext == "djv") return QString::fromUtf8("Tài liệu DjVu");
    if (ext == "cbz") return QString::fromUtf8("Truyện tranh CBZ");
    if (ext == "mobi" || ext == "prc") return QString::fromUtf8("Sách điện tử MOBI");
    if (ext == "azw" || ext == "azw3" || ext == "kf8") return QString::fromUtf8("Sách Kindle AZW3");
    return QString::fromUtf8("Tài liệu");
}

QHash<QString, QString> ScanWorker::indexCoverCache(const QString &cacheDir)
{
    QHash<QString, QString> result;
    if (cacheDir.isEmpty()) return result;

    QDir dir(cacheDir);
    if (!dir.exists()) return result;

    const QStringList files = dir.entryList(QDir::Files | QDir::NoSymLinks, QDir::Unsorted);
    QHash<QString, int> bestRank;
    result.reserve(files.size());
    bestRank.reserve(files.size());

    foreach (const QString &name, files) {
        int dot = name.lastIndexOf(QLatin1Char('.'));
        if (dot <= 0) continue;
        QString ext = name.mid(dot + 1).toLower();
        int rank = 0;
        if (ext == QLatin1String("jpg")) rank = 4;
        else if (ext == QLatin1String("jpeg")) rank = 3;
        else if (ext == QLatin1String("png")) rank = 2;
        else if (ext == QLatin1String("webp")) rank = 1;
        else continue;

        QString base = name.left(dot);
        if (rank > bestRank.value(base, 0)) {
            bestRank.insert(base, rank);
            result.insert(base, cacheDir + QLatin1Char('/') + name);
        }
    }
    return result;
}

void ScanWorker::scanDir(const QString &dirPath, int depth, QSet<QString> &visitedDirs, QSet<QString> &addedPaths,
                         const QHash<QString, QString> &coverCache, QList<QVariantMap> &books)
{
    if (depth > 12 || m_cancelled) return;

    QDir dir(dirPath);
    if (!dir.exists()) return;

    QString canon = dir.canonicalPath();
    if (canon.isEmpty() || visitedDirs.contains(canon)) return;
    visitedDirs.insert(canon);

    QFileInfoList allFiles = dir.entryInfoList(QDir::Files | QDir::NoSymLinks, QDir::Unsorted);
    foreach (const QFileInfo &fi, allFiles) {
        if (m_cancelled) return;

        QString ext = fi.suffix().toLower();
        if (!isSupportedBookExt(ext)) continue;

        QString absPath = fi.absoluteFilePath();
        if (addedPaths.contains(absPath)) continue;
        addedPaths.insert(absPath);

        if (m_prefs.hiddenPaths.contains(absPath)) {
            continue;
        }

        QString rawName = fi.completeBaseName().replace('_', ' ');
        QString bookTitle = rawName;
        QString bookAuthor = defaultAuthorLabelForExt(ext);
        QString bookSeries = "";
        int bookSeriesIndex = 0;
        QString cover = "";
        QString formatBadge = ext.toUpper();

        QString hash = QString(QCryptographicHash::hash(absPath.toUtf8(), QCryptographicHash::Md5).toHex());

        QString cachedTitle = m_prefs.cachedTitles.value(absPath);
        QString cachedAuthor = m_prefs.cachedAuthors.value(absPath);
        if (cachedTitle.isEmpty() && m_prefs.lastBookPath == absPath) {
            cachedTitle = m_prefs.lastBookTitle;
            cachedAuthor = m_prefs.lastBookAuthor;
        }

        if (!cachedTitle.isEmpty()) {
            bookTitle = cachedTitle;
            if (!cachedAuthor.isEmpty()) {
                bookAuthor = cachedAuthor;
            }
        }

        cover = coverCache.value(hash);

        bool dirtyMeta = false;
        bool dirtySeries = false;

        // Keep ScanWorker pure filesystem + cache lookup (~1-2s for 1,000+ books);
        // uncached covers are extracted asynchronously afterwards by CoverExtractWorker.
        if (cachedTitle.isEmpty()) {
            dirtyMeta = true;
        }

        splitTitleAuthorIfGeneric(rawName, bookTitle, bookAuthor);

        qint64 size = fi.size();
        QString fileSizeStr;
        if (size < 1024 * 1024) {
            fileSizeStr = QString("%1 KB").arg(qMax((qint64)1, size / 1024));
        } else {
            fileSizeStr = QString("%1 MB").arg(QString::number(size / (1024.0 * 1024.0), 'f', 1));
        }

        QDateTime modTime = fi.lastModified();

        if (bookSeries.isEmpty()) {
            if (m_prefs.cachedSeries.contains(absPath)) {
                bookSeries = m_prefs.cachedSeries.value(absPath);
                bookSeriesIndex = m_prefs.cachedSeriesIdx.value(absPath, 0);
            } else {
                extractSeriesFromTitleOrFile(bookTitle, rawName, bookSeries, bookSeriesIndex);
                dirtySeries = true;
            }
        }

        int savedProg = m_prefs.progressPct.value(absPath, 0);

        QVariantMap bookMap;
        bookMap["title"] = bookTitle;
        bookMap["author"] = bookAuthor;
        bookMap["series"] = bookSeries;
        bookMap["seriesIndex"] = bookSeriesIndex;
        bookMap["filePath"] = absPath;
        bookMap["path"] = absPath;
        bookMap["cover"] = cover;
        bookMap["format"] = (ext == "djv") ? QString("djvu") : ext;
        bookMap["formatBadge"] = formatBadge;
        bookMap["fileSize"] = fileSizeStr;
        bookMap["fileSizeBytes"] = size;
        bookMap["fileSizeSort"] = QString("%1").arg(size, 14, 10, QChar('0'));
        bookMap["dateModified"] = modTime.toString("dd/MM/yyyy");
        bookMap["modifiedIso"] = modTime.toString("yyyy-MM-dd hh:mm:ss");
        bookMap["modifiedTimestamp"] = (qint64)modTime.toTime_t();
        bookMap["progress"] = savedProg;
        bookMap["progressStr"] = savedProg > 0 ? QString("%1%").arg(savedProg) : QString("0%");
        bookMap["isCompleted"] = (savedProg >= 100);
        bookMap["isFavorite"] = m_prefs.favorites.contains(absPath);
        bookMap["isReadingList"] = m_prefs.readingList.contains(absPath);
        bookMap["isOpened"] = m_prefs.opened.contains(absPath);
        if (dirtyMeta) bookMap["_dirtyMeta"] = true;
        if (dirtySeries) bookMap["_dirtySeries"] = true;

        books.append(bookMap);
    }

    QFileInfoList dirEntries = dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks, QDir::Unsorted);
    foreach (const QFileInfo &subDir, dirEntries) {
        if (m_cancelled) return;
        if (shouldSkipScanDir(subDir)) {
            continue;
        }
        scanDir(subDir.absoluteFilePath(), depth + 1, visitedDirs, addedPaths, coverCache, books);
    }
}

void ScanWorker::run()
{
    QList<QVariantMap> books;
    QSet<QString> addedPaths;
    QSet<QString> visitedDirs;
    const QHash<QString, QString> coverCache = indexCoverCache(m_cacheDir);

    foreach (const QString &rootPath, m_searchRoots) {
        if (m_cancelled) break;
        scanDir(rootPath, 0, visitedDirs, addedPaths, coverCache, books);
    }

    if (!m_cancelled || (m_emitPartial && !books.isEmpty())) {
        emit scanCompleted(books);
    }
}

// =============================================================================
// CoverExtractWorker Implementation (Asynchronous Background Cover Extraction)
// =============================================================================

CoverExtractWorker::CoverExtractWorker(const QStringList &bookPaths, const QString &cacheDir, QObject *parent)
    : QThread(parent)
    , m_bookPaths(bookPaths)
    , m_cacheDir(cacheDir)
    , m_cancelled(0)
{
}

CoverExtractWorker::~CoverExtractWorker()
{
    cancel();
    wait();
}

void CoverExtractWorker::cancel()
{
    m_cancelled.fetchAndStoreOrdered(1);
}

void CoverExtractWorker::run()
{
    foreach (const QString &path, m_bookPaths) {
        if (m_cancelled) break;

        QFileInfo fi(path);
        if (!fi.exists()) continue;
        if (fi.size() > 80 * 1024 * 1024) continue; // Skip files >80MB

        QString ext = fi.suffix().toLower();
        QString hash = QString(QCryptographicHash::hash(path.toUtf8(), QCryptographicHash::Md5).toHex());
        QString existingCover = findCachedCoverFile(m_cacheDir, hash);
        QString cachedNoCover = m_cacheDir + "/" + hash + ".nocover";

        if (!existingCover.isEmpty()) {
            emit coverExtracted(path, existingCover);
            continue;
        }
        if (QFile::exists(cachedNoCover)) {
            continue;
        }

        QString cover;
        if (ext == "epub") {
            EpubParser ep;
            if (ep.open(path)) {
                cover = ep.extractCover(m_cacheDir);
                ep.close();
            }
        } else if (ext == "mobi" || ext == "azw" || ext == "azw3" || ext == "kf8" || ext == "prc") {
            MobiParser mp;
            if (mp.open(path)) {
                cover = mp.extractCover(m_cacheDir);
                mp.close();
            }
        } else if (ext == "fb2") {
            Fb2Parser fb;
            if (fb.open(path)) {
                cover = fb.extractCover(m_cacheDir);
                fb.close();
            }
        } else if (ext == "cbz") {
            CbzParser cp;
            if (cp.open(path)) {
                cover = cp.extractCover(m_cacheDir);
                cp.close();
            }
        }

        if (!cover.isEmpty() && QFile::exists(cover)) {
            emit coverExtracted(path, cover);
        } else {
            // Write marker file to avoid re-attempting corrupt or coverless books
            QFile noCov(cachedNoCover);
            if (noCov.open(QIODevice::WriteOnly)) {
                noCov.close();
            }
        }

        // Yield 15ms so GUI thread remains 100% responsive
        msleep(15);
    }
}

ImportMetaWorker::ImportMetaWorker(const QString &cacheDir, QObject *parent)
    : QThread(parent)
    , m_cacheDir(cacheDir)
    , m_cancelled(0)
{
}

ImportMetaWorker::~ImportMetaWorker()
{
    cancel();
    wait();
}

void ImportMetaWorker::enqueue(const QString &filePath)
{
    QMutexLocker locker(&m_mutex);
    if (!m_queue.contains(filePath)) {
        m_queue.append(filePath);
    }
}

bool ImportMetaWorker::hasPending()
{
    QMutexLocker locker(&m_mutex);
    return !m_queue.isEmpty();
}

void ImportMetaWorker::cancel()
{
    m_cancelled.fetchAndStoreOrdered(1);
}

void ImportMetaWorker::run()
{
    while (!m_cancelled) {
        QString filePath;
        {
            QMutexLocker locker(&m_mutex);
            if (m_queue.isEmpty()) break;
            filePath = m_queue.takeFirst();
        }

        QFileInfo fi(filePath);
        if (!fi.exists() || !fi.isFile()) continue;

        QString absPath = fi.canonicalFilePath();
        if (absPath.isEmpty()) absPath = fi.absoluteFilePath();

        QString ext = fi.suffix().toLower();
        QString rawName = fi.completeBaseName().replace('_', ' ');
        QString bookTitle = rawName;
        QString bookAuthor = defaultAuthorLabelForExt(ext);
        QString bookSeries;
        int bookSeriesIndex = 0;
        bool saveTitle = false;
        bool saveAuthor = false;

        QString hash = QString(QCryptographicHash::hash(absPath.toUtf8(), QCryptographicHash::Md5).toHex());
        QString cover = findCachedCoverFile(m_cacheDir, hash);

        if (ext == "epub") {
            EpubParser ep;
            if (ep.open(absPath, true)) {
                if (cover.isEmpty()) cover = ep.extractCover(m_cacheDir);
                if (!ep.title().isEmpty()) { bookTitle = ep.title(); saveTitle = true; }
                if (!ep.author().isEmpty() && ep.author() != "Unknown Author") { bookAuthor = ep.author(); saveAuthor = true; }
                if (!ep.series().isEmpty()) { bookSeries = ep.series(); bookSeriesIndex = ep.seriesIndex(); }
                ep.close();
            }
        } else if (ext == "fb2") {
            Fb2Parser fb;
            if (fb.open(absPath, true)) {
                if (cover.isEmpty()) cover = fb.extractCover(m_cacheDir);
                if (!fb.title().isEmpty()) { bookTitle = fb.title(); saveTitle = true; }
                if (!fb.author().isEmpty()) { bookAuthor = fb.author(); saveAuthor = true; }
                if (!fb.series().isEmpty()) { bookSeries = fb.series(); bookSeriesIndex = fb.seriesIndex(); }
                fb.close();
            }
        } else if (ext == "cbz") {
            CbzParser cp;
            if (cp.open(absPath, true)) {
                if (cover.isEmpty()) cover = cp.extractCover(m_cacheDir);
                if (!cp.title().isEmpty()) { bookTitle = cp.title(); saveTitle = true; }
                if (!cp.author().isEmpty()) { bookAuthor = cp.author(); saveAuthor = true; }
                if (!cp.series().isEmpty()) { bookSeries = cp.series(); bookSeriesIndex = cp.seriesIndex(); }
                cp.close();
            }
        } else if (ext == "mobi" || ext == "azw" || ext == "azw3" || ext == "kf8" || ext == "prc") {
            MobiParser mp;
            if (mp.open(absPath, true)) {
                if (cover.isEmpty()) cover = mp.extractCover(m_cacheDir);
                if (!mp.title().isEmpty()) { bookTitle = mp.title(); saveTitle = true; }
                if (!mp.author().isEmpty()) { bookAuthor = mp.author(); saveAuthor = true; }
                if (!mp.series().isEmpty()) { bookSeries = mp.series(); bookSeriesIndex = mp.seriesIndex(); }
                mp.close();
            }
        } else if (ext == "pdf") {
            // Read /Title and /Author without instantiating PdfParser/LibrisPdfCore on a background worker thread.
            QString pdfTitle;
            QString pdfAuthor;
            if (PdfParser::readBasicPdfMetadata(absPath, pdfTitle, pdfAuthor)) {
                if (!pdfTitle.isEmpty()) { bookTitle = pdfTitle; saveTitle = true; }
                if (!pdfAuthor.isEmpty() && !isGenericBookAuthor(pdfAuthor)) { bookAuthor = pdfAuthor; saveAuthor = true; }
            }
        }

        splitTitleAuthorIfGeneric(rawName, bookTitle, bookAuthor);
        if (!isGenericBookAuthor(bookAuthor)) {
            saveTitle = true;
            saveAuthor = true;
        }

        if (bookSeries.isEmpty()) {
            ScanWorker::extractSeriesFromTitleOrFile(bookTitle, rawName, bookSeries, bookSeriesIndex);
        }

        qint64 size = fi.size();
        QString fileSizeStr = (size < 1024 * 1024)
            ? QString("%1 KB").arg(qMax((qint64)1, size / 1024))
            : QString("%1 MB").arg(QString::number(size / (1024.0 * 1024.0), 'f', 1));
        QDateTime modTime = fi.lastModified();

        QVariantMap bookMap;
        bookMap["title"] = bookTitle;
        bookMap["author"] = bookAuthor;
        bookMap["series"] = bookSeries;
        bookMap["seriesIndex"] = bookSeriesIndex;
        bookMap["filePath"] = absPath;
        bookMap["path"] = absPath;
        bookMap["cover"] = cover;
        bookMap["format"] = (ext == "djv") ? QString("djvu") : ext;
        bookMap["formatBadge"] = ext.toUpper();
        bookMap["fileSize"] = fileSizeStr;
        bookMap["fileSizeBytes"] = size;
        bookMap["fileSizeSort"] = QString("%1").arg(size, 14, 10, QChar('0'));
        bookMap["dateModified"] = modTime.toString("dd/MM/yyyy");
        bookMap["modifiedIso"] = modTime.toString("yyyy-MM-dd hh:mm:ss");
        bookMap["modifiedTimestamp"] = (qint64)modTime.toTime_t();
        if (saveTitle) bookMap["_saveTitle"] = true;
        if (saveAuthor) bookMap["_saveAuthor"] = true;

        if (!m_cancelled) {
            emit bookMetaExtracted(bookMap);
        }
        msleep(5);
    }
}

PdfOcrWorker::PdfOcrWorker(const QString &filePath, const QString &password, int pageNumber, int rotDeg, int generation, QObject *parent)
    : QThread(parent)
    , m_filePath(filePath)
    , m_password(password)
    , m_pageNumber(pageNumber)
    , m_rotDeg(rotDeg)
    , m_generation(generation)
    , m_cancelled(0)
{
}

PdfOcrWorker::~PdfOcrWorker()
{
    cancel();
    wait();
}

void PdfOcrWorker::cancel()
{
    m_cancelled = 1;
}

bool PdfOcrWorker::matches(const QString &filePath, int pageNumber) const
{
    return !m_cancelled && m_pageNumber == pageNumber && m_filePath == filePath;
}

void PdfOcrWorker::run()
{
    if (m_cancelled || m_filePath.isEmpty()) return;
    bool ok = false;
    QVariantList words;
    QString text = PdfParser::executeStandaloneOcr(m_filePath, m_password, m_pageNumber, m_rotDeg, &ok, &words, &m_cancelled);
    if (!m_cancelled) {
        emit ocrFinished(m_generation, m_pageNumber, m_filePath, ok, text, words);
    }
}

EpubTocResolveWorker::EpubTocResolveWorker(const QString &filePath, int generation, QObject *parent)
    : QThread(parent)
    , m_filePath(filePath)
    , m_generation(generation)
    , m_cancelled(0)
{
}

EpubTocResolveWorker::~EpubTocResolveWorker()
{
    cancel();
    wait();
}

void EpubTocResolveWorker::cancel()
{
    m_cancelled.fetchAndStoreOrdered(1);
}

void EpubTocResolveWorker::run()
{
    if (m_cancelled || m_filePath.isEmpty()) return;
    EpubParser parser;
    if (!parser.open(m_filePath)) {
        if (!m_cancelled) {
            emit tocResolved(m_filePath, m_generation, QStringList(), QStringList());
        }
        return;
    }
    if (m_cancelled) return;
    parser.resolveFallbackChapterTitles(&m_cancelled);
    if (m_cancelled) return;

    const QList<EpubChapter> chapters = parser.chapters();
    const QList<EpubTocEntry> toc = parser.tocEntries();
    QStringList chapterTitles;
    chapterTitles.reserve(chapters.size());
    for (int i = 0; i < chapters.size(); ++i) {
        chapterTitles.append(chapters.at(i).title);
    }
    QStringList tocTitles;
    tocTitles.reserve(toc.size());
    for (int i = 0; i < toc.size(); ++i) {
        tocTitles.append(toc.at(i).title);
    }
    if (!m_cancelled) {
        emit tocResolved(m_filePath, m_generation, chapterTitles, tocTitles);
    }
}
