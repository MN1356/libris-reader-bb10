#include "PdfParser.hpp"
#include "pdfcore.h"
#include "pdfsession.h"
#include "pdftocentry.h"
#include "pdfrenderedpage.h"
#include "pdfrenderrequest.h"
#include "pdfabstractdocument.h"
#include "interfaces/ipdfsettings.h"
#include "mupdf_text_api.h"
#include "libris_ocr_api.h"

#include <QFileInfo>
#include <QFile>
#include <QDir>
#include <QBuffer>
#include <QTime>
#include <QtGui/QImage>
#include <bb/PixelFormat>
#include <QTextCodec>
#include <QCryptographicHash>
#include <QDebug>
#include <QThread>
#include <QMutex>
#include <QMutexLocker>
#include <QWaitCondition>
#include <QMap>
#include <QVector>
#include <QMetaObject>

// Serialize C wrapper calls across worker/UI threads; heap-allocated so detached threads never hit static teardown.
static QMutex * const s_mupdfMutex = new QMutex();
static QMutex * const s_ocrMutex = new QMutex();

struct PdfFastWord {
    double x0;
    double y0;
    double x1;
    double y1;
    int line;
    int block;
    QString text;
};

class LibrisPdfSettings : public INSRSettings {
public:
    bool autoCrop;
    bool invertedColors;
    bool starting;

    LibrisPdfSettings()
        : autoCrop(false)
        , invertedColors(false)
        , starting(false)
    {}

    virtual bool isWordWrap() const { return true; }
    virtual bool isInvertedColors() const { return invertedColors; }
    virtual bool isAutoCrop() const { return autoCrop; }
    virtual bool isEncodingAutodetection() const { return true; }
    virtual QString getTextEncoding() const { return QString::fromLatin1("UTF-8"); }
    virtual bool isStarting() const { return starting; }
};

static QByteArray librisImageDataToJpeg(const bb::ImageData &data, int quality = 84)
{
    int w = data.width();
    int h = data.height();
    if (w <= 0 || h <= 0) return QByteArray();
    const unsigned char *src = data.constPixels();
    int srcBpl = data.bytesPerLine();
    if (!src || srcBpl < w * 4) return QByteArray();

    QImage img(w, h, QImage::Format_RGB888);
    if (img.isNull()) return QByteArray();
    for (int y = 0; y < h; ++y) {
        const unsigned char *s = src + y * srcBpl;
        unsigned char *d = img.scanLine(y);
        for (int x = 0; x < w; ++x) {
            d[0] = s[0];
            d[1] = s[1];
            d[2] = s[2];
            s += 4;
            d += 3;
        }
    }
    QByteArray ba;
    QBuffer buf(&ba);
    buf.open(QIODevice::WriteOnly);
    img.save(&buf, "JPG", quality);
    return ba;
}

static bb::ImageData librisJpegToImageData(const QByteArray &jpg)
{
    if (jpg.isEmpty()) return bb::ImageData();
    QImage decoded = QImage::fromData(jpg, "JPG");
    if (decoded.isNull()) return bb::ImageData();
    if (decoded.format() != QImage::Format_RGB888) {
        decoded = decoded.convertToFormat(QImage::Format_RGB888);
    }
    int w = decoded.width();
    int h = decoded.height();
    bb::ImageData out(bb::PixelFormat::RGBX, w, h);
    unsigned char *dst = out.pixels();
    int dstBpl = out.bytesPerLine();
    for (int y = 0; y < h; ++y) {
        const unsigned char *s = decoded.constScanLine(y);
        unsigned char *d = dst + y * dstBpl;
        for (int x = 0; x < w; ++x) {
            d[0] = s[0];
            d[1] = s[1];
            d[2] = s[2];
            d[3] = 0xFF;
            s += 3;
            d += 4;
        }
    }
    return out;
}

class PdfStreamWorker : public QThread {
public:
    explicit PdfStreamWorker(PdfParser *parser)
        : QThread(parser)
        , m_parser(parser)
        , m_doc(NULL)
        , m_pendingDoc(NULL)
        , m_hasPendingDoc(false)
        , m_hasPendingMeta(false)
        , m_stop(false)
        , m_generation(0)
        , m_pageWidth(720)
        , m_focusPage(1)
        , m_activePage(0)
        , m_activeWidth(0)
        , m_docPageCount(0)
        , m_inverted(false)
        , m_autoCrop(false)
        , m_rotation(NSRAbstractDocument::NSR_DOCUMENT_ROTATION_0)
    {}

    virtual ~PdfStreamWorker() {
        stopWorker();
    }

    static inline int fastWidthFor(int fullWidth) {
        return qBound(400, fullWidth / 3, 540);
    }

    void setDocument(NSRAbstractDocument *doc, int gen, int pageWidth, bool inverted, bool autoCrop,
                     NSRAbstractDocument::NSRDocumentRotation rot,
                     const QString &filePath = QString(), const QString &password = QString(), int pageCount = 0) {
        QMutexLocker lock(&m_mutex);
        if (m_hasPendingDoc && m_pendingDoc && m_pendingDoc != doc) {
            delete m_pendingDoc;
        }
        m_pendingDoc = doc;
        m_hasPendingDoc = true;
        m_hasPendingMeta = true;
        m_pendingFilePath = filePath;
        m_pendingPassword = password;
        m_pendingPageCount = pageCount;
        m_generation = gen;
        m_pageWidth = qMax(240, pageWidth);
        m_inverted = inverted;
        m_autoCrop = autoCrop;
        m_rotation = rot;
        m_fastQueue.clear();
        m_hiresQueue.clear();
        m_activeWidth = 0;
        m_cond.wakeOne();
    }

    void updateSettings(int gen, int pageWidth, bool inverted, bool autoCrop,
                        NSRAbstractDocument::NSRDocumentRotation rot) {
        QMutexLocker lock(&m_mutex);
        m_generation = gen;
        m_pageWidth = qMax(240, pageWidth);
        m_inverted = inverted;
        m_autoCrop = autoCrop;
        m_rotation = rot;
        m_fastQueue.clear();
        m_hiresQueue.clear();
        m_activeWidth = 0;
        m_cond.wakeOne();
    }

    void setFocusPage(int focusPage) {
        if (focusPage < 1) return;
        QMutexLocker lock(&m_mutex);
        m_focusPage = focusPage;
        for (int i = m_fastQueue.size() - 1; i >= 0; --i) {
            if (qAbs(m_fastQueue.at(i) - m_focusPage) > 6) {
                m_fastQueue.removeAt(i);
            }
        }
        for (int i = m_hiresQueue.size() - 1; i >= 0; --i) {
            if (qAbs(m_hiresQueue.at(i) - m_focusPage) > 1) {
                m_hiresQueue.removeAt(i);
            }
        }
    }

    void enqueuePage(int pageNumber, int gen, int focusPage, int knownWidth = 0) {
        if (pageNumber < 1) return;
        QMutexLocker lock(&m_mutex);
        if (gen != m_generation || m_stop) return;
        if (!m_doc && !m_hasPendingDoc && m_filePath.isEmpty() && m_pendingFilePath.isEmpty()) return;
        if (focusPage >= 1) {
            m_focusPage = focusPage;
            for (int i = m_fastQueue.size() - 1; i >= 0; --i) {
                if (qAbs(m_fastQueue.at(i) - m_focusPage) > 6) {
                    m_fastQueue.removeAt(i);
                }
            }
            for (int i = m_hiresQueue.size() - 1; i >= 0; --i) {
                if (qAbs(m_hiresQueue.at(i) - m_focusPage) > 1) {
                    m_hiresQueue.removeAt(i);
                }
            }
        }
        if (qAbs(pageNumber - m_focusPage) > 5) {
            return;
        }
        QString activePath = !m_pendingFilePath.isEmpty() ? m_pendingFilePath : m_filePath;
        bool progressive = (activePath.endsWith(".pdf", Qt::CaseInsensitive) && m_pageWidth > 960);
        if (!progressive) {
            if (knownWidth >= m_pageWidth) return;
            if (pageNumber == m_activePage || m_fastQueue.contains(pageNumber)) {
                return;
            }
            m_fastQueue.append(pageNumber);
            m_cond.wakeOne();
            return;
        }

        if (knownWidth >= m_pageWidth) return;
        int fastW = fastWidthFor(m_pageWidth);
        bool added = false;
        if (knownWidth < fastW && pageNumber != m_activePage && !m_fastQueue.contains(pageNumber)) {
            m_fastQueue.append(pageNumber);
            added = true;
        }
        if (qAbs(pageNumber - m_focusPage) <= 1 &&
            !(m_activePage == pageNumber && m_activeWidth >= m_pageWidth) &&
            !m_hiresQueue.contains(pageNumber)) {
            m_hiresQueue.append(pageNumber);
            added = true;
        }
        if (added) {
            m_cond.wakeOne();
        }
    }

    void markPageFullRes(int pageNumber, int gen) {
        if (pageNumber < 1) return;
        QMutexLocker lock(&m_mutex);
        if (gen != m_generation || m_stop) return;
        m_fastQueue.removeAll(pageNumber);
        m_hiresQueue.removeAll(pageNumber);
    }

    bool stopWorker() {
        {
            QMutexLocker lock(&m_mutex);
            m_stop = true;
            m_parser = NULL;
            m_fastQueue.clear();
            m_hiresQueue.clear();
            m_cond.wakeAll();
        }
        const bool stopped = wait(5000);
        if (stopped) {
            if (m_pendingDoc) {
                delete m_pendingDoc;
                m_pendingDoc = NULL;
                m_hasPendingDoc = false;
            }
            if (m_doc) {
                delete m_doc;
                m_doc = NULL;
            }
        }
        return stopped;
    }

protected:
    virtual void run() {
        for (;;) {
            int pageNumber = 0;
            int gen = 0;
            int pageWidth = 720;
            int targetWidth = 720;
            bool isHiResPass = true;
            bool inverted = false;
            bool autoCrop = false;
            NSRAbstractDocument::NSRDocumentRotation rot = NSRAbstractDocument::NSR_DOCUMENT_ROTATION_0;
            QString curPath;
            QString curPw;

            {
                QMutexLocker lock(&m_mutex);
                m_activePage = 0;
                m_activeWidth = 0;
                while (!m_stop && !m_hasPendingDoc && !m_hasPendingMeta &&
                       m_fastQueue.isEmpty() && m_hiresQueue.isEmpty()) {
                    m_cond.wait(&m_mutex);
                }
                if (m_hasPendingMeta) {
                    m_filePath = m_pendingFilePath;
                    m_password = m_pendingPassword;
                    m_docPageCount = m_pendingPageCount;
                    m_hasPendingMeta = false;
                }
                if (m_hasPendingDoc) {
                    NSRAbstractDocument *oldDoc = m_doc;
                    m_doc = m_pendingDoc;
                    m_pendingDoc = NULL;
                    m_hasPendingDoc = false;
                    lock.unlock();
                    if (oldDoc) delete oldDoc;
                    lock.relock();
                }
                if (m_stop) {
                    break;
                }
                bool isPdfPath = m_filePath.endsWith(".pdf", Qt::CaseInsensitive);
                if ((m_fastQueue.isEmpty() && m_hiresQueue.isEmpty()) || (!isPdfPath && !m_doc)) {
                    continue;
                }
                bool progressive = (isPdfPath && m_pageWidth > 960);
                bool poppedFast = true;
                int picked = 0;
                if (progressive) {
                    picked = takeClosestPage(m_fastQueue, m_focusPage, 1);
                    if (picked > 0) {
                        poppedFast = true;
                    } else if (m_hiresQueue.removeOne(m_focusPage)) {
                        picked = m_focusPage;
                        poppedFast = false;
                    }
                }
                if (picked <= 0) {
                    if (!m_fastQueue.isEmpty()) {
                        picked = takeClosestPage(m_fastQueue, m_focusPage);
                        poppedFast = true;
                    } else {
                        picked = takeClosestPage(m_hiresQueue, m_focusPage);
                        poppedFast = false;
                    }
                }
                pageNumber = picked;
                gen = m_generation;
                pageWidth = m_pageWidth;
                if (progressive && poppedFast) {
                    targetWidth = fastWidthFor(pageWidth);
                    isHiResPass = false;
                } else {
                    targetWidth = pageWidth;
                    isHiResPass = true;
                }
                m_activePage = pageNumber;
                m_activeWidth = targetWidth;
                inverted = m_inverted;
                autoCrop = m_autoCrop;
                rot = m_rotation;
                curPath = m_filePath;
                curPw = m_password;
                PdfParser *cacheParser = m_parser;

                if (cacheParser && cacheParser->hasStreamPage(pageNumber, gen, targetWidth)) {
                    QMetaObject::invokeMethod(cacheParser, "onStreamPageReady", Qt::QueuedConnection,
                                              Q_ARG(int, gen), Q_ARG(int, pageNumber));
                    continue;
                }

                // Compressed cache only holds full-res renders, so hitting it satisfies any pass cleanly.
                if (cacheParser && cacheParser->tryCompressedCache(gen, pageNumber)) {
                    qDebug() << "[PdfStreamWorker] cache-hit pg=" << pageNumber;
                    QMetaObject::invokeMethod(cacheParser, "onStreamPageReady", Qt::QueuedConnection,
                                              Q_ARG(int, gen), Q_ARG(int, pageNumber));
                    continue;
                }

            }

            bb::ImageData img;
            QString extractedText;
            QTime timer;
            timer.start();
            bool usedMupdf = false;

            if (curPath.endsWith(".pdf", Qt::CaseInsensitive)) {
                int rotDeg = 0;
                if (rot == NSRAbstractDocument::NSR_DOCUMENT_ROTATION_90) rotDeg = 90;
                else if (rot == NSRAbstractDocument::NSR_DOCUMENT_ROTATION_180) rotDeg = 180;
                else if (rot == NSRAbstractDocument::NSR_DOCUMENT_ROTATION_270) rotDeg = 270;

                QByteArray pathBytes = curPath.toUtf8();
                QByteArray pwBytes = curPw.toUtf8();
                unsigned char *rgbx = NULL;
                int rw = 0, rh = 0;
                {
                    QMutexLocker mLock(s_mupdfMutex);
                    int rc = libris_mupdf_render_page(
                        pathBytes.constData(),
                        pwBytes.isEmpty() ? "" : pwBytes.constData(),
                        pageNumber,
                        targetWidth,
                        rotDeg,
                        inverted ? 1 : 0,
                        autoCrop ? 1 : 0,
                        &rgbx,
                        &rw,
                        &rh
                    );
                    if (rc > 0 && rgbx && rw > 0 && rh > 0) {
                        img = bb::ImageData::fromPixels(rgbx, bb::PixelFormat::RGBX, rw, rh, rw * 4);
                        usedMupdf = true;
                    }
                    libris_mupdf_free_bitmap(rgbx);
                }
            }

            if (!usedMupdf && m_doc) {
                if (pageNumber < 1 || pageNumber > m_doc->getPageCount()) {
                    qWarning() << "[PdfStreamWorker] Invalid doc/page:" << (m_doc != NULL) << "pg=" << pageNumber;
                    continue;
                }
                m_doc->setPageWidth(targetWidth);
                m_doc->setZoomToWidth(true);
                m_doc->setInvertedColors(inverted);
                m_doc->setAutoCrop(autoCrop);
                m_doc->setRotation(rot);
                m_doc->setTextOnly(false);

                NSRRenderInfo info = m_doc->renderPage(pageNumber);
                if (info.isSuccessRender()) {
                    img = m_doc->getCurrentPage();
                    extractedText = m_doc->getText();
                }
            }

            qDebug() << "[PdfStreamWorker] rendered pg=" << pageNumber
                     << (usedMupdf ? "mupdf" : "nsr")
                     << (isHiResPass ? "hires" : "fast")
                     << "ms=" << timer.elapsed()
                     << "size=" << img.width() << "x" << img.height()
                     << "w=" << targetWidth << "inv=" << inverted;

            QByteArray jpg;
            if (isHiResPass && img.width() > 0 && img.height() > 0) {
                jpg = librisImageDataToJpeg(img, 84);
            }
            {
                QMutexLocker lock(&m_mutex);
                const bool validGen = !m_stop && !m_hasPendingDoc && !m_hasPendingMeta && gen == m_generation;
                m_activePage = 0;
                m_activeWidth = 0;
                if (validGen && m_parser && img.width() > 0 && img.height() > 0) {
                    m_parser->storeStreamPage(gen, pageNumber, img, extractedText);
                    QMetaObject::invokeMethod(m_parser, "onStreamPageReady", Qt::QueuedConnection,
                                              Q_ARG(int, gen), Q_ARG(int, pageNumber));
                    if (!jpg.isEmpty()) m_parser->storeCompressedPage(gen, pageNumber, jpg);
                }
            }
        }
        if (m_doc) {
            delete m_doc;
            m_doc = NULL;
        }
    }

private:
    static int takeClosestPage(QList<int> &queue, int focusPage, int maxDist = -1) {
        int bestIdx = -1;
        int bestDist = 0;
        for (int i = 0; i < queue.size(); ++i) {
            int cand = queue.at(i);
            int d = qAbs(cand - focusPage);
            if (maxDist >= 0 && d > maxDist) continue;
            if (bestIdx < 0 || d < bestDist || (d == bestDist && (cand >= focusPage) && (queue.at(bestIdx) < focusPage))) {
                bestIdx = i;
                bestDist = d;
            }
        }
        return (bestIdx >= 0) ? queue.takeAt(bestIdx) : 0;
    }

    PdfParser *m_parser;
    QMutex m_mutex;
    QWaitCondition m_cond;
    NSRAbstractDocument *m_doc;
    NSRAbstractDocument *m_pendingDoc;
    bool m_hasPendingDoc;
    bool m_hasPendingMeta;
    bool m_stop;
    int m_generation;
    int m_pageWidth;
    int m_focusPage;
    int m_activePage;
    int m_activeWidth;
    int m_docPageCount;
    bool m_inverted;
    bool m_autoCrop;
    NSRAbstractDocument::NSRDocumentRotation m_rotation;
    QString m_filePath;
    QString m_password;
    QString m_pendingFilePath;
    QString m_pendingPassword;
    int m_pendingPageCount;
    QList<int> m_fastQueue;
    QList<int> m_hiresQueue;
};

struct PdfParserPrivate {
    QString filePath;
    QString title;
    QString author;
    QString series;
    int seriesIndex;
    QString coverPath;
    QString description;
    QString genre;
    int currentPage;
    int pageCount;
    QList<BookChapter> chapters;
    QList<EpubTocEntry> tocEntries;

    LibrisPdfSettings *pdfSettings;
    LibrisPdfCore *core;
    LibrisPdfSession *session;
    int screenWidth;

    PdfStreamWorker *streamWorker;
    mutable QMutex streamMutex;
    QMap<int, bb::ImageData> streamCache;
    QList<int> streamLru;
    QMap<int, QByteArray> compressedCache;
    QList<int> compressedLru;
    int streamGeneration;

    mutable QMutex textDocMutex;
    NSRAbstractDocument *textDoc;
    QMap<int, QString> textCache;
    QList<int> textLru;
    QMap<int, QVariantList> wordsCache;
    QMap<int, QVector<PdfFastWord> > fastWordsCache;
    QList<int> wordsLru;
    QMap<int, QVariantList> ocrWordsCache;
    QMap<int, QVector<PdfFastWord> > ocrFastWordsCache;
    QMap<int, QString> ocrTextCache;
    QMap<int, QStringList> pageImagesCache;

    PdfParserPrivate()
        : seriesIndex(0)
        , currentPage(1)
        , pageCount(0)
        , pdfSettings(NULL)
        , core(NULL)
        , session(NULL)
        , screenWidth(720)
        , streamWorker(NULL)
        , streamGeneration(0)
        , textDoc(NULL)
    {
    }
};

PdfParser::PdfParser(QObject *parent)
    : QObject(parent)
    , d(new PdfParserPrivate())
{
    d->pdfSettings = new LibrisPdfSettings();
    d->session = new LibrisPdfSession();
    d->core = new LibrisPdfCore(d->pdfSettings, NULL, this);
    d->streamWorker = new PdfStreamWorker(this);
    d->streamWorker->setStackSize(2 * 1024 * 1024);
    d->streamWorker->start();

    connect(d->core, SIGNAL(pageRendered(int)), this, SLOT(onCorePageRendered(int)));
    connect(d->core, SIGNAL(sessionFileOpened(QString)), this, SLOT(onCoreSessionFileOpened(QString)));
    connect(d->core, SIGNAL(sessionFileClosed(QString)), this, SLOT(onCoreSessionFileClosed(QString)));
    connect(d->core, SIGNAL(needIndicator(bool)), this, SLOT(onCoreNeedIndicator(bool)));
    connect(d->core, SIGNAL(errorWhileOpening(NSRAbstractDocument::NSRDocumentError)),
            this, SLOT(onCoreError(NSRAbstractDocument::NSRDocumentError)));
}

PdfParser::~PdfParser()
{
    prepareForDestruction();
    if (d) {
        if (d->streamWorker) {
            if (d->streamWorker->wait(0)) {
                delete d->streamWorker;
            } else {
                d->streamWorker->setParent(NULL);
                connect(d->streamWorker, SIGNAL(finished()), d->streamWorker, SLOT(deleteLater()));
                if (d->streamWorker->isFinished()) d->streamWorker->deleteLater();
            }
            d->streamWorker = NULL;
        }
        {
            QMutexLocker tLock(&d->textDocMutex);
            if (d->textDoc) {
                delete d->textDoc;
                d->textDoc = NULL;
            }
        }
        if (d->core) {
            delete d->core;
            d->core = NULL;
        }
        if (d->pdfSettings) {
            delete d->pdfSettings;
            d->pdfSettings = NULL;
        }
        if (d->session) {
            delete d->session;
            d->session = NULL;
        }
        delete d;
        d = NULL;
    }
    QMutexLocker mLock(s_mupdfMutex);
    libris_mupdf_close_cache();
}

void PdfParser::prepareForDestruction()
{
    if (d) {
        if (d->streamWorker) {
            d->streamWorker->stopWorker();
        }
        if (d->core) {
            d->core->prepareForDestruction();
        }
    }
}

bool PdfParser::open(const QString &filePath, int targetPage)
{
    close();

    QFileInfo fi(filePath);
    if (!fi.exists() || !fi.isFile() || !d->session || !d->core) {
        return false;
    }

    {
        QMutexLocker lock(&d->streamMutex);
        d->filePath = filePath;
    }
    QString cleanBase = fi.completeBaseName().replace('_', ' ').simplified();
    d->title = cleanBase;
    d->author = "Tài liệu " + fi.suffix().toUpper();
    d->currentPage = (targetPage >= 1) ? targetPage : 1;

    parseMetadata();

    d->session->setFile(filePath);
    d->session->setPage(d->currentPage);
    d->session->setFitToWidth(true);
    d->session->setZoomGraphic(0.0);

    d->core->setScreenWidth(d->screenWidth);
    d->core->loadSession(d->session);
    if (!filePath.endsWith(".pdf", Qt::CaseInsensitive)) {
        d->core->setZoom(0.0, LibrisPdfRenderRequest::NSR_RENDER_REASON_ZOOM_TO_WIDTH);
    }

    {
        QMutexLocker lock(&d->streamMutex);
        d->streamGeneration++;
        d->streamCache.clear();
        d->streamLru.clear();
        d->compressedCache.clear();
        d->compressedLru.clear();
        d->textCache.clear();
        d->textLru.clear();
        d->wordsCache.clear();
        d->fastWordsCache.clear();
        d->wordsLru.clear();
        d->ocrWordsCache.clear();
        d->ocrFastWordsCache.clear();
        d->ocrTextCache.clear();
        d->pageImagesCache.clear();
    }
    {
        QMutexLocker mLock(s_mupdfMutex);
        libris_mupdf_close_cache();
    }
    {
        QMutexLocker tLock(&d->textDocMutex);
        if (d->textDoc) {
            delete d->textDoc;
            d->textDoc = NULL;
        }
        // Lazy-open NSR fallback text handler only when non-PDF or when MuPDF finds no text
        if (!filePath.endsWith(".pdf", Qt::CaseInsensitive)) {
            d->textDoc = d->core->fileHandlerByPath(filePath);
        }
    }
    if (d->streamWorker) {
        bool isPdfFile = filePath.endsWith(".pdf", Qt::CaseInsensitive);
        NSRAbstractDocument *streamDoc = isPdfFile ? NULL : d->core->fileHandlerByPath(filePath);
        QString pw = d->session ? d->session->getPassword() : QString();
        d->streamWorker->setDocument(streamDoc, d->streamGeneration, d->screenWidth,
                                     d->pdfSettings ? d->pdfSettings->invertedColors : false,
                                     d->pdfSettings ? d->pdfSettings->autoCrop : false,
                                     NSRAbstractDocument::NSR_DOCUMENT_ROTATION_0,
                                     filePath, pw, 0);
        d->streamWorker->setFocusPage(d->currentPage);
    }

    return true;
}

void PdfParser::close()
{
    if (!d) return;
    {
        QMutexLocker lock(&d->streamMutex);
        d->streamGeneration++;
        d->streamCache.clear();
        d->streamLru.clear();
        d->compressedCache.clear();
        d->compressedLru.clear();
        d->textCache.clear();
        d->textLru.clear();
        d->wordsCache.clear();
        d->fastWordsCache.clear();
        d->wordsLru.clear();
        d->ocrWordsCache.clear();
        d->ocrFastWordsCache.clear();
        d->ocrTextCache.clear();
        d->pageImagesCache.clear();
    }
    {
        QMutexLocker mLock(s_mupdfMutex);
        libris_mupdf_close_cache();
    }
    {
        QMutexLocker tLock(&d->textDocMutex);
        if (d->textDoc) {
            delete d->textDoc;
            d->textDoc = NULL;
        }
    }
    if (d->streamWorker) {
        d->streamWorker->setDocument(NULL, d->streamGeneration, d->screenWidth, false, false,
                                     NSRAbstractDocument::NSR_DOCUMENT_ROTATION_0);
    }
    if (d->core && d->core->isSessionLoaded()) {
        d->core->resetSession();
    }
    {
        QMutexLocker lock(&d->streamMutex);
        d->filePath.clear();
    }
    d->title.clear();
    d->author.clear();
    d->series.clear();
    d->seriesIndex = 0;
    d->coverPath.clear();
    d->description.clear();
    d->genre.clear();
    d->currentPage = 1;
    d->pageCount = 0;
    d->chapters.clear();
    d->tocEntries.clear();
}

bool PdfParser::isOpen() const
{
    return d && d->core && d->core->isSessionLoaded();
}

QString PdfParser::title() const { return d ? d->title : QString(); }
QString PdfParser::author() const { return d ? d->author : QString(); }
QString PdfParser::series() const { return d ? d->series : QString(); }
int PdfParser::seriesIndex() const { return d ? d->seriesIndex : 0; }
QString PdfParser::coverPath() const { return d ? d->coverPath : QString(); }
QString PdfParser::description() const { return d ? d->description : QString(); }
QString PdfParser::genre() const { return d ? d->genre : QString(); }
int PdfParser::currentPage() const { return d ? d->currentPage : 1; }
QList<BookChapter> PdfParser::chapters() const { return d ? d->chapters : QList<BookChapter>(); }
QList<EpubTocEntry> PdfParser::tocEntries() const { return d ? d->tocEntries : QList<EpubTocEntry>(); }

int PdfParser::chapterCount() const
{
    if (d && d->core && d->core->isSessionLoaded()) {
        int cnt = d->core->getPagesCount();
        if (cnt > 0) return cnt;
    }
    return d ? d->pageCount : 0;
}

void PdfParser::setScreenWidth(int width)
{
    if (d) {
        d->screenWidth = width;
        if (d->core) {
            d->core->setScreenWidth(width);
        }
        invalidateStreamCache();
    }
}

void PdfParser::navigateToPage(int pageNumber)
{
    if (d && d->core && d->core->isSessionLoaded()) {
        d->currentPage = pageNumber;
        d->core->navigateToPage(LibrisPdfCore::PAGE_LOAD_CUSTOM, pageNumber);
    }
}

void PdfParser::nextPage()
{
    if (d && d->core && d->core->isSessionLoaded()) {
        d->core->navigateToPage(LibrisPdfCore::PAGE_LOAD_NEXT);
    }
}

void PdfParser::prevPage()
{
    if (d && d->core && d->core->isSessionLoaded()) {
        d->core->navigateToPage(LibrisPdfCore::PAGE_LOAD_PREV);
    }
}

bb::ImageData PdfParser::currentImageData() const
{
    if (d && d->core && d->core->isSessionLoaded()) {
        return d->core->getCurrentPage().getImage();
    }
    return bb::ImageData();
}

bb::cascades::Image PdfParser::currentImage() const
{
    bb::ImageData data = currentImageData();
    if (data.width() > 0 && data.height() > 0) {
        return bb::cascades::Image(data);
    }
    return bb::cascades::Image();
}

QString PdfParser::currentText() const
{
    if (d && d->core && d->core->isSessionLoaded()) {
        return d->core->getCurrentPage().getText();
    }
    return QString();
}

bool PdfParser::hasText() const
{
    return !currentText().trimmed().isEmpty();
}

QString PdfParser::pageText(int pageNumber)
{
    if (!d || pageNumber < 1) return QString();
    int total = chapterCount();
    if (total > 0 && pageNumber > total) return QString();

    {
        QMutexLocker lock(&d->streamMutex);
        if (d->ocrTextCache.contains(pageNumber)) {
            return d->ocrTextCache.value(pageNumber);
        }
        if (d->textCache.contains(pageNumber)) {
            d->textLru.removeAll(pageNumber);
            d->textLru.append(pageNumber);
            return d->textCache.value(pageNumber);
        }
    }

    QString extracted;
    if (d->filePath.endsWith(".pdf", Qt::CaseInsensitive)) {
        QVariantList boxes = pageWordBoxes(pageNumber);
        if (!boxes.isEmpty()) {
            int prevBlock = -1;
            int prevLine = -1;
            for (int i = 0; i < boxes.size(); ++i) {
                QVariantMap m = boxes.at(i).toMap();
                QString t = m.value("text").toString();
                if (t.isEmpty()) continue;
                int blk = m.value("block").toInt();
                int ln = m.value("line").toInt();
                if (!extracted.isEmpty()) {
                    if (blk != prevBlock) extracted.append("\n\n");
                    else if (ln != prevLine) extracted.append("\n");
                    else extracted.append(' ');
                }
                extracted.append(t);
                prevBlock = blk;
                prevLine = ln;
            }
        }
    }

    if (extracted.trimmed().isEmpty() && d->core && d->core->isSessionLoaded() && d->currentPage == pageNumber) {
        extracted = currentText();
    }

    if (extracted.trimmed().isEmpty()) {
        QMutexLocker tLock(&d->textDocMutex);
        if (!d->textDoc && d->core && !d->filePath.isEmpty()) {
            d->textDoc = d->core->fileHandlerByPath(d->filePath);
        }
        if (d->textDoc && d->textDoc->isValid()) {
            int docPages = d->textDoc->getPageCount();
            if (docPages <= 0 || pageNumber <= docPages) {
                d->textDoc->setTextOnly(true);
                NSRRenderInfo info = d->textDoc->renderPage(pageNumber);
                if (info.isSuccessRender()) {
                    extracted = d->textDoc->getText();
                }
            }
        }
    }

    {
        QMutexLocker lock(&d->streamMutex);
        d->textCache.insert(pageNumber, extracted);
        d->textLru.removeAll(pageNumber);
        d->textLru.append(pageNumber);
        while (d->textLru.size() > 32) {
            int oldPg = d->textLru.takeFirst();
            d->textCache.remove(oldPg);
        }
    }
    return extracted;
}

bool PdfParser::hasEmbeddedOcr(int probeLimit)
{
    if (!d) return false;
    int total = chapterCount();
    if (total <= 0) return !currentText().trimmed().isEmpty();

    if (!pageText(d->currentPage).trimmed().isEmpty()) {
        return true;
    }
    int limit = qMin(total, qMax(1, probeLimit));
    for (int p = 1; p <= limit; ++p) {
        if (!pageText(p).trimmed().isEmpty()) {
            return true;
        }
    }
    if (total > limit) {
        int q1 = qMax(1, total / 4);
        int q2 = qMax(1, total / 2);
        if (!pageText(q1).trimmed().isEmpty() || !pageText(q2).trimmed().isEmpty()) {
            return true;
        }
    }
    return false;
}

int PdfParser::findNextTextPage(int startPage, int maxScanPages)
{
    if (!d) return -1;
    int total = chapterCount();
    if (total <= 0) return -1;
    int pStart = qBound(1, startPage, total);
    int pEnd = qMin(total, pStart + qMax(1, maxScanPages) - 1);
    for (int p = pStart; p <= pEnd; ++p) {
        if (!pageText(p).trimmed().isEmpty()) {
            return p;
        }
    }
    return -1;
}

void PdfParser::rotate()
{
    if (d && d->core && d->core->isSessionLoaded()) {
        d->core->rotate(LibrisPdfCore::ROTATE_DIRECTION_RIGHT);
        invalidateStreamCache();
    }
}

void PdfParser::setZoom(double zoom)
{
    if (d && d->core && d->core->isSessionLoaded()) {
        d->core->setZoom(zoom, LibrisPdfRenderRequest::NSR_RENDER_REASON_ZOOM);
    }
}

double PdfParser::zoom() const
{
    if (d && d->core && d->core->isSessionLoaded()) {
        return d->core->getZoom();
    }
    return 100.0;
}

void PdfParser::resetZoom()
{
    if (d && d->core && d->core->isSessionLoaded()) {
        d->core->setZoom(0.0, LibrisPdfRenderRequest::NSR_RENDER_REASON_ZOOM_TO_WIDTH);
    }
}

void PdfParser::zoomIn()
{
    if (d && d->core && d->core->isSessionLoaded()) {
        double current = d->core->getZoom();
        d->core->setZoom(current * 1.25, LibrisPdfRenderRequest::NSR_RENDER_REASON_ZOOM);
    }
}

void PdfParser::zoomOut()
{
    if (d && d->core && d->core->isSessionLoaded()) {
        double current = d->core->getZoom();
        d->core->setZoom(current / 1.25, LibrisPdfRenderRequest::NSR_RENDER_REASON_ZOOM);
    }
}

bool PdfParser::isInvertedColors() const
{
    if (d && d->core && d->core->isSessionLoaded()) {
        return d->core->isInvertedColors();
    }
    return false;
}

void PdfParser::switchInvertedColors()
{
    if (d && d->core && d->core->isSessionLoaded()) {
        d->core->switchInvertedColors();
        invalidateStreamCache();
    }
}

bool PdfParser::isAutoCrop() const
{
    return d && d->pdfSettings ? d->pdfSettings->autoCrop : false;
}

void PdfParser::setAutoCrop(bool enabled)
{
    if (d && d->pdfSettings) {
        if (d->pdfSettings->autoCrop == enabled) {
            return;
        }
        d->pdfSettings->autoCrop = enabled;
        if (d->core && d->core->isSessionLoaded()) {
            d->core->reloadSettings();
        }
        invalidateStreamCache();
    }
}

void PdfParser::switchAutoCrop()
{
    setAutoCrop(!isAutoCrop());
}

bool PdfParser::isTextReflow() const
{
    if (d && d->core && d->core->isSessionLoaded()) {
        return d->core->isTextReflow();
    }
    return false;
}

void PdfParser::switchTextReflow()
{
    if (d && d->core && d->core->isSessionLoaded()) {
        d->core->switchTextReflow();
    }
}

bool PdfParser::isPasswordProtected(const QString &filePath) const
{
    if (d && d->core) {
        return d->core->isPasswordProtected(filePath);
    }
    return false;
}

QImage PdfParser::imageDataToQImage(const bb::ImageData &imgData, bool uninvert)
{
    int w = imgData.width();
    int h = imgData.height();
    const unsigned char *pixels = (const unsigned char *)imgData.pixels();
    int stride = imgData.bytesPerLine();
    if (w <= 0 || h <= 0 || !pixels || stride < w) {
        return QImage();
    }

    bool isGray = (stride < w * 4);
    QImage qimg(w, h, QImage::Format_RGB32);
    if (qimg.isNull()) {
        return QImage();
    }
    for (int y = 0; y < h; ++y) {
        const unsigned char *srcRow = pixels + y * stride;
        QRgb *dstRow = reinterpret_cast<QRgb *>(qimg.scanLine(y));
        if (isGray) {
            for (int x = 0; x < w; ++x) {
                int v = srcRow[x];
                if (uninvert) v = 255 - v;
                dstRow[x] = qRgb(v, v, v);
            }
        } else {
            for (int x = 0; x < w; ++x) {
                int r = srcRow[x * 4];
                int g = srcRow[x * 4 + 1];
                int b = srcRow[x * 4 + 2];
                if (uninvert) {
                    r = 255 - r;
                    g = 255 - g;
                    b = 255 - b;
                }
                dstRow[x] = qRgb(r, g, b);
            }
        }
    }
    return qimg;
}

QString PdfParser::extractCover(const QString &cacheDir)
{
    if (!d || d->filePath.isEmpty() || cacheDir.isEmpty()) return QString();

    QDir().mkpath(cacheDir);
    QString hash = QString(QCryptographicHash::hash(d->filePath.toUtf8(), QCryptographicHash::Md5).toHex());
    QString outPath = cacheDir + "/" + hash + ".png";

    if (QFile::exists(outPath) && QFileInfo(outPath).size() > 0) {
        d->coverPath = outPath;
        return outPath;
    }

    // Always prefer rendering page 1 for PDF cover thumbnails (avoid saving arbitrary current page)
    if (d->filePath.endsWith(".pdf", Qt::CaseInsensitive)) {
        QByteArray pathBytes = d->filePath.toUtf8();
        QByteArray pwBytes = d->session ? d->session->getPassword().toUtf8() : QByteArray();
        unsigned char *rgbx = NULL;
        int rw = 0, rh = 0;
        int rc = 0;
        {
            QMutexLocker mLock(s_mupdfMutex);
            rc = libris_mupdf_render_page(
                pathBytes.constData(),
                pwBytes.isEmpty() ? "" : pwBytes.constData(),
                1,
                320,
                0,
                0,
                0,
                &rgbx,
                &rw,
                &rh
            );
        }
        if (rc > 0 && rgbx && rw > 0 && rh > 0) {
            QImage qimg(rw, rh, QImage::Format_RGB32);
            if (!qimg.isNull()) {
                for (int y = 0; y < rh; ++y) {
                    const unsigned char *srcRow = rgbx + (size_t)y * (size_t)rw * 4;
                    QRgb *dstRow = reinterpret_cast<QRgb *>(qimg.scanLine(y));
                    for (int x = 0; x < rw; ++x) {
                        dstRow[x] = qRgb(srcRow[x * 4], srcRow[x * 4 + 1], srcRow[x * 4 + 2]);
                    }
                }
                QImage thumbnail = qimg.scaled(240, 320, Qt::KeepAspectRatio, Qt::SmoothTransformation);
                if (thumbnail.save(outPath, "PNG")) {
                    QMutexLocker mLock(s_mupdfMutex);
                    libris_mupdf_free_bitmap(rgbx);
                    d->coverPath = outPath;
                    return outPath;
                }
            }
            QMutexLocker mLock(s_mupdfMutex);
            libris_mupdf_free_bitmap(rgbx);
        }
    }

    if (d->currentPage == 1 || !d->filePath.endsWith(".pdf", Qt::CaseInsensitive)) {
        bb::ImageData imgData = currentImageData();
        QImage qimg = imageDataToQImage(imgData, isInvertedColors());
        if (!qimg.isNull()) {
            QImage thumbnail = qimg.scaled(240, 320, Qt::KeepAspectRatio, Qt::FastTransformation);
            if (thumbnail.save(outPath, "PNG")) {
                d->coverPath = outPath;
                return outPath;
            }
        }
    }

    return QString();
}

void PdfParser::onCorePageRendered(int number)
{
    int gen = 0;
    if (d) {
        d->currentPage = number;
        if (d->core) {
            d->pageCount = d->core->getPagesCount();
        }
        {
            QMutexLocker lock(&d->streamMutex);
            gen = d->streamGeneration;
        }
        bb::ImageData imgData = currentImageData();
        QString txt = currentText();
        qDebug() << "[PdfParser::onCorePageRendered] pg=" << number << "size=" << imgData.width() << "x" << imgData.height();
        if (imgData.width() > 0 && imgData.height() > 0) {
            storeStreamPage(gen, number, imgData, txt);
            if (imgData.width() >= d->screenWidth && d->streamWorker) {
                d->streamWorker->markPageFullRes(number, gen);
            }
            emit streamPageRendered(number);
        }
    }
    emit pageRendered(number);
}

void PdfParser::requestStreamPage(int pageNumber, int focusPage, int knownWidth)
{
    if (!d || !d->streamWorker || pageNumber < 1) return;
    int gen = 0;
    bool cachedWider = false;
    {
        QMutexLocker lock(&d->streamMutex);
        gen = d->streamGeneration;
        if (d->streamCache.contains(pageNumber) && d->streamCache.value(pageNumber).width() > knownWidth) {
            cachedWider = true;
        }
    }
    if (cachedWider) {
        emit streamPageRendered(pageNumber);
        return;
    }
    d->streamWorker->enqueuePage(pageNumber, gen, (focusPage >= 1) ? focusPage : pageNumber, knownWidth);
}

void PdfParser::setStreamPriorityPage(int focusPage)
{
    if (d && d->streamWorker && focusPage >= 1) {
        d->streamWorker->setFocusPage(focusPage);
    }
}

bool PdfParser::hasStreamPage(int pageNumber, int generation, int minWidth) const
{
    if (!d) return false;
    QMutexLocker lock(&d->streamMutex);
    if (generation >= 0 && generation != d->streamGeneration) {
        return false;
    }
    if (!d->streamCache.contains(pageNumber)) {
        return false;
    }
    return (minWidth <= 0 || d->streamCache.value(pageNumber).width() >= minWidth);
}

bb::ImageData PdfParser::streamPageImageData(int pageNumber) const
{
    if (!d) return bb::ImageData();
    QMutexLocker lock(&d->streamMutex);
    return d->streamCache.value(pageNumber);
}

bb::ImageData PdfParser::takeStreamPageImageData(int pageNumber)
{
    if (!d) return bb::ImageData();
    QMutexLocker lock(&d->streamMutex);
    bb::ImageData img = d->streamCache.take(pageNumber);
    d->streamLru.removeAll(pageNumber);
    return img;
}

bool PdfParser::tryCompressedCache(int generation, int pageNumber)
{
    if (!d) return false;
    QByteArray jpg;
    {
        QMutexLocker lock(&d->streamMutex);
        if (generation != d->streamGeneration || !d->compressedCache.contains(pageNumber)) {
            return false;
        }
        jpg = d->compressedCache.value(pageNumber);
        d->compressedLru.removeAll(pageNumber);
        d->compressedLru.append(pageNumber);
    }
    bb::ImageData img = librisJpegToImageData(jpg);
    if (img.width() <= 0 || img.height() <= 0) return false;
    storeStreamPage(generation, pageNumber, img);
    return true;
}

void PdfParser::storeCompressedPage(int generation, int pageNumber, const QByteArray &jpgData)
{
    if (!d || jpgData.isEmpty()) return;
    QMutexLocker lock(&d->streamMutex);
    if (generation != d->streamGeneration) return;
    d->compressedCache.insert(pageNumber, jpgData);
    d->compressedLru.removeAll(pageNumber);
    d->compressedLru.append(pageNumber);
    while (d->compressedLru.size() > 48) {
        int oldPg = d->compressedLru.takeFirst();
        d->compressedCache.remove(oldPg);
    }
}

void PdfParser::invalidateStreamCache()
{
    if (!d) return;
    int gen = 0;
    {
        QMutexLocker lock(&d->streamMutex);
        d->streamGeneration++;
        d->streamCache.clear();
        d->streamLru.clear();
        d->compressedCache.clear();
        d->compressedLru.clear();
        d->wordsCache.clear();
        d->fastWordsCache.clear();
        d->wordsLru.clear();
        d->ocrWordsCache.clear();
        d->ocrFastWordsCache.clear();
        gen = d->streamGeneration;
    }
    if (d->streamWorker && d->core) {
        bool inv = d->core->isInvertedColors();
        bool ac = d->pdfSettings ? d->pdfSettings->autoCrop : false;
        NSRAbstractDocument::NSRDocumentRotation rot = d->core->getRotation();
        d->streamWorker->updateSettings(gen, d->screenWidth, inv, ac, rot);
    }
}

void PdfParser::storeStreamPage(int generation, int pageNumber, const bb::ImageData &img, const QString &pageText)
{
    if (!d || img.width() <= 0 || img.height() <= 0) return;
    QMutexLocker lock(&d->streamMutex);
    if (generation != d->streamGeneration) return;
    if (!d->streamCache.contains(pageNumber) || d->streamCache.value(pageNumber).width() <= img.width()) {
        d->streamCache.insert(pageNumber, img);
        d->streamLru.removeAll(pageNumber);
        d->streamLru.append(pageNumber);
        while (d->streamLru.size() > 6) {
            int evictPage = d->streamLru.takeFirst();
            d->streamCache.remove(evictPage);
        }
    }
    if (!pageText.trimmed().isEmpty()) {
        d->textCache.insert(pageNumber, pageText);
        d->textLru.removeAll(pageNumber);
        d->textLru.append(pageNumber);
        while (d->textLru.size() > 32) {
            int oldPg = d->textLru.takeFirst();
            d->textCache.remove(oldPg);
        }
    }
}

QVariantList PdfParser::pageWordBoxes(int pageNumber)
{
    QVariantList result;
    if (!d || pageNumber < 1 || d->filePath.isEmpty()) return result;
    if (!d->filePath.endsWith(".pdf", Qt::CaseInsensitive)) {
        return result;
    }
    int total = chapterCount();
    if (total > 0 && pageNumber > total) return result;

    NSRAbstractDocument::NSRDocumentRotation rot = NSRAbstractDocument::NSR_DOCUMENT_ROTATION_0;
    if (d->core) {
        rot = d->core->getRotation();
    }

    {
        QMutexLocker lock(&d->streamMutex);
        if (d->ocrWordsCache.contains(pageNumber)) {
            QVariantList cached = d->ocrWordsCache.value(pageNumber);
            d->wordsCache.insert(pageNumber, cached);
            d->fastWordsCache.insert(pageNumber, d->ocrFastWordsCache.value(pageNumber));
            return cached;
        }
        if (d->wordsCache.contains(pageNumber)) {
            d->wordsLru.removeAll(pageNumber);
            d->wordsLru.append(pageNumber);
            return d->wordsCache.value(pageNumber);
        }
    }

    qDebug() << "[PdfParser::pageWordBoxes] enter pg=" << pageNumber;
    QByteArray pathBytes = d->filePath.toUtf8();
    QByteArray pwBytes = d->session ? d->session->getPassword().toUtf8() : QByteArray();
    LibrisPdfWordBox *words = NULL;
    int count = 0;
    char *utf8 = NULL;
    int utf8Len = 0;

    int rc = 0;
    {
        QMutexLocker mLock(s_mupdfMutex);
        rc = libris_mupdf_extract_page_words(
            pathBytes.constData(),
            pwBytes.isEmpty() ? "" : pwBytes.constData(),
            pageNumber,
            &words,
            &count,
            &utf8,
            &utf8Len
        );
    }

    QVector<PdfFastWord> fastVec;
    if (rc > 0 && words && utf8) {
        result.reserve(count);
        fastVec.reserve(count);
        for (int i = 0; i < count; ++i) {
            const LibrisPdfWordBox &wb = words[i];
            if (wb.length <= 0 || wb.offset < 0 || wb.offset > utf8Len || wb.length > utf8Len - wb.offset) {
                continue;
            }
            double x0 = wb.x0, y0 = wb.y0, x1 = wb.x1, y1 = wb.y1;
            double rx0 = x0, ry0 = y0, rx1 = x1, ry1 = y1;
            if (rot == NSRAbstractDocument::NSR_DOCUMENT_ROTATION_90) {
                rx0 = 1.0 - y1; ry0 = x0;
                rx1 = 1.0 - y0; ry1 = x1;
            } else if (rot == NSRAbstractDocument::NSR_DOCUMENT_ROTATION_180) {
                rx0 = 1.0 - x1; ry0 = 1.0 - y1;
                rx1 = 1.0 - x0; ry1 = 1.0 - y0;
            } else if (rot == NSRAbstractDocument::NSR_DOCUMENT_ROTATION_270) {
                rx0 = y0; ry0 = 1.0 - x1;
                rx1 = y1; ry1 = 1.0 - x0;
            }

            QString wordStr = QString::fromUtf8(utf8 + wb.offset, wb.length).normalized(QString::NormalizationForm_C);
            PdfFastWord fw;
            fw.x0 = rx0;
            fw.y0 = ry0;
            fw.x1 = rx1;
            fw.y1 = ry1;
            fw.line = wb.line_id;
            fw.block = wb.block_id;
            fw.text = wordStr;
            fastVec.append(fw);

            QVariantMap m;
            m["x0"] = rx0;
            m["y0"] = ry0;
            m["x1"] = rx1;
            m["y1"] = ry1;
            m["line"] = wb.line_id;
            m["block"] = wb.block_id;
            m["text"] = wordStr;
            result.append(m);
        }
    }
    {
        QMutexLocker mLock(s_mupdfMutex);
        libris_mupdf_free_words(words, utf8);
    }

    {
        QMutexLocker lock(&d->streamMutex);
        d->wordsCache.insert(pageNumber, result);
        d->fastWordsCache.insert(pageNumber, fastVec);
        d->wordsLru.removeAll(pageNumber);
        d->wordsLru.append(pageNumber);
        while (d->wordsLru.size() > 16) {
            int oldPg = d->wordsLru.takeFirst();
            d->wordsCache.remove(oldPg);
            d->fastWordsCache.remove(oldPg);
        }
    }
    QString sample;
    for (int i = 0; i < qMin(10, result.size()); ++i) {
        if (!sample.isEmpty()) sample += ' ';
        sample += result.at(i).toMap().value("text").toString();
    }
    qDebug() << "[PdfParser::pageWordBoxes] exit pg=" << pageNumber << "rc=" << rc << "words=" << result.size() << "sample=" << sample;
    return result;
}

int PdfParser::nearestWordIndex(int pageNumber, double nx, double ny)
{
    if (!d || pageNumber < 1) return -1;
    QVector<PdfFastWord> words;
    {
        QMutexLocker lock(&d->streamMutex);
        if (d->fastWordsCache.contains(pageNumber)) {
            words = d->fastWordsCache.value(pageNumber);
        }
    }
    if (words.isEmpty()) {
        pageWordBoxes(pageNumber);
        QMutexLocker lock(&d->streamMutex);
        words = d->fastWordsCache.value(pageNumber);
    }
    if (words.isEmpty()) return -1;

    int bestIdx = 0;
    double bestScore = 1e9;
    double bestArea = 1e9;
    for (int i = 0; i < words.size(); ++i) {
        const PdfFastWord &w = words.at(i);
        double dx = 0.0;
        if (nx < w.x0) dx = w.x0 - nx;
        else if (nx > w.x1) dx = nx - w.x1;
        double dy = 0.0;
        if (ny < w.y0) dy = w.y0 - ny;
        else if (ny > w.y1) dy = ny - w.y1;
        double score = dx * dx + (dy * 2.5) * (dy * 2.5);
        double area = (w.x1 - w.x0) * (w.y1 - w.y0);
        if (score < bestScore - 1e-9 || (score == 0.0 && bestScore == 0.0 && area < bestArea)) {
            bestScore = score;
            bestArea = area;
            bestIdx = i;
        }
    }
    return bestIdx;
}

QVariantMap PdfParser::buildSelection(int pageNumber, int idxA, int idxB)
{
    QVariantMap out;
    if (!d || pageNumber < 1) return out;
    QVector<PdfFastWord> words;
    {
        QMutexLocker lock(&d->streamMutex);
        if (d->fastWordsCache.contains(pageNumber)) {
            words = d->fastWordsCache.value(pageNumber);
        }
    }
    if (words.isEmpty()) {
        pageWordBoxes(pageNumber);
        QMutexLocker lock(&d->streamMutex);
        words = d->fastWordsCache.value(pageNumber);
    }
    int n = words.size();
    if (n == 0) return out;

    int lo = qMax(0, qMin(n - 1, qMin(idxA, idxB)));
    int hi = qMax(0, qMin(n - 1, qMax(idxA, idxB)));

    double minX = 1.0, minY = 1.0, maxX = 0.0, maxY = 0.0;
    QString text;
    text.reserve((hi - lo + 1) * 7);

    QVariantList bars;
    int curLine = -999999;
    double rx0 = 0.0, ry0 = 0.0, rx1 = 0.0, ry1 = 0.0;
    bool hasRun = false;

    for (int i = lo; i <= hi; ++i) {
        const PdfFastWord &w = words.at(i);
        if (w.x0 < minX) minX = w.x0;
        if (w.y0 < minY) minY = w.y0;
        if (w.x1 > maxX) maxX = w.x1;
        if (w.y1 > maxY) maxY = w.y1;
        if (!text.isEmpty()) text += ' ';
        text += w.text;

        bool sameVisualLine = false;
        if (hasRun) {
            if (w.line == curLine) {
                sameVisualLine = true;
            } else {
                double ov = qMin(ry1, w.y1) - qMax(ry0, w.y0);
                double minH = qMin(ry1 - ry0, w.y1 - w.y0);
                if (minH > 0.0 && ov > 0.45 * minH && w.x0 >= rx0 - 0.02 && w.x0 <= rx1 + 0.10) {
                    sameVisualLine = true;
                }
            }
        }
        if (!hasRun || !sameVisualLine) {
            if (hasRun) {
                QVariantMap b;
                b["x0"] = rx0; b["y0"] = ry0; b["x1"] = rx1; b["y1"] = ry1;
                bars.append(b);
            }
            hasRun = true;
            curLine = w.line;
            rx0 = w.x0; ry0 = w.y0; rx1 = w.x1; ry1 = w.y1;
        } else {
            curLine = w.line;
            if (w.x0 < rx0) rx0 = w.x0;
            if (w.y0 < ry0) ry0 = w.y0;
            if (w.x1 > rx1) rx1 = w.x1;
            if (w.y1 > ry1) ry1 = w.y1;
        }
    }
    if (hasRun) {
        QVariantMap b;
        b["x0"] = rx0; b["y0"] = ry0; b["x1"] = rx1; b["y1"] = ry1;
        bars.append(b);
    }

    const PdfFastWord &wLo = words.at(lo);
    const PdfFastWord &wHi = words.at(hi);
    out["lo"] = lo;
    out["hi"] = hi;
    out["text"] = text.trimmed();
    out["minX"] = minX;
    out["minY"] = minY;
    out["maxX"] = maxX;
    out["maxY"] = maxY;
    out["loX0"] = wLo.x0;
    out["loY0"] = wLo.y0;
    out["loY1"] = wLo.y1;
    out["hiX1"] = wHi.x1;
    out["hiY0"] = wHi.y0;
    out["hiY1"] = wHi.y1;
    out["bars"] = bars;
    return out;
}

bool PdfParser::hasOcrForPage(int pageNumber) const
{
    if (!d || pageNumber < 1) return false;
    QMutexLocker lock(&d->streamMutex);
    return d->ocrWordsCache.contains(pageNumber);
}

bool PdfParser::ocrJobSnapshot(int pageNumber, QString &outFilePath, QString &outPassword, int &outRotDeg) const
{
    if (!d || pageNumber < 1) return false;
    QString fp;
    {
        QMutexLocker lock(&d->streamMutex);
        fp = d->filePath;
    }
    if (fp.isEmpty() || !fp.endsWith(".pdf", Qt::CaseInsensitive)) return false;
    int total = chapterCount();
    if (total > 0 && pageNumber > total) return false;

    outFilePath = fp;
    outPassword = d->session ? d->session->getPassword() : QString();
    int rotDeg = 0;
    if (d->core) {
        NSRAbstractDocument::NSRDocumentRotation rot = d->core->getRotation();
        if (rot == NSRAbstractDocument::NSR_DOCUMENT_ROTATION_90) rotDeg = 90;
        else if (rot == NSRAbstractDocument::NSR_DOCUMENT_ROTATION_180) rotDeg = 180;
        else if (rot == NSRAbstractDocument::NSR_DOCUMENT_ROTATION_270) rotDeg = 270;
    }
    outRotDeg = rotDeg;
    return true;
}

QString PdfParser::executeStandaloneOcr(const QString &filePath, const QString &password, int pageNumber, int rotDeg,
                                        bool *outSuccess, QVariantList *outWords, const QAtomicInt *cancelled)
{
    if (outSuccess) *outSuccess = false;
    if (outWords) outWords->clear();
    if (filePath.isEmpty() || !filePath.endsWith(".pdf", Qt::CaseInsensitive) || pageNumber < 1) {
        return QString();
    }
    if (cancelled && int(*cancelled)) return QString();

    QTime timer;
    timer.start();

    QByteArray pathBytes = filePath.toUtf8();
    QByteArray pwBytes = password.toUtf8();
    unsigned char *rgbx = NULL;
    int imgW = 0;
    int imgH = 0;
    int rcImg = 0;
    {
        QMutexLocker mLock(s_mupdfMutex);
        rcImg = libris_mupdf_render_page(
            pathBytes.constData(),
            pwBytes.isEmpty() ? "" : pwBytes.constData(),
            pageNumber,
            2200,
            rotDeg,
            0,
            0,
            &rgbx,
            &imgW,
            &imgH
        );
        if (rcImg <= 0 || !rgbx || imgW <= 8 || imgH <= 8) {
            if (rgbx) libris_mupdf_free_bitmap(rgbx);
            qWarning() << "[PdfParser::runPageOcr] render failed pg=" << pageNumber << "rc=" << rcImg;
            return QString();
        }
    }

    if (cancelled && int(*cancelled)) {
        QMutexLocker mLock(s_mupdfMutex);
        libris_mupdf_free_bitmap(rgbx);
        return QString();
    }

    QVariantList varList;
    QString fullText;
    {
        QMutexLocker oLock(s_ocrMutex);
        if (libris_ocr_init("app/native/assets/tessdata", "vie") <= 0) {
            QMutexLocker mLock(s_mupdfMutex);
            libris_mupdf_free_bitmap(rgbx);
            qWarning() << "[PdfParser::runPageOcr] libris_ocr_init failed";
            return QString();
        }

        LibrisOcrWord *oWords = NULL;
        int oCount = 0;
        char *oUtf8 = NULL;
        int oUtf8Len = 0;
        int rcOcr = libris_ocr_recognize_rgbx(rgbx, imgW, imgH, imgW * 4, &oWords, &oCount, &oUtf8, &oUtf8Len);
        {
            QMutexLocker mLock(s_mupdfMutex);
            libris_mupdf_free_bitmap(rgbx);
            rgbx = NULL;
        }

        if (rcOcr > 0 && oWords && oUtf8) {
            varList.reserve(oCount);
            int prevBlock = -1;
            int prevLine = -1;
            for (int i = 0; i < oCount; ++i) {
                const LibrisOcrWord &ow = oWords[i];
                if (ow.length <= 0 || ow.offset < 0 || ow.offset > oUtf8Len || ow.length > oUtf8Len - ow.offset) continue;
                QString wordStr = QString::fromUtf8(oUtf8 + ow.offset, ow.length).normalized(QString::NormalizationForm_C);
                if (wordStr.isEmpty()) continue;

                if (!fullText.isEmpty()) {
                    if (ow.block_id != prevBlock) fullText.append("\n\n");
                    else if (ow.line_id != prevLine) fullText.append('\n');
                    else fullText.append(' ');
                }
                fullText.append(wordStr);
                prevBlock = ow.block_id;
                prevLine = ow.line_id;

                QVariantMap m;
                m["x0"] = (double)ow.x0;
                m["y0"] = (double)ow.y0;
                m["x1"] = (double)ow.x1;
                m["y1"] = (double)ow.y1;
                m["line"] = ow.line_id;
                m["block"] = ow.block_id;
                m["text"] = wordStr;
                varList.append(m);
            }
        }
        libris_ocr_free_result(oWords, oUtf8);
    }

    qDebug() << "[PdfParser::runPageOcr] pg=" << pageNumber
             << "ms=" << timer.elapsed()
             << "words=" << varList.size()
             << "sample=" << fullText.left(100);
    if (outWords) *outWords = varList;
    if (outSuccess) *outSuccess = !fullText.trimmed().isEmpty();
    return fullText;
}

void PdfParser::storeOcrResult(const QString &expectedFilePath, int pageNumber, const QVariantList &words, const QString &fullText)
{
    if (!d || pageNumber < 1 || expectedFilePath.isEmpty()) return;

    QVector<PdfFastWord> fastVec;
    fastVec.reserve(words.size());
    for (int i = 0; i < words.size(); ++i) {
        const QVariantMap m = words.at(i).toMap();
        PdfFastWord fw;
        fw.x0 = m.value("x0").toDouble();
        fw.y0 = m.value("y0").toDouble();
        fw.x1 = m.value("x1").toDouble();
        fw.y1 = m.value("y1").toDouble();
        fw.line = m.value("line").toInt();
        fw.block = m.value("block").toInt();
        fw.text = m.value("text").toString();
        fastVec.append(fw);
    }

    QMutexLocker lock(&d->streamMutex);
    if (d->filePath == expectedFilePath) {
        d->ocrWordsCache.insert(pageNumber, words);
        d->ocrFastWordsCache.insert(pageNumber, fastVec);
        d->ocrTextCache.insert(pageNumber, fullText);
        d->wordsCache.insert(pageNumber, words);
        d->fastWordsCache.insert(pageNumber, fastVec);
        d->textCache.insert(pageNumber, fullText);
    }
}

QString PdfParser::runPageOcr(int pageNumber, bool force, bool *outSuccess)
{
    if (outSuccess) *outSuccess = false;
    if (!d || pageNumber < 1) return QString();

    if (!force) {
        QMutexLocker lock(&d->streamMutex);
        if (d->ocrTextCache.contains(pageNumber)) {
            QString cached = d->ocrTextCache.value(pageNumber);
            if (outSuccess) *outSuccess = !cached.trimmed().isEmpty();
            return cached;
        }
    }

    QString filePath;
    QString password;
    int rotDeg = 0;
    if (!ocrJobSnapshot(pageNumber, filePath, password, rotDeg)) {
        return QString();
    }

    QVariantList varList;
    bool ok = false;
    QString fullText = executeStandaloneOcr(filePath, password, pageNumber, rotDeg, &ok, &varList, NULL);
    if (ok || !varList.isEmpty()) {
        storeOcrResult(filePath, pageNumber, varList, fullText);
    }
    if (outSuccess) *outSuccess = ok;
    return fullText;
}

QStringList PdfParser::pageIllustrationPaths(int pageNumber, const QString &cacheDir)
{
    QStringList outPaths;
    if (!d || pageNumber < 1 || cacheDir.isEmpty()) return outPaths;

    QString filePath;
    QString password;
    {
        QMutexLocker lock(&d->streamMutex);
        if (d->pageImagesCache.contains(pageNumber)) {
            return d->pageImagesCache.value(pageNumber);
        }
        filePath = d->filePath;
    }

    if (filePath.isEmpty() || !filePath.endsWith(".pdf", Qt::CaseInsensitive)) {
        return outPaths;
    }
    int total = chapterCount();
    if (total > 0 && pageNumber > total) return outPaths;
    if (d->session) password = d->session->getPassword();

    QByteArray pathBytes = filePath.toUtf8();
    QByteArray pwBytes = password.toUtf8();
    LibrisPdfImageRect *rects = NULL;
    int rCount = 0;
    int rc = 0;
    unsigned char *rgbx = NULL;
    int imgW = 0, imgH = 0;
    int rcImg = 0;
    {
        QMutexLocker mLock(s_mupdfMutex);
        rc = libris_mupdf_get_page_image_rects(
            pathBytes.constData(),
            pwBytes.isEmpty() ? "" : pwBytes.constData(),
            pageNumber,
            &rects,
            &rCount
        );
        if (rc <= 0 || !rects || rCount <= 0) {
            if (rects) libris_mupdf_free_image_rects(rects);
            QMutexLocker lock(&d->streamMutex);
            d->pageImagesCache.insert(pageNumber, outPaths);
            return outPaths;
        }

        rcImg = libris_mupdf_render_page(
            pathBytes.constData(),
            pwBytes.isEmpty() ? "" : pwBytes.constData(),
            pageNumber,
            1200,
            0,
            0,
            0,
            &rgbx,
            &imgW,
            &imgH
        );
    }
    if (rcImg > 0 && rgbx && imgW > 16 && imgH > 16) {
        QDir().mkpath(cacheDir);
        QString key = QString::fromLatin1(QCryptographicHash::hash(filePath.toUtf8(), QCryptographicHash::Md5).toHex()).left(8);
        for (int i = 0; i < rCount; ++i) {
            int x0 = qBound(0, (int)(rects[i].x0 * imgW), imgW - 1);
            int y0 = qBound(0, (int)(rects[i].y0 * imgH), imgH - 1);
            int x1 = qBound(x0 + 1, (int)(rects[i].x1 * imgW), imgW);
            int y1 = qBound(y0 + 1, (int)(rects[i].y1 * imgH), imgH);
            int cw = x1 - x0;
            int ch = y1 - y0;
            if (cw < 24 || ch < 24) continue;

            QImage crop(cw, ch, QImage::Format_RGB32);
            for (int row = 0; row < ch; ++row) {
                const unsigned char *src = rgbx + ((size_t)(y0 + row) * (size_t)imgW + (size_t)x0) * 4;
                QRgb *dst = reinterpret_cast<QRgb *>(crop.scanLine(row));
                for (int col = 0; col < cw; ++col) {
                    dst[col] = qRgb(src[0], src[1], src[2]);
                    src += 4;
                }
            }
            QString outFile = QString("%1/pdf_ocr_%2_p%3_%4.png").arg(cacheDir, key).arg(pageNumber).arg(i);
            if (crop.save(outFile, "PNG")) {
                outPaths.append(outFile);
            }
        }
    }
    {
        QMutexLocker mLock(s_mupdfMutex);
        if (rgbx) libris_mupdf_free_bitmap(rgbx);
        libris_mupdf_free_image_rects(rects);
    }

    QMutexLocker lock(&d->streamMutex);
    if (d->filePath == filePath) {
        d->pageImagesCache.insert(pageNumber, outPaths);
    }
    return outPaths;
}

void PdfParser::onStreamPageReady(int generation, int pageNumber)
{
    if (!d) return;
    bool valid = false;
    {
        QMutexLocker lock(&d->streamMutex);
        valid = (generation == d->streamGeneration && d->streamCache.contains(pageNumber));
    }
    if (valid) {
        emit streamPageRendered(pageNumber);
    }
}

void PdfParser::onCoreSessionFileOpened(const QString &file)
{
    if (d && d->core) {
        d->pageCount = d->core->getPagesCount();
        parseToc();
    }
    emit fileOpened(file);
}

void PdfParser::onCoreSessionFileClosed(const QString &file)
{
    emit fileClosed(file);
}

void PdfParser::onCoreNeedIndicator(bool enabled)
{
    emit needIndicator(enabled);
}

void PdfParser::onCoreError(NSRAbstractDocument::NSRDocumentError error)
{
    emit errorWhileOpening((int)error);
}

static QString decodePdfInfoString(const QByteArray &raw)
{
    if (raw.size() >= 2 && (unsigned char)raw[0] == 0xFE && (unsigned char)raw[1] == 0xFF) {
        QTextCodec *u16 = QTextCodec::codecForName("UTF-16BE");
        if (u16) return u16->toUnicode(raw.constData() + 2, raw.size() - 2).trimmed();
    }
    QString u8 = QString::fromUtf8(raw).trimmed();
    if (u8.contains(QChar(0xFFFD))) {
        return QString::fromLatin1(raw).trimmed();
    }
    return u8;
}

static QString extractPdfInfoField(const QByteArray &data, const char *tag)
{
    const int tagLen = static_cast<int>(strlen(tag));
    int idx = data.indexOf(tag);
    while (idx >= 0) {
        int p = idx + tagLen;
        // Require delimiter after PDF name token (avoid matching /TitlePage for /Title)
        if (p < data.size()) {
            char nextCh = data.at(p);
            bool isDelim = (nextCh == ' ' || nextCh == '\t' || nextCh == '\r' || nextCh == '\n' ||
                            nextCh == '(' || nextCh == '<');
            if (!isDelim) {
                idx = data.indexOf(tag, idx + 1);
                continue;
            }
        }
        while (p < data.size() && (data.at(p) == ' ' || data.at(p) == '\t' || data.at(p) == '\r' || data.at(p) == '\n')) {
            ++p;
        }
        if (p < data.size() && data.at(p) == '(') {
            QByteArray raw;
            raw.reserve(128);
            bool escaped = false;
            int depth = 1;
            int limit = qMin(data.size(), p + 512);
            for (int pos = p + 1; pos < limit; ++pos) {
                char c = data.at(pos);
                if (escaped) {
                    if (c == 'n') raw.append('\n');
                    else if (c == 'r') raw.append('\r');
                    else if (c == 't') raw.append('\t');
                    else if (c >= '0' && c <= '7') {
                        int oct = c - '0';
                        for (int k = 0; k < 2 && pos + 1 < limit; ++k) {
                            char nc = data.at(pos + 1);
                            if (nc >= '0' && nc <= '7') {
                                oct = (oct << 3) | (nc - '0');
                                ++pos;
                            } else {
                                break;
                            }
                        }
                        raw.append(static_cast<char>(oct & 0xFF));
                    } else {
                        raw.append(c);
                    }
                    escaped = false;
                    continue;
                }
                if (c == '\\') {
                    escaped = true;
                    continue;
                }
                if (c == '(') {
                    ++depth;
                } else if (c == ')') {
                    --depth;
                    if (depth == 0) {
                        QString decoded = decodePdfInfoString(raw);
                        if (!decoded.isEmpty()) return decoded;
                        break;
                    }
                }
                raw.append(c);
            }
        } else if (p < data.size() && data.at(p) == '<' && (p + 1 >= data.size() || data.at(p + 1) != '<')) {
            int closeHex = data.indexOf('>', p + 1);
            if (closeHex > p + 1 && (closeHex - p) <= 1024) {
                QByteArray hexDigits;
                hexDigits.reserve(closeHex - p);
                for (int pos = p + 1; pos < closeHex; ++pos) {
                    char c = data.at(pos);
                    if ((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')) {
                        hexDigits.append(c);
                    }
                }
                if (hexDigits.size() % 2 == 1) hexDigits.append('0');
                QByteArray raw = QByteArray::fromHex(hexDigits);
                QString decoded = decodePdfInfoString(raw);
                if (!decoded.isEmpty()) return decoded;
            }
        }
        idx = data.indexOf(tag, idx + 1);
    }
    return QString();
}

bool PdfParser::readBasicPdfMetadata(const QString &filePath, QString &outTitle, QString &outAuthor)
{
    outTitle.clear();
    outAuthor.clear();
    if (!filePath.endsWith(".pdf", Qt::CaseInsensitive)) {
        return false;
    }

    QFile file(filePath);
    if (!file.open(QIODevice::ReadOnly)) {
        return false;
    }

    qint64 size = file.size();
    if (size <= 0) return false;

    QByteArray data = file.read(qMin(size, (qint64)32768));
    if (size > 32768) {
        file.seek(qMax((qint64)0, size - 32768));
        data.append(file.read(32768));
    }
    file.close();

    outTitle = extractPdfInfoField(data, "/Title");
    outAuthor = extractPdfInfoField(data, "/Author");
    return !outTitle.isEmpty() || !outAuthor.isEmpty();
}

void PdfParser::parseMetadata()
{
    if (!d || !d->filePath.endsWith(".pdf", Qt::CaseInsensitive)) {
        return;
    }

    QString title;
    QString author;
    if (readBasicPdfMetadata(d->filePath, title, author)) {
        if (!title.isEmpty()) d->title = title;
        if (!author.isEmpty()) d->author = author;
    }

    splitTitleAuthorIfGeneric(QFileInfo(d->filePath).completeBaseName(), d->title, d->author);
}

void PdfParser::parseToc()
{
    if (!d) return;
    d->tocEntries.clear();
    d->chapters.clear();

    if (d->core && d->core->isSessionLoaded()) {
        LibrisPdfTocEntry *root = d->core->getToc();
        if (root) {
            QList<const LibrisPdfTocEntry *> children = root->getChildren();
            for (int i = 0; i < children.size(); ++i) {
                flattenToc(children.at(i), 0);
            }
            delete root;
        }
    }

    if (d->tocEntries.isEmpty()) {
        int total = chapterCount();
        for (int i = 1; i <= total; ++i) {
            EpubTocEntry item;
            item.title = QString("Trang %1").arg(i);
            item.chapterIndex = i;
            item.anchor = QString();
            item.level = 0;
            item.href = QString::number(i);
            d->tocEntries.append(item);

            BookChapter ch;
            ch.id = QString::number(i);
            ch.href = QString::number(i);
            ch.title = item.title;
            d->chapters.append(ch);
        }
    }
}

void PdfParser::flattenToc(const void *entryPtr, int level)
{
    if (!d || !entryPtr || level >= 64) return;
    const LibrisPdfTocEntry *entry = static_cast<const LibrisPdfTocEntry *>(entryPtr);

    QString title = entry->getTitle().trimmed();
    int page = entry->getPage();
    if (!title.isEmpty() && page > 0) {
        EpubTocEntry item;
        item.title = title;
        item.chapterIndex = page;
        item.anchor = QString();
        item.level = level;
        item.href = QString::number(page);
        d->tocEntries.append(item);

        BookChapter ch;
        ch.id = QString::number(page);
        ch.href = QString::number(page);
        ch.title = title;
        d->chapters.append(ch);
    }

    QList<const LibrisPdfTocEntry *> children = entry->getChildren();
    for (int i = 0; i < children.size(); ++i) {
        flattenToc(children.at(i), level + 1);
    }
}
