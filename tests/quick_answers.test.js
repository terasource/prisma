const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");

const source = fs.readFileSync(path.resolve(__dirname, "../ui/QuickAnswers.js"), "utf8").replace(".pragma library", "");
const api = Function(source + "\nreturn { calculate, convert, needsRates, answer, format };")();
const rates = { EUR: 1, USD: 1.25, TRY: 50, GBP: 0.8 };

test("calculates the way people type", () => {
    for (const [text, value] of [["2+3*4", 14], ["(2+3)*4", 20], ["-2^2", -4], ["2^3^2", 512], ["10/4", 2.5], ["1,5 + 2.5", 4],
        ["1.234,5 * 2", 2469], ["200 + %10", 220], ["200 - 10%", 180], ["%18 * 250", 45], ["17 % 5", 2], ["karekök(81)", 9],
        ["12 x 3", 36], ["2*pi", 2 * Math.PI], ["--5+1", 6]])
        assert.ok(Math.abs(api.calculate(text) - value) < 1e-9, text + " = " + api.calculate(text));
});

test("leaves ordinary searches alone", () => {
    for (const text of ["", "firefox", "42", "2026", "2+", "(3", "1/0", "a+b", "constructor", "tostring(1)", "3 ayar", "kate-1", "1.2.3+1"])
        assert.equal(api.answer(text, rates, "tr"), null, text);
});

test("converts units and currencies", () => {
    assert.equal(api.answer("5 km kaç mil", rates, "tr").text, "3,1069 mil");
    assert.equal(api.answer("100 f c", rates, "en").text, "37.7778 °C");
    assert.equal(api.answer("-10 c f", rates, "en").text, "14 °F");
    assert.equal(api.answer("2 saat dakika", rates, "tr").text, "120 dakika");
    assert.equal(api.answer("100 dolar kaç tl", rates, "tr").text, "4.000,00 TRY");
    assert.equal(api.answer("$100", rates, "en").text, "4,000.00 TRY");
    assert.equal(api.answer("50 tl", rates, "tr").text, "1,25 USD");
    assert.equal(api.convert("5 km kg", rates), null);
    assert.equal(api.convert("5 usd tl", {}), null);
    assert.ok(api.needsRates("5 usd tl") && !api.needsRates("5 km mil") && !api.needsRates("firefox"));
});

test("explicit local conversion reuses the calculator without rate or app actions", () => {
    assert.equal(api.answer("birim 5 km -> m", rates, "tr").text, "5.000 m");
    assert.equal(api.answer("dönüştür: 100 °F → °C", rates, "en").text, "37.7778 °C");
    assert.equal(api.answer("convert 5 cm to in", rates, "en").text, "1.9685 in");
    assert.equal(api.answer("unit .5 kg g", rates, "en").text, "500 g");
    assert.equal(api.answer("unit 2 h h", rates, "en").text, "2 h");
    assert.equal(api.answer("unit 5 km -> kg", rates, "en").error, "incompatible");
    assert.equal(api.answer("unit 5 USD -> TRY", rates, "en").error, "unknown");
    assert.equal(api.needsRates("unit 5 USD -> TRY"), false);
    assert.equal(api.answer("birim", rates, "tr").error, "syntax");
    assert.equal(api.answer("unit 1.2.3 m cm", rates, "en").error, "syntax");
});

test("data unit casing is explicit and never conflates bits with bytes", () => {
    assert.equal(api.answer("unit 8 bit -> B", rates, "en").text, "1 B");
    assert.equal(api.answer("unit 8 b -> byte", rates, "en").text, "1 B");
    assert.equal(api.answer("unit 1 MB -> Mbit", rates, "en").text, "8 Mbit");
    assert.equal(api.answer("unit 1 MiB -> MB", rates, "en").text, "1.0486 MB");
    assert.equal(api.answer("unit 1 mb -> MB", rates, "en").error, "ambiguous-data");
    assert.equal(api.answer("unit 1 GB -> GiB", rates, "en").text, "0.93132257 GiB");
});

test("invalid absolute temperatures, malformed grouping and non-finite values do not become copyable results", () => {
    assert.equal(api.answer("unit -274 C -> K", rates, "en").error, "temperature");
    assert.equal(api.answer("unit -1 K -> C", rates, "en").error, "temperature");
    assert.equal(api.answer("unit -459.67 F -> K", rates, "en").text, "0 K");
    assert.equal(api.answer("unit 1.2,3 km m", rates, "en").error, "syntax");
    assert.equal(api.answer("unit " + "9".repeat(309) + " m mm", rates, "en").error, "range");
    assert.equal(api.answer("unit " + "9".repeat(400) + " m mm", rates, "en").error, "syntax");
    assert.equal(api.convert("5 USD TRY", {USD: 0.0001, TRY: Infinity}), null);
    assert.ok(!api.answer("10^300", rates, "en").text.includes("Infinity"));
    assert.match(api.answer("10^300", rates, "tr").text, /^1,000000e\+300$/);
});
