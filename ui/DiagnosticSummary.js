.pragma library

// Strict projection, never serialize source objects, messages, URLs or logs.
// These codes are intentionally stable and language-independent for support.
const browserManifest = ["present","invalid","missing"]
const browserListener = ["listening","stopped","not-observed"]
const browserReply = ["replied","partial","no-reply","not-checked","no-endpoint"]
const kateConnection = ["connected","no-editor","no-response","unknown"]
const obsConnection = ["disconnected","connecting","identifying","connected","timeout","auth-failed",
    "incompatible","lost","refused","socket-error","protocol-error"]

function code(value, allowed) {
    return typeof value === "string" && allowed.includes(value) ? value : "unknown"
}
function version(value) {
    return typeof value === "string" && /^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$/.test(value)
        && value.trim() === value ? value : ""
}
function platform(native, os) {
    if (native === false && os === "linux") return "kde-linux"
    if (native === true && os === "windows") return "windows"
    if (native === true && os === "osx") return "macos"
    if (native === true && os === "linux") return "qt-native-preview"
    return "unknown"
}
function validClock(at) {
    return Number.isSafeInteger(at) && at >= 946684800000 && at <= 253402300799999
}
function observedAt(at, now) {
    return validClock(at) && at <= now ? new Date(at).toISOString() : "unreported"
}
function buildSummary(input = {}, now, blocked) {
    if (blocked !== false || !validClock(now)) return ""
    input = input ?? {}
    const host = platform(input.nativeShell, input.os)
    const kde = host === "kde-linux"
    const checks = kde && input.hasOverview === true ? (input.checks ?? {}) : {}
    const observations = kde && input.hasOverview === true ? (input.observations ?? {}) : {}
    const supported = value => kde ? value : "unsupported"
    const staticAt = kde ? observedAt(observations.staticAt,now) : "unreported"
    const kateAt = kde ? observedAt(observations.kateAt,now) : "unreported"
    const replyAt = kde ? observedAt(observations.browserReplyAt,now) : "unreported"
    const recent = replyAt !== "unreported" && now - observations.browserReplyAt < 60000
    const reply = kind => supported(recent ? code(observations.browserReplies?.[kind],browserReply)
        : replyAt !== "unreported" ? "expired" : "unknown")
    const obsSupported = input.obsSupported === true
    const obsCode = code(input.obsConnection,obsConnection)
    const obs = !obsSupported ? "unsupported"
        : (obsCode === "connected") !== (input.obsReady === true) ? "unknown" : obsCode
    return [
        "Prizma integration diagnostics v1",
        "Captured UTC: " + new Date(now).toISOString(),
        "Platform: " + host,
        "Prizma version: " + (version(input.releaseVersion) || version(input.appVersion) || "unreported"),
        "OS version: unreported",
        "KWin bridge: " + supported(input.kwinAvailable === true ? "connected" : input.kwinAvailable === false ? "unavailable" : "unknown"),
        "Chrome/Chromium manifest: " + supported(code(checks.chromium,browserManifest)),
        "Chrome/Chromium listener: " + supported(code(checks.chromiumHost,browserListener)),
        "Firefox manifest: " + supported(code(checks.firefox,browserManifest)),
        "Firefox listener: " + supported(code(checks.firefoxHost,browserListener)),
        "Browser/Kate installation observed UTC: " + staticAt,
        "Chrome reply: " + reply("chrome"),
        "Chromium reply: " + reply("chromium"),
        "Firefox reply: " + reply("firefox"),
        "Browser reply observed UTC: " + (recent ? replyAt : replyAt === "unreported" ? "unreported" : "expired"),
        "Kate plugin: " + supported(checks.kate === true ? "present" : checks.kate === false ? "missing" : "unknown"),
        "Kate connection: " + supported(code(checks.kateConnection,kateConnection)),
        "Kate connection observed UTC: " + kateAt,
        "OBS connection: " + obs,
        "OBS connection observed UTC: " + (obsSupported ? observedAt(input.obsConnectionAt,now) : "unreported")
    ].join("\n")
}
