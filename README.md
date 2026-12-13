# Daybook

**Omarchy Plugins No. 02 by Foxems** · A calendar you can write in, right under the clock.

![Daybook with an example Monday agenda, week numbers and month markers](preview.png)

Click Friday, type `14:30 Coffee with Eva`, press **Enter**. Click the circle when you're done. If plans change, click the title and put a new date at the start: `2027-01-08 14:30 Coffee with Eva`.

## Install

For Omarchy **4.6.1** with the stock clock on the bar. A private checkout requires Git access to this repository.

```sh
omarchy plugin install https://github.com/Foxems/omarchy-daybook.git --enable
```

Daybook replaces `omarchy.clock` in its existing slot. Click the clock or use **Super + Ctrl + Alt + D**. Right-click still cycles formats; middle-click opens time zones. The stock clock's hidden life-expectancy editor isn't included.

## Plan your day

| View | What you'll see |
| --- | --- |
| Day | Timed plans first, then untimed tasks, then completed items. |
| From here | Unfinished plans from the selected date onward, in date order. |
| Overdue | Open entries dated before today. Nothing is moved automatically. |
| Search | All dates, including completed items. Matches any part of a title. |

- **Add:** type a title, optionally preceded by `YYYY-MM-DD` and/or a 24-hour time. Times are local labels, not alarms.
- **Edit:** click a title. Press **Enter** to save or **Esc** to cancel. To reschedule, prefix the new date before the time.
- **Complete:** click the circle. Click the check to reopen. A dim mark under a date means everything on it is done.
- **Delete:** click `×`, then **Delete?** to confirm.
- **Browse:** click a date, scroll over the grid to change months, or click **W** to switch Monday/Sunday starts. The year meter follows the selected date.

| Key outside the editor | Action |
| --- | --- |
| Arrows or `h j k l` | Move by day or week |
| `[` / `]` | Previous / next month |
| `T` / `W` | Today / toggle week start |
| `N` or Enter | Focus the input |
| `A` / `/` | Toggle upcoming / search |
| Esc | Cancel input, then close |

## Data and restore

Entries live in `$XDG_DATA_HOME/omarchy-daybook.json` (normally `~/.local/share/omarchy-daybook.json`), **not** in the plugin repository. Back up that file. It is plain JSON, not encrypted. Quit the shell before manually restoring a backup. Don't edit the file concurrently: atomic replacement isn't multi-writer synchronization.

The plugin uses no network, external calendar, background helper or notification service. It reads the agenda on first open, watches for changes, and uses the clock's own tick. Limits: 5,000 entries and 180 characters per title. Unknown or malformed data blocks writes instead of resetting the file. English and Czech labels are included.

```sh
omarchy plugin disable foxems.daybook   # restore the built-in clock; keep entries
omarchy plugin enable foxems.daybook    # switch back
```

## Development

```sh
omarchy plugin validate "$PWD"
omarchy agent look plugin "$PWD"
node --test tests/model.test.cjs
python tests/smoke.py
```

The Quickshell smoke test uses a temporary data directory, sample entries and an offscreen window. Set `PREVIEW=1` to regenerate the screenshot. The clock host, timer and calendar math derive from Omarchy's MIT-licensed clock. See [LICENSE](LICENSE).
