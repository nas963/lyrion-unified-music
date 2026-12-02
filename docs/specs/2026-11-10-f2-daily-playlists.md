# F2: Daily playlists (specification)

Status: design approved 2026-11-10, specification waiting for review.
Based on: `docs/HANDOFF-Lyrion-MaterialSkin.md`, the F1 specification, `docs/research/2026-11-10-provera-sekcija-6.md`.

## 1. Goal
Every day there are new playlists for categories the user defines. A cheap AI model makes them at night, without listening history. The mixes are played from a new **Your Daily Mixes** item on Material's Home page.

Success means:
- Every category has a new mix in the morning, made of tracks that really exist on some source.
- Every track shows which source it comes from.
- A failed night job does not leave an empty list.
- A good mix can be kept for good as an LMS playlist.

## 2. Out of scope
- Listening history as input to the model.
- Providers other than Anthropic and OpenAI.
- A settings page in Material's look.
- A source icon in the play queue on the right.
- Fixing the Qobuz plugin bug for hi-res tracks.

## 3. Behavior
### 3.1 Navigation
```text
Your Daily Mixes
└── <category> (Add · Next · Play)   today's mix, or the last successful one
    ├── mix tracks (Add · Next · Play)
    └── Previous days
        └── YYYY-MM-DD (Add · Next · Play)
            └── tracks of that day (Add · Next · Play)
```
- The item is on Home right below `Extras`.
- The buttons are **Append to queue**, **Play next** and **Play now**, with the same meaning as in Material.
- A click on a row opens the next level.
- If a category has no mix for today, the last successful one is shown, with its date in the subtitle.
- Every track has a source emblem.

### 3.2 Saving
The menu of a category row and of a day row has:
- **Save as playlist**, with the suggested name `<category> YYYY-MM-DD`.
- **Add to playlist**, with a choice of an existing LMS playlist.

The playlist is filled with the URLs from the saved mix, including `qobuz://` and `tidal://`.

### 3.3 Choosing tracks
- The model is asked for 3 times as many suggestions as the number of tracks.
- A suggestion is looked up with the F1 search. Only a track whose `track_key` matches the suggestion is accepted.
- The first source in the order from section 3.4 that has it is chosen.
- The lookup stops when the number of tracks is reached. If there are fewer, the shorter list is kept.
- Repeats from day to day are allowed.

### 3.4 Primary source
One setting for F1 and F2. The primary source goes first, and the others keep the order `local, qobuz, tidal`.

| Primary source | Order |
|---|---|
| `local` (default) | local, qobuz, tidal |
| `qobuz` | qobuz, local, tidal |
| `tidal` | tidal, local, qobuz |

This setting replaces `sourceOrder` from F1. On migration the existing value is converted: the first source becomes the primary one.

### 3.5 Variety
The models are called without `temperature`, because `claude-haiku-5-5` rejects it. For each category and day the code picks an emphasis at random and sends it in the prompt:
- one of the category's genres,
- a decade,
- the mix of well-known and lesser-known tracks.

## 4. Settings
A page in the plugin's Lyrion settings, with a shortcut in `Extras`. Everything is stored on the server.

| Setting | Rules |
|---|---|
| Primary source | Drop-down list: local, qobuz, tidal |
| Categories | Rows with a name and a list of genres; adding and deleting. The name is unique and not empty, and the genre list is not empty. |
| Tracks per category | Whole number from 5 to 100, default 30 |
| Model | Drop-down list: `claude-haiku-5-5`, `gpt-6-luna` |
| Anthropic key, OpenAI key | Fields that do not show the saved value |
| Run time | HH:MM, default 04:00 |
| Time zone | Zone name, default `Europe/Belgrade` |
| Run now | A button that starts the job at once and shows the result |

**Validation:** a model whose provider has no key entered is marked as unavailable. The settings are not saved if the chosen model has no key, and the user gets a message.

## 5. Architecture
Extension of the `UnifiedMusic` plugin:

| Module | Task | Depends on Lyrion |
|---|---|---|
| `Mix/Config.pm` | Reading and validating settings | no (prefs are injected) |
| `Mix/Prompt.pm` | The request and the daily emphasis; the random number generator is injected | no |
| `AI/Anthropic.pm`, `AI/OpenAI.pm` | Building the request and reading the answer | no (HTTP is injected) |
| `Mix/Resolver.pm` | Suggestion to track, one at a time | no (search is injected) |
| `Mix/Store.pm` | JSON files and deleting old ones | no (the folder is injected) |
| `Mix/Scheduler.pm` | Timer, catch-up, locking, retries | no (time and timer are injected) |
| `Plugin.pm` | CLI commands and the link to Lyrion | yes |
| `Settings.pm` and the page | Settings from section 4 | yes |

Both adapters have the same interface:
`suggest({model, api_key, prompt, count}, $done)`, where `$done` gets `{suggestions => [{artist, title}]}` or `{error => text}`, exactly once.

The adapters use the native APIs: Anthropic `POST /v1/messages`, OpenAI its current API with a JSON schema. The exact fields and header versions are confirmed from the official documentation before the adapters are written. Anthropic's OpenAI-compatible layer is not used. The output is structured by a JSON schema, and output tokens are limited to 16,000 per call.

Storage: the folder `unifiedmusic/mixes/YYYY-MM-DD/<category-slug>.json` in the Lyrion prefs folder, with the fields:
```json
{ "category": "Jazz", "date": "2026-11-11", "model": "claude-haiku-5-5",
  "tracks": [{ "title": "So What", "artist": "Miles Davis", "album": "Kind Of Blue",
               "source": "qobuz", "url": "qobuz://13176083.flac", "image": "..." }] }
```
Files older than 7 days are deleted after every job.

**The fork changes only:** the Home item, showing the lists through existing types, the three buttons, the menu items from 3.2.

**Emblem for the local source (F1 and F2):** a folder icon, added to `emblems.json`. In F1 it replaces the text "Local" in the group row and in the list of versions.

## 6. CLI
```json
["unifiedmusic", "mixes", "items"]
["unifiedmusic", "mix", "items", "category:<name>", "date:<YYYY-MM-DD>"]
["unifiedmusic", "mix", "play", "cmd:play|add|insert", "category:<name>", "date:<YYYY-MM-DD>"]
["unifiedmusic", "mix", "save", "category:<name>", "date:<YYYY-MM-DD>", "name:<name>"]
["unifiedmusic", "mix", "append", "category:<name>", "date:<YYYY-MM-DD>", "playlist_id:<id>"]
["unifiedmusic", "mix", "run"]
```
`date` is optional; without it, today's or the last successful mix applies. Playing a single track uses the existing `playlist play|add|insert <url>`.

## 7. Night job
1. The job starts at the set time. The server runs in UTC, so the time is computed in the time zone from the settings.
2. Categories are handled one at a time, and suggestions one at a time.
3. At server start, if today's job is not done and the scheduled time has passed, the job runs once.
4. Only one job can run at a time.

## 8. Errors
| Situation | Behavior |
|---|---|
| API error, rejected key, request refused by the model | The category is skipped, the last mix stays, a log entry. |
| Invalid JSON or a stop because of `max_tokens` | One repeated call, then skip. |
| Fewer tracks than asked for | The shorter list is kept. |
| No tracks at all | No empty mix is saved. |
| No player connected | A retry every hour, at most 6 times. |
| Server off at the scheduled time | Catch-up at start, once a day. |
| A job is already running | A new one does not start; "Run now" reports it. |
| Damaged mix file | Skipped, with a log entry; the previous one is used. |

Keys are not written to the log and are not returned in settings answers. Lyrion prefs are plain text on the server.

## 9. Installation and testing
| Level | Method |
|---|---|
| Modules without Lyrion | TDD over `ssh lyrion`, outside the live plugin, with recorded sample API answers |
| Fork | `node --test`, build `mkrel.py` |
| Probes before writing (with consent) | Saving `qobuz://` and `tidal://` URLs into an LMS playlist |
| On the server | "Run now" with both models (one call each, with the user's keys), the three buttons on both levels, Previous days, Save and Add to playlist, catch-up at start |
| Regression | F1 search, primary source, SR11 |

- Every fork release gets a new version (`900.6.4.15` and up), so the browser does not keep the old JavaScript.
- `install-f1.sh` gets a check for a `900.` version in the ZIP and instructions for restoring if it fails midway.
- Changes on the server: announcement, consent, backup, the user runs the `sudo` step.

## 10. Risks
- The services' text format is still not a stable interface (F1).
- Models can suggest tracks that do not exist. That is why 3 times as many suggestions are asked for.
- The lookup time is an estimate: about 3 s per suggestion.
- Qobuz hi-res tracks may not play because of a known plugin bug; the plugin setting is 16/44.1.
- The cost per model is an estimate and can change.
