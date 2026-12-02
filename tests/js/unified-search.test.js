'use strict';

const test = require('node:test');
const assert = require('node:assert');
const { unifiedToBrowseItems, unifiedVersionItems, playCommandFor, unifiedKeepCurrentSearch } = require('../../src/UnifiedMusic/HTML/EN/plugins/UnifiedMusic/material/unified-material.js');

function version(source, extra) {
    return Object.assign({ source: source, title: 'Kind of Blue', artist: 'Miles Davis', play: { item_id: 'x' } }, extra || {});
}
function group(count, sources) {
    const versions = [];
    for (let i = 0; i < count; ++i) {
        versions.push(version(sources[i % sources.length]));
    }
    return { title: 'Kind of Blue', artist: 'Miles Davis', sources: sources, versions: versions };
}
function empty(missing, albums) {
    return { albums: albums || [], tracks: [], artists: [], works: [], playlists: [], missing: missing || [] };
}

test('a group gives the version count and sources', () => {
    const r = unifiedToBrowseItems(empty([], [group(3, ['local', 'qobuz', 'tidal'])]));
    assert.strictEqual(r.items[0].header, true);
    assert.strictEqual(r.items[1].versions.length, 3);
    assert.deepStrictEqual(r.items[1].sources, ['local', 'qobuz', 'tidal']);
    assert.match(r.items[1].subtitle, /3 versions/);
    assert.strictEqual(r.items[1].unified, true);
    assert.strictEqual(r.missingNote, undefined);
});

test('one version uses the singular', () => {
    const r = unifiedToBrowseItems(empty([], [group(1, ['qobuz'])]));
    assert.match(r.items[1].subtitle, /1 version\b/);
});

test('empty types have no header', () => {
    assert.deepStrictEqual(unifiedToBrowseItems(empty()).items, []);
});

test('headers go in order and have a unique id', () => {
    const resp = empty([], [group(1, ['local'])]);
    resp.tracks = [group(2, ['qobuz'])];
    const items = unifiedToBrowseItems(resp).items;
    assert.deepStrictEqual(items.filter(i => i.header).map(i => i.title), ['Albums (1)', 'Tracks (1)']);
    assert.strictEqual(new Set(items.map(i => i.id)).size, items.length);
});

test('missing source', () => {
    assert.match(unifiedToBrowseItems(empty(['tidal'])).missingNote, /TIDAL/);
    assert.match(unifiedToBrowseItems(empty(['local', 'qobuz'])).missingNote, /Local, Qobuz/);
});

test('source icons in the subtitle through getEmblem', () => {
    const options = { emblemUrl: s => '/e/' + s, emblemBackground: () => '#123' };
    const r = unifiedToBrowseItems(empty([], [group(2, ['local', 'qobuz'])]), options);
    assert.match(r.items[1].subtitle, /src="\/e\/qobuz"/);
    assert.match(r.items[1].subtitle, /Local/);
});

test('text from tags is escaped', () => {
    const g = group(1, ['local']);
    g.title = '<b>A&B';
    g.artist = '<i>C';
    const row = unifiedToBrowseItems(empty([], [g])).items[1];
    assert.strictEqual(row.title, '&lt;b&gt;A&B');
    assert.match(row.subtitle, /&lt;i&gt;C/);
});

test('a long section is shortened, all items stay in allItems', () => {
    const groups = [];
    for (let i = 0; i < 5; ++i) {
        groups.push(group(1, ['qobuz']));
    }
    const resp = empty([], groups);
    resp.tracks = [group(1, ['local'])];
    const items = unifiedToBrowseItems(resp, { initialLimit: 2 }).items;
    assert.strictEqual(items[0].title, 'Albums (2 / 5)');
    assert.strictEqual(items[0].allItems.length, 5);
    assert.strictEqual(items[3].header, true);
    assert.strictEqual(items[3].title, 'Tracks (1)');
    assert.strictEqual(items[3].allItems, undefined);
    assert.strictEqual(items.length, 5);
});

test('the local source has a folder emblem', () => {
    const fs = require('node:fs');
    const path = require('node:path');
    assert.strictEqual(require('../../src/UnifiedMusic/HTML/EN/plugins/UnifiedMusic/material/unified-material.js').UNIFIED_LOCAL_EMBLEM.name, 'folder-local');
    assert.ok(fs.existsSync(path.join(__dirname, '../../src/UnifiedMusic/HTML/EN/plugins/UnifiedMusic/material/folder-local.svg')));
});

test('a version with an emblem has no source text', () => {
    const v = [version('local', { year: 1959 })];
    const withEmblem = unifiedVersionItems({ versions: v }, { getEmblem: () => ({ name: 'x' }) });
    assert.doesNotMatch(withEmblem[0].subtitle, /Local/);
    assert.match(unifiedVersionItems({ versions: v })[0].subtitle, /Local/);
});

test('a group and a version without a cover get a generic image', () => {
    const g = group(1, ['local']);
    const opt = { defaultImage: '/default' };
    assert.strictEqual(unifiedToBrowseItems(empty([], [g]), opt).items[1].image, '/default');
    assert.strictEqual(unifiedVersionItems(g, opt)[0].image, '/default');
});

test('the same term does not cancel a search in progress', () => {
    assert.strictEqual(unifiedKeepCurrentSearch('Kind of Blue', 'Kind of Blue', true), true);
    assert.strictEqual(unifiedKeepCurrentSearch('  Kind   of Blue ', 'Kind of Blue', true), true);
});

test('a new term or a finished search goes ahead', () => {
    assert.strictEqual(unifiedKeepCurrentSearch('Kind', 'Kind of Blue', true), false);
    assert.strictEqual(unifiedKeepCurrentSearch('Kind of Blue', 'Kind of Blue', false), false);
    assert.strictEqual(unifiedKeepCurrentSearch(undefined, 'Kind of Blue', true), false);
});

test('play commands', () => {
    assert.deepStrictEqual(playCommandFor({ play: { track_id: 5 } }), ['playlistcontrol', 'cmd:load', 'track_id:5']);
    assert.deepStrictEqual(playCommandFor({ play: { album_id: 7 } }), ['playlistcontrol', 'cmd:load', 'album_id:7']);
    assert.deepStrictEqual(playCommandFor({ play: { playlist_id: 9 } }), ['playlistcontrol', 'cmd:load', 'playlist_id:9']);
    assert.deepStrictEqual(playCommandFor({ play: { work_id: 3 } }), ['playlistcontrol', 'cmd:load', 'work_id:3']);
    assert.deepStrictEqual(playCommandFor({ play: { url: 'qobuz://1.flac' } }), ['playlist', 'play', 'qobuz://1.flac']);
    assert.deepStrictEqual(playCommandFor({ play: { item_id: 'a.1' } }), ['globalsearch', 'playlist', 'play', 'item_id:a.1']);
});

test('versions have a source, year and format', () => {
    const items = unifiedVersionItems({ versions: [
        version('local', { year: 1959, format: 'dsf', samplerate: 2822400, samplesize: 1, album: 'Box' }),
        version('qobuz', { year: 1997 }),
    ] });
    assert.strictEqual(items.length, 2);
    assert.match(items[0].subtitle, /Local/);
    assert.match(items[0].subtitle, /1959/);
    assert.match(items[0].subtitle, /DSF/);
    assert.match(items[0].subtitle, /Box/);
    assert.strictEqual(items[0].unifiedVersion.source, 'local');
    assert.match(items[1].subtitle, /Qobuz/);
    assert.notStrictEqual(items[0].id, items[1].id);
});

test('artist versions open the artist instead of playing', () => {
    const items = unifiedVersionItems({ kind: 'artist', versions: [
        { source: 'local', title: 'Miles Davis', play: { artist_id: 11 } },
        { source: 'tidal', title: 'Miles Davis', play: { item_id: 'z.1' } },
    ] });
    assert.strictEqual(items[0].unifiedVersion, undefined);
    assert.deepStrictEqual(items[0].command, ['albums']);
    assert.ok(items[0].params.includes('artist_id:11'));
    assert.deepStrictEqual(items[1].command, ['globalsearch', 'items']);
    assert.ok(items[1].params.includes('item_id:z.1'));
    assert.ok(items[1].params.includes('menu:1'));
});

test('an artist in the list carries the type for the versions page', () => {
    const resp = empty();
    resp.artists = [{ title: 'Miles Davis', sources: ['local'], versions: [{ source: 'local', title: 'Miles Davis', play: { artist_id: 1 } }] }];
    assert.strictEqual(unifiedToBrowseItems(resp).items[1].kind, 'artist');
});
