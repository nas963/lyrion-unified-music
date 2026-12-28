# Unified Music for Lyrion: installation

The plugin adds to Material Skin a unified search across your local library, Qobuz and TIDAL, daily mixes suggested by AI, and playlists built from a text listing albums or songs (for example Gemini's summary of a YouTube video).

## Requirements
- Lyrion Music Server 9.0 or later (pure Perl, no system packages; tested on Debian/Ubuntu).
- Material Skin, installed from the Lyrion settings (Settings → Plugins).
- For Qobuz and TIDAL: their Lyrion plugins, signed in. They are optional; the plugin also works with the local library only.
- For daily mixes and list import: an API key for Anthropic (`claude-haiku-5-5`) or OpenAI (`gpt-6-luna`). Search works without it. The cost is small: one mix list (one category, one day) costs about 1 cent; a category that runs every night comes to about 30 cents a month.

## Install and update
In Lyrion, **Settings → Plugins**: add this repository at the bottom of the page, enable **Unified Music** and restart Lyrion. Then reload Material in your browser.

```
https://nas963.github.io/lyrion-unified-music/repo.xml
```

Lyrion then updates the plugin itself, like any other.

Alternatively, on a Debian/Ubuntu server with the `lyrionmusicserver` package, one command does the same (adds the repository, installs the plugin, restarts Lyrion and removes old manual installs up to 1.2.6):

```bash
curl -fsSL https://github.com/nas963/lyrion-unified-music/releases/latest/download/get.sh | sudo bash
```

Material Skin itself is not modified: Material 6.5.1 and newer loads the add-ons from the plugin; for an older version the plugin adds one block to its `custom.js`. If a new Material Skin version changes something the add-ons rely on, Material keeps working without the add-ons until a new release of this package is out.

## Setup
In Lyrion, open Settings → Plugins → **Unified Music** and enter:
- mix categories and their genres,
- your API key,
- the time for the nightly mix run.

Then save. The API key is stored on the server as plain text.

## Usage
- **Search:** the normal search in Material returns results from all sources at once.
- **Mixes:** **Your Daily Mixes** is on the home screen; each mix usually has at most two songs by the same artist and one per album, local recordings longer than 30 minutes are skipped, and among versions with the same title the one closest to the usual length is chosen. A genre entry that is a record label (for example ECM) means recordings released on that label. Earlier days are in the three-dot menu, under **Previous days**.
- **List import:** on the home screen open **Imported lists** → **Import list from text** and paste a text with a list (for example what Gemini writes for a YouTube video). AI recognises albums and songs; for an artist without a named album it picks a representative album. Before the search you see the recognised entries, can change the suggested name or pick an existing playlist to extend. Everything is searched in the source order from the settings. The same list shows what was found where, and what was not; extending a playlist adds to its existing entry. The three-dot menu renames a list together with its playlist, and the magnifier in the top bar filters the imported lists by name, artists and titles.

## Daily mixes: what you can set
Each category is a short description that the AI turns into a list of recordings, which are then looked up in your sources. Categories are flexible:
- **Genres** from your library (tick them in the list) or typed in, for example `Cool jazz`.
- **Record labels** work as genres, for example `ECM`: recordings released on that label.
- **"Like …"** asks for music similar to a recording, an artist or a style: `Like Frank Zappa`, `Like Casta diva, Norma, Bellini`. The suggestions keep the genre and form of the reference (an aria brings arias, not pop songs).
- **Classical music** is suggested by composer and work, and the version closest to the usual length is chosen.
- Every day a different **emphasis** and **decade** are mixed in within each category, so the same category does not repeat itself.

The **AI prompt** is a template you can edit in the settings (**Edit prompt**; **Default** restores the built-in one). It uses placeholders filled in for each category: `{count}`, `{category}`, `{genres}`, `{like}`, `{artists}`, `{emphasis}`, `{balance}`, `{decade}`. So you can ask for more obscure recordings, only live versions, a different balance between known and lesser-known artists, or anything else the model understands. An edited prompt stays as you saved it; the default one follows plugin updates.

## Uninstall

```bash
curl -fsSL https://github.com/nas963/lyrion-unified-music/releases/latest/download/get.sh | sudo bash -s uninstall
```

Removes the plugin and its block from `custom.js`. Mixes and settings stay on disk.

## Known issue
Some Qobuz hi-res tracks do not play through the Qobuz plugin on every player. If that happens, choose `FLAC 16 bits / 44.1 kHz` in the Qobuz plugin settings.

Material Skin is the work of Craig Drummond. Qobuz and TIDAL are used only through their existing Lyrion plugins.
