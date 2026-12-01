#ifndef BOOKCHAPTER_HPP
#define BOOKCHAPTER_HPP

#include <QString>

struct BookChapter {
    QString id;
    QString href;
    QString title;
};

// Backwards-compatible alias for existing EPUB codebase
typedef BookChapter EpubChapter;

inline bool isGenericBookAuthor(const QString &author)
{
    QString a = author.trimmed().toLower();
    if (a.isEmpty()) return true;
    return (a == QString::fromUtf8("chưa rõ tác giả") ||
            a == QString::fromUtf8("tác giả không rõ") ||
            a == "unknown author" ||
            a == "unknown" ||
            a == "epub ebook" ||
            a == QString::fromUtf8("văn bản txt") ||
            a == "markdown" ||
            a == "web / html" ||
            a == "fb2 fictionbook" ||
            a == QString::fromUtf8("tài liệu pdf") ||
            a == QString::fromUtf8("tài liệu djvu") ||
            a == "pdf document" ||
            a == "djvu document" ||
            a == QString::fromUtf8("truyện tranh cbz") ||
            a == QString::fromUtf8("sách điện tử mobi") ||
            a == QString::fromUtf8("sách kindle azw3") ||
            a == QString::fromUtf8("tài liệu") ||
            a == "admin" ||
            a == "administrator" ||
            a == "user" ||
            a == "owner" ||
            a.startsWith("microsoft word"));
}

inline void splitTitleAuthorIfGeneric(const QString &rawBaseName, QString &title, QString &author)
{
    if (!isGenericBookAuthor(author)) return;
    QString cand = title.trimmed();
    if (cand.isEmpty()) cand = rawBaseName;
    cand.replace('_', ' ');
    cand = cand.simplified();
    int sepIdx = cand.lastIndexOf(" - ");
    if (sepIdx <= 0) return;
    QString left = cand.left(sepIdx).trimmed();
    QString right = cand.mid(sepIdx + 3).trimmed();
    if (!left.isEmpty() && right.length() >= 2) {
        title = left;
        author = right;
    }
}

#endif // BOOKCHAPTER_HPP
