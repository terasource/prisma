// Synthetic-only API feasibility harness. Not a file format or vault API.
// No arguments, files, settings, prompts, or platform keystore access.
#include <sodium.h>

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdlib>
#include <iostream>
#include <string_view>
#include <vector>
#include <utility>

namespace {
using Bytes = std::vector<unsigned char>;
namespace stream {
constexpr auto keyBytes = crypto_secretstream_xchacha20poly1305_KEYBYTES;
constexpr auto overhead = crypto_secretstream_xchacha20poly1305_ABYTES;
constexpr auto chunk = 64U * 1024U;
constexpr auto maxRecords = 40U;
}
using Key = std::array<unsigned char, stream::keyBytes>;
using Salt = std::array<unsigned char, crypto_pwhash_SALTBYTES>;
using Header = std::array<unsigned char, crypto_secretstream_xchacha20poly1305_HEADERBYTES>;
using Nonce = std::array<unsigned char, crypto_aead_xchacha20poly1305_ietf_NPUBBYTES>;
using Wrapped = std::array<unsigned char, stream::keyBytes + crypto_aead_xchacha20poly1305_ietf_ABYTES>;
constexpr std::string_view envelopeAd = "synthetic-fixture-envelope-v1";
constexpr std::string_view streamAd = "synthetic-fixture-stream-v1";
constexpr std::string_view goodPass = "synthetic-only passphrase A";
constexpr std::string_view badPass = "synthetic-only passphrase B";

// Fixed *experiment* costs, not a product recommendation or format.
constexpr auto ops = 2ULL;
constexpr std::size_t memory = 64U * 1024U * 1024U;
constexpr auto algorithm = crypto_pwhash_ALG_ARGON2ID13;
static_assert(stream::keyBytes == crypto_aead_xchacha20poly1305_ietf_KEYBYTES);

struct Secret {
    Key bytes{};
    ~Secret() { sodium_memzero(bytes.data(), bytes.size()); }
    Secret() = default;
    Secret(const Secret&) = delete;
    Secret& operator=(const Secret&) = delete;
};
struct State {
    crypto_secretstream_xchacha20poly1305_state value{};
    ~State() { sodium_memzero(&value, sizeof value); }
};
struct EraseBytes {
    Bytes value;
    ~EraseBytes() {
        if (!value.empty()) sodium_memzero(value.data(), value.size());
    }
};
struct Envelope {
    Salt salt{};
    Nonce nonce{};
    Wrapped wrapped{};
};
struct Cipher {
    Header header{};
    std::vector<Bytes> records;
};

const unsigned char* u(std::string_view s) {
    return reinterpret_cast<const unsigned char*>(s.data());
}
void require(bool ok, const char* description) {
    if (!ok) {
        std::cerr << "FAIL: " << description << '\n';
        std::exit(1);
    }
}
bool derive(Secret& key, std::string_view pass, const Salt& salt) {
    return crypto_pwhash(key.bytes.data(), key.bytes.size(), pass.data(), pass.size(),
                        salt.data(), ops, memory, algorithm) == 0;
}
bool wrap(Envelope& e, const Secret& dek) {
    randombytes_buf(e.salt.data(), e.salt.size());
    randombytes_buf(e.nonce.data(), e.nonce.size());
    Secret kek;
    if (!derive(kek, goodPass, e.salt)) return false;
    unsigned long long length = 0;
    return crypto_aead_xchacha20poly1305_ietf_encrypt(
               e.wrapped.data(), &length, dek.bytes.data(), dek.bytes.size(),
               u(envelopeAd), envelopeAd.size(), nullptr, e.nonce.data(), kek.bytes.data()) == 0
           && length == e.wrapped.size();
}
bool recover(Secret& dek, const Envelope& e, std::string_view pass,
             std::string_view ad = envelopeAd) {
    Secret kek;
    if (!derive(kek, pass, e.salt)) return false;
    unsigned long long length = 0;
    const bool ok = crypto_aead_xchacha20poly1305_ietf_decrypt(
               dek.bytes.data(), &length, nullptr, e.wrapped.data(), e.wrapped.size(),
               u(ad), ad.size(), e.nonce.data(), kek.bytes.data()) == 0
           && length == dek.bytes.size();
    if (!ok) sodium_memzero(dek.bytes.data(), dek.bytes.size());
    return ok;
}
bool encryptFixture(Cipher& out, const Bytes& payload, const Secret& key) {
    // The fixture holds records in memory; it does not emit a serialized container.
    if (payload.size() > std::size_t(stream::chunk) * stream::maxRecords) return false;
    State state;
    if (crypto_secretstream_xchacha20poly1305_init_push(
            &state.value, out.header.data(), key.bytes.data()) != 0) return false;
    out.records.clear();
    std::size_t pos = 0;
    do {
        const auto size = std::min(std::size_t(stream::chunk), payload.size() - pos);
        const bool final = pos + size == payload.size();
        Bytes record(size + stream::overhead);
        unsigned long long length = 0;
        const auto* data = size ? payload.data() + pos : nullptr;
        if (crypto_secretstream_xchacha20poly1305_push(
                &state.value, record.data(), &length, data, size, u(streamAd), streamAd.size(),
                final ? crypto_secretstream_xchacha20poly1305_TAG_FINAL
                      : crypto_secretstream_xchacha20poly1305_TAG_MESSAGE) != 0 ||
            length != record.size()) return false;
        out.records.push_back(std::move(record));
        pos += size;
    } while (pos < payload.size());
    return true;
}
bool verifiesFixture(const Cipher& input, const Bytes& expected, const Secret& key,
                     std::string_view ad = streamAd) {
    // No partial plaintext is returned, even if early chunks authenticate.
    // Check against generated fixture content only after a valid terminal record.
    if (input.records.empty() || input.records.size() > stream::maxRecords) return false;
    State state;
    if (crypto_secretstream_xchacha20poly1305_init_pull(
            &state.value, input.header.data(), key.bytes.data()) != 0) return false;
    EraseBytes pending;
    pending.value.reserve(input.records.size() * stream::chunk);
    EraseBytes chunkBytes;
    chunkBytes.value.resize(stream::chunk);
    bool final = false;
    for (std::size_t i = 0; i < input.records.size(); ++i) {
        const auto& record = input.records[i];
        if (final || record.size() < stream::overhead ||
            record.size() > stream::chunk + stream::overhead) return false;
        unsigned long long length = 0;
        unsigned char tag = 0;
        if (crypto_secretstream_xchacha20poly1305_pull(
                &state.value, chunkBytes.value.data(), &length, &tag,
                record.data(), record.size(), u(ad), ad.size()) != 0 ||
            length > stream::chunk) return false;
        final = tag == crypto_secretstream_xchacha20poly1305_TAG_FINAL;
        if (final ? i + 1 != input.records.size()
                  : tag != crypto_secretstream_xchacha20poly1305_TAG_MESSAGE || length != stream::chunk)
            return false;
        pending.value.insert(pending.value.end(), chunkBytes.value.begin(),
                             chunkBytes.value.begin() + static_cast<std::ptrdiff_t>(length));
    }
    return final && pending.value == expected;
}
Bytes synthetic(std::size_t size) {
    Bytes data(size);
    for (std::size_t i = 0; i < size; ++i)
        data[i] = static_cast<unsigned char>((i * 17U + 3U) % 251U);
    return data;
}
void pass(const char* name) { std::cout << "PASS: " << name << '\n'; }
}

int main() {
    require(sodium_init() >= 0, "sodium init");
    std::cout << "libsodium runtime " << sodium_version_string() << '\n';

    Envelope sealed;
    Cipher beforeRecovery;
    const auto recoveryFixture = synthetic(stream::chunk + 19);
    {
        Secret original;
        crypto_secretstream_xchacha20poly1305_keygen(original.bytes.data());
        require(wrap(sealed, original), "envelope creation");
        require(encryptFixture(beforeRecovery, recoveryFixture, original), "encrypt before destroying original key");
    } // Original key gone before recovery.
    Secret recovered;
    require(recover(recovered, sealed, goodPass), "independent passphrase recovery");
    require(verifiesFixture(beforeRecovery, recoveryFixture, recovered), "recovered key authenticates pre-existing ciphertext");
    Secret unsuccessful;
    require(!recover(unsuccessful, sealed, badPass), "wrong passphrase rejected");
    auto badEnvelope = sealed;
    badEnvelope.wrapped[0] ^= 1;
    require(!recover(unsuccessful, badEnvelope, goodPass), "wrapped key tamper");
    badEnvelope = sealed;
    badEnvelope.salt[0] ^= 1;
    require(!recover(unsuccessful, badEnvelope, goodPass), "salt tamper");
    badEnvelope = sealed;
    badEnvelope.nonce[0] ^= 1;
    require(!recover(unsuccessful, badEnvelope, goodPass), "nonce tamper");
    require(!recover(unsuccessful, sealed, goodPass, "wrong version"), "envelope AD tamper");
    pass("key wrapping, independent recovery, wrong passphrase, wrapped-key/salt/nonce/AD tamper");

    for (const auto size : {std::size_t(0), std::size_t(1), std::size_t(stream::chunk),
                            std::size_t(stream::chunk + 7), std::size_t(2 * 1024 * 1024 + 19)}) {
        const auto data = synthetic(size);
        Cipher encrypted;
        require(encryptFixture(encrypted, data, recovered), "encrypt fixture");
        require(verifiesFixture(encrypted, data, recovered), "verify fixture");
        Cipher next;
        require(encryptFixture(next, data, recovered), "second independent header");
        require(encrypted.header != next.header, "sampled header differs");
        require(verifiesFixture(next, data, recovered), "verify second fixture");
    }
    pass("empty, one-byte, exact chunk, irregular, >2 MiB; fresh sampled headers");

    const auto data = synthetic(stream::chunk * 3 + 19);
    Cipher pristine;
    require(encryptFixture(pristine, data, recovered), "adversarial fixture");
    Secret wrongKey;
    crypto_secretstream_xchacha20poly1305_keygen(wrongKey.bytes.data());
    require(!verifiesFixture(pristine, data, wrongKey), "wrong data key");
    require(!verifiesFixture(pristine, data, recovered, "changed metadata"), "AAD mismatch");
    Cipher bad = pristine;
    bad.header[0] ^= 1;
    require(!verifiesFixture(bad, data, recovered), "header tamper");
    bad = pristine;
    bad.records[1][0] ^= 1;
    require(!verifiesFixture(bad, data, recovered), "record tamper");
    bad = pristine;
    bad.records.pop_back();
    require(!verifiesFixture(bad, data, recovered), "missing final record");
    bad = pristine;
    bad.records.back().pop_back();
    require(!verifiesFixture(bad, data, recovered), "truncated final record");
    bad = pristine;
    std::swap(bad.records[0], bad.records[1]);
    require(!verifiesFixture(bad, data, recovered), "record reorder");
    bad = pristine;
    bad.records.insert(bad.records.begin() + 1, bad.records[0]);
    require(!verifiesFixture(bad, data, recovered), "record replay");
    bad = pristine;
    bad.records.push_back(bad.records.back());
    require(!verifiesFixture(bad, data, recovered), "trailing data after final");
    bad = pristine;
    bad.records[0].resize(stream::chunk + stream::overhead + 1);
    require(!verifiesFixture(bad, data, recovered), "oversized record");
    require(verifiesFixture(pristine, data, recovered), "unmodified fixture remains valid");
    pass("wrong key, AAD/header/ciphertext tamper, missing/truncated final, reorder, replay, trailing, size bounds");
    std::cout << "Synthetic cryptographic API feasibility passed; no vault feature.\n";
}
