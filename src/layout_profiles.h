#pragma once
#include "screen_memory.h"
#include "kwin_desktop_toggle.h"

#include "workspace_content.h"
#include "mapped_layout_preview.h"
#include <QDeadlineTimer>

#include <QDBusContext>
#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QStringList>
#include <QTemporaryFile>
#include <QTimer>
#include <QUrl>
#include <QVariantList>

#include <functional>
#include <memory>

class LayoutProfiles final : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "app.prizma.Layouts")
    Q_PROPERTY(QString activeProfileId READ activeProfileId NOTIFY activeProfileChanged)
    Q_PROPERTY(QString activeProfileMode READ activeProfileMode NOTIFY activeProfileChanged)
    Q_PROPERTY(QStringList fullscreenOutputs READ fullscreenOutputs NOTIFY fullscreenChanged)
    Q_PROPERTY(QString pointerZone READ pointerZone NOTIFY pointerZoneChanged)
    Q_PROPERTY(QVariantMap pointerSnapshot READ pointerSnapshot NOTIFY pointerSnapshotChanged)
    Q_PROPERTY(QStringList dockOutputs READ dockOutputs NOTIFY dockOutputsChanged)
    Q_PROPERTY(QStringList coveredOutputs READ coveredOutputs NOTIFY coveredOutputsChanged)
    Q_PROPERTY(QString maximizedOutput READ maximizedOutput NOTIFY maximizedOutputChanged)
    Q_PROPERTY(bool rememberScreens READ rememberScreens WRITE setRememberScreens NOTIFY rememberScreensChanged)
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    Q_PROPERTY(bool showDesktopSupported READ available NOTIFY availableChanged)
    Q_PROPERTY(bool showDesktopPending READ showDesktopPending NOTIFY showDesktopPendingChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY canUndoChanged)
    Q_PROPERTY(QVariantList restoreReport READ restoreReport NOTIFY restoreReportChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(QVariantList profiles READ profiles NOTIFY profilesChanged)
    Q_PROPERTY(QVariantMap windowMenu READ windowMenu NOTIFY windowMenuChanged)
    Q_PROPERTY(QString windowStatus READ windowStatus NOTIFY windowStatusChanged)
    Q_PROPERTY(QString activeWindowId READ activeWindowId NOTIFY foregroundChanged)
    Q_PROPERTY(QVariantMap projectContext READ projectContext NOTIFY projectChanged)
    Q_PROPERTY(QVariantMap projectSuggestion READ projectSuggestion NOTIFY projectChanged)
    Q_PROPERTY(bool resumeEnabled READ resumeEnabled WRITE setResumeEnabled NOTIFY resumeChanged)
    Q_PROPERTY(QVariantMap resumeSuggestion READ resumeSuggestion NOTIFY resumeChanged)
    Q_PROPERTY(bool lastReportResume READ lastReportResume NOTIFY restoreReportChanged)
    Q_PROPERTY(QVariantMap tilePreview READ tilePreview NOTIFY tilePreviewChanged)
    Q_PROPERTY(bool canUndoTile READ canUndoTile NOTIFY tileUndoChanged)

public:
    explicit LayoutProfiles(bool connectToKwin);
    ~LayoutProfiles() override;

    QString activeProfileId() const { return m_activeProfileId; }
    QString activeProfileMode() const { return m_activeProfileMode; }
    QStringList fullscreenOutputs() const { return m_showingDesktop ? QStringList() : m_fullscreenOutputs; }
    QString fullscreenApp() const { return m_showingDesktop ? QString() : m_fullscreenApp; }
    QString activeWindowId() const { return m_projectWindow.value("id").toString(); }
    QString foregroundApp() const { return m_projectWindow.value("app").toString(); }
    QString foregroundTitle() const { return m_projectWindow.value("title").toString(); }
    QString pointerZone() const { return m_pointerZone; }
    QVariantMap pointerSnapshot() const { return m_pointerSnapshot; }
    // Displays where a window reaches the place of the dock.
    QStringList dockOutputs() const { return m_showingDesktop ? QStringList() : m_dockOutputs; }
    QStringList coveredOutputs() const { return m_showingDesktop ? QStringList() : m_coveredOutputs; }
    QString maximizedOutput() const { return m_maximizedOutput; }
    bool rememberScreens() const { return m_memory.enabled(); }
    void setRememberScreens(bool enabled);
    bool available() const { return m_exported && !m_kwinOwner.isEmpty(); }
    bool busy() const { return !m_token.isEmpty(); }
    bool showDesktopPending() const { return m_desktopToggle.pending(); }
    bool canUndo() const { return !m_undoWindows.isEmpty(); }
    QVariantList restoreReport() const { return m_restoreReport; }
    QString status() const { return m_status; }
    QVariantList profiles() const;
    QVariantMap windowMenu() const { return m_windowMenu; }
    // Gives the windows of the menu their real program before anyone sees them.
    void setWindowNaming(std::function<QVariantMap(QVariantMap)> naming) { m_naming = std::move(naming); }
    QString windowStatus() const { return m_windowStatus; }
    // The project the front window itself belongs to; empty in a browser, a game and the like.
    QString foregroundProject() const;
    QVariantMap projectContext() const { return m_projectContext; }
    QVariantMap projectSuggestion() const { return m_projectSuggestion; }
    bool resumeEnabled() const { return m_resumeEnabled; }
    void setResumeEnabled(bool enabled);
    QVariantMap resumeSuggestion() const;
    bool lastReportResume() const { return m_resumeReport; }
    QVariantMap tilePreview() const { return m_tilePreview; }
    bool canUndoTile() const { return !m_tileUndo.isEmpty(); }
    bool focusKonsole(uint pid, const QString &title);
    bool canFocusApplication(const QStringList &names) const;
    void focusApplication(const QStringList &names);
    void setPromptActivities(const QVariantList &activities);

    Q_INVOKABLE void refresh();
    Q_INVOKABLE bool saveMode(const QString &name, const QString &mode);
    Q_INVOKABLE bool save(const QString &name);
    Q_INVOKABLE void update(const QString &id);
    Q_INVOKABLE QVariantList compareVersion(const QString &id, const QString &version) const;
    Q_INVOKABLE bool previewVersion(const QString &id, const QString &version);
    Q_INVOKABLE bool preview(const QString &id);
    Q_INVOKABLE bool previewResume(const QString &id);
    Q_INVOKABLE bool applyPreviewedResume(const QString &id);
    Q_INVOKABLE void dismissResumeSuggestion();
    Q_INVOKABLE void cancelResumePreview();
    Q_INVOKABLE bool previewTile(const QStringList &ids, const QString &preset, const QString &output, int gap);
    Q_INVOKABLE bool applyPreviewedTile(const QString &token);
    Q_INVOKABLE void cancelTilePreview();
    Q_INVOKABLE bool undoLastTile();
    Q_INVOKABLE bool applyPreviewedProfile(const QString &id, const QString &version);
    Q_INVOKABLE QVariantMap previewImport(const QUrl &source);
    Q_INVOKABLE bool confirmImport(const QString &token);
    Q_INVOKABLE void cancelImport(const QString &token);
    Q_INVOKABLE bool exportProfile(const QString &id, const QUrl &destination, const QVariantMap &appearance = {});
    Q_INVOKABLE QString previewBrowser(const QString &id);
    Q_INVOKABLE void cancelBrowserPreview(const QString &token);
    Q_INVOKABLE bool applyBrowserSelection(const QString &token, const QVariantList &selection);
    Q_INVOKABLE QStringList savedOutputs(const QString &id) const;
    Q_INVOKABLE bool previewMappedGeometry(const QString &id, const QVariantMap &mapping);
    Q_INVOKABLE bool applyMappedGeometry(const QString &id);
    Q_INVOKABLE void cancelMappedPreview() { m_mappedReview.cancel(); }
    Q_INVOKABLE bool applyAdaptedGeometry(const QString &id);
    Q_INVOKABLE QVariantList projectBrowserUrls() const;
    Q_INVOKABLE bool applyAdapted(const QString &id);
    Q_INVOKABLE bool applyGeometry(const QString &id);
    Q_INVOKABLE bool undo();
    Q_INVOKABLE bool previewReport();
    Q_INVOKABLE bool retryWindow(int row);
    Q_INVOKABLE bool apply(const QString &id);
    Q_INVOKABLE bool bindProject(const QString &id, const QString &path);
    Q_INVOKABLE bool unbindProject(const QString &id, const QString &path);
    Q_INVOKABLE void refreshWindows(const QString &output);
    Q_INVOKABLE bool toggleDesktop();
    Q_INVOKABLE void moveWindow(const QString &id, const QString &kind, const QString &destination);
    Q_INVOKABLE void focusWindowGroup(const QStringList &ids, const QString &output);
    Q_INVOKABLE void focusWindow(const QString &id, const QString &output);
    // Give the keyboard back to the window that had it before a panel page opened.
    Q_INVOKABLE void returnFocus();
    Q_INVOKABLE void minimizeWindow(const QString &id, const QString &output);
    Q_INVOKABLE void closeWindow(const QString &id, const QString &output);
    Q_INVOKABLE void closeWindows(const QStringList &ids, const QString &output);
    Q_INVOKABLE void switchDesktop(const QString &id, const QString &output);

Q_SIGNALS:
    void rememberScreensChanged();
    void foregroundChanged();
    void activeProfileChanged();
    void maximizedOutputChanged();
    void coveredOutputsChanged();
    void dockOutputsChanged();
    void pointerZoneChanged();
    void pointerSnapshotChanged();
    void fullscreenChanged();
    void availableChanged();
    void showDesktopPendingChanged();
    void showDesktopFinished(bool success);
    void busyChanged();
    void statusChanged();
    void canUndoChanged();
    void restoreReportChanged();
    void previewReady();
    void resumePreviewReady();
    void resumeChanged();
    void tilePreviewChanged();
    void tileUndoChanged();
    void previewInvalidated();
    void mappedPreviewReady();
    void browserPreviewApplied(const QString &token, bool success);
    void browserPreviewReady(const QString &token, const QVariantList &rows);
    void profilesChanged();
    void windowMenuChanged();
    void windowStatusChanged();
    void projectChanged();
    void windowNavigationCompleted(const QString &action, bool success);

public Q_SLOTS:
    Q_SCRIPTABLE QString applicationScreen(const QString &token, const QString &app, const QString &closedOn);
    Q_SCRIPTABLE void complete(const QString &token, const QString &json);
    Q_SCRIPTABLE QString requestLaunch(const QString &token, int index, bool anotherWindow);
    Q_SCRIPTABLE QString inspectContent(const QString &token, const QString &json);
    // From KWin itself; its scripts are not told.
    void setShowingDesktop(bool showing);
    Q_SCRIPTABLE void taskListChanged(const QString &token);
    Q_SCRIPTABLE void fullscreenWindows(const QString &token, const QString &json);
    Q_SCRIPTABLE void pointerMoved(const QString &token, const QString &zone);
    Q_SCRIPTABLE void windowsOverDock(const QString &token, const QString &json);
    Q_SCRIPTABLE void windowsUnderRail(const QString &token, const QString &json);
    Q_SCRIPTABLE void activeProjectWindow(const QString &token, const QString &json);

private:
    ScreenMemory m_memory;
    bool applyProfile(const QString &id, const QString &action, const QString &version = {}, bool adapt = false, bool guarded = false);
    bool fromActiveScript(const QString &token) const;
    bool start(const QString &action, const QString &profileId, const QString &name, const QJsonArray &windows,
               const QJsonObject &options = {});
    bool loadProfiles();
    bool changeProjectLink(const QString &id, const QString &path, bool bind);
    void replaceProfiles(const QJsonArray &profiles);
    void startProjectObserver();
    void stopProjectObserver();
    void resolveProjectWindow();
    void updateProject();
    QString storeProfile(const QJsonArray &windows);
    void finish(const QString &status, bool success = false);
    void whenIdle(std::function<void()> action);
    std::function<void()> m_queued;
    void unloadScript();
    void replaceReport(const QJsonArray &rows, int replaceAt = -1);
    QJsonArray resumeWindows(const QString &id) const;
    void rememberResumeProfile();
    void clearTilePreview();
    void replaceTileUndo(const QJsonObject &undo);
    void setStatus(const QString &status);
    void setWindowStatus(const QString &status);

    QString m_maximizedOutput;
    QStringList m_coveredOutputs, m_dockOutputs;
    bool m_showingDesktop = false;
    KWinDesktopToggle m_desktopToggle;
    QString m_pointerZone;
    QVariantMap m_pointerSnapshot;
    QStringList m_fullscreenOutputs;
    QString m_fullscreenApp;
    void setFullscreen(const QStringList &outputs, const QString &app);
    void setPointerZone(const QString &zone, const QVariantMap &snapshot = {});
    void setCoveredOutputs(const QStringList &outputs);
    QString m_path;
    QJsonArray m_profiles;
    QJsonObject m_stagedImport;
    QString m_importToken;
    QString m_kwinOwner;
    QString m_activeOwner;
    QString m_token;
    QString m_action;
    QString m_profileId;
    QString m_captureMode;
    QString m_activeProfileId;
    QString m_activeProfileMode;
    bool m_resumeEnabled = false;
    bool m_resumeReport = false;
    bool m_resumePreviewCanceled = false;
    QString m_resumeCandidate;
    struct ResumePreview {
        QString id;
        QJsonArray windows;
        QJsonObject plan;
        QDeadlineTimer deadline;
    };
    ResumePreview m_preparedResume;
    QJsonObject m_tileRequest, m_tilePlan, m_tileUndo;
    QVariantMap m_tilePreview;
    bool m_tilePreviewCanceled = false;
    QDeadlineTimer m_tileDeadline;
    QString m_undoProfileId;
    QString m_undoProfileMode;
    QString m_name;
    QString m_status;
    QString m_windowStatus;
    QTimer m_taskRefresh;
    QString m_taskOutput;
    QVariantMap m_windowMenu;
    std::function<QVariantMap(QVariantMap)> m_naming;
    QVariantMap m_projectContext;
    QVariantMap m_projectSuggestion;
    QJsonObject m_projectWindow;
    QJsonArray m_restoreWindows;
    QJsonArray m_undoWindows;
    QVariantList m_restoreReport;
    QJsonArray m_reportRetry;
    QJsonArray m_reportSource;
    struct ProfilePreview {
        QString id, version;
        QJsonArray windows;
        QJsonObject plan;
    };
    ProfilePreview m_preparedPreview;
    struct BrowserPreview {
        QString token, profile;
        QJsonArray windows;
        BrowserRestorePlan plan;
        QDeadlineTimer deadline;
    };
    BrowserPreview m_browserPreview;
    bool m_browserProbeRunning = false;
    QString m_pendingPreviewVersion;
    QJsonObject m_pendingMapping;
    MappedLayoutReview m_mappedReview;
    int m_retryRow = -1;
    QString m_foregroundProject;
    bool m_projectInFront = false;
    QString m_promptProject;
    QString m_projectToken;
    QTimer m_promptExpiry;
    QTimer m_timeout;
    std::unique_ptr<QTemporaryFile> m_script;
    std::unique_ptr<QTemporaryFile> m_projectScript;
    bool m_resolvingProject = false;
    bool m_exported = false;
};
