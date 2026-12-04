#ifndef APPTRANSLATOR_HPP
#define APPTRANSLATOR_HPP

#include <QTranslator>
#include <QMap>
#include <QHash>
#include <QString>
#include <QStringList>

class AppTranslator : public QTranslator {
    Q_OBJECT

public:
    explicit AppTranslator(QObject *parent = 0);

    static QStringList supportedLanguages();
    static bool isSupportedLanguage(const QString &lang);

    void setLanguage(const QString &lang);
    QString currentLanguage() const;

    virtual QString translate(const char *context, const char *sourceText,
                              const char *disambiguation = 0) const;
    virtual bool isEmpty() const;

private:
    QString m_language; // "vi", "en", "zh-CN", "zh-TW", "es", "fr", "de", "ru", "ja", "pt"
    QMap<QString, QString> m_en;
    QMap<QString, QString> m_vi;
    QHash<QString, QString> m_overlay;

    void initTranslations();
    void add(const char *source, const char *en, const char *vi);
    void loadOverlay(const QString &lang);
    static QString unescapeTsv(const QString &s);
};

#endif // APPTRANSLATOR_HPP
