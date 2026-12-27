.pragma library

// Native Qt rectangle contours overlap. Calculate each contour's alpha from
// the desired combined profile, rather than stacking equal translucent bands.
// This keeps brightness independent of screen scale and layer count.
function profile(distance, strength) {
    if (!Number.isFinite(strength) || strength <= 0 || !Number.isFinite(distance)) return 0
    const t = Math.max(0, Math.min(1, distance))
    const peak = .48 * (1 - Math.exp(-.8 * strength))
    return peak * Math.exp(-3 * t * t) * (1 - t) * (1 - t) * (1 + 2 * t)
}
function layerOpacity(index, layers, strength) {
    if (!Number.isInteger(layers) || layers <= 0 || !Number.isInteger(index) || index < 0 || index >= layers) return 0
    const inner = profile(index / layers, strength), outer = profile((index + 1) / layers, strength)
    return Math.max(0, Math.min(1, 1 - (1 - inner) / (1 - outer)))
}
