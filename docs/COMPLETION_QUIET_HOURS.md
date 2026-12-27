# Quiet hours for AI reply notifications

Settings → Notifications → AI and jobs → **Quiet hours for AI alerts** is
available when the local prompt-notification backend supports completion
popups. It is off by default. Enter two distinct 24-hour local times (HH:mm)
and explicitly enable/update the range. An end earlier than the start spans
midnight (for example, 22:00–08:00). The start minute is included; the end
minute is excluded. Disable and reset clears the preference.

The setting only suppresses popup delivery of completed AI responses; it
does not enable completion popups, change the existing focus/presentation
settings, or activate system-wide Do Not Disturb. Both the ordinary reply
popup policy and the optional focus-allowed reply policy respect the same
range. Approval prompts, OS notifications, critical warnings, and recorded
notification history/unread states are unaffected by this schedule.

The range is evaluated from the existing panel clock in the computer's
local timezone, not UTC or a fixed elapsed duration. Repeated local clock
minutes (daylight-saving changes) follow the same wall-clock rule. Existing
settings with no range, invalid input, identical endpoints, or an invalid
clock do not silently mute replies. No background service, network request,
queued replay, or extra polling is introduced.
