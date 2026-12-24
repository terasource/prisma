#include "island_chat.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

IslandChat::IslandChat(QObject *parent)
    : QObject(parent), m_provider(m_settings.value("chat/provider", "Ollama").toString()),
      m_model(m_settings.value("chat/model").toString())
{
}

bool IslandChat::hasKey() const
{
    return !m_key.isEmpty() || !qgetenv("OPENAI_API_KEY").isEmpty();
}

void IslandChat::configure(const QString &provider, const QString &model, const QString &key)
{
    if (busy() || (provider != "OpenAI" && provider != "Ollama"))
        return;
    if (provider != m_provider || model.trimmed() != m_model)
        m_messages.clear();
    m_provider = provider;
    m_model = model.trimmed();
    if (!key.trimmed().isEmpty() && provider == "OpenAI")
        m_key = key.trimmed().toUtf8();
    m_settings.setValue("chat/provider", m_provider);
    m_settings.setValue("chat/model", m_model);
    m_status.clear();
    Q_EMIT changed();
}

void IslandChat::clear()
{
    cancel();
    m_messages.clear();
    m_status.clear();
    Q_EMIT changed();
}

void IslandChat::cancel()
{
    if (!m_request)
        return;
    auto *reply = m_request.data();
    m_request = nullptr;
    reply->abort();
    m_status = tr("İstek iptal edildi.");
    Q_EMIT changed();
}

bool IslandChat::send(const QString &message)
{
    const QString prompt = message.trimmed();
    if (busy() || prompt.isEmpty())
        return false;
    const bool local = m_provider == "Ollama";
    if (m_model.isEmpty() || (!local && !hasKey()) || prompt.size() > 32000) {
        m_status = m_model.isEmpty() ? tr("Ayarlarda model adını gir.")
            : prompt.size() > 32000 ? tr("Mesaj 32.000 karakteri aşıyor.") : tr("OpenAI API anahtarı gerekli.");
        Q_EMIT changed();
        return false;
    }

    // Keep the local provider on loopback, including when Ollama uses a custom port.
    const auto host = QString::fromUtf8(qgetenv("OLLAMA_HOST"));
    const QUrl configured(host.contains("://") ? host : "http://" + host);
    QUrl localUrl("http://127.0.0.1:11434/api/chat");
    if (configured.port() > 0)
        localUrl.setPort(configured.port());
    QNetworkRequest request(local ? localUrl
                                  : QUrl("https://api.openai.com/v1/chat/completions"));
    request.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
    request.setTransferTimeout(120000);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    if (!local)
        request.setRawHeader("Authorization", "Bearer " + (m_key.isEmpty() ? qgetenv("OPENAI_API_KEY") : m_key));

    // Only completed turns form the context for the next request.
    if (!m_messages.isEmpty() && m_messages.last().toMap().value("role") == "user")
        m_messages.removeLast();
    while (m_messages.size() >= 40)
        m_messages.remove(0, 2);
    m_messages.append(QVariantMap{{"role", "user"}, {"content", prompt}});
    const QJsonObject body{{"model", m_model}, {"messages", QJsonArray::fromVariantList(m_messages)}, {"stream", false}};
    auto *reply = m_network.post(request, QJsonDocument(body).toJson(QJsonDocument::Compact));
    m_request = reply;
    m_status.clear();
    connect(reply, &QNetworkReply::finished, this, [this, reply, local] {
        reply->deleteLater();
        if (m_request != reply)
            return;
        m_request = nullptr;
        const auto data = QJsonDocument::fromJson(reply->readAll()).object();
        const auto choices = data.value("choices").toArray();
        const auto answer = local ? data.value("message").toObject()
            : choices.isEmpty() ? QJsonObject{} : choices.first().toObject().value("message").toObject();
        const QString content = answer.value("content").toString();
        if (reply->error() == QNetworkReply::NoError && !content.isEmpty())
            m_messages.append(QVariantMap{{"role", "assistant"}, {"content", content}});
        else {
            const QString detail = local ? data.value("error").toString() : data.value("error").toObject().value("message").toString();
            m_status = detail.isEmpty() ? tr("Yanıt alınamadı. %1").arg(reply->errorString()) : detail.left(320);
        }
        Q_EMIT changed();
    });
    Q_EMIT changed();
    return true;
}
