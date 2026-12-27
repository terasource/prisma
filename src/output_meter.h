#pragma once
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVariantList>
#include <memory>

// One output monitor shared by all visible media controls, including mirrors.
class OutputMeter final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList levels READ levels NOTIFY levelsChanged)
public:
    explicit OutputMeter(bool available = true);
    ~OutputMeter() override;
    void outputChanged();
    QVariantList levels() const { return m_levels; }
    Q_INVOKABLE void listen(QObject *view, bool active);
Q_SIGNALS:
    void levelsChanged();
private:
    struct Source;
    std::unique_ptr<Source> source;
    QSet<QObject *> views;
    QTimer timer;
    QVariantList m_levels;
    int silent = 0;
    bool available;
    void poll();
    void clear();
    void detach(QObject *view);
};
