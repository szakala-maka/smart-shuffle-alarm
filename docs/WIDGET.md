# Android home-screen widget

Add **Clock and next alarm** from the launcher's widget picker. The native widget
shows the system clock, date, and next Smart Shuffle alarm. Tap anywhere to open
the app. Resize it horizontally or vertically; the shorter layout omits the date
and uses a single detail line. Enlarge it for long labels or larger system fonts.
English and Polish status strings are included, and clock/date formats follow
the device locale and 12/24-hour preference.

Android 12+ uses the system wallpaper palette, with neutral light/dark fallback
colors on Android 8–11. Text uses scalable system fonts; statuses are written
as text and do not depend on color. The live clock retains its own accessibility
text rather than a frozen content description on the widget container.

## Native data and updates

`AlarmWidgetProvider` renders `RemoteViews` containing Android `TextClock`s.
The host updates the clocks; `updatePeriodMillis` is zero and there is no custom
per-minute timer, service, network access, or Flutter engine for this widget.

`NativeWidgetProjection` reads the persisted device-protected plan without
changing it. Active alarms take priority. Regular upcoming alarms require an
enabled definition, while pending snoozes remain visible for consumed, disabled
one-shots. Deleted definitions and expired pending entries are omitted. The
current definition supplies the label after edits.

A future entry is displayed as scheduled only when the exact-alarm permission
is currently available, its persisted `osSchedules` signature matches, there is
no scheduling error for that alarm, and `osScheduleBootCount` matches the current
boot. This is the most recent registration result, not an OS-wide query or a
guarantee of audible delivery. Unknown boot metadata, legacy registration state,
denied grants, and failed registrations show **Alarm needs attention** until
successful native reconciliation. The widget never reconciles or arms alarms.

Every successful `NativePlanStore.write` requests a best-effort refresh using
that committed snapshot, including the final registration results from `arm`.
Passing the snapshot avoids a persistence/render recursion. Launcher updates
obtain a read-only snapshot under the engine's transition lock. Widget failures
are caught and logged so they cannot fail persistence or ringing. A store read
failure replaces stale alarm text with **Alarm status unavailable**, where the
launcher permits updating it.

The Direct Boot aware provider refreshes for widget installation/resizing,
boot/unlock, package replacement, date/time/timezone, locale/configuration and
exact-alarm permission grant broadcasts. The existing alarm receiver owns
reconciliation; its completed writes refresh the widget again, so receiver
ordering cannot leave a previous-boot registration shown as scheduled.
Configuration changes also have an application-context receiver while the
process is alive, because Android does not deliver that broadcast to manifest
receivers. When the process is absent, configuration/resource reinflation is
owned by the launcher host; this needs launcher verification.
Force-stop, launcher refresh behavior, OEM power policy, and denied-grant
revocation broadcasts remain system limitations. Revoking a permission can
terminate the process without a widget callback; the next widget/native update
checks the current permission before displaying a registration.

## Verification

`NativeWidgetProjectionTest` adds 11 pure JVM cases for earliest registration,
read-only projection, current labels, disabled one-shot snoozes and active rings,
deleted/disabled definitions, permission denial, per-alarm failures, edited
signatures, boot changes, malformed/expired entries and an earlier failed alarm.
Run the app module's `testDebugUnitTest` task with the project's configured
Flutter/Android runtime. Launcher installation, resizing, TalkBack, font scaling,
wallpaper/day-night updates, process-dead transitions and reboot presentation
require device/launcher verification; pure projection tests do not establish
those behaviors.

The DUMP-protected debug-only `widget` fixture also checks provider registration
and applies the production RemoteViews on Android in eight combinations of
light/dark mode, compact/tall size and English/Polish locale, with 1.5x fonts.
The API26/36/37 acceptance runner requires all eight cases. This checks native
inflation and remote method compatibility; it does not install a widget on a
launcher or establish tap/resize/TalkBack behavior there.

## App appearance

The alarm home page is a time-sorted list with edit and enable controls. Manual
shuffle is available from the editor overflow.
There is no schedule summary/hero, countdown or introductory copy. One concise,
actionable warning remains when permissions or native registration need attention.
Extra alarm options are collapsed by default; inheritance and shuffle controls
remain available. Secondary screens use shorter copy and on-demand platform notes.

The app reads the Android 12+ OS tonal palette through pinned `dynamic_color`1.8.1,
including primary, secondary and neutral roles in both themes. It refreshes on
resume/brightness changes without taking over the alarm event channel. Desktop
system accents are used where supplied by the plugin. Older Android and iOS,
which do not expose that wallpaper palette through this API, retain a readable
standard blue fallback. Light/dark/system appearance preferences remain available.
The native Android alarm screen and widget also use the system resource palette.
