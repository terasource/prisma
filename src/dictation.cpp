#include "dictation.h"

#include <QDir>
#include <QFileInfo>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTemporaryDir>

#include <algorithm>
#include <csignal>

namespace {
constexpr int longest = 120000;
}

Dictation::Dictation(const QString &folder, QObject *parent) : QObject(parent), m_folder(folder)
{
    if (!folder.isEmpty()) {
        // One of our own can use the graphics card, which the large model needs to be quick enough.
        m_engine = QStandardPaths::findExecutable(QStringLiteral("whisper-cli"), {folder});
        m_ownEngine = !m_engine.isEmpty();
        if (m_engine.isEmpty())
            m_engine = QStandardPaths::findExecutable(QStringLiteral("whisper-cli"));
        if (m_engine.isEmpty())
            m_engine = QStandardPaths::findExecutable(QStringLiteral("whisper-cli"), {QDir::homePath() + QStringLiteral("/.local/bin")});
        m_microphone = QStandardPaths::findExecutable(QStringLiteral("pw-record"));
    }
    m_limit.setSingleShot(true);
}

Dictation::~Dictation()
{
    m_process.disconnect(this);
    if (m_process.state() != QProcess::NotRunning) {
        m_process.kill();
        m_process.waitForFinished(500);
    }
}

const Dictation::Model &Dictation::model() const
{
    static const Model large{"ggml-large-v3-turbo-q5_0.bin", "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin",
                             "394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2", 574041195};
    static const Model small{"ggml-small-q5_1.bin", "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin",
                             "ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb", 190085487};
    return m_ownEngine ? large : small;
}

namespace {
constexpr const char *voiceName = "ggml-silero-v5.1.2.bin";
}

QString Dictation::pathOf(const Model &model) const { return QDir(m_folder).filePath(QLatin1String(model.name)); }

bool Dictation::ready() const
{
    return available() && QFile::exists(pathOf(model())) && QFile::exists(QDir(m_folder).filePath(QLatin1String(voiceName)));
}

int Dictation::modelSize() const { return int(model().size / 1000000); }

void Dictation::setStage(const QString &stage)
{
    if (stage != m_stage) {
        m_stage = stage;
        Q_EMIT changed();
    }
}

QString Dictation::tidy(const QString &text)
{
    auto plain = text.simplified();
    // Notes on sounds such as [Müzik] or (gülüyor) are not what was said.
    static const QRegularExpression notes(QStringLiteral("\\[[^\\]]*\\]|\\([^)]*\\)|[♪♫]"));
    plain.remove(notes);
    plain = plain.simplified();
    // What the model makes up when it hears nothing: the ends of the films it learned from.
    static const QRegularExpression invented(QStringLiteral("^(altyazı\\s*(m\\.?\\s*k\\.?)?|[iİ]zlediğiniz için teşekkür(ler| ederim| ederiz)|abone ol.*|thanks for watching|thank you for watching)[.!… ]*$"),
                                             QRegularExpression::CaseInsensitiveOption | QRegularExpression::UseUnicodePropertiesOption);
    return invented.match(plain).hasMatch() ? QString() : plain;
}

void Dictation::clean()
{
    m_limit.stop();
    m_limit.disconnect(this);
    m_process.disconnect(this);
    m_sound.reset();
}

void Dictation::cancel()
{
    if (m_reply) {
        m_reply->abort();
        return;
    }
    if (m_stage != u"listening" && m_stage != u"writing")
        return;
    clean();
    if (m_process.state() != QProcess::NotRunning) {
        m_process.kill();
        m_process.waitForFinished(500);
    }
    setStage({});
}

void Dictation::toggle(const QString &language)
{
    if (m_stage == u"listening") {
        ::kill(pid_t(m_process.processId()), SIGINT); // It then writes the end of its file.
        return;
    }
    if (!m_stage.isEmpty() || !ready() || m_process.state() != QProcess::NotRunning)
        return;
    m_language = language == u"en" ? QStringLiteral("en") : QStringLiteral("tr");
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    m_sound = std::make_unique<QTemporaryDir>((runtime.isEmpty() ? QDir::tempPath() : runtime) + QStringLiteral("/prizma-voice-XXXXXX"));
    if (!m_sound->isValid()) {
        clean();
        Q_EMIT failed(QStringLiteral("record"));
        return;
    }
    connect(&m_process, &QProcess::finished, this, &Dictation::recognise);
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            clean();
            setStage({});
            Q_EMIT failed(QStringLiteral("record"));
        }
    });
    connect(&m_limit, &QTimer::timeout, this, [this] { toggle({}); });
    m_limit.start(longest);
    m_process.setProcessChannelMode(QProcess::SeparateChannels);
    m_process.start(m_microphone, {QStringLiteral("--rate"), QStringLiteral("16000"), QStringLiteral("--channels"), QStringLiteral("1"),
                                   QStringLiteral("--format"), QStringLiteral("s16"), m_sound->filePath(QStringLiteral("voice.wav"))});
    setStage(QStringLiteral("listening"));
}

void Dictation::recognise()
{
    m_limit.stop();
    m_limit.disconnect(this);
    m_process.disconnect(this);
    const auto voice = m_sound->filePath(QStringLiteral("voice.wav"));
    if (QFileInfo(voice).size() < 16000) { // Half a second.
        clean();
        setStage({});
        Q_EMIT silent();
        return;
    }
    setStage(QStringLiteral("writing"));
    const auto stop = [this](const QString &reason) {
        clean();
        setStage({});
        Q_EMIT failed(reason);
    };
    const auto read = [this, stop](const QString &sound) {
        m_process.disconnect(this);
        connect(&m_process, &QProcess::finished, this, [this, stop](int code, QProcess::ExitStatus status) {
            const auto text = tidy(QString::fromUtf8(m_process.readAllStandardOutput()));
            if (status != QProcess::NormalExit || code != 0) {
                stop(QStringLiteral("read"));
                return;
            }
            clean();
            setStage({});
            if (text.isEmpty())
                Q_EMIT silent();
            else
                Q_EMIT heard(text);
        });
        connect(&m_process, &QProcess::errorOccurred, this, [stop](QProcess::ProcessError error) {
            if (error == QProcess::FailedToStart)
                stop(QStringLiteral("read"));
        });
        m_process.start(m_engine, {QStringLiteral("-m"), pathOf(model()), QStringLiteral("--vad"), QStringLiteral("-vm"), QDir(m_folder).filePath(QLatin1String(voiceName)),
                                   QStringLiteral("-l"), m_language, QStringLiteral("-t"), QStringLiteral("8"), QStringLiteral("-nt"), QStringLiteral("-np"),
                                   QStringLiteral("-f"), sound});
    };
    connect(&m_limit, &QTimer::timeout, this, [this, stop] {
        m_process.disconnect(this);
        m_process.kill();
        m_process.waitForFinished(500);
        stop(QStringLiteral("read"));
    });
    m_limit.start(90000);
    // A quiet voice is made louder first; recognition fails on it otherwise.
    const auto leveller = QStandardPaths::findExecutable(QStringLiteral("ffmpeg"));
    if (leveller.isEmpty()) {
        QTimer::singleShot(0, this, [read, voice] { read(voice); });
        return;
    }
    const auto even = m_sound->filePath(QStringLiteral("even.wav"));
    connect(&m_process, &QProcess::finished, this, [this, read, voice, even] {
        const bool made = QFileInfo(even).size() > 1000;
        // Not from within its own signal: the process is started again.
        QTimer::singleShot(0, this, [this, read, sound = made ? even : voice] {
            if (m_stage == u"writing")
                read(sound);
        });
    });
    QTimer::singleShot(0, this, [this, leveller, voice, even] {
        if (m_stage == u"writing")
            m_process.start(leveller, {QStringLiteral("-v"), QStringLiteral("error"), QStringLiteral("-y"), QStringLiteral("-i"), voice, QStringLiteral("-af"),
                                       QStringLiteral("highpass=f=70,dynaudnorm=f=250:g=7:p=0.9:m=20"), QStringLiteral("-ar"), QStringLiteral("16000"),
                                       QStringLiteral("-ac"), QStringLiteral("1"), even});
    });
}

void Dictation::fetch()
{
    if (!available() || ready() || !m_stage.isEmpty() || !QDir().mkpath(m_folder))
        return;
    m_percent = 0;
    setStage(QStringLiteral("fetching"));
    fetchNext({model(), {voiceName, "https://huggingface.co/ggml-org/whisper-vad/resolve/main/ggml-silero-v5.1.2.bin",
                         "29940d98d42b91fbd05ce489f3ecf7c72f0a42f027e4875919a28fb4c04ea2cf", 885098}});
}

void Dictation::fetchNext(const QList<Model> &wanted)
{
    if (wanted.isEmpty()) {
        setStage({});
        return;
    }
    const auto next = wanted.constFirst();
    if (QFile::exists(pathOf(next))) {
        fetchNext(wanted.mid(1));
        return;
    }
    auto file = std::make_shared<QFile>(pathOf(next) + QStringLiteral(".part"));
    auto digest = std::make_shared<QCryptographicHash>(QCryptographicHash::Sha256);
    if (!file->open(QIODevice::WriteOnly)) {
        setStage({});
        Q_EMIT failed(QStringLiteral("fetch"));
        return;
    }
    QNetworkRequest request(QUrl(QString::fromLatin1(next.address)));
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("desktop-dictation"));
    m_reply = m_network.get(request);
    auto *reply = m_reply.data();
    const auto take = [reply, file, digest] {
        const auto part = reply->readAll();
        digest->addData(part);
        file->write(part);
    };
    connect(reply, &QNetworkReply::readyRead, this, take);
    connect(reply, &QNetworkReply::downloadProgress, this, [this, next](qint64 done, qint64) {
        const int percent = int(std::clamp<qint64>(100 * done / next.size, 0, 100));
        if (percent != m_percent && next.size > 10000000) {
            m_percent = percent;
            Q_EMIT changed();
        }
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, file, digest, take, next, wanted] {
        take();
        const bool whole = reply->error() == QNetworkReply::NoError && file->size() == next.size && digest->result().toHex() == next.digest;
        reply->deleteLater();
        m_reply.clear();
        file->close();
        if (!whole || !file->rename(pathOf(next))) {
            file->remove();
            setStage({});
            Q_EMIT failed(QStringLiteral("fetch"));
            return;
        }
        fetchNext(wanted.mid(1));
    });
}
