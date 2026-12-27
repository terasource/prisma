#pragma once

#include <QImage>
#include <QObject>
#include <QPointer>
#include <QSet>
#include <QStringList>

#include <memory>

class QTemporaryDir;
class QProcess;

// Takes a colour or the words from a spot on the screen. Everything happens on this computer.
class ScreenTools final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)

public:
    explicit ScreenTools(bool live, QObject *parent = nullptr);
    bool busy() const { return m_busy; }
    Q_INVOKABLE void pickColor();
    Q_INVOKABLE void copyText();
    // A square code somewhere on the screen.
    Q_INVOKABLE void readCode(const QString &request);
    Q_INVOKABLE void cancelCodeRead(const QString &request);
    Q_INVOKABLE void drawCode(const QString &request, const QString &text);
    void setBlocked(bool blocked);
    Q_INVOKABLE void copyPlain(const QString &text) { copy(text); }
    Q_INVOKABLE QString clipboardText() const;
    // Folder and languages to read with; the languages are empty when none is installed.
    static QPair<QString, QString> languages(const QStringList &folders);
    static QImage readable(const QImage &picture);
    static QString tidy(const QString &text);

Q_SIGNALS:
    void busyChanged();
    void colorCopied(const QString &color);
    void textCopied(const QString &text);
    void codeRead(const QString &request, const QString &text);
    void codeDrawn(const QString &request, const QString &text, const QString &image);
    void failed(const QString &reason);

private:
    void setBusy(bool busy);
    void capture(bool code, const QString &request = {});
    void decode(const std::shared_ptr<QTemporaryDir> &folder, quint64 generation);
    void read(const std::shared_ptr<QTemporaryDir> &folder, quint64 generation);
    void copy(const QString &text);
    bool captureCurrent(quint64 generation) const;
    void finishCapture(quint64 generation);
    void invalidateCapture();
    bool m_live, m_busy = false, m_blocked = false;
    quint64 m_captureGeneration = 0, m_privacyGeneration = 0;
    QString m_codeReadRequest;
    QPointer<QProcess> m_captureProcess;
    QSet<QProcess *> m_draws;
};
