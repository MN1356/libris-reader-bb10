#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QTextCodec>
#include <QUrl>
#include <QDebug>

#include "TxtParser.cpp"
#include "Fb2Parser.hpp"
#include "opds_origin_under_test.hpp"

static int failures = 0;
static void check(bool ok, const char *test)
{
    if (ok) qDebug() << "PASS:" << test;
    else { qCritical() << "FAIL:" << test; ++failures; }
}

static void checkCover(const QString &name, const QString &reference,
                       const QString &binaryId, const QByteArray &encoding)
{
    QString xml = "<?xml version=\"1.0\" encoding=\"" + QString::fromLatin1(encoding) +
        "\"?><FictionBook><description><title-info><book-title>Cover test</book-title>"
        "<coverpage><image href=\"#" + reference + "\"/></coverpage>"
        "</title-info></description><body><section><p>" +
        QString(80000, QLatin1Char('a')) +
        "</p></section></body><binary id=\"" + binaryId + "\" content-type=\"image/png\">"
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jX1sAAAAASUVORK5CYII="
        "</binary></FictionBook>";
    QFile f(name + ".fb2");
    bool written = f.open(QIODevice::WriteOnly);
    if (written) {
        QByteArray content = QTextCodec::codecForName(encoding)->fromUnicode(xml);
        written = f.write(content) == content.size();
        f.close();
    }
    check(written, "FB2 fixture creation");
    if (!written) return;
    for (int metadata = 0; metadata <= 1; ++metadata) {
        Fb2Parser parser;
        QString cache = name + (metadata ? "_meta" : "_full");
        bool opened = parser.open(f.fileName(), metadata != 0);
        check(opened && !parser.extractCover(cache).isEmpty(),
              metadata ? "FB2 metadata cover" : "FB2 full cover");
    }
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QString prose = "<p>one = \"two\" and on = 5</p>";
    check(sanitizeRawHtml(prose) == prose, "HTML prose preserved");
    QString hostile = "<img/onerror=alert(1) src=x><svg/onload=alert(1)>"
        "<a href=\"data:text/html,<script>alert(1)</script>\">x</a>"
        "<a href=\"&#106;ava&#x73;cript:alert(1)\">y</a>"
        "<a href=\"java&#10;script:alert(1)\">z</a>"
        "<form action='vbscript:alert(1)'><button formaction='data:text/html;base64,AA'>go</button></form>";
    QString safe = sanitizeRawHtml(hostile).toLower();
    check(!safe.contains("onerror") && !safe.contains("onload"), "HTML slash event handlers");
    check(!safe.contains("data:text/html") && !safe.contains("&#106;") &&
          !safe.contains("java&#10;") && !safe.contains("vbscript:"), "HTML active URI blocking");
    check(sanitizeRawHtml("<a title='one = \"two\"' href='https://example.com'>safe</a>") ==
          "<a title='one = \"two\"' href='https://example.com'>safe</a>", "HTML safe attributes preserved");

    checkCover("case", "Image01", "IMAGE01", "UTF-8");
    checkCover("fallback", "missing", "cover-png", "UTF-8");
    checkCover("legacy", QString::fromUtf8("Обложка"), QString::fromUtf8("ОБЛОЖКА"), "windows-1251");
    check(isSameOpdsOrigin(QUrl("https://example.com/catalog"), QUrl("https://EXAMPLE.COM:443/other")), "same OPDS origin");
    check(!isSameOpdsOrigin(QUrl("https://example.com/catalog"), QUrl("https://cdn.example.com/book")), "cross-host OPDS origin");
    check(!isSameOpdsOrigin(QUrl("https://example.com"), QUrl("http://example.com")), "cross-scheme OPDS origin");
    check(!isSameOpdsOrigin(QUrl("https://example.com"), QUrl("https://example.com:444")), "cross-port OPDS origin");

    return failures ? 1 : 0;
}
