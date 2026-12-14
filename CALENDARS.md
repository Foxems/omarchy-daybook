# Calendar exchange

Local tasks, reminders and backups require only the Omarchy shell and Python. Optional ICS conversion uses [icalendar](https://icalendar.readthedocs.io/) and provider refresh uses [vdirsyncer](https://vdirsyncer.pimutils.org/en/stable/). **Upgrading from 0.5.0?** The previous uv cache warmup no longer enables calendar tools.

## Prepare the calendar environment

With `uv` and Python 3.14 installed, review [calendar.lock](calendar.lock) and run this once as your desktop user. Setup may download wheels. The plugin never runs setup on its own.

```sh
cd "${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/foxems.daybook"
python3 -I calendar_tools.py setup
```

Setup requires exact versions and SHA-256 hashes for both adapters and all transitive dependencies. It accepts wheels only and checks the installed dependency set before making the environment available. The private environment lives under `$XDG_DATA_HOME/daybook/calendar-tools/` (normally `~/.local/share/daybook/calendar-tools/`). It is keyed by the lock digest and Python ABI. After a lock or Python minor version change, review the new lock and repeat setup. Daybook will not fall back to global packages or resolve dependencies at runtime.

In Settings, scroll down to **Open data folder**. The default is `~/.local/share/daybook/`, or `$XDG_DATA_HOME/daybook/`.

## One-time exchange

- **Export** writes `daybook.ics` in that folder, replacing the previous export. This includes the displayed calendars, including external entries. Keep it private.
- **Import** reads `inbox.ics` there. Click twice to confirm. It adds editable copies; reimporting the same UID will not overwrite edits. Use subscriptions instead for changing calendars.
- Use a JSON backup, not an ICS export, for a lossless restore. ICS uses `VEVENT` for both tasks and meetings. Daybook exports floating local times, date-only entries, titles, notes, categories, priority, supported recurrence rules and exceptions. Entry colors and completion use Daybook-specific fields that other apps may ignore. Alarms, pins and settings are not transferred.

Import supports single-day events, daily, weekly, weekdays, monthly and yearly repeats with intervals, end dates and exclusion dates. Zoned start times are converted to the current local zone, not kept linked to a foreign zone across DST changes. Multi-day events, overridden instances, count-based rules and complex recurrences are not supported. Unsupported rules can reject a whole import; filter those events in the provider rather than editing the live agenda. `VTODO` is not imported.

## Read-only subscriptions

Put one or more `.ics` files in `sources/` inside the data folder. Subfolders work too. **Refresh calendar sources** replaces the previous external snapshot, leaving local entries alone. Read-only entries have an arrow instead of a checkbox. Files must total at most 4 MB, with up to 5,000 entries across all calendars. If no files are available, Daybook keeps the existing snapshot. Use an empty valid `VCALENDAR` to deliberately clear it.

You can use your own sync tool to populate that folder. Or follow the steps below for **manual provider refresh** from Daybook. There is no scheduled network polling or write-back of local Daybook tasks to the provider.

## Optional provider adapter

1. Complete setup above and open the data folder once to create `sources/`.

2. Create a private vdirsyncer configuration at `$XDG_CONFIG_HOME/daybook/vdirsyncer` (default `~/.config/daybook/vdirsyncer`). Use a dedicated pair called `daybook`. The example assumes default XDG paths and a single public HTTPS calendar feed. Use a feed you trust.

   ```ini
   [general]
   status_path = "~/.local/state/daybook/vdirsyncer/"

   [pair daybook]
   a = "provider"
   b = "mirror"
   collections = null

   [storage mirror]
   type = "filesystem"
   path = "~/.local/share/daybook/sources/feed/"
   fileext = ".ics"

   [storage provider]
   type = "http"
   url = "https://calendar.example.org/public.ics"
   read_only = true
   ```

3. For **CalDAV or Nextcloud**, replace the provider with `type = "caldav"` and your server's HTTPS calendar URL. For Nextcloud the DAV base is typically `https://your-server/remote.php/dav/`. Use `collections = ["from a"]` in the pair for discovery. For **Google Calendar**, use `type = "google_calendar"` with the adapter's `token_file`, `client_id` and `client_secret` options, and discover collections from `a`. See [provider configuration](https://vdirsyncer.pimutils.org/en/stable/config.html) for account setup and credential storage. Keep the provider **read-only**; the adapter follows your configuration. Do not put account files or private feed URLs in the plugin repository.

4. Discover the pair interactively before using the button. Only approve creation of a **local** mirror. Run discovery again after changing collections.

   ```sh
   cd "${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/foxems.daybook"
   python3 -I calendar_tools.py discover
   ```

5. Click **Refresh calendar sources** and confirm. When the dedicated configuration exists, the helper runs `sync daybook` with a 20-second timeout before reading the local mirror. If sync fails, the current agenda stays in place. For diagnostics run the preceding command with `sync` instead of `discover`. Remove the dedicated configuration from that path to return to file-only refresh.
