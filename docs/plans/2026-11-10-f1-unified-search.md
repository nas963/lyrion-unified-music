# F1: Unified search - implementation plan

> **For agents:** REQUIRED sub-skill: `superpowers:subagent-driven-development` or `superpowers:executing-plans`, task by task. Steps use `- [ ]` for tracking.

**Goal:** One search in Material Skin across the local library, Qobuz and TIDAL, with grouped versions.

**Architecture:** A new Perl plugin `UnifiedMusic` does the search and grouping and exposes the CLI command `unifiedmusic search`. A small fork of Material 6.4.14 calls that command and shows the groups. The modules reach Lyrion through injected functions, so they are tested outside the live server.

**Technologies:** Perl 5.38 (Test::More, Unicode::Normalize), Lyrion 9.1.1 plugin API, Vue 2 / Vuetify 1 (Material), Node `node:test`, `mkrel.py` with Java.

**Specification:** `Lyrion-MaterialSkin/docs/specs/2026-11-10-f1-unified-search.md`

## Global constraints
- Communication and messages: Serbian (Latin script). Commit messages end with the attribution lines the session gives.
- Work on the `f1-pretraga` branch of the outer repo. The fork has its own git repo.
- No extracting or using application keys. The prefs files `qobuz.prefs` and `tidal.prefs` are not opened.
- The code of the Qobuz and TIDAL plugins is not copied. The services are used only through their Lyrion commands.
- The fork keeps `LICENSE`, `LICENSE.GPLv2` and Material's authorship.
- Keys and passwords never go to git.
- Changes on the server: announcement, consent, backup, restore instructions. Reading over `ssh lyrion` is allowed, and tests may write only to `~/unifiedmusic-test`.
- Limit per source: 5 s. Default source order: `local,qobuz,tidal`.
- Do not use `trackinfo items url:<service>` or `libraries getid` without a player.

## Review focus
1. A search with diacritics or Cyrillic: "Đorđe" and "Djordje" give the same key, Cyrillic stays unchanged (Task 3).
2. A title that is empty after normalization, e.g. "(Remastered)": the key is not empty, and such items are not merged with each other (Task 3).
3. An empty search or only spaces: returns an empty answer without calling the sources (Task 6).
4. A service answer that arrives after the limit: it is not added and does not finish the request twice (Task 6).
5. Local year `0`: the `year` field is left out (Task 5).

---

### Task 0: Checks before writing code (blocking)

**Files:**
- Modify: `Lyrion-MaterialSkin/docs/research/2026-11-10-provera-sekcija-6.md`

**Interfaces:** Produces: the plugin install path and the decision on the fork version, used by Tasks 8 and 9.

- [ ] **Step 1: Find the paths of the Lyrion code and plugins**

Run: `ssh lyrion 'ls -d /usr/share/squeezeboxserver/Slim /usr/lib/squeezeboxserver/Slim 2>/dev/null; ls -ld /var/lib/squeezeboxserver/Plugins /var/lib/squeezeboxserver/cache/InstalledPlugins/Plugins'`
Expected: the `Slim` folder is found. Read `Slim/Utils/OSDetect/Linux.pm` (or the Debian variant), function `dirsFor('Plugins')`, and note where a manually installed plugin survives a restart.

- [ ] **Step 2: Check that a high version prevents updates**

Read `Slim/Utils/ExtensionsManager.pm` and `Slim/Utils/PluginDownloader.pm`, looking for the version comparison (`checkVersion`) and the removal of plugins that are not in the repository.
Expected: a note on whether the installed version `900.6.4.14` prevents replacement. **If it does not, stop and ask the user.**

- [ ] **Step 3: Ask for consent and a choice of player for the probes**

Tell the user that the probe changes the chosen player's queue and briefly plays sound. The user picks the player. A player that is playing and the SR11 are not used.

- [ ] **Step 4: Try playing from the services**

On the chosen player, in order, with a check `status - 1 tags:u` after each and `pause 1` right after:
`playlist play qobuz://13176083.flac`, `playlist play tidal://169025.flc`, `playlist play tidal://album:2178485`, then `globalsearch items ... menu:1 search:Kind of Blue`, going down to `Qobuz` / `Releases` and `globalsearch playlist play item_id:<first album>`.
Expected: `mode` is `play` or `pause` and `playlist_tracks` > 0 for every call. At the end, `playlist clear`.

- [ ] **Step 5: Record the results and decide**

Extend the research file. If any probe fails, stop and extend the specification with the user before Task 1.

- [ ] **Step 6: Commit**

```bash
git add Lyrion-MaterialSkin/docs/research Lyrion-MaterialSkin/docs/specs Lyrion-MaterialSkin/docs/plans
git commit -m "F1: specification, plan and checks before implementation"
```

---

### Task 1: Fork and a test build

**Files:**
- Create: `Lyrion-MaterialSkin/src/lms-material/` (clone, separate repo)
- Modify: `.gitignore` (root), add `Lyrion-MaterialSkin/src/lms-material/`

- [ ] **Step 1: Clone the tag**

Run: `git clone --branch 6.4.14 https://github.com/CDrummond/lms-material.git Lyrion-MaterialSkin/src/lms-material`, then in it `git switch -c unified-search`.
Expected: `LICENSE`, `LICENSE.GPLv2`, `mkrel.py` exist.

- [ ] **Step 2: Exclude the fork from the outer repo**

Expected: `git status --short` in the root does not show `src/lms-material`.

- [ ] **Step 3: Build the unchanged fork**

Run `python mkrel.py` following the instructions in the script.
Expected: a ZIP with `material.min.js` is produced. **If the script does not work on Windows**, note the cause and fix it locally or move the minification into `tools/build-material.py`; do not change the source JS.

- [ ] **Step 4: Commit**

```bash
git add .gitignore
git commit -m "F1: exclude the Material fork from the outer repo"
```

---

### Task 2: Test runner and fixture data

**Files:**
- Create: `Lyrion-MaterialSkin/tools/run-perl-tests.sh`, `Lyrion-MaterialSkin/tools/capture-fixtures.ps1`
- Create: `Lyrion-MaterialSkin/tests/fixtures/{qobuz_root,qobuz_albums,qobuz_tracks,tidal_root,tidal_albums,tidal_tracks,local_albums,local_tracks}.json`
- Test: `Lyrion-MaterialSkin/tests/perl/00-env.t`

**Interfaces:** Produces: `tools/run-perl-tests.sh` (copies `src/UnifiedMusic` to `~/unifiedmusic-test/lib/Plugins/UnifiedMusic`, `tests/perl` to `t`, `tests/fixtures` to `t/fixtures`, runs `prove -r -I lib t`).

- [ ] **Step 1: Write `00-env.t`**

```perl
use Test::More;
use Unicode::Normalize;
use JSON::PP;
ok(-f 't/fixtures/qobuz_tracks.json', 'fixtures copied');
done_testing;
```

- [ ] **Step 2: Record the fixture data**

`capture-fixtures.ps1` makes the real queries from the specification, section 6, for the term "Kind of Blue", with an idle player as a parameter, and saves `result` into `tests/fixtures`.
Expected: `qobuz_tracks.json` contains `qobuz://13176083.flac`. The files contain no `session`, `token` or `password` (check with a search).

- [ ] **Step 3: Run the test**

Run: `bash Lyrion-MaterialSkin/tools/run-perl-tests.sh`
Expected: `All tests successful`.

- [ ] **Step 4: Commit**

```bash
git add Lyrion-MaterialSkin/tools Lyrion-MaterialSkin/tests
git commit -m "F1: Perl test runner and fixture data"
```

---

### Task 3: `Normalize`

**Files:**
- Create: `Lyrion-MaterialSkin/src/UnifiedMusic/Normalize.pm`
- Test: `Lyrion-MaterialSkin/tests/perl/10-normalize.t`

**Interfaces:** Produces: the package `Plugins::UnifiedMusic::Normalize` with `artist_key($name)->$string`, `title_key($title)->$string`, `album_key($artist,$title)->$string`, `track_key($artist,$title)->$string`, `plain_key($text)->$string`.

- [ ] **Step 1: Write the tests**

```perl
is title_key('Kind Of Blue (Legacy Edition)'), 'kind of blue';
is title_key('Kind of Blue (Remastered)'),     'kind of blue';
is title_key('So What - Remastered 2009'),     'so what';
is title_key('Abbey Road [2019]'),             'abbey road';
is title_key('Blues (Live Remastered)'),       'blues live remastered';
is title_key('Bitter Blue - Radio Version'),   'bitter blue radio version';
is title_key('Song (Mono)'),                   'song mono';
is artist_key('Đorđe Balašević'),              'djordje balasevic';
is artist_key('Djordje Balasevic'),            'djordje balasevic';
is artist_key('Ђорђе'),                        artist_key('Ђорђе');
isnt artist_key('Ђорђе'),                      '';
is artist_key('Simon & Garfunkel'),            'simon and garfunkel';
is artist_key('Santana feat. Rob Thomas'),     'santana';
is artist_key('Santana ft. Rob Thomas'),       'santana';
is album_key('Miles Davis','Kind of Blue'),    album_key('MILES DAVIS','Kind Of Blue (Deluxe)');
isnt title_key('(Remastered)'),                '';
isnt title_key('(Remastered)'),                title_key('[Deluxe]');
```

- [ ] **Step 2: Run, expected FAIL** (`bash Lyrion-MaterialSkin/tools/run-perl-tests.sh`: no module)

- [ ] **Step 3: Implement `Normalize.pm`**

The rules are in the specification, section 3.2. Words to remove: `remaster`, `remastered`, `deluxe`, `legacy`, `expanded`, `anniversary`, `edition`, `bonus`, `reissue`; a segment that contains `live` is kept. If nothing is left after removing segments, use `plain_key` of the whole original (normalization without step 3). The `album_key` and `track_key` keys join the parts with `\x1f`. Cyrillic must not be lost when removing diacritics: remove only combining marks (`\p{Mn}`), after NFKD, then go back to NFC.

- [ ] **Step 4: Run, expected PASS**

- [ ] **Step 5: Commit**

```bash
git add Lyrion-MaterialSkin/src/UnifiedMusic Lyrion-MaterialSkin/tests/perl
git commit -m "F1: group key normalization"
```

---

### Task 4: `Grouper`

**Files:**
- Create: `Lyrion-MaterialSkin/src/UnifiedMusic/Grouper.pm`
- Test: `Lyrion-MaterialSkin/tests/perl/20-grouper.t`

**Interfaces:**
- Uses: `Normalize` from Task 3.
- Produces: `group_items(\@items, $term, \@source_order)->\@groups`.
- Item: `{kind=>'album'|'track'|'artist', source=>'local'|'qobuz'|'tidal', title, artist, album?, year?, image?, format?, samplerate?, samplesize?, play=>{...}}`. The field `kind=>'other'` means: do not merge.
- Group: `{title, artist, sources=>[...], versions=>[items without kind]}`. Title and artist come from the first version. `sources` is unique, in `source_order`.

- [ ] **Step 1: Write the tests**

```perl
my @o = qw(local qobuz tidal);
# merging, nothing is lost
my $g = group_items([a('tidal','Kind Of Blue (Legacy Edition)'), a('qobuz','Kind Of Blue'), a('local','Kind of Blue')], 'kind of blue', \@o);
is scalar @$g, 1; is scalar @{$g->[0]{versions}}, 3;
is_deeply $g->[0]{sources}, ['local','qobuz','tidal'];
is $g->[0]{title}, 'Kind of Blue';
# Live is a separate group
is scalar @{group_items([a('local','X'), a('local','X (Live)')], 'x', \@o)}, 2;
# local quality: DSD, then samplerate, then samplesize
my @l = (f('flc',44100,16), f('flc',96000,24), f('flc',96000,16), f('dsf',2822400,1));
my $v = group_items(\@l,'x',\@o)->[0]{versions};
is_deeply [map {"$_->{format}/$_->{samplerate}/$_->{samplesize}"} @$v], ['dsf/2822400/1','flc/96000/24','flc/96000/16','flc/44100/16'];
# a service keeps its own order; source per setting
my $s = group_items([a('tidal','X'), mark(a('qobuz','X'),1), mark(a('qobuz','X'),2)],'x',['tidal','qobuz']);
is $s->[0]{versions}[0]{source}, 'tidal'; is $s->[0]{versions}[1]{n}, 1; is $s->[0]{versions}[2]{n}, 2;
# group rank: exact, starts with, other
my $r = group_items([a('qobuz','Say So What'), a('tidal','So What Now'), a('tidal','So What')],'so what',\@o);
is_deeply [map {$_->{title}} @$r], ['So What','So What Now','Say So What'];
# kind=other is not merged
is scalar @{group_items([o('local','P'), o('qobuz','P')],'p',\@o)}, 2;
```

(`a`, `f`, `mark`, `o` are helper functions in the test that build items by the same artist.)

- [ ] **Step 2: Run, expected FAIL**

- [ ] **Step 3: Implement `group_items`** following sections 3.3 and 3.4. Sorting must be stable.

- [ ] **Step 4: Run, expected PASS**

- [ ] **Step 5: Commit**

```bash
git add Lyrion-MaterialSkin/src/UnifiedMusic/Grouper.pm Lyrion-MaterialSkin/tests/perl/20-grouper.t
git commit -m "F1: grouping and version order"
```

---

### Task 5: Sources

**Files:**
- Create: `Lyrion-MaterialSkin/src/UnifiedMusic/Source/Local.pm`, `Lyrion-MaterialSkin/src/UnifiedMusic/Source/Service.pm`
- Test: `Lyrion-MaterialSkin/tests/perl/30-local.t`, `Lyrion-MaterialSkin/tests/perl/31-service.t`

**Interfaces:**
- Produces: both sources have `new(run=>$run)` and `search($term, {client=>$id, library_id=>$id}, $done)`. `$done->({items=>[...], missing=>[...]})` is called exactly once.
- `$run->($client, \@cmd, $cb)` runs a Lyrion command; `$cb->($result_hash)`, or `$cb->(undef)` on error.
- `Service->new(run=>$run, service=>'qobuz'|'tidal')`. Submenu maps: Qobuz `Releases`, `Artists`, `Songs`, `Playlists`; TIDAL `Albums`, `Artists`, `Songs`, `Playlists`.
- Pure function: `Service::parse_text($service, $type, $text)->{title, artist?, album?, year?}`.

- [ ] **Step 1: Write the parsing and mapping tests**

```perl
is_deeply parse_text('qobuz','track',"So What\nMiles Davis - Kind Of Blue"), {title=>'So What',artist=>'Miles Davis',album=>'Kind Of Blue'};
is_deeply parse_text('qobuz','album',"Kind Of Blue\nMiles Davis (1959)"), {title=>'Kind Of Blue',artist=>'Miles Davis',year=>1959};
is_deeply parse_text('tidal','track',"Bitter Blue - Radio Version\nKind Of Blue"), {title=>'Bitter Blue - Radio Version',artist=>'Kind Of Blue'};
# ambiguous: more than one " - " in the second line
is_deeply parse_text('qobuz','track',"T\nA - B - C"), {title=>"T\nA - B - C"};
is_deeply parse_text('qobuz','track',"Just a title"), {title=>'Just a title'};
```

Extra tests with fixture data: `Local` from `local_albums.json` gives `play=>{album_id=>17581}`, `year=>1959`; an item with year `0` has no `year` key; a `Local` track has `format`, `samplerate`, `samplesize` and `play=>{track_id=>...}`. `Service` with a fake `$run` over `qobuz_*.json` gives a track with `play=>{url=>'qobuz://13176083.flac'}`, an album with `play=>{item_id=>...}`, and a TIDAL album `play=>{url=>'tidal://album:2178485'}`. A missing submenu or `$cb->(undef)` gives `missing=>['qobuz']` and `$done` exactly once.

- [ ] **Step 2: Run, expected FAIL**

- [ ] **Step 3: Implement `Local.pm`**

Commands: `artists`, `albums` (`tags:aljyeS`), `tracks` (`tags:aelyoTIJu`), `works`, `playlists`, `search:<term>`, optionally `library_id`, limit 500. Works and playlists are `kind=>'other'`.

- [ ] **Step 4: Implement `Service.pm`**

`globalsearch items 0 50 menu:1 search:<term>`, the item whose `text` is the service name, then its submenu, then the lists in parallel (`0 200`). `item_id` is taken from `actions.go.params.item_id` or `params.item_id`. The URL from `presetParams.favorites_url`. Without a client, `missing` at once.

- [ ] **Step 5: Run, expected PASS**

- [ ] **Step 6: Commit**

```bash
git add Lyrion-MaterialSkin/src/UnifiedMusic/Source Lyrion-MaterialSkin/tests/perl
git commit -m "F1: local source and service sources"
```

---

### Task 6: `Search`

**Files:**
- Create: `Lyrion-MaterialSkin/src/UnifiedMusic/Search.pm`
- Test: `Lyrion-MaterialSkin/tests/perl/40-search.t`

**Interfaces:**
- Uses: the sources (Task 5), `group_items` (Task 4).
- Produces: `Search->new(sources=>{local=>$s,...}, source_order=>[...], set_timer=>$f, cancel_timer=>$f, timeout=>5)`; `->run($term,\%ctx,$done)`; `$done->(\%answer)` has the shape from the specification, section 5.
- `set_timer->($seconds,$cb)->$handle`, `cancel_timer->($handle)`.

- [ ] **Step 1: Write tests with fake sources and a fake timer**

Cases and assertions:
- All three sources answer: the answer has `albums`, `tracks`, `artists`, `works`, `playlists`, `missing=>[]`; `$done` once; the timer is cancelled.
- One source stays silent, the fake timer fires: that source is in `missing`, the other results are there.
- A source answers **after** the timer: `$done` still exactly once, the answer does not change.
- A source returns `missing`: it shows in the answer, once.
- `term` is `''` or `'   '`: empty lists, `missing=>[]`, the sources are not called.

- [ ] **Step 2: Run, expected FAIL**

- [ ] **Step 3: Implement `Search.pm`**

Sort the items by `kind` into the answer lists; `kind=>'other'` goes to `works` or `playlists` by the `list` field on the item (add it in `Local` and `Service`). The `kind` and `list` fields are not returned to the client.

- [ ] **Step 4: Run, expected PASS**

- [ ] **Step 5: Commit**

```bash
git add Lyrion-MaterialSkin/src/UnifiedMusic Lyrion-MaterialSkin/tests/perl
git commit -m "F1: parallel search with a limit per source"
```

---

### Task 7: Plugin wrapper and source setting

**Files:**
- Create: `Lyrion-MaterialSkin/src/UnifiedMusic/{Plugin.pm,Settings.pm,install.xml,strings.txt}`, `Lyrion-MaterialSkin/src/UnifiedMusic/HTML/EN/plugins/UnifiedMusic/settings/basic.html`
- Test: `Lyrion-MaterialSkin/tests/perl/50-plugin-syntax.t`

**Interfaces:**
- Uses: `Search`, the sources.
- Produces: the CLI `["unifiedmusic","search","term:...","library_id:..."]`, registered with `addDispatch(['unifiedmusic','search'],[0,1,1,\&cli])`, so a player is not required. The result is the JSON from the specification, section 5, in the `result` key of the answer.
- Pref `plugin.unifiedmusic:sourceOrder`, default `local,qobuz,tidal`.

- [ ] **Step 1: Write the test**

The test checks: `install.xml` is valid XML, `module` is `Plugins::UnifiedMusic::Plugin`, and all `.pm` files except `Plugin.pm` and `Settings.pm` pass `perl -c`. (`Plugin.pm` and `Settings.pm` depend on `Slim`, so they are checked on the server in Task 9.)

- [ ] **Step 2: Run, expected FAIL**

- [ ] **Step 3: Implement**

`cli` uses `setStatusProcessing` and `setStatusDone`. `$run` uses `Slim::Control::Request` with `callbackParameters` for asynchronous commands. `set_timer` uses `Slim::Utils::Timers::setTimer`. Source commands are not run without a `client` when the command is `globalsearch`. The settings page changes only `sourceOrder`.

- [ ] **Step 4: Run, expected PASS**

- [ ] **Step 5: Commit**

```bash
git add Lyrion-MaterialSkin/src/UnifiedMusic Lyrion-MaterialSkin/tests/perl
git commit -m "F1: Lyrion plugin wrapper and source order"
```

---

### Task 8: Fork changes

**Files (in the `src/lms-material` repo):**
- Create: `MaterialSkin/HTML/material/html/js/unified-search.js`
- Modify: `MaterialSkin/HTML/material/html/js/search-field.js` (`buildSearchResp`, sending the query around line 196, handling the answer around line 240), the script list where `search-field.js` is named, `MaterialSkin/install.xml`, `ChangeLog`
- Test: `Lyrion-MaterialSkin/tests/js/unified-search.test.js`

**Interfaces:**
- Uses: the CLI from Task 7.
- Produces: `unifiedToBrowseItems(resp, options)->{items, missingNote}` and `playCommandFor(version)->[command...]`.

- [ ] **Step 1: Write the tests (`node --test`)**

```js
test('a group gives the version count and icons', () => {
  const r = unifiedToBrowseItems({albums:[g(3,['local','qobuz','tidal'])],tracks:[],artists:[],works:[],playlists:[],missing:[]});
  assert.equal(r.items[1].versions.length, 3);
  assert.deepEqual(r.items[1].sources, ['local','qobuz','tidal']);
  assert.equal(r.missingNote, undefined);
});
test('missing source', () => {
  assert.match(unifiedToBrowseItems(empty(['tidal'])).missingNote, /TIDAL/);
});
test('play commands', () => {
  assert.deepEqual(playCommandFor({play:{track_id:5}}), ['playlistcontrol','cmd:load','track_id:5']);
  assert.deepEqual(playCommandFor({play:{album_id:7}}), ['playlistcontrol','cmd:load','album_id:7']);
  assert.deepEqual(playCommandFor({play:{url:'qobuz://1.flac'}}), ['playlist','play','qobuz://1.flac']);
  assert.deepEqual(playCommandFor({play:{item_id:'a.1'}}), ['globalsearch','playlist','play','item_id:a.1']);
});
```

Type titles are `header` items in `items`, so the first group is at index 1.

- [ ] **Step 2: Run, expected FAIL** (`node --test Lyrion-MaterialSkin/tests/js/`)

- [ ] **Step 3: Implement `unified-search.js`** (no dependency on Vue, conditional export for Node)

- [ ] **Step 4: Hook up `search-field.js`**

When `can unifiedmusic search` returns 1, one command is sent with the player ID and the existing `seachReqId`. Otherwise the existing flow stays. The versions page uses the existing browse list view; the emblem is given through `extid` (`qobuz:...`, `tidal:...`); for local, with no emblem in this phase, the source is written in the subtitle.

- [ ] **Step 5: Set version `900.6.4.14` in `install.xml`** and add a `ChangeLog` entry, without removing the existing authorship data.

- [ ] **Step 6: Run the tests and the build**

Expected: `node --test` PASS; `mkrel.py` produces a ZIP, and `grep unifiedToBrowseItems` finds the function in `material.min.js`.

- [ ] **Step 7: Commit in the fork repo**

```bash
git add -A
git commit -m "Unified search through the UnifiedMusic plugin"
```

Commit the tests in the outer repo separately.

---

### Task 9: Installation and verification on the server

**Files:**
- Create: `Lyrion-MaterialSkin/tools/install-f1.sh`, `Lyrion-MaterialSkin/tools/rollback-f1.sh`, `Lyrion-MaterialSkin/docs/INSTALL-F1.md`

**Interfaces:** Uses: the paths from Task 0, the ZIP from Task 8, the plugin from Task 7.

- [ ] **Step 1: Write the scripts**

`install-f1.sh`: archives `MaterialSkin` to `/var/lib/squeezeboxserver/backup-f1-<date>.tar.gz`, copies the plugin and the fork, sets the owner `squeezeboxserver:nogroup`, restarts `lyrionmusicserver`. `rollback-f1.sh`: restores the archive, removes `UnifiedMusic`, restarts the service. Both stop at the first error. The commands restart the server, which interrupts playback.

- [ ] **Step 2: Announce the change and ask for consent**

Show the user what changes, the effect of the restart and the restore command. **Do not continue without consent.**

- [ ] **Step 3: The user runs the installation**

Expected: `systemctl is-active lyrionmusicserver` is `active`; the log has no `UnifiedMusic` errors; `can unifiedmusic search ?` returns 1.

- [ ] **Step 4: Check the command**

Queries: "Kind of Blue", "So What", a term without local results, "Đorđe", a Cyrillic term, a term with `:` and `/` (e.g. "AC/DC: Live"), without a player. Measure the total time.
Expected: the shape from the specification; "Kind of Blue" has a group with the sources `local`, `qobuz`, `tidal`; "So What" is at the top of the tracks; without a player, `missing` contains both services.

- [ ] **Step 5: Check in the browser**

In Material: group row, number of versions, icons, a click opens the versions, "play" plays the first version (with consent, on a player the user picks), changing the source order changes the first version.

- [ ] **Step 6: Regression and simulation**

The SR11 and the other players are connected; the plugin list has the other plugins. Simulation of a missing source: a temporarily short limit in the pref or a test on the server, with consent.

- [ ] **Step 7: Independent review and notes**

Write the results into `docs/research`, including what was not tested and the measured time.

- [ ] **Step 8: Commit**

```bash
git add Lyrion-MaterialSkin/tools Lyrion-MaterialSkin/docs
git commit -m "F1: installation, restore and verification results"
```
