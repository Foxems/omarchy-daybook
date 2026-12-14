<p align="center">
  <img src="assets/hero.webp" width="100%" alt="Daybook — Omarchy Plugins No. 02 by Foxems">
</p>

<p align="center">
  <b>A calendar you can write in, right under the Omarchy clock.</b><br>
  Schedule a coffee, check off a task or find out what you missed yesterday.
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#plan-your-day">Quick add</a> · <a href="#controls">Controls</a> · <a href="#reminders">Reminders</a> · <a href="CALENDARS.md">Calendar sync</a> · <a href="#data-and-restore">Backups</a>
</p>

<p align="center">
  <a href="preview.png"><img src="preview.png" width="100%" alt="Daybook showing Monday the 14th with three appointments, a task and a completed item"></a><br>
  <sub>Month view and daily agenda · Offscreen render with sample entries · <a href="assets/empty.png">Empty day</a></sub>
</p>

## Install

Daybook **0.5.3** targets Omarchy **4.6.1** with the stock clock on the bar and Python 3 installed. Calendar subscriptions and ICS exchange are optional. They require [one-time setup with uv and the pinned calendar lock](CALENDARS.md), including when upgrading from 0.5.0.

[What's new in 0.5.3](CHANGELOG.md): a clickable reminder bell, 24- and 72-hour alerts, and fixes for recurring events and calendar imports.

```sh
omarchy plugin install https://github.com/Foxems/omarchy-daybook.git --enable
```

Daybook replaces `omarchy.clock` in its existing slot. Click the clock or use **Super + Ctrl + Alt + D**. Right-click still cycles formats; middle-click opens time zones. The stock clock's hidden life-expectancy editor isn't included.

Already installed? Run `omarchy plugin update foxems.daybook`. Open the gear to check the running version. A second version after an arrow means the manifest on disk is newer or different; reload the shell if needed. The first save upgrades a v1 agenda and keeps the old file as a previous version.

## Removal

Run `omarchy plugin remove foxems.daybook` and confirm the prompt. Omarchy restores the stock clock if Daybook was enabled. Your agenda, reminder history and backups remain in the data directory. To switch back temporarily without uninstalling, use `omarchy plugin disable foxems.daybook`.

## Plan your day

Select a date and press **N** or click **+**. The editor takes titles literally, so “Friday dinner” stays on the day you choose.

- **All day** keeps an entry pinned above the week timeline and shades all 24 hours behind timed appointments. Pick a color or let the tag set it. Existing untimed tasks appear here too.
- **At a time** marks one moment without reserving an hour.
- **Time range** takes a start and end on the same day. Type `930` or `09:30`, use the arrows for five-minute steps, or pick a 15, 30, 45, 60 or 90 minute duration.

Choose a different date directly on the calendar. Add a category, priority, reminder, repeat rule, location or notes, then press **Enter** in a field or click **Save**.

Prefer **Quick Add**? Press **Enter** outside the editor or click the input. Check the preview, then press **Enter** to save or click the pencil to adjust details. Parsing happens locally.

| Try this | Result |
| --- | --- |
| `Tomorrow 14:30 Coffee #personal` | Tomorrow at 14:30 in Personal |
| `Friday 18:30 Dinner` | Next Friday, even when today is Friday |
| `In 3 days Pay rent !high` | High priority, three days from today |
| `Every Monday 9:00-10:15 Review #work ~10m` | Weekly meeting with a ten-minute reminder |
| `Every 2 weeks Water plants until 2027-12-31` | Every other week from the selected day, inclusive end date |
| `2027-01-08 14:30 Dentist ~90m` | Explicit date with a 90-minute reminder |

Dates and times are local. Relative dates use **today**, not the currently browsed month. English prefixes, `dnes` and `zítra` are recognized. Use `every day`, `every weekday`, `every week`, `every month` or `every year`. Nonexistent dates are skipped, not moved to the last day of a month. A duration must end on the same date. Use one category, one priority (`!high`, `!normal`, `!low`) and one reminder per entry.

<p align="center">
  <a href="assets/week.png"><img src="assets/week.png" width="49%" alt="A scrollable week timeline with appointments"></a>
  <a href="assets/edit.png"><img src="assets/edit.png" width="49%" alt="Editing the time, repeat rule, notes and reminder"></a><br>
  <sub>Week timeline · Event editor</sub>
</p>

| View | What you'll see |
| --- | --- |
| Day | Today's countdown, progress and first overdue task. Pins and priority come before time. Click the progress count to expand completed items. |
| From here | Upcoming open plans, including the next four occurrences per series. |
| Overdue | Open entries before today, oldest outstanding date per local series. |
| Search | Search titles, notes and locations, including completed items. One result per stored entry or series. |

## Controls

- **Reschedule:** drag a title onto a date or choose a date while editing. Click Undo beside the category filter to reverse the last local change. Undo is in memory, not a permanent history.
- **Edit:** click a title to pin, duplicate, add notes or open an HTTPS link. Enter saves, Esc cancels. Closing the panel preserves a draft on that monitor until a shell reload.
- **Repeat:** use the dropdown beside the repeat icon. Edits affect just one occurrence unless you select **From here**. End a series from there, or skip one occurrence with `×` and **Delete?**. Completing a single date leaves the series intact.
- **Browse:** hover a date for a preview. Click the month heading to jump by month or year, **Week** to see the timeline, or **W** to toggle the week start. The dots preview up to three items. The timeline is a preview; the daily list shows all entries, including overlaps.
- **Week:** scroll the hours while all-day entries stay visible. A line marks the current minute in today's column. Overlaps sit side by side. Hover for full names and times, or click a day to see its agenda. The preview uses up to 64 entries per day.
- **Organize:** use the tag dropdown beside Undo. Try `#work`, `#personal`, `#health`, `#finance`, `#important`, `#projects` or make your own. Enter `music #75aaff` in Settings to give `#music` a color.
- **Personalize:** open the gear and scroll. Choose a default view, density, week numbers, weekend highlights, year progress and completion behavior. Optional holiday markers cover current Czech and US national dates, not regional or substitute days.

| Key outside the editor | Action |
| --- | --- |
| Arrows or `h j k l` | Move by day or week |
| `[` / `]` | Previous / next month |
| `T` / `W` | Today / toggle week start |
| `N` / Enter | Open the editor / focus Quick Add |
| `A` / `/` | Toggle upcoming / search |
| `V` / `U` | Toggle week view / undo |
| `G` | Toggle list navigation. Up/down select, Enter edits, `C` checks off, `X` twice deletes. |
| Esc | Cancel input, then close |

<p align="center"><img src="assets/divider.svg" width="100%" alt=""></p>

## Reminders

Click an entry title or press **N**, then click the **bell** or the dropdown beside it. Choose **At start**, **5 / 10 / 15 / 30 / 60 minutes before**, or scroll for **24 / 72 hours before**. On an all-day entry, choosing a reminder switches to **At a time** and asks for the event's start time. Enter it and click **Save**. Switching back to **All day** removes the reminder. Settings → Notifications → New event reminder sets a default for new timed entries only (initially off).

**One reminder per occurrence**, not a daily countdown. Quick Add accepts one lead in minutes, from `~0m` (at start) through `~10080m` (one week). `In 3 days 09:00 Trip ~1440m` alerts once, 24 hours before the trip. `Every day 09:00 Walk ~10m` creates a daily event with an 08:50 alert each day. Quick Add reminders require a start time.

Daybook uses the bar clock, not an extra polling service. While the widget is enabled, due alerts are delivered in batches of up to five per minute. On wake or restart it catches up on the last 24 hours. **Snooze** uses your preferred 5, 10, 15 or 30 minutes. **Done** completes just that occurrence. Delivery history is shared across monitors. Times follow the current time zone.

The clock can show the remaining count, overdue count, and the next event within a configurable window. All three indicators start off. **Hide titles in clock** is on by default and only affects the bar. Notifications always show the time and a generic reminder label. Daybook never passes event titles, notes or locations to the notification command.

<p align="center">
  <a href="assets/settings.png"><img src="assets/settings.png" width="78%" alt="Settings for appearance, agenda, reminders and clock"></a><br>
  <sub>Settings · <a href="assets/narrow.png">View the narrow light layout</a></sub>
</p>

## Data and restore

Entries and preferences live in `$XDG_DATA_HOME/omarchy-daybook.json` (normally `~/.local/share/omarchy-daybook.json`), **not** in the plugin repository. The `.alerts` sidecar records delivery and snoozes. Data and backups are local plain text, not encrypted. Daybook reads the agenda on startup and watches for changes. Short-lived Python helpers lock and compare the saved revision before atomic replacement. A conflict leaves the newer file intact.

**Settings → Open data folder** opens `$XDG_DATA_HOME/daybook/`. Three previous versions rotate on save. **Save named backup** writes `backup.json` separately. Restore either that snapshot or the previous version after confirmation. If a malformed agenda blocks writes, quit the shell and keep a copy of the damaged file before manually restoring a valid backup.

Limits: 5,000 stored entries, 180 characters per title, 500 per note. English and Czech labels are included. [Optional ICS exchange, subscriptions, CalDAV, Nextcloud and Google setup](CALENDARS.md) uses a separate adapter. No network access is required for local planning.

```sh
omarchy plugin disable foxems.daybook   # restore the built-in clock; keep entries
omarchy plugin enable foxems.daybook    # switch back
```

## Development

```sh
omarchy plugin validate "$PWD"
python tests/lint.py  # Qt 6 qmllint with Quickshell's qs.* import mapping
omarchy agent look plugin "$PWD"
node --test tests/model.test.cjs
python tests/storage.py
BENCH=1 python tests/smoke.py
NARROW=1 python tests/smoke.py
# After calendar setup (tests use the cached locked wheels offline):
EXCHANGE=1 python tests/smoke.py
python -B tests/integrations.py
```

The Quickshell smoke test uses temporary files, sample entries and an offscreen window. `PREVIEW=1` regenerates the screenshots. A 0.5.0 run of 50 day changes over 5,000 generated entries (50 weekly series) took **5 ms median, 9 ms p95** on the development machine. This measures synchronous QML navigation and active bindings, not frame latency or disk I/O. The integration test mocks desktop notification delivery and runs a real filesystem-to-filesystem sync, not a live account. The clock host, timer and calendar math derive from Omarchy's MIT-licensed clock. See [LICENSE](LICENSE).
