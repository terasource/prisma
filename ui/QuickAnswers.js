.pragma library

// Arithmetic, units and currencies for the search field. Nothing is evaluated as code.

function fold(text) {
    return String(text ?? "").trim().toLowerCase().replace(/ı/g, "i").normalize("NFD").replace(/[\u0300-\u036f]/g, "")
}

// "1.234,5" and "1,234.5" are both 1234.5; a lone separator before exactly three digits stays a decimal point.
function number(text) {
    const comma = text.lastIndexOf(","), dot = text.lastIndexOf(".")
    if (comma >= 0 && dot >= 0) {
        const decimal = comma > dot ? "," : "."
        const group = decimal === "," ? "." : ","
        text = text.split(group).join("")
        if (text.indexOf(decimal) !== text.lastIndexOf(decimal)) return NaN
        text = text.replace(",", ".")
    } else if ((text.match(/[.,]/g) ?? []).length > 1) {
        if (!/^\d{1,3}([.,]\d{3})+$/.test(text)) return NaN
        text = text.replace(/[.,]/g, "")
    } else {
        text = text.replace(",", ".")
    }
    return /^(\d+\.?\d*|\.\d+)$/.test(text) ? Number(text) : NaN
}

function calculate(source) {
    const text = fold(source).replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-").replace(/π/g, "pi")
        .replace(/(\d)\s*x\s*(?=[\d(])/g, "$1*").replace(/karekok/g, "sqrt")
    const tokens = text.match(/\d[\d.,]*|\.\d+|[a-z]+|\*\*|[-+*\/^()%]|\S/g) ?? []
    let at = 0, operations = 0
    const fail = () => { throw new Error("syntax") }
    const functions = { sqrt: Math.sqrt, sin: x => Math.sin(x * Math.PI / 180), cos: x => Math.cos(x * Math.PI / 180),
        tan: x => Math.tan(x * Math.PI / 180), ln: Math.log, log: Math.log10, abs: Math.abs }
    function atom() {
        const token = tokens[at++]
        if (token === "(") {
            const value = sum()
            if (tokens[at++] !== ")") fail()
            return { value: value.value }
        }
        if (token === "%") { // "%18" as people write it here
            operations++
            return { value: atom().value / 100, percent: true }
        }
        if (Object.prototype.hasOwnProperty.call(functions, token)) {
            if (tokens[at] !== "(") fail()
            operations++
            return { value: functions[token](atom().value) }
        }
        if (token === "pi") { operations++; return { value: Math.PI } }
        const value = number(token ?? "")
        if (isNaN(value)) fail()
        if (tokens[at] === "%" && !/^[\d.(]/.test(tokens[at + 1] ?? "")) {
            at++; operations++
            return { value: value / 100, percent: true }
        }
        return { value }
    }
    function sign() {
        if (tokens[at] === "-") { at++; return { value: -sign().value } }
        if (tokens[at] === "+") { at++; return sign() }
        return power()
    }
    function power() {
        const base = atom()
        if (tokens[at] !== "^" && tokens[at] !== "**") return base
        at++; operations++
        return { value: Math.pow(base.value, sign().value) }
    }
    function product() {
        let left = sign()
        while (["*", "/", "%"].includes(tokens[at])) {
            const operator = tokens[at++]
            const right = sign().value
            operations++
            left = { value: operator === "*" ? left.value * right : operator === "/" ? left.value / right : left.value % right }
        }
        return left
    }
    function sum() {
        let left = product()
        while (tokens[at] === "+" || tokens[at] === "-") {
            const operator = tokens[at++]
            const right = product()
            operations++
            // 200 + %10 is 220, as on a pocket calculator.
            const amount = right.percent ? left.value * right.value : right.value
            left = { value: operator === "+" ? left.value + amount : left.value - amount }
        }
        return left
    }
    try {
        const result = sum().value
        return at === tokens.length && operations > 0 && isFinite(result) ? result : null
    } catch (error) {
        return null
    }
}

const units = [
    { mm: 0.001, cm: 0.01, m: 1, metre: 1, meter: 1, km: 1000, kilometre: 1000, inc: 0.0254, inch: 0.0254, in: 0.0254, ft: 0.3048,
      feet: 0.3048, fit: 0.3048, yd: 0.9144, yard: 0.9144, mil: 1609.344, mi: 1609.344, mile: 1609.344, miles: 1609.344 },
    { mg: 1e-6, g: 0.001, gr: 0.001, gram: 0.001, kg: 1, kilo: 1, ton: 1000, oz: 0.028349523125, ons: 0.028349523125,
      lb: 0.45359237, lbs: 0.45359237, pound: 0.45359237, libre: 0.45359237 },
    { ml: 0.001, cl: 0.01, l: 1, lt: 1, litre: 1, liter: 1, galon: 3.785411784, gallon: 3.785411784, gal: 3.785411784 },
    { m2: 1, metrekare: 1, donum: 1000, hektar: 10000, ha: 10000, km2: 1e6, acre: 4046.8564224, ft2: 0.09290304 },
    { "m/s": 1, "km/h": 1 / 3.6, kmh: 1 / 3.6, mph: 0.44704, knot: 0.514444444444 },
    { bit: 0.125, b: 1, byte: 1, bayt: 1, kb: 1e3, mb: 1e6, gb: 1e9, tb: 1e12, kib: 1024, mib: 1048576, gib: 1073741824, tib: 1099511627776 },
    { ms: 0.001, sn: 1, saniye: 1, s: 1, sec: 1, dk: 60, dakika: 60, min: 60, saat: 3600, sa: 3600, h: 3600, hour: 3600, hours: 3600,
      gun: 86400, day: 86400, days: 86400, hafta: 604800, week: 604800, weeks: 604800 }
]
const degrees = { c: "C", "°c": "C", celsius: "C", santigrat: "C", derece: "C", f: "F", "°f": "F", fahrenheit: "F", fahrenayt: "F", k: "K", kelvin: "K" }
const currencies = { tl: "TRY", try: "TRY", lira: "TRY", "₺": "TRY", dolar: "USD", usd: "USD", dollar: "USD", dollars: "USD", "$": "USD",
    euro: "EUR", eur: "EUR", avro: "EUR", "€": "EUR", sterlin: "GBP", gbp: "GBP", "£": "GBP", yen: "JPY", jpy: "JPY", "¥": "JPY",
    frank: "CHF", chf: "CHF", zloti: "PLN", zloty: "PLN", pln: "PLN", kron: "SEK", sek: "SEK", nok: "NOK", dkk: "DKK", cny: "CNY", yuan: "CNY",
    aud: "AUD", cad: "CAD", inr: "INR", krw: "KRW", won: "KRW", czk: "CZK", huf: "HUF", ron: "RON", brl: "BRL", mxn: "MXN" }
const own = (table, key) => Object.prototype.hasOwnProperty.call(table, key) ? table[key] : undefined

function split(source) {
    const text = fold(source).replace(/['’](?:[a-z]+)/g, "").replace(/^([$€£¥₺])\s*([\d.,]+)/, "$2 $1")
    const match = /^([-−]?[\d.,]+)\s*([^\d\s.,][^\s]*)(?:\s+(?:kac|ne kadar|to|in|=|->|eder))*(?:\s+([^\s]+))?(?:\s+(?:eder|kac|yapar|mi))*\s*\??$/.exec(text)
    if (!match) return null
    const amount = number(match[1].replace(/^[-−]/, "")) * (/^[-−]/.test(match[1]) ? -1 : 1)
    return isNaN(amount) ? null : { amount, from: match[2], to: match[3] ?? "" }
}

function needsRates(source) {
    const parts = split(source)
    return !!parts && !!own(currencies, parts.from) && (!parts.to || !!own(currencies, parts.to))
}

function convert(source, rates) {
    const parts = split(source)
    if (!parts) return null
    const from = own(currencies, parts.from)
    if (from) {
        const to = parts.to ? own(currencies, parts.to) : from === "TRY" ? "USD" : "TRY"
        if (!to || to === from || !rates?.[from] || !rates?.[to]) return null
        return { value: parts.amount / rates[from] * rates[to], unit: to, kind: "currency" }
    }
    if (!parts.to) return null
    const fromDegree = own(degrees, parts.from), toDegree = own(degrees, parts.to)
    if (fromDegree && toDegree && fromDegree !== toDegree) {
        const celsius = fromDegree === "C" ? parts.amount : fromDegree === "F" ? (parts.amount - 32) / 1.8 : parts.amount - 273.15
        return { value: toDegree === "C" ? celsius : toDegree === "F" ? celsius * 1.8 + 32 : celsius + 273.15,
                 unit: toDegree === "K" ? "K" : "°" + toDegree, kind: "unit" }
    }
    for (const family of units) {
        const a = own(family, parts.from), b = own(family, parts.to)
        if (a !== undefined && b !== undefined && a !== b)
            return { value: parts.amount * a / b, unit: parts.to, kind: "unit" }
    }
    return null
}

function format(value, language, decimals) {
    const size = Math.abs(value)
    const digits = decimals ?? (size === 0 || size >= 1000 ? 2 : size >= 1 ? 4 : 8)
    if (size !== 0 && (size >= 1e15 || size < 1e-8)) return value.toExponential(6)
    let [whole, part] = value.toFixed(digits).split(".")
    if (decimals === undefined) part = (part ?? "").replace(/0+$/, "")
    const [group, point] = language === "en" ? [",", "."] : [".", ","]
    whole = whole.replace(/\B(?=(\d{3})+(?!\d))/g, group)
    if (/^-0$/.test(whole) && !part) whole = "0"
    return part ? whole + point + part : whole
}

function answer(source, rates, language) {
    const converted = convert(source, rates)
    if (converted) {
        const text = format(converted.value, language, converted.kind === "currency" ? 2 : undefined)
        return { kind: converted.kind, text: text + " " + converted.unit, copy: text }
    }
    const result = calculate(source)
    if (result === null) return null
    const text = format(Math.round(result * 1e10) / 1e10, language)
    return { kind: "calculation", text, copy: text }
}
