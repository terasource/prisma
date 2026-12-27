#include "shot_editor.h"
#include "shot_capture.h"
#include <QGuiApplication>
#include <QImage>
#include <QTemporaryDir>
#include <QFile>
#include <QClipboard>
#include <QQmlEngine>
#include <QQmlContext>
#include <QQmlComponent>
#include <QQuickWindow>
#include <QQuickStyle>
#include <QTest>
#include <memory>
#include <functional>
#define CHECK(expression) do { if (!(expression)) qFatal("CHECK failed: %s", #expression); } while (false)

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    QTemporaryDir dir;
    CHECK(dir.isValid());
    const auto original = dir.filePath("fixture.png");
    QImage image(40, 30, QImage::Format_ARGB32);
    image.fill(Qt::blue);
    image.setText("fixture-note", "synthetic metadata must not be exported");
    CHECK(image.save(original));
    QFile originalBytes(original);
    CHECK(originalBytes.open(QIODevice::ReadOnly));
    const auto untouched = originalBytes.readAll();
    originalBytes.close();
    ShotCaptureStore store;
    int grabbed = 0;
    const auto success = [&] { ++grabbed; return ShotCaptureFrame{image, {}}; };
    CHECK(store.capture(false, success).file.isEmpty() && grabbed == 0);
    const auto denied = store.capture(true, [&] { ++grabbed; return ShotCaptureFrame{{}, "permission"}; });
    CHECK(denied.file.isEmpty() && denied.error == "permission" && !store.hasFiles());
    const auto capture = store.capture(true, success);
    CHECK(capture.file.isLocalFile() && store.owns(capture.file) && QImage(capture.file.toLocalFile()) == image);
    const auto again = store.capture(true, success);
    CHECK(again.file.isLocalFile() && again.file != capture.file && !store.owns(QUrl::fromLocalFile(original)));
    for (int i = 0; i < 18; ++i) CHECK(store.capture(true, success).file.isLocalFile());
    const auto countBeforeLimit = grabbed;
    CHECK(store.capture(true, success).error == "limit" && grabbed == countBeforeLimit);
    CHECK(store.remove(again.file) && !QFile::exists(again.file.toLocalFile()));
    CHECK(!store.remove(QUrl::fromLocalFile(original)));
    store.clear();
    CHECK(!QFile::exists(capture.file.toLocalFile()) && !QFile::exists(again.file.toLocalFile()) && QFile::exists(original));
    ShotCanvas canvas;
    canvas.setSource(QUrl::fromLocalFile(original));
    canvas.setMarks({QVariantMap{{"kind", "crop"}, {"points", QVariantList{5, 4, 25, 20}}}});
    const auto output = canvas.save();
    CHECK(output.isLocalFile() && output.toLocalFile() != original);
    const auto result = QImage(output.toLocalFile());
    CHECK(result.size() == QSize(20, 16));
    CHECK(QImage(original) == image);
    const auto next = canvas.save();
    CHECK(next != output && QImage(output.toLocalFile()) == result);
    canvas.setDraft({{"kind", "crop"}, {"points", QVariantList{1, 1, 10, 10}}});
    const auto draftOutput = canvas.save();
    CHECK(QImage(draftOutput.toLocalFile()).size() == QSize(20, 16));
    canvas.setMarks({});
    CHECK(QImage(canvas.save().toLocalFile()).size() == image.size());
    canvas.setMarks({QVariantMap{{"kind", "crop"}, {"points", QVariantList{5, 4, 25, 20}}}});
    const auto permanent = QUrl::fromLocalFile(dir.filePath("permanent.png"));
    CHECK(canvas.saveAs(permanent) == permanent);
    CHECK(canvas.saveAs(permanent).isEmpty());
    CHECK(canvas.saveAs(QUrl::fromLocalFile(original)).isEmpty() && QImage(original) == image);
    canvas.setEnabled(false);
    CHECK(canvas.save().isEmpty() && !canvas.copy());
    canvas.setEnabled(true);
    CHECK(canvas.copy() && app.clipboard()->image().size() == QSize(20, 16));

    // Opaque redaction overwrites every aligned pixel, including any earlier
    // annotation, rather than just reducing resolution.
    const QVariantMap firstMark{{"kind", "box"}, {"color", "#ff0000"}, {"size", 5}, {"points", QVariantList{6, 5, 16, 15}}};
    const QVariantMap redaction{{"kind", "redact"}, {"color", "#ffffff"}, {"size", 1}, {"points", QVariantList{5.2, 4.8, 20.1, 15.2}}};
    const QVariantMap trim{{"kind", "crop"}, {"points", QVariantList{2, 2, 30, 25}}};
    QImage transparent(4, 4, QImage::Format_ARGB32_Premultiplied);
    transparent.fill(Qt::transparent);
    const auto clipped = ShotCanvas::draw(transparent, {QVariantMap{{"kind", "redact"}, {"points", QVariantList{-2,-2,2,2}}}});
    CHECK(clipped.pixelColor(0,0) == QColor(Qt::black));
    CHECK(clipped.pixelColor(3,3).alpha() == 0);
    canvas.setDraft({});
    canvas.setMarks({firstMark, redaction, trim});
    CHECK(canvas.exportSize() == QSize(28, 23));
    canvas.setExportPreview(true);
    CHECK(canvas.exportPreview());
    const auto flattened = canvas.save();
    CHECK(flattened.isLocalFile());
    const QImage exported(flattened.toLocalFile());
    CHECK(exported.size() == canvas.exportSize());
    CHECK(exported.textKeys().isEmpty());
    for (int y = 4; y < 16; ++y)
        for (int x = 5; x < 21; ++x)
            CHECK(exported.pixelColor(x - 2, y - 2) == QColor(Qt::black));
    CHECK(exported.pixelColor(25, 18) == QColor(Qt::blue));
    // No alpha or previous pixels remain in the redaction, while a draft is
    // never included in the committed preview/export.
    canvas.setDraft({{"kind", "redact"}, {"points", QVariantList{25, 18, 28, 23}}});
    CHECK(QImage(canvas.save().toLocalFile()) == exported);
    CHECK(canvas.copy());
    const auto copied = app.clipboard()->image();
    CHECK(copied.size() == exported.size() && copied.textKeys().isEmpty());
    CHECK(copied.convertToFormat(QImage::Format_ARGB32) == exported.convertToFormat(QImage::Format_ARGB32));
    CHECK(originalBytes.open(QIODevice::ReadOnly) && originalBytes.readAll() == untouched);
    originalBytes.close();
    canvas.setExportPreview(false);

    QQuickStyle::setStyle("Basic");
    QQmlEngine engine;
    ShotEditor shots(engine, nullptr, 1.0, &app); // registers actual canvas; never captures
    QObject panel;
    engine.rootContext()->setContextProperty("prizmaShots", &shots);
    QQmlComponent component(&engine, QUrl::fromLocalFile(QStringLiteral(PRIZMA_TEST_UI_DIR "/ShotEditor.qml")));
    if (!component.isReady()) qWarning() << component.errors();
    CHECK(component.isReady());
    std::unique_ptr<QObject> editorObject(component.createWithInitialProperties({
        {"file", QUrl::fromLocalFile(original)}, {"panel", QVariant::fromValue(&panel)}}));
    CHECK(editorObject);
    auto *window = qobject_cast<QQuickWindow *>(editorObject.get());
    auto *view = window->findChild<ShotCanvas *>("shotCanvas");
    CHECK(window && view);
    window->show();
    QTest::qWait(150);
    // Repeater delegates are visual children and do not necessarily share
    // the Window's QObject parent tree.
    std::function<QQuickItem *(QQuickItem *, const QString &)> visualFind =
        [&](QQuickItem *root, const QString &name) -> QQuickItem * {
            if (root->objectName() == name) return root;
            for (auto *child : root->childItems())
                if (auto *found = visualFind(child, name)) return found;
            return nullptr;
        };
    auto itemNamed = [&](const char *name) { return visualFind(window->contentItem(), QString::fromLatin1(name)); };
    auto click = [&](const char *name) {
        auto *item = itemNamed(name);
        if (!item || !item->isEnabled()) qWarning() << "Unavailable fixture button" << name << item;
        CHECK(item && item->isEnabled());
        const auto point = item->mapToScene(QPointF(item->width()/2, item->height()/2)).toPoint();
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, point);
        QTest::qWait(50);
    };
    auto drag = [&](QPointF a, QPointF b) {
        const auto map = [&](QPointF point) {
            return view->mapToScene(QPointF(point.x() * view->width()/view->pictureSize().width(),
                                           point.y() * view->height()/view->pictureSize().height())).toPoint();
        };
        QTest::mousePress(window, Qt::LeftButton, Qt::NoModifier, map(a));
        QTest::mouseMove(window, map(b));
        QTest::mouseRelease(window, Qt::LeftButton, Qt::NoModifier, map(b));
        QTest::qWait(50);
    };
    click("shotTool-redact");
    CHECK(window->property("tool").toString() == "redact");
    drag({5,4}, {20,16});
    CHECK(view->marks().size() == 1 && view->marks().first().toMap().value("kind").toString() == "redact");
    click("shotTool-crop");
    drag({2,2}, {30,25});
    CHECK(view->marks().size() == 2 && view->exportSize() == QSize(28,23));
    click("shotUndo");
    CHECK(view->marks().size() == 1 && view->exportSize() == image.size());
    click("shotRedo");
    CHECK(view->marks().size() == 2);
    click("shotPreviewExport");
    CHECK(view->exportPreview());
    CHECK(!itemNamed("shotTool-redact")->isEnabled());
    const auto preview = view->save();
    CHECK(preview.isLocalFile() && QImage(preview.toLocalFile()).size() == view->exportSize());
    CHECK(QImage(preview.toLocalFile()).pixelColor(8,8) == QColor(Qt::black));
    QTest::qWait(80);
    const auto rendered = window->grabWindow();
    CHECK(!rendered.isNull());
    const auto displayedPixel = [&](int x, int y) {
        const auto point = view->mapToScene(QPointF((x + 0.5) * view->width() / view->exportSize().width(),
                                                   (y + 0.5) * view->height() / view->exportSize().height()));
        return rendered.pixelColor(qRound(point.x() * rendered.width() / window->width()),
                                   qRound(point.y() * rendered.height() / window->height()));
    };
    CHECK(displayedPixel(8,8) == QColor(Qt::black));
    CHECK(displayedPixel(25,18) == QColor(Qt::blue));
    click("shotPreviewExport");
    CHECK(!view->exportPreview() && itemNamed("shotTool-redact")->isEnabled());
    shots.setBlocked(true);
    CHECK(!view->isEnabled() && !view->copy());
    window->hide();
}
