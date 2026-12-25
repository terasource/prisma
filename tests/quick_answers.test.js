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
