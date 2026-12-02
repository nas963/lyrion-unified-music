'use strict';

const test = require('node:test');
const assert = require('node:assert');
const bundle = '../../src/UnifiedMusic/HTML/EN/plugins/UnifiedMusic/material/unified-material.js';
const { importListToItems, importDetailToItems, importPlayCommand, importStatusText, importResultText } = require(bundle);

const options = { entryMenu: ['P', 'I', 'A', 'R'], removeMenu: ['R'], itemMenu: ['P', 'I', 'A'], defaultImage: '/d', getEmblem: s => ({ name: s }) };

test('the import list starts with the new import item', () => {
    const items = importListToItems({ imports: [
        { id: '1', name: 'Fusion & Co', date: '2026-11-13', found: 9, total: 10, tracks: 87, playlist_id: 5 },
        { id: '2', date: '2026-11-12', error: 'None of the 3 items were found.', found: 0, total: 3 },
    ] }, options);
    assert.strictEqual(items.length, 3);
    assert.ok(items[0].importNew);
    assert.strictEqual(items[1].importId, '1');
    assert.strictEqual(items[1].rawTitle, 'Fusion & Co');
    assert.match(items[1].subtitle, /9 of 10 found/);
    assert.match(items[1].subtitle, /87 tracks/);
    assert.deepStrictEqual(items[1].menu, ['P', 'I', 'A', 'R']);
    assert.match(items[2].subtitle, /None of the 3/);
    assert.deepStrictEqual(items[2].menu, ['R']);
    assert.strictEqual(items[2].rawTitle, 'Import 2026-11-12');
});

test('an import in progress shows on the first item', () => {
    assert.match(importListToItems({ imports: [], running: 1 }, options)[0].subtitle, /running/);
});

test('details: a found album, a track and an item that was not found', () => {
    const items = importDetailToItems({ import: { id: 'x' }, items: [
        { type: 'album', artist: 'Hiromi', title: 'Spark', artist_only: 1, found: { source: 'qobuz', title: 'Spark', artist: 'Hiromi', count: 9, image: '/i' } },
        { type: 'track', artist: 'Jackson Browne', title: 'Linda Paloma', found: { source: 'local', title: 'Linda Paloma', artist: 'Jackson Browne', album: 'The Pretender', count: 1 } },
        { type: 'track', artist: 'Nobody', title: 'Nothing', missing: 1 },
    ] }, options);
    assert.match(items[0].subtitle, /9 tracks/);
    assert.match(items[0].subtitle, /representative album/);
    assert.deepStrictEqual(items[0].emblem, { name: 'qobuz' });
    assert.strictEqual(items[0].importId, 'x');
    assert.strictEqual(items[0].importIndex, 0);
    assert.match(items[1].subtitle, /The Pretender/);
    assert.strictEqual(items[1].image, '/d');
    assert.ok(items[2].importMissing);
    assert.match(items[2].subtitle, /Not found/);
    assert.strictEqual(items[2].menu, undefined);
});

test('commands to play an import', () => {
    assert.deepStrictEqual(importPlayCommand('play', 'x'), ['unifiedmusic', 'import', 'play', 'cmd:play', 'id:x']);
    assert.deepStrictEqual(importPlayCommand('add', 'x', 0), ['unifiedmusic', 'import', 'play', 'cmd:add', 'id:x', 'item:0']);
});

test('progress and result text', () => {
    assert.match(importStatusText({ stage: 'reading' }), /AI/);
    assert.strictEqual(importStatusText({ stage: 'searching', done: 2, total: 10, current: 'Hiromi - Spark' }), 'Searching 3 / 10: Hiromi - Spark…');
    assert.match(importResultText({ name: 'Fusion', playlist_id: 3, found: 9, total: 10, tracks: 87 }), /Playlist "Fusion" created: 9 of 10 found, 87 tracks/);
    assert.strictEqual(importResultText({ error: 'No albums or tracks were recognised in the text.' }), 'No albums or tracks were recognised in the text.');
});

test('multi-line text is sent URI-encoded', () => {
    const { importRunCommandFor } = require(bundle);
    const command = importRunCommandFor('1. A - "B"\n2. Č: D');
    assert.deepStrictEqual(command.slice(0, 4), ['unifiedmusic', 'import', 'run', 'encoding:uri']);
    assert.ok(!/\n/.test(command[4]));
    assert.strictEqual(decodeURIComponent(command[4].slice(5)), '1. A - "B"\n2. Č: D');
    assert.strictEqual(command.length, 5);
});

test('second step: new or existing playlist', () => {
    const { importContinueCommand } = require(bundle);
    const created = importContinueCommand({ name: '  My   list: Č ' });
    assert.deepStrictEqual(created.slice(0, 4), ['unifiedmusic', 'import', 'continue', 'encoding:uri']);
    assert.strictEqual(decodeURIComponent(created[4].slice(5)), 'My list: Č');
    assert.strictEqual(created.length, 5);

    const appended = importContinueCommand({ id: 42, name: 'Jazz & Co' });
    assert.strictEqual(appended[4], 'playlist_id:42');
    assert.strictEqual(decodeURIComponent(appended[5].slice(14)), 'Jazz & Co');
});

test('review of the recognized items', () => {
    const { importReviewLines } = require(bundle);
    assert.deepStrictEqual(importReviewLines({ items: [
        { type: 'album', artist: 'Hiromi', title: 'Alive', artist_only: 1 },
        { type: 'album', artist: 'Miles Davis', title: 'Kind of Blue' },
        { type: 'track', artist: 'Peter Hurford', title: 'Organ Sonata No. 1', whole_work: 1 },
        { type: 'track', artist: 'Paul Simon', title: '50 Ways' },
    ] }), ['Album (representative): Hiromi - Alive', 'Album: Miles Davis - Kind of Blue', 'Work: Peter Hurford - Organ Sonata No. 1', 'Track: Paul Simon - 50 Ways']);
});

test('an append differs from a new playlist in the list', () => {
    const items = importListToItems({ imports: [
        { id: '1', name: 'Jazz', date: '2026-11-13', found: 1, total: 1, tracks: 7, playlist_id: 5, appended: 1 },
        { id: '2', name: 'Jazz', date: '2026-11-13', found: 3, total: 3, tracks: 24, playlist_id: 5 },
    ] }, options);
    assert.match(items[1].subtitle, /added to playlist/);
    assert.strictEqual(items[1].icon, 'playlist_add');
    assert.doesNotMatch(items[2].subtitle, /added/);
});

test('an appended playlist in the message', () => {
    assert.match(importResultText({ name: 'Jazz', playlist_id: 3, found: 2, total: 2, tracks: 5, appended: 1 }), /Playlist "Jazz" extended: 2 of 2 found/);
});

test('import list filter', () => {
    const { importFilterItems } = require(bundle);
    const items = importListToItems({ imports: [
        { id: '1', name: 'Fusion heroes', date: '2026-11-13', found: 9, total: 10, tracks: 87, playlist_id: 5, terms: 'Hiromi Alive Snarky Puppy Culcha Vulcha' },
        { id: '2', name: 'HiFi test', date: '2026-11-12', found: 10, total: 10, tracks: 14, playlist_id: 6, terms: 'Antonín Dvořák Đorđe Balašević' },
    ] }, options);
    assert.strictEqual(importFilterItems(items, '').length, 3);
    assert.deepStrictEqual(importFilterItems(items, 'fusion').map(i => i.id), ['import.new', 'import.entry.0']);
    assert.deepStrictEqual(importFilterItems(items, 'snarky  hiromi').map(i => i.importId), [undefined, '1']);
    assert.deepStrictEqual(importFilterItems(items, 'dvorak').map(i => i.importId), [undefined, '2']);
    assert.deepStrictEqual(importFilterItems(items, 'djordje').map(i => i.importId), [undefined, '2']);
    assert.deepStrictEqual(importFilterItems(items, '2026-11-12').map(i => i.importId), [undefined, '2']);
    assert.deepStrictEqual(importFilterItems(items, 'nothing').map(i => i.importId), [undefined]);
});

test('renaming an imported list', () => {
    const { importRenameCommand } = require(bundle);
    const command = importRenameCommand('17-1', '  Jazz  rock: Č ');
    assert.deepStrictEqual(command.slice(0, 5), ['unifiedmusic', 'import', 'rename', 'id:17-1', 'encoding:uri']);
    assert.strictEqual(decodeURIComponent(command[5].slice(5)), 'Jazz rock: Č');
});

test('classical: movements and another recording', () => {
    const items = importDetailToItems({ import: { id: 'x' }, items: [
        { type: 'track', artist: 'Howard Griffiths', title: 'Kol Nidrei', composer: 'Max Bruch', whole_work: 1,
          found: { source: 'qobuz', title: 'Kol Nidrei', artist: 'Max Bruch', count: 3, other_performer: 1 } },
    ] }, options);
    assert.match(items[0].subtitle, /3 movements/);
    assert.match(items[0].subtitle, /other recording \(wanted: Howard Griffiths\)/);
});
