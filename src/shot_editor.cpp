#include "shot_editor.h"

#ifndef PRIZMA_PORTABLE_SHOTS
#include <KSystemClipboard>
#include <LayerShellQt/Window>
#endif
#include <QClipboard>
#include <QGuiApplication>
#include <QScreen>
#include <QTimer>
#if defined(PRIZMA_PORTABLE_SHOTS) && defined(Q_OS_MACOS)
#include <CoreGraphics/CoreGraphics.h>
#endif
#include <QBuffer>
#include <QFileInfo>
#include <QFile>
#include <QDir>
#include <QImageReader>
#include <QMimeData>
#include <QPainter>
#include <QPainterPath>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QtMath>
#include <cstring>

ShotCanvas::ShotCanvas(QQuickItem *parent) : QQuickPaintedItem(parent) { setAntialiasing(true); }

void ShotCanvas::setSource(const QUrl &source)
{
    if (source == m_source)
        return;
    m_source = source;
    setExportPreview(false);
    m_draft.clear();
    Q_EMIT draftChanged();
    const bool local = source.isLocalFile() && source.host().isEmpty();
    QImageReader reader(local ? source.toLocalFile() : QString());
    reader.setAutoTransform(true);
    const auto dimensions = local ? reader.size() : QSize();
    if (!source.isLocalFile() || !source.host().isEmpty() || !dimensions.isValid() || qint64(dimensions.width()) * dimensions.height() > 40000000) {
        m_picture = {}; m_drawn = {}; m_marks.clear(); m_draft.clear();
        Q_EMIT sourceChanged(); Q_EMIT marksChanged(); update(); return;
    }
    m_picture = reader.read().convertToFormat(QImage::Format_ARGB32_Premultiplied);
    m_picture.setDevicePixelRatio(1);
    m_drawn = m_picture;
    m_marks.clear();
    Q_EMIT sourceChanged();
    Q_EMIT marksChanged();
    update();
}

void ShotCanvas::setMarks(const QVariantList &marks)
{
    m_marks = marks;
    m_drawn = draw(m_picture, marks);
    Q_EMIT marksChanged();
    update();
}

void ShotCanvas::setDraft(const QVariantMap &draft)
{
    m_draft = draft;
    Q_EMIT draftChanged();
    update();
}

QSize ShotCanvas::exportSize() const
{
    return m_drawn.isNull() ? QSize{} : crop(false).size();
}

void ShotCanvas::setExportPreview(bool preview)
{
    if (m_exportPreview == preview)
        return;
    m_exportPreview = preview;
    Q_EMIT exportPreviewChanged();
    update();
}

void ShotCanvas::paint(QPainter *painter)
{
    if (m_drawn.isNull())
        return;
    painter->setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
    if (m_exportPreview) {
        // Draw exactly the same committed, flattened and cropped pixels as
        // Save/Copy, not the original with a translucent mask or a draft.
        const auto image = exported();
        if (!image.isNull())
            painter->drawImage(QRectF(0, 0, width(), height()), image);
        return;
    }
    painter->scale(width() / m_drawn.width(), height() / m_drawn.height());
    painter->drawImage(0, 0, m_drawn);
    if (!m_draft.isEmpty() && m_draft.value("kind").toString() != u"crop")
        mark(*painter, m_drawn, m_draft);
    const QRect cropArea = crop();
    if (cropArea.isValid() && cropArea != m_drawn.rect()) {
        QPainterPath mask;
        mask.addRect(m_drawn.rect());
        mask.addRect(cropArea);
        mask.setFillRule(Qt::OddEvenFill);
        painter->fillPath(mask, QColor(0, 0, 0, 175));
        painter->setPen(QPen(Qt::white, 1.5));
        painter->drawRect(cropArea);
    }
}

QImage ShotCanvas::draw(const QImage &picture, const QVariantList &marks)
{
    auto result = picture;
    for (const auto &entry : marks) {
        // What is hidden must hide earlier marks as well, so each one works on what is there so far.
        const auto below = result;
        QPainter painter(&result);
        painter.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        mark(painter, below, entry.toMap());
    }
    return result;
}

void ShotCanvas::mark(QPainter &painter, const QImage &picture, const QVariantMap &entry)
{
    QPolygonF points;
    const auto numbers = entry.value("points").toList();
    for (qsizetype i = 0; i + 1 < numbers.size(); i += 2)
        points.append({numbers.at(i).toReal(), numbers.at(i + 1).toReal()});
    if (points.isEmpty())
        return;
    const auto kind = entry.value("kind").toString();
    const QColor color(entry.value("color").toString());
    const auto size = qBound(1.0, entry.value("size", 6).toReal(), 200.0);
    const auto first = points.constFirst(), last = points.constLast();
    painter.save();
    painter.setPen(QPen(color, size, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    painter.setBrush(Qt::NoBrush);
    if (kind == u"arrow") {
        const QLineF line(first, last);
        const auto head = qMin(line.length(), size * 4.2);
        if (line.length() > 1) {
            const auto unit = (last - first) / line.length();
            const QPointF side(-unit.y(), unit.x());
            const auto neck = last - unit * head;
            painter.drawLine(first, neck + unit * (head * 0.25));
            painter.setPen(Qt::NoPen);
            painter.setBrush(color);
            painter.drawPolygon(QPolygonF{last, neck + side * head * 0.55, neck - side * head * 0.55});
        }
    } else if (kind == u"box") {
        painter.drawRoundedRect(QRectF(first, last).normalized(), size * 1.2, size * 1.2);
    } else if (kind == u"pen" || kind == u"marker") {
        if (kind == u"marker") {
            auto soft = color;
            soft.setAlphaF(0.38f);
            painter.setPen(QPen(soft, size * 4, Qt::SolidLine, Qt::FlatCap, Qt::RoundJoin));
        }
        if (points.size() == 1)
            painter.drawPoint(first);
        else
            painter.drawPolyline(points);
    } else if (kind == u"redact") {
        const auto area = QRectF(first, last).normalized().toAlignedRect().intersected(picture.rect());
        if (area.isValid()) {
            // Replace every pixel in the aligned rectangle, including alpha
            // and any earlier annotation. Ink/weight do not affect redaction.
            painter.setCompositionMode(QPainter::CompositionMode_Source);
            painter.setRenderHint(QPainter::Antialiasing, false);
            painter.fillRect(area, Qt::black);
        }
    } else if (kind == u"blur") {
        const auto area = QRectF(first, last).normalized().toAlignedRect().intersected(picture.rect());
        if (area.width() > 1 && area.height() > 1) {
            // Coarse pixelation is a visual effect, not guaranteed redaction.
            // Sensitive material should use the distinct opaque redact tool.
            const int block = qMax(14, qMin(area.width(), area.height()) / 5);
            const auto small = picture.copy(area).scaled(qMax(1, area.width() / block), qMax(1, area.height() / block),
                                                         Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
            painter.setRenderHint(QPainter::SmoothPixmapTransform, false);
            painter.drawImage(area, small);
        }
    } else if (kind == u"text" || kind == u"number") {
        QFont font(QStringLiteral("Inter Variable"));
        font.setPixelSize(qRound(size * (kind == u"text" ? 5 : 3.4)));
        font.setWeight(QFont::Bold);
        painter.setFont(font);
        const auto words = entry.value("text").toString();
        if (kind == u"number") {
            const auto reach = size * 3.2;
            painter.setPen(QPen(Qt::white, size * 0.5));
            painter.setBrush(color);
            painter.drawEllipse(first, reach, reach);
            painter.setPen(color.lightnessF() > 0.7 ? QColor("#141416") : Qt::white);
            painter.drawText(QRectF(first.x() - reach, first.y() - reach, reach * 2, reach * 2), Qt::AlignCenter, words);
        } else {
            const QFontMetricsF metrics(font);
            auto place = QPointF(first.x(), first.y() + metrics.ascent());
            for (const auto &line : words.split(u'\n')) {
                QPainterPath path;
                path.addText(place, font, line);
                // An edge of the opposite lightness keeps it readable on anything.
                painter.setBrush(Qt::NoBrush);
                painter.setPen(QPen(color.lightnessF() > 0.45 ? QColor(0, 0, 0, 170) : QColor(255, 255, 255, 200), size * 0.7, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
                painter.drawPath(path);
                painter.fillPath(path, color);
                place.ry() += metrics.lineSpacing();
            }
        }
    }
    painter.restore();
}

QRect ShotCanvas::crop(bool includeDraft) const
{
    auto area = m_picture.rect();
    auto entries = m_marks;
    if (includeDraft && !m_draft.isEmpty()) entries.append(m_draft);
    for (const auto &entry : entries) {
        const auto mark = entry.toMap();
        const auto points = mark.value("points").toList();
        if (mark.value("kind").toString() != u"crop" || points.size() != 4) continue;
        const auto candidate = QRectF(QPointF(points[0].toReal(), points[1].toReal()),
                                      QPointF(points[2].toReal(), points[3].toReal())).normalized().toAlignedRect().intersected(m_picture.rect());
        if (candidate.width() >= 2 && candidate.height() >= 2) area = candidate;
    }
    return area;
}

QImage ShotCanvas::exported() const
{
    if (!isEnabled() || m_drawn.isNull()) return {};
    // Drafts are display-only. Copy committed pixels to a fresh buffer
    // without source-image text metadata or any hidden out-of-crop pixels.
    const auto area = crop(false);
    if (!area.isValid())
        return {};
    QImage packed(area.size(), QImage::Format_ARGB32_Premultiplied);
    if (packed.isNull())
        return {};
    for (int y = 0; y < area.height(); ++y)
        std::memcpy(packed.scanLine(y), m_drawn.constScanLine(area.y() + y) + area.x() * 4,
                    size_t(area.width()) * 4);
    return packed;
}

QUrl ShotCanvas::saveAs(const QUrl &target) const
{
    if (!target.isLocalFile() || !target.host().isEmpty()) return {};
    const QFileInfo info(target.toLocalFile());
    if (!info.isAbsolute() || info.suffix().compare(QStringLiteral("png"), Qt::CaseInsensitive) != 0) return {};
    const auto image = exported();
    if (image.isNull()) return {};
    QFile output(info.absoluteFilePath());
    if (!output.open(QIODevice::WriteOnly | QIODevice::NewOnly)) return {};
    if (image.save(&output, "PNG") && output.flush()) return target;
    output.remove();
    return {};
}

QUrl ShotCanvas::save() const
{
    const QFileInfo original(m_source.toLocalFile());
    if (!isEnabled() || m_drawn.isNull() || !original.dir().exists()) return {};
    for (int i = 1; i < 1000; ++i) {
        const auto path = original.dir().filePath(QStringLiteral("%1-%2.png").arg(original.completeBaseName()).arg(i));
        if (QFileInfo::exists(path)) continue;
        return saveAs(QUrl::fromLocalFile(path));
    }
    return {};
}

bool ShotCanvas::copy() const { return ShotEditor::copyImage(exported()); }

ShotEditor::ShotEditor(QQmlEngine &engine, QQuickWindow *panel, qreal scale, QObject *parent)
    : QObject(parent), m_engine(engine), m_panel(panel), m_scale(scale)
{
    qmlRegisterType<ShotCanvas>("Prizma", 1, 0, "ShotCanvas");
}

bool ShotEditor::copyImage(const QImage &image)
{
    QByteArray png;
    QBuffer buffer(&png);
    if (image.isNull() || !buffer.open(QIODevice::WriteOnly) || !image.save(&buffer, "PNG"))
        return false;
    auto *data = new QMimeData;
    data->setData(QStringLiteral("image/png"), png);
    data->setImageData(image);
#ifdef PRIZMA_PORTABLE_SHOTS
    QGuiApplication::clipboard()->setMimeData(data);
#else
    KSystemClipboard::instance()->setMimeData(data, QClipboard::Clipboard);
#endif
    return true;
}

static bool validImage(const QUrl &file)
{
    if (!file.isLocalFile() || !file.host().isEmpty()) return false;
    const QFileInfo info(file.toLocalFile());
    if (!info.isFile() || info.isSymLink() || info.size() > 80 * 1024 * 1024) return false;
    QImageReader reader(info.absoluteFilePath());
    const auto size = reader.size();
    return size.isValid() && qint64(size.width()) * size.height() <= 40000000 && reader.canRead();
}

bool ShotEditor::copy(const QUrl &file) const { return !m_blocked && validImage(file) && copyImage(QImage(file.toLocalFile())); }
bool ShotEditor::discard(const QUrl &file)
{
    if (m_blocked || file != m_captureFile || !validImage(file)) return false;
    if (!m_captureStore.owns(file)) return QFile::moveToTrash(file.toLocalFile());
    if (!m_captureStore.remove(file)) return false;
    Q_EMIT temporaryCapturesChanged();
    return true;
}

bool ShotEditor::nativeCaptureAvailable() const
{
#if defined(PRIZMA_PORTABLE_SHOTS) && defined(Q_OS_MACOS)
    return QGuiApplication::platformName() == u"cocoa";
#elif defined(PRIZMA_PORTABLE_SHOTS) && defined(Q_OS_WIN)
    return QGuiApplication::platformName() == u"windows";
#else
    return false;
#endif
}

void ShotEditor::captureCurrentScreen()
{
    if (m_blocked || m_capturePending) return;
    if (!nativeCaptureAvailable()) { Q_EMIT captureFailed(QStringLiteral("unsupported")); return; }
    m_capturePending = true;
    const auto generation = ++m_captureGeneration;
    Q_EMIT capturePendingChanged();
    // The explicit button closes its popover first. No polling and no background capture.
    QTimer::singleShot(260, this, [this, generation] {
        if (generation != m_captureGeneration || m_blocked) return;
        m_capturePending = false;
        Q_EMIT capturePendingChanged();
        const auto result = m_captureStore.capture(!m_blocked, [this]() -> ShotCaptureFrame {
#if defined(PRIZMA_PORTABLE_SHOTS) && defined(Q_OS_MACOS)
            // Preflight only. Never request the Screen Recording permission.
            if (!CGPreflightScreenCaptureAccess()) return {{}, QStringLiteral("permission")};
#endif
#if defined(PRIZMA_PORTABLE_SHOTS) && (defined(Q_OS_MACOS) || defined(Q_OS_WIN))
            if (m_panel && m_panel->screen()) return {m_panel->screen()->grabWindow(0).toImage(), {}};
#endif
            return {{}, QStringLiteral("unsupported")};
        });
        if (result.file.isEmpty()) { Q_EMIT captureFailed(result.error); return; }
        if (!offer(result.file)) {
            m_captureStore.remove(result.file);
            Q_EMIT captureFailed(QStringLiteral("unavailable"));
        }
        Q_EMIT temporaryCapturesChanged();
    });
}

void ShotEditor::clearTemporaryCaptures()
{
    ++m_captureGeneration;
    if (m_capturePending) { m_capturePending = false; Q_EMIT capturePendingChanged(); }
    for (auto *window : findChildren<QQuickWindow *>(Qt::FindDirectChildrenOnly)) {
        if (m_captureStore.owns(window->property("file").toUrl())) window->hide();
    }
    m_captureStore.clear();
    Q_EMIT temporaryCapturesChanged();
}

void ShotEditor::setBlocked(bool blocked)
{
    if (m_blocked == blocked) return;
    m_blocked = blocked;
    if (blocked) {
        m_captureFile = QUrl();
        clearTemporaryCaptures();
        for (auto *window : findChildren<QQuickWindow *>(Qt::FindDirectChildrenOnly)) window->hide();
    }
    Q_EMIT blockedChanged();
}

QQuickWindow *ShotEditor::make(const QString &page, const QUrl &file)
{
    if (m_blocked || !m_panel || !validImage(file))
        return nullptr;
    QQmlComponent component(&m_engine, QUrl(QStringLiteral("qrc:/panel/") + page));
    auto *object = component.createWithInitialProperties({{QStringLiteral("file"), file}, {QStringLiteral("panel"), QVariant::fromValue(m_panel)}});
    auto *window = qobject_cast<QQuickWindow *>(object);
    if (!window) {
        qWarning() << component.errors();
        delete object;
        return nullptr;
    }
    window->QObject::setParent(this);
    window->setScreen(m_panel->screen());
    connect(window, &QWindow::visibleChanged, window, [window](bool shown) {
        if (!shown)
            window->deleteLater();
    });
    return window;
}

bool ShotEditor::offer(const QUrl &file) { return showCard(file, true); }
bool ShotEditor::preview(const QUrl &file) { return showCard(file, false); }

bool ShotEditor::showCard(const QUrl &file, bool captured)
{
    if (m_card)
        m_card->hide();
    auto *window = make(QStringLiteral("ShotCard.qml"), file);
    if (!window)
        return false;
    m_card = window;
    m_captureFile = captured ? file : QUrl();
    window->setProperty("allowDiscard", captured);
#ifndef PRIZMA_PORTABLE_SHOTS
    if (QGuiApplication::platformName().startsWith(u"wayland")) {
        auto *surface = LayerShellQt::Window::get(window);
        surface->setScope(QStringLiteral("notification"));
        surface->setScreen(m_panel->screen());
        surface->setLayer(LayerShellQt::Window::LayerOverlay);
        surface->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorBottom | LayerShellQt::Window::AnchorRight));
        surface->setExclusiveZone(0); // Above the bar at the bottom.
        surface->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        surface->setMargins(QMargins(0, 0, qRound(14 * m_scale), qRound(14 * m_scale)));
    } else
#endif
    {
        const auto area = window->screen()->availableGeometry();
        window->setPosition(area.right() - window->width() - 14, area.bottom() - window->height() - 14);
    }
    window->show();
    return true;
}

bool ShotEditor::edit(const QUrl &file)
{
    auto *window = make(QStringLiteral("ShotEditor.qml"), file);
    if (!window)
        return false;
    window->show();
    window->requestActivate();
    return true;
}
