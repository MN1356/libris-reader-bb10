#ifndef TTSMANAGER_HPP
#define TTSMANAGER_HPP

#include <QObject>
#include <QStringList>
#include <QUrl>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QFile>
#include <QDir>
#include <QTime>
#include <QTimer>
#include <QThread>
#include <QList>
#include <QPair>
#include <bb/multimedia/MediaPlayer>
#include "TlsHttpClient.hpp"

class EspeakSynthWorker : public QThread
{
    Q_OBJECT

public:
    EspeakSynthWorker(int gen, int index, const QString &spokenText,
                      const QString &voiceSpec, int rate, int pitch,
                      const QString &wavPath, QObject *parent = 0)
        : QThread(parent)
        , m_gen(gen)
        , m_index(index)
        , m_spokenText(spokenText)
        , m_voiceSpec(voiceSpec)
        , m_rate(rate)
        , m_pitch(pitch)
        , m_wavPath(wavPath)
    {}

signals:
    void synthFinished(int gen, int index, bool ok, const QString &wavPath, const QString &err);

protected:
    void run();

private:
    int m_gen;
    int m_index;
    QString m_spokenText;
    QString m_voiceSpec;
    int m_rate;
    int m_pitch;
    QString m_wavPath;
};

class TtsManager : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool active READ isActive NOTIFY activeChanged)
    Q_PROPERTY(bool playing READ isPlaying NOTIFY playingChanged)
    Q_PROPERTY(bool loading READ isLoading NOTIFY loadingChanged)
    Q_PROPERTY(int currentSentenceIndex READ currentSentenceIndex NOTIFY currentSentenceChanged)
    Q_PROPERTY(int totalSentences READ totalSentences NOTIFY sentencesChanged)
    Q_PROPERTY(QString currentSentenceText READ currentSentenceText NOTIFY currentSentenceChanged)
    Q_PROPERTY(double speed READ speed WRITE setSpeed NOTIFY speedChanged)
    Q_PROPERTY(double pitch READ pitch WRITE setPitch NOTIFY pitchChanged)
    Q_PROPERTY(QString pitchDisplayName READ pitchDisplayName NOTIFY pitchChanged)
    Q_PROPERTY(QString language READ language WRITE setLanguage NOTIFY languageChanged)
    Q_PROPERTY(QString detectedLanguage READ detectedLanguage NOTIFY detectedLanguageChanged)
    Q_PROPERTY(bool isOffline READ isOffline NOTIFY isOfflineChanged)
    Q_PROPERTY(QString ttsMode READ ttsMode WRITE setTtsMode NOTIFY ttsModeChanged)
    Q_PROPERTY(int cacheProgress READ cacheProgress NOTIFY cacheProgressChanged)
    Q_PROPERTY(bool isCaching READ isCaching NOTIFY isCachingChanged)
    Q_PROPERTY(QString ttsEngine READ ttsEngine WRITE setTtsEngine NOTIFY ttsEngineChanged)
    Q_PROPERTY(QString ttsProvider READ ttsProvider WRITE setTtsProvider NOTIFY ttsProviderChanged)
    Q_PROPERTY(QString ttsVoice READ ttsVoice WRITE setTtsVoice NOTIFY ttsVoiceChanged)
    Q_PROPERTY(QString voiceDisplayName READ voiceDisplayName NOTIFY ttsVoiceChanged)
    Q_PROPERTY(QString zaloApiKey READ zaloApiKey WRITE setZaloApiKey NOTIFY zaloApiKeyChanged)
    Q_PROPERTY(QString fptApiKey READ fptApiKey WRITE setFptApiKey NOTIFY fptApiKeyChanged)
    Q_PROPERTY(QString voiceRssApiKey READ voiceRssApiKey WRITE setVoiceRssApiKey NOTIFY voiceRssApiKeyChanged)
    Q_PROPERTY(QString customTtsUrl READ customTtsUrl WRITE setCustomTtsUrl NOTIFY customTtsUrlChanged)
    Q_PROPERTY(QString customTtsVoice READ customTtsVoice WRITE setCustomTtsVoice NOTIFY customTtsVoiceChanged)
    Q_PROPERTY(QString customApiKey READ customApiKey WRITE setCustomApiKey NOTIFY customApiKeyChanged)
    Q_PROPERTY(QString geminiApiKey READ geminiApiKey WRITE setGeminiApiKey NOTIFY geminiApiKeyChanged)
    Q_PROPERTY(QString geminiVoice READ geminiVoice WRITE setGeminiVoice NOTIFY geminiVoiceChanged)
    Q_PROPERTY(QString geminiModel READ geminiModel WRITE setGeminiModel NOTIFY geminiModelChanged)
    Q_PROPERTY(QString geminiStyle READ geminiStyle WRITE setGeminiStyle NOTIFY geminiStyleChanged)
    Q_PROPERTY(QString geminiTestStatus READ geminiTestStatus NOTIFY geminiTestStatusChanged)
    Q_PROPERTY(QString geminiTestState READ geminiTestState NOTIFY geminiTestStateChanged)
    Q_PROPERTY(bool isTestingGemini READ isTestingGemini NOTIFY isTestingGeminiChanged)
    Q_PROPERTY(QString espeakViRegion READ espeakViRegion WRITE setEspeakViRegion NOTIFY espeakChanged)
    Q_PROPERTY(QString espeakEnRegion READ espeakEnRegion WRITE setEspeakEnRegion NOTIFY espeakChanged)
    Q_PROPERTY(QString espeakVariant READ espeakVariant WRITE setEspeakVariant NOTIFY espeakChanged)
    Q_PROPERTY(bool espeakAvailable READ espeakAvailable NOTIFY espeakChanged)
    Q_PROPERTY(QString bookTitle READ bookTitle NOTIFY bookContextChanged)
    Q_PROPERTY(QString bookAuthor READ bookAuthor NOTIFY bookContextChanged)

    // Sleep Timer properties
    Q_PROPERTY(bool isSleepTimerActive READ isSleepTimerActive NOTIFY sleepTimerChanged)
    Q_PROPERTY(int sleepTimerMinutes READ sleepTimerMinutes NOTIFY sleepTimerChanged)
    Q_PROPERTY(int sleepTimerRemainingSeconds READ sleepTimerRemainingSeconds NOTIFY sleepTimerTick)
    Q_PROPERTY(QString sleepTimerDisplayStr READ sleepTimerDisplayStr NOTIFY sleepTimerTick)
    Q_PROPERTY(bool sleepAtChapterEnd READ sleepAtChapterEnd WRITE setSleepAtChapterEnd NOTIFY sleepTimerChanged)

public:
    explicit TtsManager(QObject *parent = 0);
    virtual ~TtsManager();

    bool isActive() const;
    bool isPlaying() const;
    bool isLoading() const;
    int currentSentenceIndex() const;
    int totalSentences() const;
    QString currentSentenceText() const;
    double speed() const;
    Q_INVOKABLE void setSpeed(double spd);
    double pitch() const;
    Q_INVOKABLE void setPitch(double p);
    Q_INVOKABLE void togglePitch();
    QString pitchDisplayName() const;
    QString language() const;
    Q_INVOKABLE void setLanguage(const QString &lang);
    QString detectedLanguage() const;
    QString effectiveLanguageForSentence(int index) const;
    Q_INVOKABLE void cycleLanguage();
    bool isOffline() const;
    QString ttsMode() const;
    Q_INVOKABLE void setTtsMode(const QString &mode);
    Q_INVOKABLE void toggleMode();
    int cacheProgress() const;
    bool isCaching() const;

    QString ttsProvider() const;
    Q_INVOKABLE void setTtsProvider(const QString &provider);
    Q_INVOKABLE void cycleProvider();

    QString ttsVoice() const;
    Q_INVOKABLE void setTtsVoice(const QString &voice);
    Q_INVOKABLE void cycleVoice();
    QString voiceDisplayName() const;
    void notifyLanguageChanged();

    QString ttsEngine() const;
    Q_INVOKABLE void setTtsEngine(const QString &engine);
    Q_INVOKABLE void cycleEngine();

    QString zaloApiKey() const;
    Q_INVOKABLE void setZaloApiKey(const QString &key);

    QString fptApiKey() const;
    Q_INVOKABLE void setFptApiKey(const QString &key);

    QString voiceRssApiKey() const;
    Q_INVOKABLE void setVoiceRssApiKey(const QString &key);

    QString customTtsUrl() const;
    Q_INVOKABLE void setCustomTtsUrl(const QString &url);

    QString customTtsVoice() const;
    Q_INVOKABLE void setCustomTtsVoice(const QString &voice);

    QString customApiKey() const;
    Q_INVOKABLE void setCustomApiKey(const QString &key);

    QString geminiApiKey() const;
    Q_INVOKABLE void setGeminiApiKey(const QString &key);

    QString geminiVoice() const;
    Q_INVOKABLE void setGeminiVoice(const QString &voice);

    QString geminiModel() const;
    Q_INVOKABLE void setGeminiModel(const QString &model);

    QString geminiStyle() const;
    Q_INVOKABLE void setGeminiStyle(const QString &style);

    QString geminiTestStatus() const;
    QString geminiTestState() const;
    bool isTestingGemini() const;
    Q_INVOKABLE void testGeminiApiKey(const QString &key = QString());
    Q_INVOKABLE void cancelGeminiTest();

    QString espeakViRegion() const { return m_espeakViRegion; }
    Q_INVOKABLE void setEspeakViRegion(const QString &r);
    QString espeakEnRegion() const { return m_espeakEnRegion; }
    Q_INVOKABLE void setEspeakEnRegion(const QString &r);
    QString espeakVariant() const { return m_espeakVariant; }
    Q_INVOKABLE void setEspeakVariant(const QString &v);
    bool espeakAvailable() const;

    QString bookTitle() const;
    QString bookAuthor() const;
    Q_INVOKABLE void setBookContext(const QString &title, const QString &author);

    Q_INVOKABLE void testVoice(const QString &sampleText = QString());

    Q_INVOKABLE void startWithText(const QString &htmlOrText, const QString &lang = QString(), bool isChapter = false);
    Q_INVOKABLE void play();
    Q_INVOKABLE void pause();
    Q_INVOKABLE void togglePlayPause();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void nextSentence();
    Q_INVOKABLE void prevSentence();
    Q_INVOKABLE void seekSentence(int index);
    Q_INVOKABLE void toggleSpeed();
    Q_INVOKABLE void preCacheChapter();
    Q_INVOKABLE void clearCache();

    // Sleep Timer Support
    bool isSleepTimerActive() const;
    int sleepTimerMinutes() const;
    int sleepTimerRemainingSeconds() const;
    QString sleepTimerDisplayStr() const;
    bool sleepAtChapterEnd() const;
    Q_INVOKABLE void setSleepAtChapterEnd(bool enable);
    Q_INVOKABLE void startSleepTimer(int minutes);
    Q_INVOKABLE void cancelSleepTimer();
    Q_INVOKABLE void cycleSleepTimer();

signals:
    void activeChanged(bool active);
    void playingChanged(bool playing);
    void loadingChanged(bool loading);
    void currentSentenceChanged(int index, const QString &text);
    void sentencesChanged(int total);
    void speedChanged(double speed);
    void pitchChanged(double pitch);
    void languageChanged(const QString &lang);
    void ttsEngineChanged(const QString &engine);
    void ttsProviderChanged(const QString &provider);
    void ttsVoiceChanged(const QString &voice);
    void zaloApiKeyChanged(const QString &key);
    void fptApiKeyChanged(const QString &key);
    void voiceRssApiKeyChanged(const QString &key);
    void customTtsUrlChanged(const QString &url);
    void customTtsVoiceChanged(const QString &voice);
    void customApiKeyChanged(const QString &key);
    void geminiApiKeyChanged(const QString &key);
    void geminiVoiceChanged(const QString &voice);
    void geminiModelChanged(const QString &model);
    void geminiStyleChanged(const QString &style);
    void geminiTestStatusChanged(const QString &status);
    void geminiTestStateChanged(const QString &state);
    void isTestingGeminiChanged(bool testing);
    void bookContextChanged(const QString &title, const QString &author);
    void detectedLanguageChanged(const QString &lang);
    void isOfflineChanged(bool offline);
    void ttsModeChanged(const QString &mode);
    void espeakChanged();
    void cacheProgressChanged(int current, int total);
    void isCachingChanged(bool caching);
    void errorOccurred(const QString &message);
    void sentenceFinished(int index);
    void chapterFinished();
    void sleepTimerChanged();
    void sleepTimerTick(int remainingSeconds, const QString &displayStr);
    void sleepTimerFinished();

private slots:
    void onPlaybackCompleted();
    void onMediaStateChanged(bb::multimedia::MediaState::Type state);
    void onNetworkReplyFinished();
    void onCurrentTlsFinished(bool ok, int httpStatus, const QByteArray &data, const QString &errorString);
    void onPrefetchReplyFinished();
    void onPrefetchTlsFinished(bool ok, int httpStatus, const QByteArray &data, const QString &errorString);
    void onBatchCacheReplyFinished();
    void onBatchCacheTlsFinished(bool ok, int httpStatus, const QByteArray &data, const QString &errorString);
    void onDownloadReplyFinished();
    void onDownloadTlsFinished(bool ok, int httpStatus, const QByteArray &data, const QString &errorString);
    void onGeminiTestReplyFinished();
    void onGeminiTestTlsFinished(bool ok, int httpStatus, const QByteArray &data, const QString &errorString);
    void onSleepTimerTick();
    void onRateLimitRetryTimeout();
    void onPrefetchTimerTimeout();
    void processNextBatchCache();
    void onEspeakSynthFinished(int gen, int index, bool ok, const QString &wavPath, const QString &err);

private:
    bb::multimedia::MediaPlayer *m_player;
    QNetworkAccessManager *m_nam;
    QNetworkReply *m_currentReply;
    QNetworkReply *m_prefetchReply;
    QNetworkReply *m_batchCacheReply;
    QNetworkReply *m_downloadReply;
    QNetworkReply *m_geminiTestReply;
    TlsHttpWorker *m_currentTlsWorker;
    TlsHttpWorker *m_prefetchTlsWorker;
    TlsHttpWorker *m_batchCacheTlsWorker;
    TlsHttpWorker *m_downloadTlsWorker;
    TlsHttpWorker *m_geminiTestTlsWorker;

    QTimer *m_rateLimitTimer;
    QTimer *m_prefetchTimer;
    QTimer *m_batchCacheTimer;
    int m_rateLimitRetryCount;
    int m_pendingRetryIndex;
    QString m_pendingRetryLang;
    QString m_pendingRetryMode;
    int m_pendingPrefetchIndex;
    QString m_currentRawText;

    QTimer *m_sleepTimer;
    int m_sleepTimerMinutes;
    int m_sleepTimerRemainingSeconds;
    bool m_sleepAtChapterEnd;

    QString m_cacheDir;
    QStringList m_sentences;
    int m_currentIndex;
    bool m_active;
    bool m_playing;
    bool m_loading;
    double m_speed;
    double m_pitch;
    QString m_language; // "auto", "vi", "en", "fr", "de", "es", "ru", "zh-CN", "ja", "ko"
    QString m_detectedChapterLang;
    QString m_ttsProvider; // "google", "zalo", "fpt", "voicerss", "custom"
    QString m_ttsVoice;    // voice identifier
    QString m_ttsEngine;   // backwards compatibility for google engine
    QString m_ttsMode;     // "online", "offline"
    QString m_zaloApiKey;
    QString m_fptApiKey;
    QString m_voiceRssApiKey;
    QString m_customTtsUrl;
    QString m_customTtsVoice;
    QString m_customApiKey;
    QString m_geminiApiKey;
    QString m_geminiVoice;
    QString m_geminiModel;
    QString m_geminiStyle;
    QString m_geminiTestStatus;
    QString m_geminiTestState;
    bool m_isTestingGemini;
    QTime m_geminiTestTime;
    QString m_bookTitle;
    QString m_bookAuthor;

    bool m_isChapterReading;
    bool m_isOffline;
    bool m_isCaching;
    int m_cachingIndex;
    int m_googleEndpointIndex;
    QString m_espeakViRegion;
    QString m_espeakEnRegion;
    QString m_espeakVariant;
    int m_espeakSlot;
    EspeakSynthWorker *m_espeakWorker;
    int m_espeakGen;
    QList<QPair<QString, QString> > m_pronunciationRules;
    void retireEspeakWorker(bool waitOnShutdown);
    QString normalizeTextForTts(const QString &text, const QString &lang) const;
    QString resolveEspeakVoiceSpec(const QString &effLang) const;
    bool playLocalAudioFile(const QString &path, double playbackSpeed);
    bool playSentenceWithEspeak(int index, const QString &effLang);

    void parseSentences(const QString &rawText);
    QString detectLanguage(const QString &text) const;
    QString getCacheFilePath(int index, const QString &lang) const;
    bool isSentenceCached(int index, const QString &lang) const;
    QUrl buildTtsUrl(const QString &text, const QString &lang, const QString &engine, bool useHttp = false) const;
    QUrl buildGoogleTtsUrl(const QString &text, const QString &lang, int endpointIdx) const;
    QNetworkRequest buildTtsRequest(const QUrl &url) const;
    QNetworkReply* sendProviderRequest(const QString &text, const QString &lang, int index, const QString &mode, int googleEndpointIdx = -1);
    bool dispatchProviderRequest(const QString &text, const QString &lang, int index, const QString &mode,
                                 QNetworkReply *&outReply, TlsHttpWorker *&outWorker,
                                 const char *replySlot, const char *tlsSlot, int googleEndpointIdx = -1);
    void cancelTransfers(bool includeBackground, bool waitOnShutdown = false);
    void processPlayResult(bool ok, int httpStatus, const QByteArray &data, const QString &errorString,
                           int idx, const QString &lang, const QString &provider, int googleEndpointIdx, const QString &mode);
    void processPrefetchResult(bool ok, int httpStatus, const QByteArray &data,
                               int idx, const QString &lang, const QString &provider, int googleEndpointIdx);
    void processBatchResult(bool ok, int httpStatus, const QByteArray &data,
                            int idx, const QString &lang, const QString &provider, int googleEndpointIdx);
    void processGeminiTestResult(bool ok, int httpStatus, const QByteArray &data, const QString &errorString, const QString &modelName);
    void handleAudioData(int index, const QString &lang, const QString &mode, const QByteArray &data);
    void downloadAudioUrl(const QUrl &url, int index, const QString &lang, const QString &mode);
    void playCurrentSentence();
    void prefetchSentence(int index);
    void schedulePrefetch(int nextIndex);
    void applyPitchToPlayer();
};

#endif // TTSMANAGER_HPP
