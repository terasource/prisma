#include "translator.h"

#include <KSystemClipboard>
#include <QMimeData>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTimer>

Translator::Translator(bool live, QObject *parent)
    : QObject(parent), m_program(live ? QStandardPaths::findExecutable(QStringLiteral("trans")) : QString())
{
    const auto end = [this](bool worked) {
        if (!m_busy)
            return;
        const auto output = QString::fromUtf8(m_process.readAllStandardOutput()).trimmed();
        if (m_asking) {
            const auto language = languageCode(output);
            if (!language.isEmpty())
                m_target = language == u"tr" ? QStringLiteral("en") : QStringLiteral("tr");
            m_asking = false;
            Q_EMIT changed();
            // Not from inside the signal of the process that is started again.
            QTimer::singleShot(0, this, [this] { if (m_busy && !m_asking && m_process.state() == QProcess::NotRunning) run(); });
            return;
        }
        m_result = output;
        m_busy = false;
        m_failed = !worked || m_result.isEmpty();
        Q_EMIT changed();
    };
    connect(&m_process, &QProcess::finished, this, [end](int code, QProcess::ExitStatus status) { end(code == 0 && status == QProcess::NormalExit); });
    connect(&m_process, &QProcess::errorOccurred, this, [end](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            end(false);
    });
}

Translator::~Translator()
{
    m_process.disconnect(this);
    m_process.kill();
    m_process.waitForFinished(300);
}

QString Translator::languageCode(const QString &description)
{
    static const QRegularExpression line(QStringLiteral("^Code\\s+([a-z]{2,3})\\b"), QRegularExpression::MultilineOption);
    return line.match(description).captured(1);
}

bool Translator::turkish(const QString &text)
{
    static const QRegularExpression letters(QStringLiteral("[ğĞşŞıİ]"));
    static const QRegularExpression words(QStringLiteral("\\b(?:ve|bir|bu|için|ile|değil|çok|ama|ne|var|yok|gibi|daha|olarak|mi|mu|ben|sen)\\b"),
                                          QRegularExpression::CaseInsensitiveOption | QRegularExpression::UseUnicodePropertiesOption);
    if (letters.match(text).hasMatch())
        return true;
    int found = 0;
    for (auto match = words.globalMatch(text); match.hasNext(); match.next())
        ++found;
    return found > 0 && found * 8 >= text.count(u' ') + 1;
}

void Translator::translateSelection()
{
    forget();
    // Only what is marked. What was copied may be private and is never sent on its own.
    const auto *data = available() ? KSystemClipboard::instance()->mimeData(QClipboard::Selection) : nullptr;
    if (data && data->hasText() && !data->hasFormat(QStringLiteral("x-kde-passwordManagerHint")))
        translate(data->text());
}

void Translator::translate(const QString &text, const QString &target)
{
    const auto wanted = text.trimmed().left(4000);
    if (!available() || wanted.isEmpty())
        return;
    if (m_process.state() != QProcess::NotRunning) {
        m_busy = false;
        m_process.kill();
        m_process.waitForFinished(300);
    }
    m_source = wanted;
    m_result.clear();
    m_failed = false;
    static const QRegularExpression code(QStringLiteral("^[a-z]{2}$"));
    m_target = code.match(target).hasMatch() ? target : turkish(wanted) ? QStringLiteral("en") : QStringLiteral("tr");
    // Short or hurried Turkish looks like any other language, so the service is asked which one it is.
    m_asking = !code.match(target).hasMatch();
    m_busy = true;
    run();
    QTimer::singleShot(15000, this, [this, wanted] {
        if (m_busy && m_source == wanted)
            m_process.kill();
    });
    Q_EMIT changed();
}

void Translator::run()
{
    if (m_asking) {
        m_process.start(m_program, {QStringLiteral("-identify"), QStringLiteral("-no-ansi"), QStringLiteral("-no-init"), QStringLiteral("--"), m_source.left(300)});
        m_process.closeWriteChannel();
        return;
    }
    m_process.start(m_program, {QStringLiteral("-brief"), QStringLiteral("-no-ansi"), QStringLiteral("-no-autocorrect"), QStringLiteral("-no-init"),
                                QStringLiteral("-target"), m_target, QStringLiteral("--"), m_source});
    m_process.closeWriteChannel();
}

void Translator::copyResult()
{
    if (m_result.isEmpty())
        return;
    auto *data = new QMimeData;
    data->setText(m_result);
    KSystemClipboard::instance()->setMimeData(data, QClipboard::Clipboard);
}

void Translator::forget()
{
    m_busy = false;
    m_process.kill();
    m_source.clear();
    m_result.clear();
    m_failed = false;
    Q_EMIT changed();
}
