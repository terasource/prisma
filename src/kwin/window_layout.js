function desktopName(value) {
    return String(value || "").split("/").pop().replace(/\.desktop$/i, "");
}

function windowIdentity(window) {
    const desktop = desktopName(window.desktopFileName);
    return {
        id: window.internalId ? String(window.internalId) : "",
        app: (desktop || desktopName(window.resourceClass) || desktopName(window.resourceName)).toLowerCase(),
        desktopId: desktop ? desktop + ".desktop" : "",
        tag: String(window.tag || window.windowRole || ""),
        title: String(window.caption || "")
    };
}

function outputIdentity(output) {
    return {
        name: String(output.name),
        serial: String(output.serialNumber || ""),
        model: String(output.manufacturer || "") + "/" + String(output.model || "")
    };
}

function eligible(window) {
    return window && window.managed && window.normalWindow && !window.deleted && !window.skipTaskbar
        && !window.popupWindow && !window.lockScreen && !window.lockScreenOverlay && window.output;
}

function liveWindows(space) {
    return space.windowList().filter(eligible).map(window => {
        const identity = windowIdentity(window);
        const aliases = [identity.app, desktopName(window.resourceClass).toLowerCase(),
                         desktopName(window.resourceName).toLowerCase()].filter(Boolean);
        return Object.assign(identity, { window, aliases });
    });
}

function desktopKey(desktop) {
    return desktop ? String(desktop.id) : "";
}

function currentDesktopOn(space, output) {
    return output && typeof space.currentDesktopForScreen === "function"
        ? space.currentDesktopForScreen(output) : space.currentDesktop;
}

function setDesktopOn(space, desktop, output) {
    if (output && typeof space.setCurrentDesktopForScreen === "function")
        space.setCurrentDesktopForScreen(desktop, output);
    else
        space.currentDesktop = desktop;
}

function navigableWindows(space) {
    return liveWindows(space).filter(({ id, app, window }) => id && app !== "prizma-preview" && (!space.currentActivity
        || !window.activities || !window.activities.length || window.activities.includes(space.currentActivity)));
}

// Tiling only targets ordinary, independently resizable windows visible on the
// current workspace/output. Native KWin tile/maximize states are intentionally
// left alone: we cannot reconstruct their restore geometry or tile membership.
function tileEligible(space, window, output, desktop) {
    return eligible(window) && output && window.output === output && desktopKey(desktop)
        && !space.showingDesktop && !window.minimized && !window.fullScreen && !window.tile
        && !Number(window.maximizeMode) && !window.onAllDesktops
        && window.hidden !== true && window.visible !== false && window.readyForPainting !== false
        && !window.move && !window.resize && window.moveable === true && window.resizeable === true
        && (window.desktops || []).length === 1 && desktopKey(window.desktops[0]) === desktopKey(desktop)
        && (!space.currentActivity || !window.activities || !window.activities.length || window.activities.includes(space.currentActivity));
}

function windowMenu(space, output) {
    const active = space.activeWindow;
    const current = desktopKey(currentDesktopOn(space, output));
    const windows = navigableWindows(space).map(({ id, title, app, desktopId, window }) => {
        const desktops = window.desktops || [];
        const isCurrent = !desktops.length
            || desktops.some(desktop => desktopKey(desktop) === desktopKey(currentDesktopOn(space, window.output)));
        return {
            id, title, app, desktopId, pid: Number(window.pid) || 0, output: String(window.output.name),
            desktop: desktops.map(desktop => String(desktop.name)).join(" · "),
            active: Boolean(active && String(active.internalId) === id),
            minimized: Boolean(window.minimized), fullscreen: Boolean(window.fullScreen), isCurrent,
            tileable: Boolean(tileEligible(space, window, window.output, currentDesktopOn(space, window.output)))
        };
    });
    windows.sort((a, b) => Number(b.active) - Number(a.active)
        || Number(b.isCurrent) - Number(a.isCurrent) || Number(a.minimized) - Number(b.minimized)
        || (a.title || a.app).localeCompare(b.title || b.app));
    const desktops = (space.desktops || []).map(desktop => ({
        id: desktopKey(desktop), name: String(desktop.name), current: desktopKey(desktop) === current
    }));
    const outputs = space.screens.map(screen => ({
        id: String(screen.name), name: String(screen.name), current: Boolean(output && output.name === screen.name)
    }));
    return { windows, desktops, outputs };
}

function navigateWorkspace(space, action, id, output, terminal) {
    const result = success => ({ success, menu: windowMenu(space, output) });
    if (action === "move-window") {
        const candidate = navigableWindows(space).find(entry => entry.id === id);
        if (!candidate)
            return result(false);
        const window = candidate.window;
        if (terminal.kind === "point") {
            const point = /^(-?\d{1,6}),(-?\d{1,6})$/.exec(terminal.destination);
            if (!point || !window.moveable || window.fullScreen) return result(false);
            const x = Number(point[1]), y = Number(point[2]);
            const output = space.screens.find(s => x >= s.geometry.x && x < s.geometry.x + s.geometry.width
                && y >= s.geometry.y && y < s.geometry.y + s.geometry.height);
            if (!output || (output !== window.output && !window.moveableAcrossScreens)) return result(false);
            if (window.tile) window.tile = null;
            if (window.maximizable && Number(window.maximizeMode)) window.setMaximize(false, false);
            if (output !== window.output) space.sendClientToScreen(window, output);
            const area = areaFor(space, window, output);
            const width = Math.min(window.frameGeometry.width, area.width);
            const height = Math.min(window.frameGeometry.height, area.height);
            window.frameGeometry = {
                x: Math.max(area.x, Math.min(area.x + area.width - width, Math.round(x - width / 2))),
                y: Math.max(area.y, Math.min(area.y + area.height - height, y - 16)), width, height
            };
            window.minimized = false;
            space.activeWindow = window;
            return result(true);
        }
        if (terminal.kind === "desktop") {
            const destination = (space.desktops || []).find(item => desktopKey(item) === terminal.destination);
            if (!destination)
                return result(false);
            window.desktops = [destination];
            return result((window.desktops || []).some(item => desktopKey(item) === terminal.destination));
        }
        if (terminal.kind === "output") {
            const destination = space.screens.find(item => String(item.name) === terminal.destination);
            if (!destination || (window.output.name !== destination.name && !window.moveableAcrossScreens))
                return result(false);
            if (window.output.name !== destination.name)
                space.sendClientToScreen(window, destination);
            return result(String(window.output.name) === terminal.destination);
        }
        if (terminal.kind === "full") {
            if (!window.maximizable || window.fullScreen)
                return result(false);
            if (window.tile)
                window.tile = null;
            window.minimized = false;
            window.setMaximize(true, true);
            space.activeWindow = window;
            return result(true);
        }
        if (terminal.kind !== "half" || !["left", "right"].includes(terminal.destination)
            || !window.moveable || !window.resizeable || window.fullScreen)
            return result(false);
        if (window.tile)
            window.tile = null;
        if (window.maximizable && Number(window.maximizeMode))
            window.setMaximize(false, false);
        const area = areaFor(space, window, window.output);
        const width = Math.floor(area.width / 2);
        const right = terminal.destination === "right";
        window.frameGeometry = { x: area.x + (right ? width : 0), y: area.y,
            width: right ? area.width - width : width, height: area.height };
        window.minimized = false;
        space.activeWindow = window;
        return result(true);
    }
    if (action === "focus-window-group") {
        const candidates = navigableWindows(space);
        const ids = [...new Set(terminal.group || [])];
        const group = ids.map(item => candidates.find(candidate => candidate.id === item));
        if (group.length < 2 || group.some(item => !item))
            return result(false);
        const activeDesktops = group.map(({ window }) => currentDesktopOn(space, window.output));
        if (group.some(({ window }, index) => {
            const assigned = window.desktops || [];
            return assigned.length && !assigned.some(desktop => desktopKey(desktop) === desktopKey(activeDesktops[index]));
        }))
            return result(false);
        for (const { window } of group) {
            window.minimized = false;
            space.activeWindow = window;
        }
        return result(space.activeWindow === group[group.length - 1].window);
    }
    if (action === "close-window") {
        const ids = terminal && terminal.group && terminal.group.length ? terminal.group : [id];
        const closing = navigableWindows(space).filter(entry => ids.includes(entry.id) && entry.window.closeable !== false);
        if (!closing.length)
            return result(false);
        closing.forEach(entry => entry.window.closeWindow());
        // Closing is asynchronous. An application that asks first reappears on the next refresh.
        const menu = windowMenu(space, output);
        menu.windows = menu.windows.filter(window => !closing.some(entry => entry.id === window.id));
        return { success: true, menu };
    }
    if (action === "minimize-window") {
        const target = navigableWindows(space).find(entry => entry.id === id && entry.window.minimizable !== false);
        if (target)
            target.window.minimized = true;
        return result(Boolean(target));
    }
    if (action === "return-focus") {
        // Someone who had put every window away does not want one back.
        const previous = navigableWindows(space).find(entry => entry.id === id);
        const shown = previous && !previous.window.minimized && (!(previous.window.desktops || []).length
            || previous.window.desktops.some(desktop => desktopKey(desktop) === desktopKey(currentDesktopOn(space, previous.window.output))));
        if (shown)
            space.activeWindow = previous.window;
        return result(Boolean(shown));
    }
    if (action === "focus-window" || action === "focus-konsole" || action === "focus-application") {
        const candidates = navigableWindows(space);
        const terminals = action === "focus-konsole" ? candidates.filter(entry =>
            entry.aliases.some(alias => alias === "org.kde.konsole" || alias === "konsole")
            && Number(entry.window.pid) === terminal.pid) : [];
        const titled = terminal && terminal.title ? terminals.filter(entry =>
            entry.title === terminal.title || entry.title.startsWith(terminal.title + " — ")) : [];
        const names = (terminal && terminal.names || []).map(name => name.toLowerCase());
        const target = action === "focus-window" ? candidates.find(entry => entry.id === id)
            : action === "focus-application" ? candidates.filter(entry => entry.aliases.some(alias => names.includes(alias))).pop()
            : terminals.length === 1 ? terminals[0] : titled.length === 1 ? titled[0] : null;
        if (!target)
            return { success: false, menu: windowMenu(space, output) };
        const window = target.window;
        const desktops = window.desktops || [];
        const current = desktopKey(currentDesktopOn(space, window.output));
        if (desktops.length && !desktops.some(desktop => desktopKey(desktop) === current))
            setDesktopOn(space, desktops[0], window.output);
        window.minimized = false;
        space.activeWindow = window;
        return { success: space.activeWindow === window, menu: windowMenu(space, output) };
    }
    const desktop = (space.desktops || []).find(item => desktopKey(item) === id);
    if (desktop && action === "switch-desktop")
        setDesktopOn(space, desktop, output);
    return { success: Boolean(desktop && desktopKey(currentDesktopOn(space, output)) === id),
        menu: windowMenu(space, output) };
}

function areaFor(space, window, output) {
    const desktops = window.desktops;
    const desktop = desktops && desktops.length ? desktops[0] : space.currentDesktop;
    const area = space.clientArea(KWin.MaximizeArea, output, desktop);
    return area && area.width > 0 && area.height > 0 ? area : output.geometry;
}

function captureLayout(space) {
    const result = [];
    for (const window of space.windowList()) {
        if (!eligible(window))
            continue;
        const identity = windowIdentity(window);
        const frame = window.frameGeometry;
        const area = areaFor(space, window, window.output);
        if ((!identity.id && !identity.app) || !frame || frame.width <= 0 || frame.height <= 0
            || !area || area.width <= 0 || area.height <= 0)
            continue;

        result.push(Object.assign(identity, {
            output: outputIdentity(window.output),
            pid: Number(window.pid) || 0,
            desktopIds: (window.desktops || []).map(desktopKey),
            absolute: { x: frame.x, y: frame.y, width: frame.width, height: frame.height },
            workSize: { width: area.width, height: area.height },
            geometry: { x: frame.x - area.x, y: frame.y - area.y, width: frame.width, height: frame.height },
            maximize: Number(window.maximizeMode) || 0,
            fullscreen: Boolean(window.fullScreen)
        }));
    }
    return result;
}

function matchWindows(saved, available, canReuse) {
    const matches = new Map();
    const assigned = new Set();
    const sameApp = (entry, candidate) => entry.app && candidate.aliases.includes(entry.app);
    const passes = [
        (entry, candidate) => entry.id && entry.id === candidate.id,
        (entry, candidate) => sameApp(entry, candidate) && entry.tag && entry.tag === candidate.tag,
        (entry, candidate) => sameApp(entry, candidate) && entry.title && entry.title === candidate.title,
        sameApp
    ];

    for (const sameIdentity of passes) {
        const matchesIdentity = (entry, candidate) => (!canReuse || canReuse(entry, candidate)) && sameIdentity(entry, candidate);
        const pending = saved.filter(entry => !matches.has(entry));
        const remaining = available.filter(candidate => !assigned.has(candidate));
        for (const entry of pending) {
            const candidates = remaining.filter(candidate => matchesIdentity(entry, candidate));
            if (candidates.length !== 1)
                continue;
            const candidate = candidates[0];
            if (pending.filter(other => matchesIdentity(other, candidate)).length !== 1)
                continue;
            matches.set(entry, candidate.window);
            assigned.add(candidate);
        }
    }
    return matches;
}

function matchOutput(saved, screens) {
    const sameDevice = screens.filter(output => {
        const identity = outputIdentity(output);
        return saved.serial && identity.serial === saved.serial && identity.model === saved.model;
    });
    return sameDevice.find(output => output.name === saved.name)
        || (sameDevice.length === 1 ? sameDevice[0] : null)
        || screens.find(output => output.name === saved.name && (!saved.serial || !output.serialNumber));
}

function geometryOn(entry, area) {
    const frame = entry.geometry;
    const savedSize = entry.workSize;
    if (!entry.forceClamp && savedSize.width === area.width && savedSize.height === area.height)
        return { x: area.x + frame.x, y: area.y + frame.y, width: frame.width, height: frame.height };

    const scaleX = area.width / savedSize.width;
    const scaleY = area.height / savedSize.height;
    const width = Math.max(1, Math.min(area.width, Math.round(frame.width * scaleX)));
    const height = Math.max(1, Math.min(area.height, Math.round(frame.height * scaleY)));
    return {
        x: area.x + Math.max(0, Math.min(area.width - width, Math.round(frame.x * scaleX))),
        y: area.y + Math.max(0, Math.min(area.height - height, Math.round(frame.y * scaleY))),
        width, height
    };
}

function framesMatch(actual, target) {
    return ["x", "y", "width", "height"].every(key => Math.abs(actual[key] - target[key]) <= 2);
}

function layoutApplied(change) {
    const { window, outputName, target, entry } = change;
    if (!eligible(window) || window.output.name !== outputName || Boolean(window.fullScreen) !== entry.fullscreen)
        return false;
    if (entry.desktopIds && entry.desktopIds.length
        && JSON.stringify((window.desktops || []).map(desktopKey).sort()) !== JSON.stringify(entry.desktopIds.slice().sort()))
        return false;
    if (entry.fullscreen)
        return true;
    const mode = Number(window.maximizeMode) || 0;
    return (window.maximizeMode === undefined || mode === entry.maximize) && framesMatch(window.frameGeometry, target);
}

function adaptSingleScreen(space, saved) {
    const outputs = new Set(saved.map(entry => entry.output.name));
    const desktops = space.desktops || [];
    if (space.screens.length !== 1 || outputs.size < 2 || desktops.length < outputs.size)
        return saved;
    const screen = space.screens[0];
    const original = Array.from(outputs);
    const existing = saved.find(entry => matchOutput(entry.output, space.screens));
    if (existing) {
        original.splice(original.indexOf(existing.output.name), 1);
        original.unshift(existing.output.name);
    }
    const active = currentDesktopOn(space, screen);
    const targets = active ? [active, ...desktops.filter(desktop => desktopKey(desktop) !== desktopKey(active))] : desktops;
    return saved.map(entry => Object.assign({}, entry, {
        output: outputIdentity(screen), forceClamp: true, desktopIds: [desktopKey(targets[original.indexOf(entry.output.name)])]
    }));
}

function recordWindow(result, entry, status, window) {
    result[status]++;
    const row = { title: entry.title || entry.app || "", app: entry.app || "",
        output: (entry.output || {}).name || "", status };
    if (status === "constrained" && window && eligible(window) && window.internalId) {
        row.retry = {
            id: String(window.internalId), title: row.title, app: row.app, output: entry.output,
            geometry: entry.geometry, workSize: entry.workSize, maximize: entry.maximize,
            fullscreen: entry.fullscreen, desktopIds: entry.desktopIds, forceClamp: entry.forceClamp
        };
    }
    result.report.push(row);
}

function restoreLayout(space, saved, later, complete, matched) {
    const matches = matched || matchWindows(saved, liveWindows(space));
    const result = { restored: 0, unmatched: 0, missingOutput: 0, constrained: 0, report: [] };
    const changes = [];

    for (const entry of saved) {
        const output = matchOutput(entry.output, space.screens);
        const window = matches.get(entry);
        if (!output) {
            recordWindow(result, entry, "missingOutput");
        } else if (!window) {
            recordWindow(result, entry, "unmatched");
        } else {
            const target = geometryOn(entry, areaFor(space, window, output));
            const desktopIds = entry.desktopIds || [];
            const destinations = (space.desktops || []).filter(desktop => desktopIds.includes(desktopKey(desktop)));
            const deskEntry = desktopIds.length && destinations.length !== desktopIds.length
                ? Object.assign({}, entry, { desktopIds: [] }) : entry;
            const change = { entry: deskEntry, window, outputName: output.name, target, destinations };
            if (layoutApplied(change)) {
                recordWindow(result, entry, "restored");
            } else if (!window.moveable || (window.output.name !== output.name && !window.moveableAcrossScreens)) {
                recordWindow(result, deskEntry, "constrained", window);
            } else {
                if (window.fullScreen)
                    window.fullScreen = false;
                if (window.tile)
                    window.tile = null;
                if (window.maximizable && (window.maximizeMode === undefined || Number(window.maximizeMode)))
                    window.setMaximize(false, false);
                changes.push(change);
            }
        }
    }
    if (!changes.length) {
        complete(result);
        return;
    }

    const verify = attempts => {
        const restored = changes.filter(layoutApplied).length;
        if (restored < changes.length && attempts > 0) {
            later(130, () => verify(attempts - 1));
        } else {
            for (const change of changes)
                recordWindow(result, change.entry, layoutApplied(change) ? "restored" : "constrained", change.window);
            complete(result);
        }
    };
    later(130, () => {
        for (const { window, outputName, target } of changes) {
            const output = space.screens.find(screen => screen.name === outputName);
            if (!eligible(window) || !output)
                continue;
            if (window.output.name !== outputName)
                space.sendClientToScreen(window, output);
            const frame = window.frameGeometry;
            window.frameGeometry = window.resizeable ? target : {
                x: target.x, y: target.y, width: frame.width, height: frame.height
            };
        }
        later(160, () => {
            for (const { window, entry, outputName, destinations } of changes) {
                if (!eligible(window) || window.output.name !== outputName)
                    continue;
                if (entry.maximize && window.maximizable)
                    window.setMaximize(Boolean(entry.maximize & 1), Boolean(entry.maximize & 2));
                if (entry.fullscreen && window.fullScreenable)
                    window.fullScreen = true;
                // Let a visible Wayland client receive its resize configure before leaving this desktop.
                if (destinations.length)
                    window.desktops = destinations;
            }
            verify(5);
        });
    });
}

function hasContent(entry) {
    return entry.content && entry.content.items && entry.content.items.length > 0;
}

function profileMatches(saved, initial, currentContent) {
    const current = new Map((currentContent || []).map(entry => [entry.id, entry.content]));
    return matchWindows(saved, initial, (entry, candidate) => {
        if (!hasContent(entry))
            return true;
        const live = current.get(candidate.id);
        return live && live.kind === entry.content.kind && live.profile === entry.content.profile
            && JSON.stringify(live.items) === JSON.stringify(entry.content.items);
    });
}

function previewProfile(space, saved, content) {
    const initial = liveWindows(space);
    const existing = profileMatches(saved, initial, content);
    const reserved = new Set(Array.from(existing.values(), window => windowIdentity(window).id));
    const plan = { outputs: space.screens.map(screenStamp).sort(), decisions: [] };
    const result = { report: [], missingOutput: 0, move: 0, launch: 0, ignored: 0, unmatched: 0, plan };
    for (const entry of saved) {
        const output = matchOutput(entry.output, space.screens);
        const window = existing.get(entry);
        if (!matchOutput(entry.output, space.screens))
            recordWindow(result, entry, "missingOutput");
        else if (existing.has(entry))
            recordWindow(result, entry, "move");
        else if (!entry.app || (!hasContent(entry) && initial.some(candidate =>
            candidate.aliases.includes(entry.app) && !reserved.has(candidate.id))))
            recordWindow(result, entry, "unmatched");
        else
            recordWindow(result, entry, "launch");
        const status = result.report[result.report.length - 1].status;
        plan.decisions.push([status, window ? windowIdentity(window).id : "",
            output && window ? workAreaStamp(space, window, output) : ""]);
    }
    for (const candidate of initial)
        if (!reserved.has(candidate.id))
            recordWindow(result, Object.assign({}, candidate, { output: outputIdentity(candidate.window.output) }), "ignored");
    return result;
}

function restoreProfile(space, saved, later, launch, complete, currentContent, contentOnly = false, observedPlan) {
    if (observedPlan) {
        const current = previewProfile(space, saved, currentContent).plan;
        if (JSON.stringify(current.outputs) !== JSON.stringify(observedPlan.outputs)
            || JSON.stringify(current.decisions) !== JSON.stringify(observedPlan.decisions)) {
            complete({ stalePreview: true });
            return;
        }
    }
    const initial = liveWindows(space);
    const initialIds = new Set(initial.map(candidate => candidate.id));
    const existing = profileMatches(saved, initial, currentContent);
    const reserved = new Set(Array.from(existing.values(), window => windowIdentity(window).id));
    const groups = new Map();
    const queue = new Map();
    const result = { restored: 0, unmatched: 0, missingOutput: 0, constrained: 0, notOpened: 0, missingContent: 0, ready: 0, report: [] };
    let placing = false;
    let tick = 0;

    for (const entry of saved) {
        if (!contentOnly && !matchOutput(entry.output, space.screens)) {
            recordWindow(result, entry, "missingOutput");
        } else if (existing.has(entry)) {
            queue.set(entry, existing.get(entry));
        } else if (!entry.app || (!hasContent(entry) && initial.some(candidate =>
            candidate.aliases.includes(entry.app) && !reserved.has(candidate.id)))) {
            recordWindow(result, entry, "unmatched");
        } else {
            if (!groups.has(entry.app)) {
                groups.set(entry.app, {
                    app: entry.app, pending: [], aliases: [entry.app], readyAt: 1, attemptDeadline: 0, rejected: false,
                    requestId: 0, contentEntry: null, beforeLaunch: null, started: false,
                    running: initial.some(candidate => candidate.aliases.includes(entry.app))
                });
            }
            groups.get(entry.app).pending.push(entry);
        }
    }

    function putWindow(group, entry, window) {
        reserved.add(windowIdentity(window).id);
        queue.set(entry, window);
        group.pending.splice(group.pending.indexOf(entry), 1);
        group.running = true;
        group.attemptDeadline = 0;
        group.contentEntry = null;
        // A session-aware app may have more windows on the way from the same launch.
        group.readyAt = tick + 5;
    }

    function poll() {
        const active = Array.from(groups.values()).filter(group => group.pending.length > 0);
        const fresh = active.length ? liveWindows(space).filter(candidate => candidate.id
            && !initialIds.has(candidate.id) && !reserved.has(candidate.id)
            && candidate.window.readyForPainting !== false && candidate.window.frameGeometry.width > 0
            && candidate.window.frameGeometry.height > 0) : [];
        const candidates = new Map(active.map(group => [group.app, []]));
        for (const candidate of fresh) {
            const exact = active.find(group => group.app === candidate.app);
            const possible = exact ? [exact] : active.filter(group => group.aliases.some(alias => candidate.aliases.includes(alias)));
            if (possible.length === 1) {
                const group = possible[0];
                candidates.get(group.app).push(Object.assign(candidate, { aliases: [group.app] }));
            }
        }

        for (const group of active) {
            group.pending = group.pending.filter(entry => {
                if (contentOnly || matchOutput(entry.output, space.screens))
                    return true;
                recordWindow(result, entry, "missingOutput");
                return false;
            });
            const newWindows = candidates.get(group.app);
            if (group.contentEntry && group.pending.includes(group.contentEntry) && group.started) {
                const candidate = newWindows.find(entry => !group.beforeLaunch.has(entry.id));
                if (candidate)
                    putWindow(group, group.contentEntry, candidate.window);
            } else if (!group.contentEntry) {
                const plain = group.pending.filter(entry => !hasContent(entry));
                const matches = matchWindows(plain, newWindows);
                for (const [entry, window] of matches)
                    putWindow(group, entry, window);
                for (const candidate of newWindows) {
                    const next = group.pending.find(entry => !hasContent(entry));
                    if (next && !reserved.has(candidate.id))
                        putWindow(group, next, candidate.window);
                }
            }
            if (!group.pending.length)
                continue;

            if (group.rejected || tick >= 125 || (group.attemptDeadline && tick >= group.attemptDeadline)) {
                for (const entry of group.pending)
                    recordWindow(result, entry, "notOpened");
                group.pending = [];
            } else if (!group.attemptDeadline && tick >= group.readyAt) {
                group.attemptDeadline = tick + 100;
                const entry = group.pending.find(hasContent) || group.pending[0];
                const requestId = ++group.requestId;
                group.contentEntry = hasContent(entry) ? entry : null;
                group.beforeLaunch = group.contentEntry ? new Set(liveWindows(space).map(candidate => candidate.id)) : null;
                group.started = false;
                launch(entry, group.running, reply => {
                    if (requestId !== group.requestId)
                        return;
                    group.aliases = [group.app].concat(reply.aliases || []);
                    group.started = Boolean(reply.started);
                    group.rejected = !reply.started;
                    result.missingContent += Number(reply.missingContent) || 0;
                });
            }
        }

        if (contentOnly) {
            for (const entry of queue.keys())
                recordWindow(result, entry, "ready");
            queue.clear();
        }
        if (!placing && queue.size > 0) {
            const batch = new Map(queue);
            queue.clear();
            placing = true;
            restoreLayout(space, Array.from(batch.keys()), later, placed => {
                for (const key of ["restored", "unmatched", "missingOutput", "constrained"])
                    result[key] += placed[key];
                result.report.push(...placed.report);
                placing = false;
            }, batch);
        }
        if (!placing && !queue.size && Array.from(groups.values()).every(group => !group.pending.length)) {
            complete(result);
        } else {
            tick++;
            later(200, poll);
        }
    }
    poll();
}

function screenStamp(output) {
    const { x, y, width, height } = output.geometry;
    return JSON.stringify([outputIdentity(output), x, y, width, height, Number(output.scale) || 0]);
}

function workAreaStamp(space, window, output) {
    const { x, y, width, height } = areaFor(space, window, output);
    return JSON.stringify([x, y, width, height]);
}

// A login continuation is geometry-only. Unlike the regular profile restore,
// it must not reopen applications/tabs or guess a match from an app name alone.
function resumeGeometry(space, saved, preview, later, complete, observedPlan) {
    const entries = saved.map(entry => Object.assign({}, entry, {
        desktopIds: [], forceClamp: true, maximize: Number(entry.maximize) || 0
    }));
    const live = navigableWindows(space).filter(candidate => !candidate.window.fullScreen);
    const matches = matchWindows(entries.filter(entry => !entry.fullscreen), live, (entry, candidate) =>
        Boolean(entry.app) && entry.app === candidate.app && Boolean(candidate.id)
        && ((entry.id && candidate.id === entry.id) || (entry.title && candidate.title === entry.title)));
    const result = { report: [], move: 0, unmatched: 0, missingOutput: 0, ignored: 0, constrained: 0 };
    const plan = { outputs: space.screens.map(screenStamp).sort(), decisions: [] };
    const targets = new Map();
    for (const entry of entries) {
        const output = matchOutput(entry.output, space.screens);
        const window = matches.get(entry);
        const move = !entry.fullscreen && output && window && window.moveable
            && (window.output.name === output.name || window.moveableAcrossScreens);
        const status = entry.fullscreen ? "ignored" : !output ? "missingOutput" : !window ? "unmatched" : !move ? "constrained" : "move";
        const identity = move ? windowIdentity(window) : null;
        const frame = move ? window.frameGeometry : null;
        recordWindow(result, identity ? Object.assign({}, entry, { title: identity.title || entry.title }) : entry, status);
        // Include the exact current frame/desktop and target work area. A window
        // replaced or moved after preview must never be silently repositioned.
        plan.decisions.push([status, identity?.id || "", identity?.app || "", identity?.title || "",
            move ? String(window.output.name) : "", move ? workAreaStamp(space, window, output) : "",
            move ? [frame.x, frame.y, frame.width, frame.height] : [],
            move ? (window.desktops || []).map(desktopKey).sort() : [],
            move ? Number(window.maximizeMode) || 0 : 0]);
        if (move) targets.set(entry, window);
    }
    const selected = new Set(targets.values());
    for (const candidate of live) {
        if (!selected.has(candidate.window))
            recordWindow(result, Object.assign({}, candidate, { output: outputIdentity(candidate.window.output) }), "ignored");
    }
    if (preview) {
        complete(Object.assign(result, { plan }));
        return;
    }
    if (!observedPlan || JSON.stringify(plan.outputs) !== JSON.stringify(observedPlan.outputs)
        || JSON.stringify(plan.decisions) !== JSON.stringify(observedPlan.decisions)) {
        complete({ stalePreview: true });
        return;
    }
    const ids = new Set(Array.from(selected, window => windowIdentity(window).id));
    const before = captureLayout(space).filter(entry => ids.has(entry.id));
    restoreLayout(space, Array.from(targets.keys()), later, outcome => {
        for (const row of result.report.filter(row => row.status !== "move")) {
            outcome[row.status] = (outcome[row.status] || 0) + 1;
            outcome.report.push(row);
        }
        complete(Object.assign(outcome, { before }));
    }, targets);
}

function tileFractions(preset, count) {
    const layouts = {
        halves: [[0, 0, .5, 1], [.5, 0, .5, 1]],
        stacked: [[0, 0, 1, .5], [0, .5, 1, .5]],
        wide: [[0, 0, 2/3, 1], [2/3, 0, 1/3, 1]],
        thirds: [[0, 0, 1/3, 1], [1/3, 0, 1/3, 1], [2/3, 0, 1/3, 1]],
        main: [[0, 0, .5, 1], [.5, 0, .5, .5], [.5, .5, .5, .5]],
        grid: [[0, 0, .5, .5], [.5, 0, .5, .5], [0, .5, .5, .5], [.5, .5, .5, .5]]
    };
    const fractions = Object.prototype.hasOwnProperty.call(layouts, preset) ? layouts[preset] : null;
    return fractions && fractions.length === count ? fractions : null;
}

function tileFrame(rect) { return [rect.x, rect.y, rect.width, rect.height]; }
function tileRect(frame) { return { x: frame[0], y: frame[1], width: frame[2], height: frame[3] }; }
function tileFits(window, target) {
    const min = window.minSize || {}, max = window.maxSize || {};
    return target[2] >= Math.max(120, Number(min.width) || 0) && target[3] >= Math.max(96, Number(min.height) || 0)
        && (!(Number(max.width) > 0) || target[2] <= Number(max.width))
        && (!(Number(max.height) > 0) || target[3] <= Number(max.height));
}

function tilePlan(space, request, checkTarget = true) {
    if (!request || !Array.isArray(request.ids) || request.ids.length < 2 || request.ids.length > 4
        || new Set(request.ids).size !== request.ids.length || request.ids.some(id => typeof id !== "string" || !id)
        || typeof request.output !== "string" || !request.output || !Number.isInteger(request.gap) || request.gap < 0 || request.gap > 32)
        return null;
    const fractions = tileFractions(request.preset, request.ids.length);
    const outputs = space.screens.filter(screen => screen.name === request.output);
    if (!fractions || outputs.length !== 1) return null;
    const output = outputs[0], desktop = currentDesktopOn(space, output);
    if (!desktopKey(desktop) || space.showingDesktop) return null;
    const area = space.clientArea(KWin.MaximizeArea, output, desktop);
    if (!area || !tileFrame(area).every(Number.isFinite) || area.width <= 0 || area.height <= 0) return null;
    const context = { output: screenStamp(output), desktop: desktopKey(desktop), activity: String(space.currentActivity || ""), area: tileFrame(area) };
    const live = liveWindows(space);
    const rows = [], windows = [];
    for (const [index,id] of request.ids.entries()) {
        const matches = live.filter(candidate => candidate.id === id);
        if (matches.length !== 1 || matches[0].app === "prizma-preview") return null;
        const candidate = matches[0], window = candidate.window;
        if (!tileEligible(space, window, output, desktop) || !window.frameGeometry || !tileFrame(window.frameGeometry).every(Number.isFinite)) return null;
        const [fx, fy, fw, fh] = fractions[index], g = request.gap;
        const x = Math.round(area.x + g + fx * (area.width - g)), y = Math.round(area.y + g + fy * (area.height - g));
        const target = [x, y, Math.round(area.x + g + (fx + fw) * (area.width - g)) - x - g,
            Math.round(area.y + g + (fy + fh) * (area.height - g)) - y - g];
        if (checkTarget && !tileFits(window, target)) return null;
        rows.push({ id, app: candidate.app, title: candidate.title || candidate.app, start: tileFrame(window.frameGeometry), target });
        windows.push(window);
    }
    return { plan: { context, rows }, windows };
}

function tileGeometry(space, request, preview, later, complete, observedPlan) {
    const found = tilePlan(space, request);
    if (!found || (!preview && (!observedPlan || JSON.stringify(found.plan) !== JSON.stringify(observedPlan)))) {
        complete(preview ? { success: false } : { stalePreview: true });
        return;
    }
    const { plan, windows } = found;
    if (preview) {
        const [x, y, width, height] = plan.context.area;
        complete({ success: true, plan, rows: plan.rows.map((row, index) => ({ id:row.id, title:row.title, index:index + 1,
            x:(row.target[0]-x)/width, y:(row.target[1]-y)/height, width:row.target[2]/width, height:row.target[3]/height })),
            aspect: width / height });
        return;
    }
    // All checks passed in one KWin script turn. No desktop, screen, native tile,
    // fullscreen or focus operation is ever requested, only frame geometry.
    for (const [index, window] of windows.entries()) window.frameGeometry = tileRect(plan.rows[index].target);
    const settle = attempts => {
        const placed = windows.filter((window,index) => eligible(window) && framesMatch(window.frameGeometry,tileRect(plan.rows[index].target))).length;
        if (placed < windows.length && attempts > 0) { later(120, () => settle(attempts-1)); return; }
        const after = tilePlan(space, request, false);
        const unchangedContext = after && JSON.stringify(after.plan.context) === JSON.stringify(plan.context)
            && after.plan.rows.every((row,index) => row.id === plan.rows[index].id && row.app === plan.rows[index].app && row.title === plan.rows[index].title);
        const changed = windows.filter((window,index) => eligible(window) && !framesMatch(window.frameGeometry,tileRect(plan.rows[index].start))).length;
        const undoPlan = changed > 0 && unchangedContext ? { request, context: plan.context,
            rows: plan.rows.map((row,index) => ({ id:row.id, app:row.app, title:row.title, before:row.start, after:after.plan.rows[index].start })) } : null;
        complete({ success: placed === windows.length, placed, constrained: windows.length-placed, changed, undoPlan });
    };
    later(120, () => settle(4));
}

function undoTileGeometry(space, undoPlan, later, complete) {
    const found = undoPlan && tilePlan(space, undoPlan.request, false);
    if (!found || JSON.stringify(found.plan.context) !== JSON.stringify(undoPlan.context)
        || !Array.isArray(undoPlan.rows) || found.plan.rows.length !== undoPlan.rows.length
        || found.plan.rows.some((row,index) => {
            const expected = undoPlan.rows[index];
            return row.id !== expected.id || row.app !== expected.app || row.title !== expected.title
                || JSON.stringify(row.start) !== JSON.stringify(expected.after)
                || !Array.isArray(expected.before) || expected.before.length !== 4 || !expected.before.every(Number.isFinite)
                || expected.before[2] <= 0 || expected.before[3] <= 0;
        })) {
        complete({ stalePreview: true });
        return;
    }
    for (const [index,window] of found.windows.entries()) window.frameGeometry = tileRect(undoPlan.rows[index].before);
    const settle = attempts => {
        const restored = found.windows.filter((window,index) => eligible(window) && framesMatch(window.frameGeometry,tileRect(undoPlan.rows[index].before))).length;
        if (restored < found.windows.length && attempts > 0) { later(120, () => settle(attempts-1)); return; }
        complete({ success: restored === found.windows.length, restored, constrained: found.windows.length-restored });
    };
    later(120, () => settle(4));
}

function mappedGeometry(space, saved, mapping, preview, later, complete, observedPlan) {
    const sources = new Set(saved.map(entry => entry.output && entry.output.name));
    if (!mapping || typeof mapping !== "object" || Array.isArray(mapping)
        || !saved.length || saved.length > 128 || sources.size > 16
        || Object.keys(mapping).length !== sources.size) {
        complete({ invalidMapping: true });
        return;
    }
    const targets = new Map();
    for (const source of sources) {
        if (typeof source !== "string" || !source || !Object.prototype.hasOwnProperty.call(mapping, source)
            || typeof mapping[source] !== "string") {
            complete({ invalidMapping: true });
            return;
        }
        const screen = space.screens.find(output => String(output.name) === mapping[source]);
        if (!screen) {
            complete({ invalidMapping: true });
            return;
        }
        targets.set(source, screen);
    }
    const screens = saved.map(entry => targets.get(entry.output.name));
    const outputStamps = Array.from(targets.values(), screenStamp);
    const entries = saved.map((entry, index) => Object.assign({}, entry, {
        output: outputIdentity(screens[index]), desktopIds: [], forceClamp: true
    }));
    const live = liveWindows(space);
    const matches = preview ? matchWindows(entries, live, (_, candidate) => Boolean(candidate.id)) : new Map();
    if (preview) {
        const windows = entries.map((entry, index) => {
            const window = matches.get(entry);
            return window ? { id: String(window.internalId), area: workAreaStamp(space, window, screens[index]) } : null;
        });
        const result = { report: [], move: 0, unmatched: 0, ignored: 0,
            mappedPlan: { outputs: outputStamps, windows } };
        const picked = new Set(matches.values());
        for (const entry of entries) {
            recordWindow(result, entry, matches.has(entry) ? "move" : "unmatched");
        }
        for (const candidate of live) {
            if (!picked.has(candidate.window))
                recordWindow(result, Object.assign({}, candidate, { output: outputIdentity(candidate.window.output) }), "ignored");
        }
        complete(result);
    } else {
        if (!observedPlan || !Array.isArray(observedPlan.windows) || observedPlan.windows.length !== entries.length
            || JSON.stringify(observedPlan.outputs) !== JSON.stringify(outputStamps)) {
            complete({ invalidMapping: true });
            return;
        }
        const byId = new Map(live.map(candidate => [candidate.id, candidate.window]));
        for (const [index, entry] of entries.entries()) {
            const expected = observedPlan.windows[index];
            const window = expected && byId.get(expected.id);
            if (!window)
                continue;
            if (workAreaStamp(space, window, screens[index]) !== expected.area) {
                complete({ invalidMapping: true });
                return;
            }
            matches.set(entry, window);
        }
        const before = captureLayout(space);
        restoreLayout(space, entries, later, result => complete(Object.assign(result, { before })), matches);
    }
}

function retrySameWindows(space, saved, later, complete) {
    const matches = matchWindows(saved, liveWindows(space),
        (entry, candidate) => Boolean(entry.id) && entry.id === candidate.id);
    restoreLayout(space, saved, later, complete, matches);
}

function runLayout(request) {
    const timers = [];
    function later(milliseconds, callback) {
        const timer = new QTimer();
        timers.push(timer);
        timer.singleShot = true;
        timer.interval = milliseconds;
        timer.timeout.connect(() => {
            timers.splice(timers.indexOf(timer), 1);
            safely(callback);
        });
        timer.start();
    }

    function complete(result) {
        callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "complete",
                 request.token, JSON.stringify(result));
    }

    function safely(action) {
        try {
            action();
        } catch (error) {
            console.warn("Prizma window layout:", String(error));
            complete({ failed: true });
        }
    }

    function launch(entry, anotherWindow, callback) {
        callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "requestLaunch",
                 request.token, request.windows.indexOf(entry), anotherWindow, json => safely(() => callback(JSON.parse(json))));
    }

    safely(() => {
        if (request.action === "list-windows" || request.action === "focus-window" || request.action === "switch-desktop"
            || request.action === "focus-konsole" || request.action === "focus-application"
            || request.action === "return-focus" || request.action === "close-window" || request.action === "minimize-window" || request.action === "move-window" || request.action === "focus-window-group") {
            const output = workspace.screens.find(screen => String(screen.name) === request.output);
            complete(request.action === "list-windows" ? { success: true, menu: windowMenu(workspace, output) }
                : navigateWorkspace(workspace, request.action, request.target, output, request));
        } else if (request.action === "capture")
            complete({ windows: captureLayout(workspace) });
        else if (request.action === "undo" || request.action === "retry") {
            retrySameWindows(workspace, request.windows, later, complete);
        } else if (request.action === "preview-tile" || request.action === "apply-tile") {
            tileGeometry(workspace, request.tileRequest, request.action === "preview-tile", later, complete, request.tilePlan);
        } else if (request.action === "undo-tile") {
            undoTileGeometry(workspace, request.tileUndo, later, complete);
        } else if (request.action === "preview-resume" || request.action === "apply-resume") {
            resumeGeometry(workspace, request.windows, request.action === "preview-resume", later, complete, request.resumePlan);
        } else if (request.action === "preview-mapping" || request.action === "apply-mapping") {
            mappedGeometry(workspace, request.windows, request.mapping, request.action === "preview-mapping", later, complete, request.mappedPlan);
        } else if (request.action === "preview") {
            const preview = content => complete(previewProfile(workspace, request.windows, content));
            if (request.windows.some(hasContent))
                callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "inspectContent", request.token,
                    JSON.stringify(captureLayout(workspace)), json => safely(() => preview(JSON.parse(json))));
            else
                preview();
        } else if (request.action === "browser-only") {
            callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "inspectContent", request.token,
                JSON.stringify(captureLayout(workspace)), json => safely(() =>
                    restoreProfile(workspace, request.windows, later, launch, complete, JSON.parse(json), true)));
        } else if (request.action === "restore" || request.action === "geometry-only") {
            const before = captureLayout(workspace);
            const withUndo = result => complete(Object.assign(result, { before }));
            if (request.adapt) {
                const adapted = adaptSingleScreen(workspace, request.windows);
                if (request.action === "geometry-only") {
                    if (adapted === request.windows)
                        complete({ noAdaptation: true });
                    else
                        retrySameWindows(workspace, adapted, later, withUndo);
                    return;
                }
                request.windows = adapted;
            }
            if (request.action === "geometry-only") {
                restoreLayout(workspace, request.windows, later, withUndo);
                return;
            }
            const restore = content => {
                const snapshot = captureLayout(workspace);
                restoreProfile(workspace, request.windows, later, launch,
                    result => complete(result.stalePreview ? result : Object.assign(result, { before: snapshot })),
                    content, false, request.previewPlan);
            };
            if (request.windows.some(hasContent)) {
                callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "inspectContent", request.token,
                         JSON.stringify(captureLayout(workspace)), json => safely(() => restore(JSON.parse(json))));
            } else {
                restore();
            }
        }
    });
}
