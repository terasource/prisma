#pragma once

#include <QObject>
#include <QProcess>

// Translates the selected text with translate-shell. The text goes to Google Translate; nothing is sent unasked.
class Translator final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString source READ source NOTIFY changed)
    Q_PROPERTY(QString result READ result NOTIFY changed)
    Q_PROPERTY(QString target READ target NOTIFY changed)
    Q_PROPERTY(bool failed READ failed NOTIFY changed)

public:
    explicit Translator(bool live, QObject *parent = nullptr);
    ~Translator() override;
    bool available() const { return !m_program.isEmpty(); }
    bool busy() const { return m_busy; }
    QString source() const { return m_source; }
    QString result() const { return m_result; }
    QString target() const { return m_target; }
    bool failed() const { return m_failed; }
    // The text marked in any window.
    Q_INVOKABLE void translateSelection();
    Q_INVOKABLE void translate(const QString &text, const QString &target = {});
    Q_INVOKABLE void copyResult();
    Q_INVOKABLE void forget();
    static QString languageCode(const QString &description);
    static bool turkish(const QString &text);

Q_SIGNALS:
    void changed();

private:
    QString m_program, m_source, m_result, m_target;
    QProcess m_process;
    void run();
    bool m_busy = false, m_failed = false, m_asking = false;
};
