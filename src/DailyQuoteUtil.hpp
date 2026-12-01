#ifndef DAILYQUOTEUTIL_HPP
#define DAILYQUOTEUTIL_HPP

#include <QList>
#include <QSet>
#include <QString>
#include <QVariantMap>

namespace LibrisQuoteRecall {

inline QString quoteBookKey(const QVariantMap &hl)
{
    QString fp = hl.value("filePath").toString().trimmed();
    if (!fp.isEmpty()) {
        return fp.toLower();
    }
    return hl.value("bookTitle").toString().trimmed().toLower();
}

// Picks up to maxQuotes (default 4) highlights for the Home screen recall carousel.
// When highlights exist across >= 2 distinct books, caps at 1 highlight per book;
// otherwise shows up to maxQuotes highlights from that single book.
inline QList<QVariantMap> selectHomeRecallQuotes(const QList<QVariantMap> &allHighlights, int maxQuotes = 4)
{
    QList<QVariantMap> valid;
    QSet<QString> distinctBooks;
    for (int i = 0; i < allHighlights.size(); ++i) {
        const QVariantMap &hl = allHighlights.at(i);
        if (hl.value("text").toString().trimmed().isEmpty()) {
            continue;
        }
        valid.append(hl);
        distinctBooks.insert(quoteBookKey(hl));
    }

    QList<QVariantMap> result;
    if (valid.isEmpty() || maxQuotes <= 0) {
        return result;
    }

    if (distinctBooks.size() >= 2) {
        QSet<QString> seenBooks;
        for (int i = 0; i < valid.size() && result.size() < maxQuotes; ++i) {
            QString bk = quoteBookKey(valid.at(i));
            if (seenBooks.contains(bk)) {
                continue;
            }
            seenBooks.insert(bk);
            result.append(valid.at(i));
        }
    } else {
        for (int i = 0; i < valid.size() && result.size() < maxQuotes; ++i) {
            result.append(valid.at(i));
        }
    }
    return result;
}

} // namespace LibrisQuoteRecall

#endif // DAILYQUOTEUTIL_HPP
