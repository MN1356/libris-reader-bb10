#ifndef QUOTECARDRENDERER_HPP
#define QUOTECARDRENDERER_HPP

#include <QtGui/QImage>
#include <QtGui/QPainter>
#include <QtGui/QLinearGradient>
#include <QtGui/QPen>
#include <QtGui/QColor>
#include <QtGui/QPolygon>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QPoint>
#include <QRect>
#include <QString>
#include <QStringList>
#include <QVector>

#include <ft2build.h>
#include FT_FREETYPE_H

namespace LibrisQuoteCard {

struct QuoteCardOptions {
    QString quoteText;
    QString bookTitle;
    QString author;
    QString note;
    QColor accent;
    bool darkObsidianStyle;
};

inline QString findFontFile(bool serif, bool bold)
{
    QStringList candidates;
    if (serif) {
        if (bold) {
            candidates << "/usr/fonts/font_repository/dejavu/DejaVuSerif-Bold.ttf"
                       << "/base/usr/fonts/font_repository/dejavu/DejaVuSerif-Bold.ttf"
                       << "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf";
        }
        candidates << "/usr/fonts/font_repository/dejavu/DejaVuSerif.ttf"
                   << "/base/usr/fonts/font_repository/dejavu/DejaVuSerif.ttf"
                   << "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf";
    }
    if (bold) {
        candidates << "/usr/fonts/font_repository/dejavu/DejaVuSans-Bold.ttf"
                   << "/base/usr/fonts/font_repository/dejavu/DejaVuSans-Bold.ttf"
                   << "/usr/fonts/font_repository/monotype/SlatePro-Bold.ttf"
                   << "/base/usr/fonts/font_repository/monotype/SlatePro-Medium.ttf"
                   << "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf";
    }
    candidates << "/usr/fonts/font_repository/dejavu/DejaVuSans.ttf"
               << "/base/usr/fonts/font_repository/dejavu/DejaVuSans.ttf"
               << "/usr/fonts/font_repository/monotype/SlatePro-Regular.ttf"
               << "/usr/fonts/font_repository/monotype/SlatePro.ttf"
               << "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf";

    foreach (const QString &path, candidates) {
        if (QFile::exists(path)) {
            return path;
        }
    }

    // Fallback: locate any bundled TTF/OTF font in BB10 system repository without calling QFontDatabase
    static QString cachedFallback;
    if (!cachedFallback.isEmpty() && QFile::exists(cachedFallback)) {
        return cachedFallback;
    }
    QStringList roots;
    roots << "/usr/fonts/font_repository" << "/base/usr/fonts/font_repository";
    foreach (const QString &root, roots) {
        if (!QDir(root).exists()) continue;
        QDirIterator it(root, QStringList() << "*.ttf" << "*.otf", QDir::Files, QDirIterator::Subdirectories);
        if (it.hasNext()) {
            cachedFallback = it.next();
            return cachedFallback;
        }
    }
    return QString();
}

inline int ftMeasureTextWidth(FT_Face face, int pxSize, const QString &text, int extraSpacing = 0)
{
    if (!face || text.isEmpty()) return 0;
    FT_Set_Pixel_Sizes(face, 0, static_cast<FT_UInt>(pxSize));
    const QVector<uint> cps = text.toUcs4();
    int width = 0;
    for (int i = 0; i < cps.size(); ++i) {
        FT_UInt gid = FT_Get_Char_Index(face, cps.at(i));
        if (FT_Load_Glyph(face, gid, FT_LOAD_DEFAULT) == 0) {
            width += static_cast<int>(face->glyph->advance.x >> 6);
            if (i + 1 < cps.size()) width += extraSpacing;
        }
    }
    return width;
}

inline QStringList ftWrapLines(FT_Face face, int pxSize, const QString &text, int maxWidth, int maxLines)
{
    QStringList lines;
    if (text.isEmpty() || maxLines <= 0) return lines;
    if (!face) {
        lines << text;
        return lines;
    }

    const QStringList paragraphs = text.split('\n');
    for (int p = 0; p < paragraphs.size() && lines.size() < maxLines; ++p) {
        QString para = paragraphs.at(p).simplified();
        if (para.isEmpty()) {
            if (!lines.isEmpty()) lines.append(QString());
            continue;
        }
        const QStringList words = para.split(' ', QString::SkipEmptyParts);
        QString curLine;
        for (int w = 0; w < words.size(); ++w) {
            const QString &word = words.at(w);
            QString candidate = curLine.isEmpty() ? word : (curLine + QLatin1Char(' ') + word);
            if (ftMeasureTextWidth(face, pxSize, candidate) <= maxWidth || curLine.isEmpty()) {
                curLine = candidate;
            } else {
                lines.append(curLine);
                if (lines.size() >= maxLines) {
                    QString &last = lines.last();
                    if (!last.endsWith(QString::fromUtf8("…"))) {
                        last = last.left(qMax(1, last.length() - 3)).trimmed() + QString::fromUtf8("…");
                    }
                    return lines;
                }
                curLine = word;
            }
        }
        if (!curLine.isEmpty() && lines.size() < maxLines) {
            lines.append(curLine);
        }
    }
    return lines;
}

inline QString ftElideText(FT_Face face, int pxSize, const QString &text, int maxWidth)
{
    if (!face || ftMeasureTextWidth(face, pxSize, text) <= maxWidth) return text;
    QString trimmed = text;
    const QString ell = QString::fromUtf8("…");
    while (trimmed.length() > 1 && ftMeasureTextWidth(face, pxSize, trimmed + ell) > maxWidth) {
        trimmed.chop(1);
    }
    return trimmed.trimmed() + ell;
}

inline void ftDrawLine(QImage &img, FT_Face face, int pxSize, int startX, int baselineY,
                       const QColor &color, const QString &text, int extraSpacing = 0)
{
    if (!face || text.isEmpty()) return;
    FT_Set_Pixel_Sizes(face, 0, static_cast<FT_UInt>(pxSize));
    const QVector<uint> cps = text.toUcs4();
    const int imgW = img.width();
    const int imgH = img.height();
    const int cr = color.red();
    const int cg = color.green();
    const int cb = color.blue();
    const int ca = color.alpha();

    int penX = startX;
    for (int i = 0; i < cps.size(); ++i) {
        FT_UInt gid = FT_Get_Char_Index(face, cps.at(i));
        if (FT_Load_Glyph(face, gid, FT_LOAD_RENDER) != 0) {
            continue;
        }
        FT_GlyphSlot slot = face->glyph;
        const FT_Bitmap &bm = slot->bitmap;
        const int gx = penX + slot->bitmap_left;
        const int gy = baselineY - slot->bitmap_top;

        if (bm.pixel_mode == FT_PIXEL_MODE_GRAY && bm.buffer) {
            for (int row = 0; row < bm.rows; ++row) {
                int dy = gy + row;
                if (dy < 0 || dy >= imgH) continue;
                QRgb *dstLine = reinterpret_cast<QRgb *>(img.scanLine(dy));
                const unsigned char *srcRow = bm.buffer + row * bm.pitch;
                for (int col = 0; col < bm.width; ++col) {
                    int dx = gx + col;
                    if (dx < 0 || dx >= imgW) continue;
                    unsigned int alpha = (static_cast<unsigned int>(srcRow[col]) * ca) / 255u;
                    if (alpha == 0) continue;
                    if (alpha >= 255u) {
                        dstLine[dx] = qRgb(cr, cg, cb);
                    } else {
                        QRgb bg = dstLine[dx];
                        unsigned int inv = 255u - alpha;
                        int nr = (cr * static_cast<int>(alpha) + qRed(bg) * static_cast<int>(inv)) / 255;
                        int ng = (cg * static_cast<int>(alpha) + qGreen(bg) * static_cast<int>(inv)) / 255;
                        int nb = (cb * static_cast<int>(alpha) + qBlue(bg) * static_cast<int>(inv)) / 255;
                        dstLine[dx] = qRgb(nr, ng, nb);
                    }
                }
            }
        }
        penX += static_cast<int>(slot->advance.x >> 6) + extraSpacing;
    }
}

inline QString renderQuoteCardToPng(const QuoteCardOptions &opts, const QString &fallbackDir)
{
    QString cleanQuote = opts.quoteText.trimmed();
    if (cleanQuote.isEmpty()) return QString();

    const int maxLen = opts.darkObsidianStyle ? 520 : 480;
    if (cleanQuote.length() > maxLen) {
        cleanQuote = cleanQuote.left(maxLen - 3).trimmed() + QString::fromUtf8("…");
    }

    const int W = 1080;
    const int H = 1080;
    QImage img(W, H, QImage::Format_ARGB32);
    img.fill(opts.darkObsidianStyle ? QColor(10, 9, 8) : QColor("#14110E"));

    // Geometric background, border, stripe & emblem only (never QFont/QPainter::drawText on BB10 Cascades!)
    {
        QPainter p(&img);
        p.setRenderHint(QPainter::Antialiasing, true);

        if (opts.darkObsidianStyle) {
            QLinearGradient bgGrad(0, 0, W, H);
            bgGrad.setColorAt(0.0, QColor(28, 24, 19));
            bgGrad.setColorAt(1.0, QColor(8, 7, 6));
            p.fillRect(0, 0, W, H, bgGrad);
            p.setPen(QPen(QColor(42, 37, 30), 2));
            p.drawRect(44, 44, W - 88, H - 88);
            p.setPen(QPen(QColor(212, 163, 89, 140), 2));
            p.drawRect(60, 60, W - 120, H - 120);
            p.setPen(QPen(QColor(212, 163, 89, 180), 3));
            p.drawLine(116, 865, W - 116, 865);

            // Mini Libris Emblem
            p.setPen(Qt::NoPen);
            p.setBrush(QColor(245, 239, 230));
            p.drawRect(808, 898, 10, 40);
            p.drawRect(808, 928, 30, 10);
            p.setBrush(QColor(212, 163, 89));
            QPolygon ribbonPoly;
            ribbonPoly << QPoint(825, 898) << QPoint(837, 898) << QPoint(837, 922) << QPoint(831, 916) << QPoint(825, 922);
            p.drawPolygon(ribbonPoly);
        } else {
            QRect cardRect(72, 72, 936, 936);
            p.fillRect(cardRect, QColor("#1D1915"));
            p.setPen(QPen(QColor("#2E2720"), 2));
            p.drawRect(cardRect);
            p.fillRect(QRect(72, 72, 10, 936), opts.accent);
            p.setPen(QPen(QColor("#3A3128"), 2));
            p.drawLine(130, 815, 950, 815);
        }
        p.end();
    }

    FT_Library ftLib = NULL;
    if (FT_Init_FreeType(&ftLib) == 0 && ftLib) {
        QString serifPath = findFontFile(true, false);
        QString serifBoldPath = findFontFile(true, true);
        QString sansPath = findFontFile(false, false);
        QString sansBoldPath = findFontFile(false, true);

        FT_Face serifFace = NULL, serifBoldFace = NULL, sansFace = NULL, sansBoldFace = NULL;
        if (!serifPath.isEmpty()) FT_New_Face(ftLib, serifPath.toUtf8().constData(), 0, &serifFace);
        if (!serifBoldPath.isEmpty()) FT_New_Face(ftLib, serifBoldPath.toUtf8().constData(), 0, &serifBoldFace);
        if (!sansPath.isEmpty()) FT_New_Face(ftLib, sansPath.toUtf8().constData(), 0, &sansFace);
        if (!sansBoldPath.isEmpty()) FT_New_Face(ftLib, sansBoldPath.toUtf8().constData(), 0, &sansBoldFace);

        if (!serifFace) serifFace = sansFace;
        if (!serifBoldFace) serifBoldFace = serifFace ? serifFace : sansBoldFace;
        if (!sansFace) sansFace = serifFace;
        if (!sansBoldFace) sansBoldFace = sansFace ? sansFace : serifBoldFace;

        const QColor markColor = opts.darkObsidianStyle ? QColor(212, 163, 89) : opts.accent;
        ftDrawLine(img, serifBoldFace, opts.darkObsidianStyle ? 120 : 96,
                   opts.darkObsidianStyle ? 112 : 126,
                   opts.darkObsidianStyle ? 190 : 185,
                   markColor, QString::fromUtf8("“"));

        // Quote text with automatic line wrapping + vertical centering inside quote box
        int len = cleanQuote.length();
        int qPx = (len <= 140) ? 44 : ((len <= 280) ? 36 : 30);
        int textX = opts.darkObsidianStyle ? 116 : 130;
        int textMaxW = opts.darkObsidianStyle ? (W - 232) : 820;
        QString trimmedNote = opts.note.trimmed();
        int boxTop = opts.darkObsidianStyle ? 245 : 225;
        int boxHeight = opts.darkObsidianStyle ? (trimmedNote.isEmpty() ? 560 : 445) : 550;
        int lineStep = qRound(qPx * 1.38);
        int maxLines = qMax(2, boxHeight / lineStep);
        QStringList qLines = ftWrapLines(serifFace, qPx, cleanQuote, textMaxW, maxLines);

        int totalTextH = qLines.size() * lineStep;
        int baseline = boxTop + qMax(qPx, (boxHeight - totalTextH) / 2 + qPx);
        for (int li = 0; li < qLines.size(); ++li) {
            ftDrawLine(img, serifFace, qPx, textX, baseline, QColor(245, 239, 230), qLines.at(li));
            baseline += lineStep;
        }

        // Optional personal note
        if (!trimmedNote.isEmpty()) {
            int nPx = 26;
            QString noteStr = QString::fromUtf8("Ghi chú: ") + trimmedNote;
            QStringList nLines = ftWrapLines(sansFace, nPx, noteStr, textMaxW, 3);
            int nBase = 735;
            for (int ni = 0; ni < nLines.size(); ++ni) {
                ftDrawLine(img, sansFace, nPx, textX, nBase, QColor(182, 173, 160), nLines.at(ni));
                nBase += qRound(nPx * 1.32);
            }
        }

        // Book Title & Author footer
        QString safeTitle = opts.bookTitle.trimmed().isEmpty() ? QString("Libris") : opts.bookTitle.trimmed();
        QString safeAuthor = opts.author.trimmed();
        if (opts.darkObsidianStyle) {
            int tPx = 30;
            ftDrawLine(img, sansBoldFace, tPx, 116, 926, QColor(245, 239, 230),
                       ftElideText(sansBoldFace, tPx, safeTitle, 610));
            if (!safeAuthor.isEmpty()) {
                int aPx = 23;
                ftDrawLine(img, sansFace, aPx, 116, 968, QColor(156, 148, 136),
                           ftElideText(sansFace, aPx, safeAuthor, 610));
            }
            ftDrawLine(img, sansBoldFace, 26, 850, 928, QColor(230, 192, 123), QString("LIBRIS"), 4);
        } else {
            int tPx = 28;
            ftDrawLine(img, sansBoldFace, tPx, 130, 874, opts.accent,
                       ftElideText(sansBoldFace, tPx, safeTitle, 820));
            QString metaStr = safeAuthor.isEmpty() ? QString("Libris • BlackBerry 10")
                                                   : (safeAuthor + QString::fromUtf8("  •  Libris"));
            ftDrawLine(img, sansFace, 21, 130, 920, QColor("#9C9488"),
                       ftElideText(sansFace, 21, metaStr, 820));
        }

        if (serifFace) FT_Done_Face(serifFace);
        if (serifBoldFace && serifBoldFace != serifFace) FT_Done_Face(serifBoldFace);
        if (sansFace && sansFace != serifFace) FT_Done_Face(sansFace);
        if (sansBoldFace && sansBoldFace != sansFace && sansBoldFace != serifBoldFace) FT_Done_Face(sansBoldFace);
        FT_Done_FreeType(ftLib);
    }

    QString outDir = "/accounts/1000/shared/photos";
    QDir().mkpath(outDir);
    if (!QDir().exists(outDir) || !QFileInfo(outDir).isWritable()) {
        outDir = fallbackDir;
        QDir().mkpath(outDir);
    }
    static qulonglong s_seq = 0;
    QString outPath = outDir + QString("/Libris_Quote_%1_%2.png")
                                   .arg(QDateTime::currentMSecsSinceEpoch())
                                   .arg(++s_seq);
    if (img.save(outPath, "PNG")) {
        return outPath;
    }
    return QString();
}

} // namespace LibrisQuoteCard

#endif // QUOTECARDRENDERER_HPP
