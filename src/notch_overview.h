#pragma once

#include <QNetworkAccessManager>
#include "build_status.h"
#include <QObject>
#include <QSettings>
#include <QVariantList>
#include <QVariantMap>

class NotchOverview final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap integrationChecks READ integrationChecks NOTIFY integrationChecksChanged)
    Q_PROPERTY(QVariantMap integrationObservations READ integrationObservations NOTIFY integrationObservationsChanged)
    Q_PROPERTY(QVariantList buildResults READ buildResults NOTIFY buildResultsChanged)
    Q_PROPERTY(QVariantList buildRunning READ buildRunning NOTIFY buildResultsChanged)
    Q_PROPERTY(QVariantList buildHistory READ buildHistory NOTIFY buildResultsChanged)
    Q_PROPERTY(QVariantList cities READ cities NOTIFY weatherChanged)
    Q_PROPERTY(QVariantMap weather READ weather NOTIFY weatherChanged)
    Q_PROPERTY(QString weatherStatus READ weatherStatus NOTIFY weatherChanged)
    Q_PROPERTY(QVariantList wallpapers READ wallpapers NOTIFY wallpapersChanged)
    Q_PROPERTY(QVariantList collectionItems READ collectionItems NOTIFY wallpapersChanged)
    Q_PROPERTY(QString wallpaperStatus READ wallpaperStatus NOTIFY wallpapersChanged)

public:
    explicit NotchOverview(QObject *parent = nullptr);
    QVariantMap integrationChecks() const { return m_integrationChecks; }
    // Fixed code/timestamp metadata only, never project or tab content.
    QVariantMap integrationObservations() const { return m_integrationObservations; }
    Q_INVOKABLE void refreshIntegrationChecks();
    Q_INVOKABLE QString checkProjectTabs(const QVariantList &checkpointUrls);
    QVariantList buildResults() const { return m_build.latest; }
    QVariantList buildRunning() const { return m_build.running; }
    QVariantList buildHistory() const { return m_build.history; }
    Q_INVOKABLE void clearBuildResults();
    Q_INVOKABLE void refreshBuildResult(const QString &projectPath = {});
    Q_INVOKABLE bool openBuildLog(const QString &name) const;
    QVariantList cities() const { return m_cities; }
    QVariantMap weather() const { return m_weather; }
    QString weatherStatus() const { return m_weatherStatus; }
    QVariantList wallpapers() const { return m_wallpapers; }
    QVariantList collectionItems() const { return m_collectionItems; }
    QString wallpaperStatus() const { return m_wallpaperStatus; }

    Q_INVOKABLE void searchCity(const QString &query);
    Q_INVOKABLE void selectCity(int index);
    Q_INVOKABLE void refreshWeather();
    Q_INVOKABLE void loadWallpapers();
    Q_INVOKABLE void browseCollection(const QString &key, const QString &words = {});
    Q_INVOKABLE void saveCollectionImage(const QUrl &url);
    Q_INVOKABLE void addWallpaper(const QUrl &url);
    Q_INVOKABLE void applyWallpaper(const QUrl &url);

Q_SIGNALS:
    void integrationChecksChanged();
    void integrationObservationsChanged();
    void projectTabsChecked(const QString &id, const QVariantMap &result);
    void buildResultsChanged();
    void weatherChanged();
    void wallpapersChanged();

private:
    void refreshKateConnection();
    void setIntegrationCheck(const QString &key, const QVariant &result);
    void markIntegrationObserved(const QString &key);
    void rememberBrowserReplyCodes(const QVariantMap &summary);
    QVariantMap m_integrationChecks;
    QVariantMap m_integrationObservations;
    bool m_kateProbePending = false;
    BuildStatus::Snapshot m_build;
    bool m_projectTabsInFlight = false;
    QNetworkAccessManager m_network;
    void browseWallhaven(const QString &words, const QString &order, int serial);
    QSettings m_settings;
    QVariantList m_cities;
    QVariantMap m_weather;
    QVariantMap m_location;
    QVariantList m_wallpapers;
    QVariantList m_collectionItems;
    int m_collectionRequest = 0;
    QString m_weatherStatus;
    QString m_wallpaperStatus;
    qint64 m_weatherAt = 0;
    int m_cityRequest = 0;
    int m_weatherRequest = 0;
    bool m_weatherPending = false;
};
