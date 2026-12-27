#include "shot_editor.h"
#include <QGuiApplication>
#include <QImage>
#include <QTemporaryDir>
#include <QFile>
#include <QClipboard>
#include <cassert>

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    QTemporaryDir dir;
    assert(dir.isValid());
    const auto original = dir.filePath("fixture.png");
    QImage image(40, 30, QImage::Format_ARGB32);
    image.fill(Qt::blue);
    assert(image.save(original));
    ShotCanvas canvas;
    canvas.setSource(QUrl::fromLocalFile(original));
    canvas.setMarks({QVariantMap{{"kind", "crop"}, {"points", QVariantList{5, 4, 25, 20}}}});
    const auto output = canvas.save();
    assert(output.isLocalFile() && output.toLocalFile() != original);
    const auto result = QImage(output.toLocalFile());
    assert(result.size() == QSize(20, 16));
    assert(QImage(original) == image);
    const auto next = canvas.save();
    assert(next != output && QImage(output.toLocalFile()) == result);
    canvas.setDraft({{"kind", "crop"}, {"points", QVariantList{1, 1, 10, 10}}});
    const auto draftOutput = canvas.save();
    assert(QImage(draftOutput.toLocalFile()).size() == QSize(20, 16));
    canvas.setMarks({});
    assert(QImage(canvas.save().toLocalFile()).size() == image.size());
    canvas.setMarks({QVariantMap{{"kind", "crop"}, {"points", QVariantList{5, 4, 25, 20}}}});
    canvas.setEnabled(false);
    assert(canvas.save().isEmpty() && !canvas.copy());
    canvas.setEnabled(true);
    assert(canvas.copy() && app.clipboard()->image().size() == QSize(20, 16));
}
