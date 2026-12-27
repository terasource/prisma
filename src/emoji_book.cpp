#include "emoji_book.h"

#include <QBuffer>
#include <QFile>
#include <QHash>
#include <QtEndian>

#include <algorithm>

EmojiBook::EmojiBook(const QStringList &dictionaries, QObject *parent) : QObject(parent), m_dictionaries(dictionaries) {}

QString EmojiBook::fold(const QString &text)
{
    // "gulen yuz" finds "gülen yüz" too.
    QString result;
    const auto spread = text.toLower().normalized(QString::NormalizationForm_D);
    for (const auto letter : spread) {
        if (letter == QChar(0x131))
            result += u'i';
        else if (letter.category() != QChar::Mark_NonSpacing)
            result += letter;
    }
    return result;
}

QList<EmojiBook::Entry> EmojiBook::read(const QByteArray &file)
{
    const auto data = qUncompress(file);
    const char *at = data.constData(), *const end = at + data.size();
    bool intact = true;
    const auto number = [&]() -> quint32 {
        if (end - at < 4) {
            intact = false;
            return 0;
        }
        const auto value = qFromLittleEndian<quint32>(at);
        at += 4;
        return value;
    };
    const auto word = [&]() -> QString {
        const auto size = number();
        if (!intact || qint64(size) > end - at) {
            intact = false;
            return {};
        }
        const auto value = QString::fromUtf8(at, size);
        at += size;
        return value;
    };
    QList<Entry> entries;
    const auto count = number();
    for (quint32 i = 0; intact && i < count && i < 20000; ++i) {
        Entry entry;
        entry.text = word();
        entry.name = word();
        entry.group = int(number());
        const auto words = number();
        QStringList all{entry.name};
        for (quint32 k = 0; intact && k < words; ++k)
            all.append(word());
        entry.words = fold(all.join(u' '));
        // One skin colour is enough to choose from.
        const auto points = entry.text.toUcs4();
        const bool toned = std::any_of(points.cbegin(), points.cend(), [](uint point) { return point >= 0x1f3fb && point <= 0x1f3ff; });
        if (intact && !toned && !entry.text.isEmpty())
            entries.append(entry);
    }
    return entries;
}

void EmojiBook::load()
{
    m_loaded = true;
    for (const auto &path : std::as_const(m_dictionaries)) {
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const auto entries = read(file.readAll());
        for (const auto &entry : entries) {
            if (const auto known = m_index.constFind(entry.text); known != m_index.cend()) {
                m_entries[*known].words += u' ' + entry.words;
            } else {
                m_index.insert(entry.text, m_entries.size());
                m_entries.append(entry);
            }
        }
    }
    static const struct { const char16_t *text, *name; } signs[] = {
        {u"→", u"sağ ok right arrow"}, {u"←", u"sol ok left arrow"}, {u"↑", u"yukarı ok up arrow"}, {u"↓", u"aşağı ok down arrow"}, {u"↔", u"iki yön ok arrow"}, {u"⇒", u"çift ok arrow"},
        {u"↵", u"enter"}, {u"⌘", u"command"}, {u"⌥", u"option"}, {u"⇧", u"shift"}, {u"⌫", u"sil backspace"}, {u"₺", u"türk lirası lira"}, {u"€", u"euro"}, {u"$", u"dolar dollar"}, {u"£", u"sterlin pound"}, {u"¥", u"yen"}, {u"₿", u"bitcoin"},
        {u"±", u"artı eksi plus minus"}, {u"×", u"çarpı times"}, {u"÷", u"bölü divide"}, {u"≠", u"eşit değil not equal"}, {u"≈", u"yaklaşık about"}, {u"≤", u"küçük eşit less"}, {u"≥", u"büyük eşit greater"},
        {u"∞", u"sonsuz infinity"}, {u"√", u"karekök root"}, {u"π", u"pi"}, {u"Σ", u"toplam sum sigma"}, {u"Δ", u"delta"}, {u"Ω", u"omega ohm"}, {u"μ", u"mikro mu"}, {u"°", u"derece degree"}, {u"‰", u"binde permille"},
        {u"²", u"kare squared"}, {u"³", u"küp cubed"}, {u"½", u"yarım half"}, {u"¼", u"çeyrek quarter"}, {u"✓", u"tik onay check"}, {u"✗", u"çarpı hayır cross"}, {u"★", u"yıldız star"}, {u"☆", u"boş yıldız star"}, {u"♥", u"kalp heart"}, {u"♪", u"nota note"},
        {u"•", u"madde nokta bullet"}, {u"·", u"orta nokta dot"}, {u"…", u"üç nokta ellipsis"}, {u"—", u"uzun çizgi dash"}, {u"–", u"kısa çizgi dash"}, {u"“", u"tırnak aç quote"}, {u"”", u"tırnak kapa quote"}, {u"’", u"kesme apostrophe"}, {u"«", u"tırnak quote"}, {u"»", u"tırnak quote"},
        {u"©", u"telif copyright"}, {u"®", u"tescilli registered"}, {u"™", u"marka trademark"}, {u"§", u"paragraf section"}, {u"¶", u"paragraf pilcrow"}, {u"№", u"numara number"}, {u"†", u"haç dagger"},
        {u"■", u"kare square"}, {u"□", u"boş kare square"}, {u"●", u"daire circle"}, {u"○", u"boş daire circle"}, {u"▲", u"üçgen triangle"}, {u"▼", u"üçgen triangle"}, {u"◆", u"elmas diamond"},
        {u"¯\\_(ツ)_/¯", u"omuz silkme shrug"}, {u"(╯°□°)╯︵ ┻━┻", u"masa devirme table flip"}, {u"( ͡° ͜ʖ ͡°)", u"lenny"}, {u"ʕ•ᴥ•ʔ", u"ayı bear"}, {u"(ง •̀_•́)ง", u"kavga fight"}};
    for (const auto &sign : signs) {
        const auto name = QString::fromUtf16(sign.name);
        const auto text = QString::fromUtf16(sign.text);
        if (!m_index.contains(text))
            m_index.insert(text,m_entries.size());
        m_entries.append({text, name, fold(name), 10});
    }
}

QVariantList EmojiBook::find(const QString &query, int group)
{
    if (!m_loaded)
        load();
    const auto wanted = fold(query.trimmed()).split(u' ', Qt::SkipEmptyParts);
    QList<QPair<int, const Entry *>> found;
    for (const auto &entry : std::as_const(m_entries)) {
        if (group > 0 && entry.group != group)
            continue;
        int rank = 0;
        bool fits = true;
        for (const auto &word : wanted) {
            const auto words = u' ' + entry.words + u' ';
            const auto at = words.indexOf(u' ' + word);
            if (at < 0 && !words.contains(word)) {
                fits = false;
                break;
            }
            // The name itself first, then a whole word, the beginning of one, and last what merely contains it.
            const bool whole = words.contains(u' ' + word + u' ');
            rank += at == 0 && whole ? 0 : whole ? 1 : at >= 0 ? 2 : 3;
        }
        if (fits)
            found.append({rank, &entry});
    }
    if (!wanted.isEmpty())
        std::stable_sort(found.begin(), found.end(), [](const auto &a, const auto &b) { return a.first < b.first; });
    QVariantList result;
    result.reserve(found.size());
    for (const auto &row : std::as_const(found))
        result.append(QVariantMap{{"text", row.second->text}, {"name", row.second->name}});
    return result;
}

QVariantMap EmojiBook::exact(const QString &text)
{
    if (text.isEmpty() || text.size() > 64) return {};
    if (!m_loaded) load();
    const auto found = m_index.constFind(text);
    if (found == m_index.cend()) return {};
    const auto &entry = m_entries.at(*found);
    return {{"text",entry.text},{"name",entry.name}};
}
