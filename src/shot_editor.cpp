#include "shot_editor.h"

#include <KSystemClipboard>
#include <LayerShellQt/Window>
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

ShotCanvas::ShotCanvas(QQuickItem *parent) : QQuickPaintedItem(parent) { setAntialiasing(true); }

void ShotCanvas::setSource(const QUrl &source)
{
    if (source == m_source)
        return;
    m_source = source;
    QImageReader reader(source.toLocalFile());
    reader.setAllocationLimit(1024);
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

void ShotCanvas::paint(QPainter *painter)
{
    if (m_drawn.isNull())
        return;
    painter->setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
    painter->scale(width() / m_drawn.width(), height() / m_drawn.height());
    painter->drawImage(0, 0, m_drawn);
    if (!m_draft.isEmpty())
        mark(*painter, m_drawn, m_draft);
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
    } else if (kind == u"blur") {
        const auto area = QRectF(first, last).normalized().toAlignedRect().intersected(picture.rect());
        if (area.width() > 1 && area.height() > 1) {
            // Large even squares: letters under them cannot be worked out again, as they can from a light blur.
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

QUrl ShotCanvas::save() const
{
    const QFileInfo original(m_source.toLocalFile());
    if (m_drawn.isNull() || !original.dir().exists())
        return {};
    for (int i = 1; i < 1000; ++i) {
        const auto path = original.dir().filePath(QStringLiteral("%1-%2.png").arg(original.completeBaseName()).arg(i));
        if (!QFileInfo::exists(path))
            return m_drawn.save(path, "PNG") ? QUrl::fromLocalFile(path) : QUrl();
    }
    return {};
}

bool ShotCanvas::copy() const { return ShotEditor::copyImage(m_drawn); }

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
    KSystemClipboard::instance()->setMimeData(data, QClipboard::Clipboard);
    return true;
}

bool ShotEditor::copy(const QUrl &file) const { return copyImage(QImage(file.toLocalFile())); }
bool ShotEditor::discard(const QUrl &file) const { return QFile::moveToTrash(file.toLocalFile()); }

QQuickWindow *ShotEditor::make(const QString &page, const QUrl &file)
{
    if (!file.isLocalFile() || !QFileInfo::exists(file.toLocalFile()))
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

bool ShotEditor::offer(const QUrl &file)
{
    if (m_card)
        m_card->hide();
    auto *window = make(QStringLiteral("ShotCard.qml"), file);
    if (!window)
        return false;
    m_card = window;
    if (QGuiApplication::platformName().startsWith(u"wayland")) {
        auto *surface = LayerShellQt::Window::get(window);
        surface->setScope(QStringLiteral("notification"));
        surface->setScreen(m_panel->screen());
        surface->setLayer(LayerShellQt::Window::LayerOverlay);
        surface->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorBottom | LayerShellQt::Window::AnchorRight));
        surface->setExclusiveZone(0); // Above the bar at the bottom.
        surface->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        surface->setMargins(QMargins(0, 0, qRound(14 * m_scale), qRound(14 * m_scale)));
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
