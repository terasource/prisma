#include "shot_editor.h"
#include "shot_capture.h"
#include <QGuiApplication>
#include <QImage>
#include <QTemporaryDir>
#include <QFile>
#include <QClipboard>
#define CHECK(expression) do { if (!(expression)) qFatal("CHECK failed: %s", #expression); } while (false)

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    QTemporaryDir dir;
    CHECK(dir.isValid());
    const auto original = dir.filePath("fixture.png");
    QImage image(40, 30, QImage::Format_ARGB32);
    image.fill(Qt::blue);
    CHECK(image.save(original));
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
}
