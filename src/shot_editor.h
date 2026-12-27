#pragma once

#include <QImage>
#include <QObject>
#include <QPointer>
#include <QQuickPaintedItem>
#include <QUrl>
#include <QVariantList>
#include "shot_capture.h"

// A picture and the marks drawn on it. What is shown and what is saved come from the same drawing.
class ShotCanvas : public QQuickPaintedItem
{
    Q_OBJECT
    Q_PROPERTY(QUrl source READ source WRITE setSource NOTIFY sourceChanged)
    // Each { kind, color, size, points: [x, y, ...], text }, in pixels of the picture.
    Q_PROPERTY(QVariantList marks READ marks WRITE setMarks NOTIFY marksChanged)
    Q_PROPERTY(QVariantMap draft READ draft WRITE setDraft NOTIFY draftChanged)
    Q_PROPERTY(QSize pictureSize READ pictureSize NOTIFY sourceChanged)
    Q_PROPERTY(QSize exportSize READ exportSize NOTIFY marksChanged)
    Q_PROPERTY(bool exportPreview READ exportPreview WRITE setExportPreview NOTIFY exportPreviewChanged)

public:
    explicit ShotCanvas(QQuickItem *parent = nullptr);
    QUrl source() const { return m_source; }
    QVariantList marks() const { return m_marks; }
    QVariantMap draft() const { return m_draft; }
    QSize pictureSize() const { return m_picture.size(); }
    QSize exportSize() const;
    bool exportPreview() const { return m_exportPreview; }
    void setExportPreview(bool preview);
    void setSource(const QUrl &source);
    void setMarks(const QVariantList &marks);
    void setDraft(const QVariantMap &draft);
    void paint(QPainter *painter) override;
    // Next to the original, whose picture stays as it was.
    Q_INVOKABLE QUrl save() const;
    Q_INVOKABLE QUrl saveAs(const QUrl &target) const;
    Q_INVOKABLE bool copy() const;
    static QImage draw(const QImage &picture, const QVariantList &marks);

Q_SIGNALS:
    void sourceChanged();
    void marksChanged();
    void draftChanged();
    void exportPreviewChanged();

private:
    static void mark(QPainter &painter, const QImage &picture, const QVariantMap &entry);
    QUrl m_source;
    QImage exported() const;
    QRect crop(bool includeDraft = true) const;
    QImage m_picture, m_drawn;
    QVariantList m_marks;
    QVariantMap m_draft;
    bool m_exportPreview = false;
};

class QQmlEngine;
class QQuickWindow;

// The small card in the corner after a screenshot, and the window for drawing on it.
class ShotEditor final : public QObject
{
    Q_OBJECT

public:
    ShotEditor(QQmlEngine &engine, QQuickWindow *panel, qreal scale, QObject *parent);
    Q_INVOKABLE bool offer(const QUrl &file);
    Q_PROPERTY(bool nativeCaptureAvailable READ nativeCaptureAvailable CONSTANT)
    Q_PROPERTY(bool capturePending READ capturePending NOTIFY capturePendingChanged)
    Q_PROPERTY(bool hasTemporaryCaptures READ hasTemporaryCaptures NOTIFY temporaryCapturesChanged)
    bool nativeCaptureAvailable() const;
    bool capturePending() const { return m_capturePending; }
    bool hasTemporaryCaptures() const { return m_captureStore.hasFiles(); }
    Q_INVOKABLE void captureCurrentScreen();
    Q_INVOKABLE void clearTemporaryCaptures();
    Q_INVOKABLE bool temporaryCapture(const QUrl &file) const { return m_captureStore.owns(file); }
    Q_PROPERTY(bool blocked READ blocked WRITE setBlocked NOTIFY blockedChanged)
    bool blocked() const { return m_blocked; }
    void setBlocked(bool blocked);
    Q_INVOKABLE bool preview(const QUrl &file);
    Q_INVOKABLE bool edit(const QUrl &file);
    Q_INVOKABLE bool copy(const QUrl &file) const;
    Q_INVOKABLE bool discard(const QUrl &file);
    static bool copyImage(const QImage &image);

Q_SIGNALS:
    void blockedChanged();
    void capturePendingChanged();
    void temporaryCapturesChanged();
    void captureFailed(const QString &reason);

private:
    bool showCard(const QUrl &file, bool captured);
    QQuickWindow *make(const QString &page, const QUrl &file);
    QQmlEngine &m_engine;
    QQuickWindow *m_panel;
    qreal m_scale;
    QPointer<QQuickWindow> m_card;
    QUrl m_captureFile;
    bool m_blocked = false;
    bool m_capturePending = false;
    quint64 m_captureGeneration = 0;
    ShotCaptureStore m_captureStore;
};
