#include <KPluginFactory>
#include <KTextEditor/Application>
#include <KTextEditor/Document>
#include <KTextEditor/Editor>
#include <KTextEditor/Plugin>
#include <QDBusConnection>

class PrizmaKate final : public KTextEditor::Plugin
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "app.prizma.Kate")

public:
    explicit PrizmaKate(QObject *parent, const QList<QVariant> &)
        : KTextEditor::Plugin(parent)
    {
        auto bus = QDBusConnection::sessionBus();
        bus.registerObject(QStringLiteral("/PrizmaDocuments"), this, QDBusConnection::ExportScriptableSlots);
    }

    ~PrizmaKate() override
    {
        QDBusConnection::sessionBus().unregisterObject(QStringLiteral("/PrizmaDocuments"));
    }

    QObject *createView(KTextEditor::MainWindow *) override { return nullptr; }

public Q_SLOTS:
    Q_SCRIPTABLE QStringList files()
    {
        QStringList result;
        if (auto *application = KTextEditor::Editor::instance()->application()) {
            for (const auto *document : application->documents()) {
                if (const auto url = document->url(); url.isLocalFile()) {
                    result.append(url.toLocalFile());
                }
            }
        }
        return result;
    }
};

K_PLUGIN_FACTORY_WITH_JSON(PrizmaKateFactory, "prizma_kate.json", registerPlugin<PrizmaKate>();)

#include "prizma_kate.moc"
