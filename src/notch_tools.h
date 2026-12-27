#pragma once

#include <QByteArray>
#include <QObject>
#include <QElapsedTimer>
#include <QTimer>
#include <QStringList>
#include <QUrl>
#include <QVariantList>
#include <functional>
#include <memory>
#include <atomic>
#include <QVariantMap>
#include "capture_transaction.h"

class QProcess;

class NotchTools final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList stashEntries READ stashEntries NOTIFY stashChanged)
    Q_PROPERTY(QVariantMap stashPreview READ stashPreview NOTIFY stashPreviewChanged)
    Q_PROPERTY(bool stashPreviewBusy READ stashPreviewBusy NOTIFY stashPreviewChanged)
    Q_PROPERTY(bool stashAvailable READ stashAvailable NOTIFY clipboardPrivacyChanged)
    Q_PROPERTY(QVariantList shelfEntries READ shelfEntries NOTIFY shelfChanged)
    Q_PROPERTY(QVariantList clipboardEntries READ clipboardEntries NOTIFY clipboardChanged)
    Q_PROPERTY(QVariantList snippets READ snippets NOTIFY snippetsChanged)
    Q_PROPERTY(bool clipboardEnabled READ clipboardEnabled WRITE setClipboardEnabled NOTIFY clipboardEnabledChanged)
    Q_PROPERTY(bool clipboardPrivate READ clipboardPrivate WRITE setClipboardPrivate NOTIFY clipboardPrivacyChanged)
    Q_PROPERTY(bool presentationMode READ presentationMode WRITE setPresentationMode NOTIFY clipboardPrivacyChanged)
    Q_PROPERTY(int clipboardRetentionMinutes READ clipboardRetentionMinutes WRITE setClipboardRetentionMinutes NOTIFY clipboardRetentionChanged)
    Q_PROPERTY(bool wayland READ isWayland CONSTANT)
    Q_PROPERTY(bool captureAvailable READ captureAvailable CONSTANT)
    Q_PROPERTY(bool captureBusy READ captureBusy NOTIFY captureBusyChanged)
    Q_PROPERTY(QUrl latestCapture READ latestCapture NOTIFY captureSaved)
    Q_PROPERTY(bool phoneAvailable READ phoneAvailable CONSTANT)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)

public:
    explicit NotchTools(QObject *parent = nullptr, std::function<qint64()> clipboardClock = {});

    // Transient paths only: no file copy, disk persistence, or directory scan.
    QVariantList stashEntries() const;
    bool stashAvailable() const { return !m_clipboardPrivate && !m_presentationMode; }
    Q_INVOKABLE int addStashFiles(const QList<QUrl> &urls);
    Q_INVOKABLE bool keepStashEntry(const QString &id, bool keep);
    Q_INVOKABLE void removeStashEntry(const QString &id);
    Q_INVOKABLE void clearStash();
    Q_INVOKABLE QUrl stashDragUrl(const QString &id) const;
    Q_INVOKABLE QString stashDragUri(const QString &id) const { return QString::fromLatin1(stashDragUrl(id).toEncoded()); }
    Q_INVOKABLE bool copyStashEntry(const QString &id);
    Q_INVOKABLE bool copyStashEntries(const QStringList &ids);
    Q_INVOKABLE QVariantMap stashMetadata(const QString &id) const;
    Q_INVOKABLE bool requestStashPreview(const QString &id);
    Q_INVOKABLE void clearStashPreview();
    QVariantMap stashPreview() const { return stashAvailable() ? m_stashPreview : QVariantMap{}; }
    bool stashPreviewBusy() const { return m_stashPreviewBusy; }
    QVariantList shelfEntries() const;
    QVariantList clipboardEntries() const;
    QVariantList snippets() const { return m_presentationMode ? QVariantList{} : m_snippets; }
    Q_INVOKABLE bool saveSnippet(const QString &text);
    Q_INVOKABLE bool copySnippet(const QString &id);
    Q_INVOKABLE void removeSnippet(const QString &id);
    bool clipboardEnabled() const { return m_clipboardEnabled; }
    bool clipboardPrivate() const { return m_clipboardPrivate; }
    bool presentationMode() const { return m_presentationMode; }
    int clipboardRetentionMinutes() const { return m_retentionMinutes; }
    Q_INVOKABLE void setClipboardPrivate(bool enabled);
    Q_INVOKABLE void setPresentationMode(bool enabled);
    Q_INVOKABLE void setClipboardRetentionMinutes(int minutes);
    bool isWayland() const;
    bool captureAvailable() const { return !m_spectacle.isEmpty(); }
    bool captureBusy() const { return m_captureBusy; }
    QUrl latestCapture() const { return m_latestCapture; }
    bool phoneAvailable() const { return !m_kdeConnect.isEmpty(); }
    QString status() const { return m_status; }

    Q_INVOKABLE QVariantList projectShelf(const QString &projectPath) const;
    Q_INVOKABLE bool addProjectShelfItem(const QString &projectPath, const QString &kind, const QString &value);
    Q_INVOKABLE int addProjectShelfFiles(const QString &projectPath, const QList<QUrl> &urls);
    Q_INVOKABLE bool useProjectShelfItem(const QString &projectPath, const QString &id);
    Q_INVOKABLE void removeProjectShelfItem(const QString &projectPath, const QString &id);
    Q_INVOKABLE int addShelfFiles(const QList<QUrl> &urls);
    Q_INVOKABLE void removeShelfEntry(const QUrl &url);
    Q_INVOKABLE bool openLocalFile(const QUrl &url);
    Q_INVOKABLE void setClipboardEnabled(bool enabled);
    Q_INVOKABLE void collectClipboard();
    Q_INVOKABLE bool restoreClipboard(const QString &id);
    Q_INVOKABLE bool keepClipboardEntry(const QString &id, bool keep);
    Q_INVOKABLE bool removeClipboardEntry(const QString &id);
    Q_INVOKABLE void clearClipboard();
    Q_INVOKABLE void captureScreenshot(bool region);
    Q_INVOKABLE void recordRegion();
    Q_INVOKABLE void openPhone();
    Q_INVOKABLE void shareShelfFile(const QUrl &url);
    Q_PROPERTY(bool shareAvailable READ shareAvailable CONSTANT)
    bool shareAvailable() const { return !m_shareHandler.isEmpty(); }

Q_SIGNALS:
    void stashChanged();
    void stashPreviewChanged();
    void shelfChanged();
    void snippetsChanged();
    void clipboardChanged();
    void clipboardEnabledChanged();
    void clipboardPrivacyChanged();
    void clipboardRetentionChanged();
    void statusChanged();
    void captureBusyChanged();
    void captureSaved(const QUrl &fileUrl);

private:
    struct ClipboardEntry {
        QString id;
        QString kind;
        QString title;
        QString text;
        QByteArray png;
        QString thumbnail;
        QList<QUrl> urls;
        qint64 capturedAt = 0;
        bool kept = false;
    };

    struct StashEntry {
        QString id;
        QString path;
        qint64 expiresAt = 0;
        bool kept = false;
    };
    void expireStash();
    void scheduleStashExpiry();
    qint64 clipboardTime() const;
    void expireClipboard();
    void scheduleClipboardExpiry();
    void saveShelf();
    void captureClipboard();
    void setStatus(const QString &status);
    void cancelPendingCapture();
    void finishScreenshot(CaptureEpoch::Token token, const ScreenshotStage &stage, bool completed);

    QList<StashEntry> m_stash;
    QVariantMap m_stashPreview;
    std::shared_ptr<std::atomic_bool> m_stashPreviewCancel;
    QString m_stashPreviewId;
    bool m_stashPreviewBusy = false;
    QTimer m_stashExpiry;
    QStringList m_shelfPaths;
    QVariantList m_snippets;
    QList<ClipboardEntry> m_history;
    QString m_spectacle;
    QString m_kdeConnect;
    QString m_shareHandler;
    QString m_status;
    QUrl m_latestCapture;
    QElapsedTimer m_elapsed;
    std::function<qint64()> m_clipboardClock;
    QTimer m_expiry;
    int m_retentionMinutes = 15;
    bool m_clipboardPrivate = false;
    bool m_presentationMode = false;
    bool m_clipboardEnabled = false;
    bool m_restoringClipboard = false;
    bool m_captureBusy = false;
    CaptureEpoch m_captureEpoch;
    QProcess *m_captureProcess = nullptr;
    std::shared_ptr<ScreenshotStage> m_captureStage;
};
