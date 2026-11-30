# Unified Music for Lyrion

Unified search across your local library, Qobuz and TIDAL, daily AI mixes, and playlists imported from text lists (for example Gemini summaries of YouTube videos), for Lyrion Music Server and the standard Material Skin.

**Discussion and support:** [Lyrion forum thread](https://forums.lyrion.org/forum/user-forums/3rd-party-software/1844539-announce-unified-music-one-search-for-local-qobuz-and-tidal-plus-daily-ai-mixes) · Bug reports: [GitHub issues](https://github.com/nas963/lyrion-unified-music/issues)

## Unified search

The normal search in Material returns one list for all sources. The same album or track from several sources becomes one entry with "N versions", and the small emblem on each version shows where it comes from: a folder for a local file, the Qobuz or TIDAL logo for streams. Versions are ordered by the source you prefer.

![One search result with versions from the local library, Qobuz and TIDAL](docs/screenshots/um-search.png)

![The three versions of an album, each with its source](docs/screenshots/um-versions.png)

## Daily mixes

Every night the plugin asks an AI model for recordings that fit each of your categories and finds them in your sources, local files first or whichever source you prefer. Categories are flexible: library genres, record labels (`ECM`), or "Like ..." entries that ask for music similar to a recording, an artist or a style (`Like Frank Zappa`, `Like Casta diva, Norma, Bellini`). The AI prompt is a template you can edit in the settings to suit your taste.

![Your Daily Mixes: one mix per category](docs/screenshots/um-categories.png)

![A mix with tracks from local files, Qobuz and TIDAL](docs/screenshots/um-mix.png)

*Covers blurred in the screenshots for copyright reasons; the source emblems are the plugin's. Album in the search: Nine Inch Nails – Ghosts I–IV (CC BY-NC-SA 3.0).*

Mixes and list import need an API key for Anthropic or OpenAI; search works without one. One mix list costs about 1 cent, so a category that runs every night comes to about 30 cents a month.

## Install

In Lyrion, **Settings > Plugins**, add this repository at the bottom of the page, enable **Unified Music** and restart Lyrion:

```
https://nas963.github.io/lyrion-unified-music/repo.xml
```

Lyrion then updates the plugin itself, like any other. Full guide with requirements, setup, mix options and removal: [English](packaging/README.en.md), [Serbian](packaging/README.md).

## Repository

- `src/UnifiedMusic`: Lyrion plugin, including the add-on script for Material Skin.
- `packaging`: install scripts and user guides.
- `tests`: Perl and Node tests.
- `docs`: specifications, plans and screenshots.

## License

MIT, see `LICENSE`. The add-on script works with the unmodified
[Material Skin](https://github.com/CDrummond/lms-material) by Craig Drummond (MIT).
