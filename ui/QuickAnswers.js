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
        const parts = text.split(decimal)
        if (parts.length !== 2 || !/^\d+$/.test(parts[1])) return NaN
        // The other separator is grouping, never arbitrarily discarded.
        const grouping = group === "." ? /^\d{1,3}(?:\.\d{3})+$/ : /^\d{1,3}(?:,\d{3})+$/
        if (!grouping.test(parts[0])) return NaN
        text = parts[0].split(group).join("") + "." + parts[1]
    } else if ((text.match(/[.,]/g) ?? []).length > 1) {
        if (!/^\d{1,3}([.,]\d{3})+$/.test(text)) return NaN
        text = text.replace(/[.,]/g, "")
    } else {
        text = text.replace(",", ".")
    }
    return /^(\d+\.?\d*|\.\d+)$/.test(text) ? Number(text) : NaN
}

function calculate(source) {
    if (String(source ?? "").length > 384) return null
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
    { mm: 0.001, milimetre: 0.001, cm: 0.01, santimetre: 0.01, m: 1, metre: 1, meter: 1, metres: 1, meters: 1, km: 1000, kilometre: 1000, kilometer: 1000, inc: 0.0254, inch: 0.0254, inches: 0.0254, in: 0.0254, ft: 0.3048,
      feet: 0.3048, fit: 0.3048, yd: 0.9144, yard: 0.9144, mil: 1609.344, mi: 1609.344, mile: 1609.344, miles: 1609.344 },
    { mg: 1e-6, g: 0.001, gr: 0.001, gram: 0.001, kg: 1, kilo: 1, kilogram: 1, kilograms: 1, ton: 1000, oz: 0.028349523125, ons: 0.028349523125,
      lb: 0.45359237, lbs: 0.45359237, pound: 0.45359237, pounds: 0.45359237, libre: 0.45359237 },
    { ml: 0.001, cl: 0.01, l: 1, lt: 1, litre: 1, liter: 1, galon: 3.785411784, gallon: 3.785411784, gal: 3.785411784 },
    { m2: 1, metrekare: 1, donum: 1000, hektar: 10000, ha: 10000, km2: 1e6, acre: 4046.8564224, ft2: 0.09290304 },
    { "m/s": 1, "km/h": 1 / 3.6, kmh: 1 / 3.6, mph: 0.44704, knot: 0.514444444444 },
    { ms: 0.001, sn: 1, saniye: 1, s: 1, sec: 1, second: 1, seconds: 1, dk: 60, dakika: 60, min: 60, minute: 60, minutes: 60, saat: 3600, sa: 3600, h: 3600, hour: 3600, hours: 3600,
      gun: 86400, day: 86400, days: 86400, hafta: 604800, week: 604800, weeks: 604800 }
]
const degrees = { c: "C", "°c": "C", celsius: "C", santigrat: "C", derece: "C", f: "F", "°f": "F", fahrenheit: "F", fahrenayt: "F", k: "K", kelvin: "K" }
const currencies = { tl: "TRY", try: "TRY", lira: "TRY", "₺": "TRY", dolar: "USD", usd: "USD", dollar: "USD", dollars: "USD", "$": "USD",
    euro: "EUR", eur: "EUR", avro: "EUR", "€": "EUR", sterlin: "GBP", gbp: "GBP", "£": "GBP", yen: "JPY", jpy: "JPY", "¥": "JPY",
    frank: "CHF", chf: "CHF", zloti: "PLN", zloty: "PLN", pln: "PLN", kron: "SEK", sek: "SEK", nok: "NOK", dkk: "DKK", cny: "CNY", yuan: "CNY",
    aud: "AUD", cad: "CAD", inr: "INR", krw: "KRW", won: "KRW", czk: "CZK", huf: "HUF", ron: "RON", brl: "BRL", mxn: "MXN" }
const own = (table, key) => Object.prototype.hasOwnProperty.call(table, key) ? table[key] : undefined

const families = ["length", "mass", "volume", "area", "speed", "time"]

// Case is meaningful: B is a byte, b is a bit; MB and Mbit differ by 8.
const dataSymbols = {
    B: [1, "B"], b: [0.125, "bit"], kB: [1e3, "kB"], KB: [1e3, "kB"],
    MB: [1e6, "MB"], GB: [1e9, "GB"], TB: [1e12, "TB"],
    Mb: [1e6 / 8, "Mbit"], Gb: [1e9 / 8, "Gbit"], Tb: [1e12 / 8, "Tbit"],
    KiB: [1024, "KiB"], MiB: [1048576, "MiB"], GiB: [1073741824, "GiB"], TiB: [1099511627776, "TiB"],
    Kib: [128, "Kibit"], Mib: [131072, "Mibit"], Gib: [134217728, "Gibit"], Tib: [137438953472, "Tibit"]
}
const dataWords = {
    bit: [0.125, "bit"], bits: [0.125, "bit"], byte: [1, "B"], bytes: [1, "B"], bayt: [1, "B"],
    kbit: [125, "kbit"], mbit: [125000, "Mbit"], gbit: [125000000, "Gbit"], tbit: [125000000000, "Tbit"],
    kbyte: [1e3, "kB"], mbyte: [1e6, "MB"], gbyte: [1e9, "GB"], tbyte: [1e12, "TB"],
    kibit: [128, "Kibit"], mibit: [131072, "Mibit"], gibit: [134217728, "Gibit"], tibit: [137438953472, "Tibit"],
    kibibyte: [1024, "KiB"], mebibyte: [1048576, "MiB"], gibibyte: [1073741824, "GiB"], tebibyte: [1099511627776, "TiB"]
}
const ambiguousData = ["kb", "mb", "gb", "tb", "kib", "mib", "gib", "tib"]

function explicitUnit(source) {
    const text = String(source ?? "").trim()
    const match = /^([^\s:]+)(?:\s*:\s*|\s+|$)/.exec(text)
    return match && ["birim", "unit", "convert", "donustur"].includes(fold(match[1]))
        ? { text: text.slice(match[0].length).trim() } : null
}

function isUnitCommand(source) { return explicitUnit(source) !== null }

function split(source) {
    const raw = String(source ?? "").trim()
    if (raw.length > 384) return null
    const text = raw.replace(/['’][A-Za-zÇĞİÖŞÜçğıöşü]+/g, "")
        .replace(/^([$€£¥₺])\s*([\d.,]+)/, "$2 $1")
        .replace(/\s*(?:->|→|=)\s*/g, " -> ").replace(/\?\s*$/, "").trim()
    const match = /^([+−-]?[\d.,]+)\s*([^\d\s.,][^\s]*)(?:\s+(.*))?$/.exec(text)
    if (!match) return null
    const amount = number(match[1].replace(/^[+−-]/, "")) * (/^[-−]/.test(match[1]) ? -1 : 1)
    if (isNaN(amount)) return null
    const words = match[3] ? match[3].trim().split(/\s+/) : []
    // Treat final "in" as inches, not a connector. Only consume connectors
    // when another word remains; Turkish suffixes are optional.
    while (words.length > 1) {
        if (fold(words[0]) === "ne" && fold(words[1]) === "kadar") words.splice(0, 2)
        else if (["kac", "to", "in", "->", "eder"].includes(fold(words[0]))) words.shift()
        else break
    }
    while (words.length > 1 && ["eder", "kac", "yapar", "mi"].includes(fold(words[words.length - 1]))) words.pop()
    if (words.length > 1) return null
    const target = words[0] ?? ""
    return { amount, from: fold(match[2]), to: fold(target), rawFrom: match[2], rawTo: target }
}

function needsRates(source) {
    if (isUnitCommand(source)) return false
    const parts = split(source)
    return !!parts && isFinite(parts.amount) && !!own(currencies, parts.from) && (!parts.to || !!own(currencies, parts.to))
}

function classify(raw) {
    const key = fold(raw)
    const data = own(dataSymbols, raw) ?? own(dataWords, key)
    if (data) return { family: "data", factor: data[0], unit: data[1] }
    if (ambiguousData.includes(key)) return { ambiguous: true }
    const degree = own(degrees, key)
    if (degree) return { family: "temperature", degree, unit: degree === "K" ? "K" : "°" + degree }
    for (let i = 0; i < units.length; ++i) {
        const factor = own(units[i], key)
        if (factor !== undefined) return { family: families[i], factor, unit: raw.toLowerCase() }
    }
    return null
}

function unitConversion(parts) {
    if (!parts || !parts.to) return { error: "syntax" }
    if (!isFinite(parts.amount)) return { error: "range" }
    const from = classify(parts.rawFrom), to = classify(parts.rawTo)
    if (from?.ambiguous || to?.ambiguous) return { error: "ambiguous-data" }
    if (!from || !to) return { error: "unknown" }
    if (from.family !== to.family) return { error: "incompatible" }
    let value
    if (from.family === "temperature") {
        let kelvin = from.degree === "K" ? parts.amount
            : from.degree === "C" ? parts.amount + 273.15 : (parts.amount - 32) / 1.8 + 273.15
        if (kelvin < -1e-9) return { error: "temperature" }
        if (kelvin < 0) kelvin = 0 // Floating-point roundoff at absolute zero.
        value = to.degree === "K" ? kelvin : to.degree === "C" ? kelvin - 273.15 : (kelvin - 273.15) * 1.8 + 32
    } else {
        value = parts.amount * (from.factor / to.factor)
        if (value === 0 && parts.amount !== 0) return { error: "range" }
    }
    return isFinite(value) ? { value, unit: to.unit, kind: "unit", family: to.family } : { error: "range" }
}

function convert(source, rates) {
    const explicit = explicitUnit(source)
    const parts = split(explicit ? explicit.text : source)
    if (!parts || !isFinite(parts.amount)) return null
    const from = own(currencies, parts.from)
    if (!explicit && from) {
        const to = parts.to ? own(currencies, parts.to) : from === "TRY" ? "USD" : "TRY"
        const a = Number(rates?.[from]), b = Number(rates?.[to])
        if (!to || to === from || !isFinite(a) || !isFinite(b) || a <= 0 || b <= 0) return null
        const value = parts.amount * (b / a)
        return isFinite(value) ? { value, unit: to, kind: "currency" } : null
    }
    const result = unitConversion(parts)
    return result.error ? null : result
}

function format(value, language, decimals) {
    const size = Math.abs(value)
    const digits = decimals ?? (size === 0 || size >= 1000 ? 2 : size >= 1 ? 4 : 8)
    if (size !== 0 && (size >= 1e15 || size < 1e-8)) {
        const scientific = value.toExponential(6)
        return language === "en" ? scientific : scientific.replace(".", ",")
    }
    let [whole, part] = value.toFixed(digits).split(".")
    if (decimals === undefined) part = (part ?? "").replace(/0+$/, "")
    const [group, point] = language === "en" ? [",", "."] : [".", ","]
    whole = whole.replace(/\B(?=(\d{3})+(?!\d))/g, group)
    if (/^-0$/.test(whole) && !part) whole = "0"
    return part ? whole + point + part : whole
}

function answer(source, rates, language) {
    const explicit = explicitUnit(source)
    if (explicit) {
        const result = unitConversion(split(explicit.text))
        if (result.error) return { kind: "unit-info", error: result.error }
        const text = format(result.value, language)
        return { kind: "unit", family: result.family, text: text + " " + result.unit, copy: text }
    }
    const converted = convert(source, rates)
    if (converted) {
        const text = format(converted.value, language, converted.kind === "currency" ? 2 : undefined)
        return { kind: converted.kind, family: converted.family, text: text + " " + converted.unit, copy: text }
    }
    const result = calculate(source)
    if (result === null) return null
    const text = format(result, language)
    return { kind: "calculation", text, copy: text }
}
