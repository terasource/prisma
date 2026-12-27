const {readFileSync} = require('node:fs')
const {resolve} = require('node:path')
const assert = require('node:assert/strict')
const {test} = require('node:test')

const files = ('AppearancePane CapabilitiesPane WorkspaceRulesPane ProfilesPane NotchToolsPane NotchOverviewPane'
    + ' DeviceStudioPane TokensPane ActivityPane BottomDock LauncherPane WindowsPane DayPane MixerPane BatteryPane NotesPane RecordPane DownloadsPane SitesPane FocusPane CallPane WidgetGrid NotchNavigation SessionsPane ActivityIsland ClipboardPane ControlsPane CalendarPane Main').split(' ')
const readUi = name => readFileSync(resolve(__dirname, '../ui', name), 'utf8')

test('new user-facing workspace panels have English labels', () => {
    const lang = readUi('Language.js')
    const entries = [...lang.matchAll(/^\s*("(?:\\.|[^"\\])*")\s*:/gm)].map(match => JSON.parse(match[1]))
    const keys = new Set(entries)
    const missing = []
    for (const file of files) {
        const text = readUi(file + '.qml')
        for (const [, literal] of text.matchAll(/Language\.text\(("(?:\\.|[^"\\])*")/g)) {
            if (!keys.has(JSON.parse(literal)))
                missing.push(file + ': ' + literal)
        }
    }
    assert.deepEqual(missing, [])
})
