#ifndef TLSHTTPCLIENT_HPP
#define TLSHTTPCLIENT_HPP

#include <QThread>
#include <QString>
#include <QByteArray>
#include <QList>
#include <QPair>

/**
 * Native OpenSSL TLS 1.2 HTTPS worker thread for BlackBerry 10.
 *
 * Bypasses Qt 4.8.6's QSslCipher_from_SSL_CIPHER parser limitation (which omits
 * OpenSSL 1.0.1i's TLSv1.2 AEAD/SHA256 cipher suites), enabling compliant TLS 1.2
 * connections to modern HTTPS endpoints while performing full X.509 chain and
 * SAN/CN hostname verification against the bundled Mozilla CA roots.
 */
class TlsHttpWorker : public QThread
{
    Q_OBJECT
public:
    TlsHttpWorker(const QString &url,
                  const QString &acceptHeader,
                  const QString &outputFilePath = QString(),
                  QObject *parent = 0);
    ~TlsHttpWorker();

    void setPostData(const QByteArray &body, const QString &contentType = "application/json");
    void addHeader(const QString &name, const QString &value);
    void setUserAgent(const QString &userAgent);

    QString responseContentType() const { return m_responseContentType; }
    QString effectiveUrl() const { return m_effectiveUrl; }

    void requestCancel();
    bool isCancelled() const;

signals:
    void progressChanged(qint64 bytesReceived, qint64 bytesTotal);
    void requestFinished(bool ok, int httpStatus, const QByteArray &body, const QString &errorString);

protected:
    void run();

private:
    QString m_url;
    QString m_acceptHeader;
    QString m_outputFilePath;
    QString m_method;
    QByteArray m_postBody;
    QString m_contentTypeHeader;
    QString m_userAgent;
    QList<QPair<QString, QString> > m_extraHeaders;
    QString m_responseContentType;
    QString m_effectiveUrl;
    volatile bool m_cancelRequested;
};

inline void retireTlsWorker(TlsHttpWorker *&worker, QObject *receiver, bool waitOnShutdown = false)
{
    if (!worker) return;
    TlsHttpWorker *w = worker;
    worker = NULL;
    QObject::disconnect(w, 0, receiver, 0);
    w->setParent(NULL);
    w->requestCancel();
    QObject::connect(w, SIGNAL(finished()), w, SLOT(deleteLater()));
    if (w->isRunning()) {
        if (waitOnShutdown && w->wait(2000)) {
            QObject::disconnect(w, SIGNAL(finished()), w, SLOT(deleteLater()));
            delete w;
        }
    } else {
        QObject::disconnect(w, SIGNAL(finished()), w, SLOT(deleteLater()));
        delete w;
    }
}

#endif // TLSHTTPCLIENT_HPP
