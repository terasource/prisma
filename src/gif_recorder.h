#pragma once

#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QRect>
#include <QTimer>
#include <QUrl>

#include <memory>

class QQmlEngine;
class QQuickWindow;
class QScreen;
class QTemporaryDir;

// Records a chosen part of a display for a few seconds and turns it into a moving picture that chats can show.
class GifRecorder final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool recording READ recording NOTIFY changed)
    Q_PROPERTY(bool making READ making NOTIFY changed)
    Q_PROPERTY(qint64 startedAt READ startedAt NOTIFY changed)

public:
    GifRecorder(QQmlEngine *engine, qreal scale, QObject *parent = nullptr);
    ~GifRecorder() override;
    bool available() const { return !m_recorder.isEmpty() && !m_converter.isEmpty(); }
    bool recording() const { return m_startedAt > 0; }
    bool making() const { return m_making; }
    qint64 startedAt() const { return m_startedAt; }
    Q_INVOKABLE void pick();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void tune(int seconds, int fps, int width);
    static QStringList recordArguments(const QRect &area, const QString &file);
    static QStringList convertArguments(const QString &video, const QString &picture, int fps = 15, int width = 800);
    // In the whole pixels of the desktop, with even sides as encoders want them.
    static QRect desktopArea(const QRectF &area, const QPoint &origin, qreal scale);

Q_SIGNALS:
    void changed();
    void saved(const QUrl &file);
    void failed();

private Q_SLOTS:
    void choose(const QRectF &area);
    void cancel();

private:
    QQuickWindow *overlay(QScreen *screen, bool framing, const QRectF &area);
    void clear();
    void record(const QRect &area);
    void recorded();
    QQmlEngine *m_engine;
    qreal m_scale;
    QString m_recorder, m_converter;
    QList<QPointer<QQuickWindow>> m_windows;
    QProcess m_process;
    QTimer m_limit;
    std::unique_ptr<QTemporaryDir> m_folder;
    qint64 m_startedAt = 0;
    bool m_making = false;
    int m_fps = 15, m_width = 800;
};
