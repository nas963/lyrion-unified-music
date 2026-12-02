# F1: Unified search (specification)

Status: design approved 2026-11-10, specification waiting for review.
Based on: `docs/HANDOFF-Lyrion-MaterialSkin.md`, `docs/research/2026-11-10-provera-sekcija-6.md`.

## 1. Goal
One search in Material Skin goes to the local library, Qobuz and TIDAL. The results are merged, and versions of the same album or track are grouped as in Roon. Nothing is dropped from the results.

Success means:
- "Kind of Blue" gives one album row with versions from every source that has it.
- The preferred source is first and plays with one click.
- An outage of one source does not break the search.

## 2. Out of scope
- F2 (daily playlists) and the rest of F3 (categories, AI, timer).
- Merging works and playlists across sources.
- ISRC or UPC grouping (the data is not available).
- Showing quality for Qobuz and TIDAL (the data is not available).
- Showing results source by source as they arrive.
- Localized names of service submenus.

## 3. Behavior
### 3.1 What is merged
| Type | Behavior |
|---|---|
| Albums | Grouped across all three sources. |
| Tracks | Grouped across all three sources. |
| Artists | Merged by name. A click leads to a choice of source. |
| Works, playlists | Stay separate per source. |

The new search replaces the existing search field in Material.

### 3.2 Group key
- Album: `normalized artist + normalized title`.
- Track: `normalized artist + normalized title`. The album is not part of the key, because TIDAL does not give it with the track.
- Artist: `normalized name`.

Normalization, in order:
1. Lower case, Unicode NFKD, diacritics removed. `đ` becomes `dj`. Cyrillic stays Cyrillic.
2. `&` becomes `and`. In the artist, everything from `feat.`, `ft.` or `featuring` on is dropped.
3. A segment in brackets (`()`, `[]`) or after ` - ` is removed if it is only a year or contains a word: `remaster`, `remastered`, `deluxe`, `legacy`, `expanded`, `anniversary`, `edition`, `bonus`, `reissue`.
4. A segment is **kept** if it contains `live`, even with a word from point 3. Everything else (e.g. `Radio Version`, `Mono`) also stays, so it is a separate group.
5. Punctuation is removed and spaces are reduced to one.

The original title is always kept and shown on the version.

### 3.3 Order of versions in a group
1. Source per setting (default: local, Qobuz, TIDAL).
2. Local versions: DSD (`dsf`, `dff`), then higher `samplerate`, then higher `samplesize`.
3. Versions from services: the order the service returned.

### 3.4 Order of groups
1. Normalized title equal to the normalized search.
2. Title starts with the search.
3. Everything else.

Within a level: the preferred source the group has, then title alphabetically.

### 3.5 Display
- Group row: title, artist, number of versions, source icons.
- A click on the row opens the list of versions from the answer already received, without a new query.
- The "play" button plays the first version.
- If a source is missing from the answer, a note says which source is missing.

## 4. Architecture
```text
src/UnifiedMusic/          Perl plugin (working name)
  Normalize.pm             group key; no dependency on Lyrion
  Grouper.pm               groups and order; no dependency on Lyrion
  Source/Local.pm          local JSON-RPC queries
  Source/Service.pm        globalsearch and text parsing
  Search.pm                parallel sources, limit, merging
  Plugin.pm                CLI command registration
  Settings.pm              source order
src/lms-material/          fork at tag 6.4.14, separate git repo, excluded from the outer one
```

Changes to the fork are limited to:
- `search-field.js`: a call to our command instead of today's separate ones.
- The group row display and the versions page.
- `install.xml`: version `900.6.4.14` (section 8).

Material's licenses and authorship (MIT, GPL-2.0) stay. The code of the Qobuz and TIDAL plugins is not copied; the services are reached only through their Lyrion commands.

## 5. Interface
Command (does not need a player, but passes it on if there is one):
```json
["unifiedmusic", "search", "term:<text>", "library_id:<id>"]
```

Answer:
```json
{
  "albums": [{
    "title": "Kind of Blue", "artist": "Miles Davis",
    "sources": ["local", "qobuz", "tidal"],
    "versions": [{
      "source": "local", "title": "Kind of Blue", "artist": "Miles Davis",
      "year": 1959, "image": "...",
      "format": "dsf", "samplerate": 2822400, "samplesize": 1,
      "play": { "album_id": 17581 }
    }]
  }],
  "tracks": [], "artists": [], "works": [], "playlists": [],
  "missing": ["tidal"]
}
```

The `play` field:
| Item | Content |
|---|---|
| Local track | `track_id` |
| Local album | `album_id` |
| Track from a service | `url` (`qobuz://...`, `tidal://...`) |
| TIDAL album | `url` (`tidal://album:<id>`) |
| Qobuz album | `item_id` from the same answer (Qobuz gives no stable URL in the answer) |

Fields a source does not give are left out. Empty results are empty lists.

## 6. Flow
1. The fork sends `unifiedmusic search`.
2. `Search` calls the sources in parallel.
   - Local: `artists`, `albums`, `tracks`, `works`, `playlists`, up to 500 per type.
   - Services: `globalsearch items` with `menu:1`, everything the service returns (Qobuz up to 200, TIDAL up to 100 per type).
3. `Source::Service` picks the service (`Qobuz`, `TIDAL`) and the submenu by its English name: Qobuz `Releases`, `Artists`, `Songs`; TIDAL `Albums`, `Artists`, `Songs`.
4. Parsing the `text` field:
   - Qobuz track: `title\nartist - album`
   - Qobuz album: `title\nartist (year)`
   - TIDAL track or album: `title\nartist`
   - The URL is read from `presetParams.favorites_url`.
5. `Grouper` builds the answer from section 5.

## 7. Errors
| Situation | Behavior |
|---|---|
| A source does not answer within 5 s | The source goes to `missing`, the rest is shown. |
| No player selected | Only local works, the services go to `missing`. |
| The service or submenu name is not found | The source goes to `missing`, with a log entry. |
| `text` cannot be split reliably | The item stays as a separate group with the whole text as its title. |
| Our command is not available | The fork falls back to Material's existing search. |

A newer query cancels an older one, through the existing `seachReqId` mechanism. Calls the server was found to reject (`trackinfo` with a service URL outside the queue, `libraries getid` without a player) are not used.

## 8. Installation
- The fork is built with Material's `mkrel.py` script (needs Java, present on the PC).
- Automatic plugin updates are on. The fork therefore gets version `900.6.4.14`. Before installing, the Lyrion code is checked to confirm this prevents replacement. If it does not, the installation stops and the user decides on a solution.
- Before the change, the current `MaterialSkin` folder is archived.
- `tools\` holds the install and restore scripts. The user runs them, because they need `sudo`.
- Every change on the server is announced before it runs and needs consent.
- Keys and passwords do not go to git.

## 9. Testing
| Level | Method |
|---|---|
| `Normalize`, `Grouper` | TDD, with fixture data from real answers; run over `ssh lyrion` in a user folder, outside the live plugin |
| Probes before writing the plugin (idle player, with consent) | playing `qobuz://` and `tidal://` URLs; opening and playing a Qobuz album through `item_id` |
| Fork build | `mkrel.py` produces a working package on the PC |
| On the server, after installation | "Kind of Blue", "So What", a term without local results, a term with Cyrillic and diacritics; simulation of a missing source |
| Regression | The SR11 and the other players work as before |

Search time is measured over the whole flow. About 2 s is expected, not yet measured.

## 10. Risks
- The services' text format is not a stable interface. A new plugin version can break the parsing; the result is worse merging or `missing`, not a crash.
- Grouping by name can wrongly merge different releases with the same name, or fail to merge e.g. `Miles Davis` and `Miles Davis Sextet`. The versions stay visible and selectable.
- A new Material version is merged into the fork by hand.
- If the probes from section 9 show that a service URL cannot be played, the playback flow changes before the plugin is written and the specification is extended.
