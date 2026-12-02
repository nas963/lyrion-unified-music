# F2: Daily playlists - implementation plan

> **For agents:** REQUIRED sub-skill: `superpowers:subagent-driven-development` or `superpowers:executing-plans`, task by task. Steps use `- [ ]` for tracking.

**Goal:** Nightly AI mixes per category, available from the Your Daily Mixes item in Material, with source icons, 7 days of history and saving to an LMS playlist.

**Architecture:** New modules in the `UnifiedMusic` plugin with no dependency on Lyrion; `Plugin.pm` injects HTTP, the timer and search into them. The `AI::Anthropic` and `AI::OpenAI` adapters share one interface. The fork gets a Home item and lists through existing types.

**Technologies:** Perl 5.38 (Test::More, JSON::PP, POSIX), Lyrion 9.1.1 plugin API, Vue 2 (Material), Node `node:test`, `mkrel.py`.

**Specification:** `Lyrion-MaterialSkin/docs/specs/2026-11-10-f2-daily-playlists.md`

## Global constraints
- Communication and messages: Serbian (Latin script). Commit messages end with the attribution lines the session gives.
- Work on the `f2-dnevne` branch of the outer repo and `unified-search` in the fork.
- Fork build: `PYTHONUTF8=1 python mkrel.py <version> --nocheck`, then `git checkout public.xml`. Before the build, delete `build/` and the old ZIP.
- Fork version: `900.6.4.15`, every next release raises the last number.
- Tests: `bash Lyrion-MaterialSkin/tools/run-perl-tests.sh` (from the Bash tool) and `node --test Lyrion-MaterialSkin/tests/js/`.
- The `qobuz.prefs` and `tidal.prefs` prefs are not opened. The services' application keys are not used. When reading the DEBUG log, always hide addresses and `app_id`.
- The user's keys never go to git, the log, CLI command answers or errors.
- Changes on the server: announcement, consent, backup, the user runs the `sudo` step.
- Models: `claude-haiku-5-5`, `gpt-6-luna`. No `temperature`. Output by JSON schema, at most 16,000 output tokens.
- Suggestions: 3 times the number of tracks. History: 7 days. Number of tracks: 5 to 100, default 30.

## Review focus
1. A category name with Cyrillic, `/`, `..` or quotes: a safe file name, never outside the mixes folder, and two categories never share a file (Task 6).
2. The model returns the same track several times: only once in the mix (Task 5).
3. The model returns JSON in a Markdown block, extra fields or empty values: the block is accepted, an item without an artist or title is skipped (Task 4).
4. A change of day or the scheduled time together with "Run now": at most one job at a time, catch-up at most once a day (Task 7).
5. An API error that contains the key: the error text does not pass it on (Task 4).

---

### Task 0: Checks before code (blocking)

**Files:** Modify: `Lyrion-MaterialSkin/docs/research/2026-11-10-provera-sekcija-6.md`

- [ ] **Step 1: Branch.** `git switch -c f2-dnevne` in the outer repo.
- [ ] **Step 2: API.** From the official documentation, record: Anthropic `POST /v1/messages` (headers, `output_config.format`, `output_config.effort`, answer fields, `stop_reason`) and the OpenAI API for `gpt-6-luna` with a JSON schema, and its price. Expected: a note in the research file, with source addresses.
- [ ] **Step 3: Time zone.** `ssh lyrion "TZ=Europe/Belgrade date"`. Expected: local time.
- [ ] **Step 4: LMS playlist probe, with consent.** With `playlists new name:` and `playlists edit cmd:add playlist_id:<id> url:<qobuz|tidal>` make a test playlist `F2-proba`, check `playlists tracks` (tag `u`), delete it with `playlists delete`. Expected: both URLs are in the playlist. If it fails, stop and extend the specification with the user.
- [ ] **Step 5: Commit** the specification, the plan and the research file.

---

### Task 1: Primary source and the local emblem (F1)

**Files:** Modify: `src/UnifiedMusic/Search.pm`, `Plugin.pm`, `Settings.pm`, `HTML/EN/plugins/UnifiedMusic/settings/basic.html`, `src/UnifiedMusic/Source/Local.pm`; fork: `html/misc/emblems.json`, `unified-search.js`. Test: `tests/perl/40-search.t`, `tests/perl/30-local.t`, `tests/js/unified-search.test.js`.

**Interfaces:** Produces: `Search::source_order_for_primary($primary)->\@order`, `Search::primary_from_order($text)->$primary`. A local track gets a `url` field from `titles_loop.url`.

- [ ] **Step 1: Tests.**
```perl
is_deeply source_order_for_primary('local'), [qw(local qobuz tidal)];
is_deeply source_order_for_primary('qobuz'), [qw(qobuz local tidal)];
is_deeply source_order_for_primary('tidal'), [qw(tidal local qobuz)];
is_deeply source_order_for_primary('xyz'), [qw(local qobuz tidal)];
is primary_from_order('tidal,qobuz,local'), 'tidal';
is primary_from_order(undef), 'local';
```
In `30-local.t`: a local track has a `url` that starts with `file:///`. In the JS test: the `local` source with `emblemUrl` gives `<img`, and without `emblemUrl` gives the text "Local".
- [ ] **Step 2:** Run, expected FAIL.
- [ ] **Step 3: Implementation.** Pref `primarySource`; in `initPlugin`, if `sourceOrder` exists and `primarySource` does not, write `primary_from_order`. A drop-down list in the settings instead of a text field. In `emblems.json` add `"local"` with a folder icon; if `/material/svg/` has no `folder` SVG, add one to the fork.
- [ ] **Step 4:** Run, expected PASS.
- [ ] **Step 5: Commit** in both repos.

---

### Task 2: `Mix::Config`

**Files:** Create: `src/UnifiedMusic/Mix/Config.pm`. Test: `tests/perl/60-mix-config.t`.

**Interfaces:** Produces: `validate(\%input)->{ok=>1, config=>\%c}` or `{ok=>0, errors=>[text...]}`. Fields: `primarySource, categories=>[{name,genres=>[...]}], trackCount, model, anthropicKey, openaiKey, runTime, timeZone`. `key_for_model(\%c)->$key`, `provider_for_model($model)->'anthropic'|'openai'`, `available_models(\%c)->[{id, available}]`.

- [ ] **Step 1: Tests** for: default `trackCount` 30, `runTime` `04:00`, `timeZone` `Europe/Belgrade`; the limits 5 and 100 pass, 4 and 101 do not; an unknown model does not pass; a chosen model without its own key gives an error that does not contain the key; the other key is not required; an empty or duplicate name (after `trim`, ignoring case) does not pass; a category without genres does not pass; `runTime` `25:00` does not pass; `available_models` marks a model without a key with `available=>0`.
- [ ] **Step 2:** FAIL.
- [ ] **Step 3:** Implementation.
- [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit.**

---

### Task 3: `Mix::Prompt`

**Files:** Create: `src/UnifiedMusic/Mix/Prompt.pm`. Test: `tests/perl/61-mix-prompt.t`.

**Interfaces:** Produces: `build({category=>{name,genres}, count=>$n, rng=>$coderef})->{system=>$text, user=>$text, requested=>$n3}`. `rng->($number)` returns a whole number from 0 to `$number-1`.

- [ ] **Step 1: Tests.** With `count=>30`, `requested` is 90 and `user` contains `90`. `user` contains the category name, the chosen genre, the decade and the mix of well-known and lesser-known. A different `rng` gives a different emphasis. A fixed `rng` gives the same output. `system` asks for real, released tracks and forbids inventing.
- [ ] **Step 2:** FAIL.
- [ ] **Step 3:** Implementation.
- [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit.**

---

### Task 4: Adapters

**Files:** Create: `src/UnifiedMusic/AI/Anthropic.pm`, `AI/OpenAI.pm`, `AI/Common.pm`. Test: `tests/perl/62-ai.t`, fixtures `tests/fixtures/ai_*.json`.

**Interfaces:** `new(http=>$f)`, `suggest({model, api_key, prompt=>{system,user}}, $done)`; `$done->({suggestions=>[{artist,title}]})` or `{error=>$text, retryable=>0|1}`, exactly once. `http->({url, headers=>{}, body=>$json}, $cb)`, `$cb->({status, body})` or `{error}`. `Common::parse_suggestions($text)->\@list | undef`; `Common::redact($text, @keys)->$text`.

- [ ] **Step 1: Tests** with recorded samples of the shapes from Task 0: the body contains the exact model and the JSON schema, and does not contain `temperature`; the key is only in the header; a valid answer gives suggestions. `parse_suggestions` accepts JSON in a Markdown block, ignores extra fields, skips items without `artist` or `title`, returns `undef` for invalid JSON. A model refusal and HTTP 401 give `retryable=>0`; invalid JSON and a stop because of `max_tokens` give `retryable=>1`. An error whose text contains the key no longer contains it after `redact`.
- [ ] **Step 2:** FAIL.
- [ ] **Step 3:** Implementation following the notes from Task 0; `max_tokens` 16000; for Haiku `output_config.effort` `low`.
- [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit.**

---

### Task 5: `Mix::Resolver`

**Files:** Create: `src/UnifiedMusic/Mix/Resolver.pm`. Test: `tests/perl/63-mix-resolver.t`.

**Interfaces:** `new(search=>$f)`, `resolve(\@suggestions, $count, $done)`; `search->($term, $cb)`, `$cb->(\%F1_answer)`. `$done->(\@tracks)`, items `{title, artist, album?, source, url, image?}`.

- [ ] **Step 1: Tests.** The term is `"artist title"`. Only a group whose `track_key` equals the suggestion is accepted. The first version of the group that has a URL is taken (respecting the source order). A suggestion without a match is skipped. It stops after `$count` tracks and does not call the search again. Duplicate suggestions (same `track_key`) give one track. A search that returns `missing` does not stop the work. Suggestions are handled sequentially.
- [ ] **Step 2:** FAIL.
- [ ] **Step 3:** Implementation. Qobuz items with `play.item_id` and no URL are not accepted.
- [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit.**

---

### Task 6: `Mix::Store`

**Files:** Create: `src/UnifiedMusic/Mix/Store.pm`. Test: `tests/perl/64-mix-store.t`.

**Interfaces:** `new(dir=>$d)`; `save(\%mix)`; `load($date,$category)->\%mix|undef`; `dates($category)->[YYYY-MM-DD newest first]`; `latest($category)->\%mix|undef`; `prune($today, 7)`; `slug($category)->$text`.

- [ ] **Step 1: Tests** in a temporary folder: `save` then `load` returns the same, including Cyrillic. `slug` for `../a/b`, `"Jazz"`, `Džez` and `Ђаз` does not leave the folder, and different categories give different `slug`s. `dates` sorts newest first. `latest` skips a damaged file and returns the previous one. Writing is atomic (a temporary file, then `rename`). `prune('2026-11-11', 7)` deletes `2026-11-03` and keeps `2026-11-04`.
- [ ] **Step 2:** FAIL.
- [ ] **Step 3:** Implementation. `slug` is an ASCII part plus a hash of the full name.
- [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit.**

---

### Task 7: `Mix::Job` and `Mix::Scheduler`

**Files:** Create: `src/UnifiedMusic/Mix/Job.pm`, `Mix/Scheduler.pm`. Test: `tests/perl/65-mix-job.t`, `66-mix-scheduler.t`.

**Interfaces:**
- `Job::run({config, adapter, resolver, store, rng, date, log}, $done)`; `$done->({ok=>[names], failed=>[{name,error}]})`.
- `Scheduler->new(now=>$f, set_timer=>$f, cancel_timer=>$f, run_job=>$f, has_player=>$f, last_run=>$f, set_last_run=>$f, config=>$f)`; `start()`, `run_now($cb)`. `now->()` returns `{date, hhmm, epoch}` in the zone from the settings.

- [ ] **Step 1: Tests for `Job`.** Categories are handled in order. A retryable error repeats the call once, a non-retryable one does not. An error in one category does not stop the others and does not delete the old mix. Zero tracks writes no file. After the job, `prune` is called.
- [ ] **Step 2: Tests for `Scheduler`.** The job starts at the set time. At start after the scheduled time, if `last_run` is yesterday, it runs once; if `last_run` is today, it does not run. Before the scheduled time it does not run. Without a player it retries every 3600 s, at most 6 times, then gives up until tomorrow. `run_now` while a job is running returns `{running=>1}` and does not start a second one. A change of time in the settings applies to the next planning. After the job, the next day is planned.
- [ ] **Step 3:** FAIL.
- [ ] **Step 4:** Implementation.
- [ ] **Step 5:** PASS.
- [ ] **Step 6: Commit.**

---

### Task 8: CLI and settings

**Files:** Modify: `src/UnifiedMusic/Plugin.pm`, `Settings.pm`, `strings.txt`, `HTML/EN/plugins/UnifiedMusic/settings/basic.html`. Create: `src/UnifiedMusic/Mix/Cli.pm`. Test: `tests/perl/67-mix-cli.t`.

**Interfaces:** The commands from section 6 of the specification. `Cli::categories($store,$config)->\@rows`, `Cli::mix_items($store,$category,$date)->\%resp`, `Cli::queue_commands($cmd,\@urls)->[[...]]`.

- [ ] **Step 1: Tests.** `categories` gives today's or the last date and the `stale` flag when it is not today's. `mix_items` gives the tracks and a `Previous days` row only if there are older days. `queue_commands('play', [a,b])` gives `[playlist,play,a]` then `[playlist,add,b]`; `add` gives only `add`; `insert` keeps the order of the tracks in the queue. An empty mix gives empty commands.
- [ ] **Step 2:** FAIL.
- [ ] **Step 3: Implementation.** `Plugin.pm` injects `Slim::Networking::SimpleAsyncHTTP`, `Slim::Utils::Timers`, the zone through `POSIX::tzset` with `TZ`, the player from `Slim::Player::Client::clients`. The settings use `Mix::Config::validate`; an empty key field keeps the saved value; the key is not shown. Categories are rows in the form. The "Run now" button calls `run_now` and shows the result.
- [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit.**

---

### Task 9: Fork changes

**Files (in `src/lms-material`):** Create: `html/js/unified-mixes.js`. Modify: `browse-page.js` (Home list and `updateTopList`), `browse-functions.js` (`browseClick`, `browseItemAction`), `MaterialSkin/HTML/material/index.html`, `ChangeLog`. Test: `tests/js/unified-mixes.test.js`.

**Interfaces:** `mixCategoriesToItems(resp, options)->items`, `mixToItems(resp, options)->items`, `mixActionCommand(act, item)->[...]`, `trackActionCommand(act, track)->[...]`.

- [ ] **Step 1: Tests.** A category row has three actions; a stale mix has the date in its subtitle. A track row has an emblem per source. `Previous days` is an item with the category and opens the list of days. Commands: `Play now`, `Play next` and `Append` give `cmd:play`, `cmd:insert`, `cmd:add`. Text from the name is escaped.
- [ ] **Step 2:** FAIL.
- [ ] **Step 3: Implementation.** The `TOP_DAILY_ID` item right after `Extras`, with the same protection in `updateTopList` as for `Extras`, so browsers with a saved list see it. `allowAdd` and `allowInsert` stay on for mix rows. Save and Add to playlist in the menu, with `promptForText` and `choose`.
- [ ] **Step 4:** PASS, build with `900.6.4.15`, check that `mixToItems` is in `material.min.js`.
- [ ] **Step 5: Commit** in both repos.

---

### Task 10: Installation and verification

**Files:** Modify: `tools/install-f1.sh`, `docs/INSTALL-F1.md`.

- [ ] **Step 1: Script.** Reject a ZIP without `<version>900\.`. A `trap` after `systemctl stop` that prints the restore command. The plugin stays in `/usr/share/squeezeboxserver/Plugins/UnifiedMusic`.
- [ ] **Step 2: Preparation.** Copy to `~/f1-install`, `bash -n`, announce the change, ask for consent. Do not continue without consent.
- [ ] **Step 3: The user runs the installation.** Expected: `F1-INSTALIRAN`, no `parseStrings` or `UnifiedMusic` errors in the log, `can unifiedmusic mixes items ?` is 1.
- [ ] **Step 4: Settings.** The user enters keys and categories; validation errors work.
- [ ] **Step 5: Run now, both models.** Expected: a mix with real tracks, measured duration and usage.
- [ ] **Step 6: Browser.** Home item, the three buttons on both levels, Previous days, icons including the folder, Save and Add to playlist, primary source in F1.
- [ ] **Step 7: Night job.** Schedule a time a few minutes ahead; check the start and the catch-up after a restart.
- [ ] **Step 8: Regression and notes.** F1 search, SR11. Write the results into `docs/research`, with what was not tested.
- [ ] **Step 9: Independent review of the branch and commit.**
