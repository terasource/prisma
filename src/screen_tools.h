#pragma once

#include <QImage>
#include <QObject>
#include <QStringList>

#include <memory>

class QTemporaryDir;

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
    Q_INVOKABLE void readCode();
    Q_INVOKABLE void drawCode(const QString &text);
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
    void codeRead(const QString &text);
    void codeDrawn(const QString &text, const QString &image);
    void failed(const QString &reason);

private:
    void setBusy(bool busy);
    void capture(bool code);
    void decode(const std::shared_ptr<QTemporaryDir> &folder);
    void read(const std::shared_ptr<QTemporaryDir> &folder);
    void copy(const QString &text);
    bool m_live, m_busy = false;
};
