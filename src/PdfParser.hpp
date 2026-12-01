#ifndef PDFPARSER_HPP
#define PDFPARSER_HPP

#include <QObject>
#include <QString>
#include <QStringList>
#include <QList>
#include <QAtomicInt>
#include <QVariantList>
#include <bb/ImageData>
#include <bb/cascades/Image>
#include <QtGui/QImage>
#include "BookChapter.hpp"
#include "EpubParser.hpp"
#include "pdfabstractdocument.h"

class PdfParserPrivate;

class PdfParser : public QObject {
    Q_OBJECT
public:
    explicit PdfParser(QObject *parent = 0);
    virtual ~PdfParser();

    bool open(const QString &filePath, int targetPage = 1);
    void close();
    bool isOpen() const;

    QString title() const;
    QString author() const;
    QString series() const;
    int seriesIndex() const;
    QString coverPath() const;
    QString description() const;
    QString genre() const;
    int chapterCount() const;
    QList<BookChapter> chapters() const;
    QList<EpubTocEntry> tocEntries() const;

    QString extractCover(const QString &cacheDir);
    static QImage imageDataToQImage(const bb::ImageData &imgData, bool uninvert = false);
    static bool readBasicPdfMetadata(const QString &filePath, QString &outTitle, QString &outAuthor);

    // Reading & Navigation
    void navigateToPage(int pageNumber);
    void nextPage();
    void prevPage();
    int currentPage() const;

    bb::ImageData currentImageData() const;
    bb::cascades::Image currentImage() const;
    QString currentText() const;
    bool hasText() const;
    QString pageText(int pageNumber);
    QVariantList pageWordBoxes(int pageNumber);
    int nearestWordIndex(int pageNumber, double nx, double ny);
    QVariantMap buildSelection(int pageNumber, int idxA, int idxB);
    bool ocrJobSnapshot(int pageNumber, QString &outFilePath, QString &outPassword, int &outRotDeg) const;
    static QString executeStandaloneOcr(const QString &filePath, const QString &password, int pageNumber, int rotDeg,
                                        bool *outSuccess = NULL, QVariantList *outWords = NULL,
                                        const QAtomicInt *cancelled = NULL);
    void storeOcrResult(const QString &expectedFilePath, int pageNumber, const QVariantList &words, const QString &fullText);
    QString runPageOcr(int pageNumber, bool force = false, bool *outSuccess = NULL);
    QStringList pageIllustrationPaths(int pageNumber, const QString &cacheDir);
    bool hasOcrForPage(int pageNumber) const;
    bool hasEmbeddedOcr(int probeLimit = 5);
    int findNextTextPage(int startPage, int maxScanPages = 30);

    // Continuous stream rendering
    void requestStreamPage(int pageNumber, int focusPage = -1, int knownWidth = 0);
    void setStreamPriorityPage(int focusPage);
    bool hasStreamPage(int pageNumber, int generation = -1, int minWidth = 0) const;
    bb::ImageData streamPageImageData(int pageNumber) const;
    bb::ImageData takeStreamPageImageData(int pageNumber);
    void invalidateStreamCache();
    void storeStreamPage(int generation, int pageNumber, const bb::ImageData &img, const QString &pageText = QString());
    bool tryCompressedCache(int generation, int pageNumber);
    void storeCompressedPage(int generation, int pageNumber, const QByteArray &jpgData);

    // Display & Layout Controls
    void setScreenWidth(int width);
    void setZoom(double zoom);
    double zoom() const;
    void resetZoom();
    void zoomIn();
    void zoomOut();

    void rotate();
    bool isInvertedColors() const;
    void switchInvertedColors();
    bool isAutoCrop() const;
    void setAutoCrop(bool enabled);
    void switchAutoCrop();
    bool isTextReflow() const;
    void switchTextReflow();
    bool isPasswordProtected(const QString &filePath) const;
    void prepareForDestruction();

Q_SIGNALS:
    void pageRendered(int pageNumber);
    void streamPageRendered(int pageNumber);
    void needIndicator(bool enabled);
    void errorWhileOpening(int errorCode);
    void fileOpened(const QString &filePath);
    void fileClosed(const QString &filePath);

private Q_SLOTS:
    void onCorePageRendered(int number);
    void onStreamPageReady(int generation, int pageNumber);
    void onCoreSessionFileOpened(const QString &file);
    void onCoreSessionFileClosed(const QString &file);
    void onCoreNeedIndicator(bool enabled);
    void onCoreError(NSRAbstractDocument::NSRDocumentError error);

private:
    PdfParserPrivate *d;
    void parseMetadata();
    void parseToc();
    void flattenToc(const void *entryPtr, int level);
};

#endif // PDFPARSER_HPP
