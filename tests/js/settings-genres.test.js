'use strict';

const test = require('node:test');
const assert = require('node:assert');
const { filterGenres, parseGenres, serializeGenres, toggleGenre } = require('../../src/UnifiedMusic/HTML/EN/plugins/UnifiedMusic/settings/genres.js');

const all = ['Art Rock', 'Bebop', 'Progressive Rock', 'Prog Metal', 'Rock, Pop', 'Žurka'];

test('the filter finds part of a name ignoring case and diacritics', () => {
    assert.deepStrictEqual(filterGenres(all, 'PROG', 50), ['Progressive Rock', 'Prog Metal']);
    assert.deepStrictEqual(filterGenres(all, 'zurka', 50), ['Žurka']);
    assert.deepStrictEqual(filterGenres(all, 'rock', 50), ['Art Rock', 'Progressive Rock', 'Rock, Pop']);
});

test('empty input shows everything up to the limit', () => {
    assert.deepStrictEqual(filterGenres(all, '', 2), ['Art Rock', 'Bebop']);
});

test('spaces around the term are ignored', () => {
    assert.deepStrictEqual(filterGenres(all, '  bebop ', 50), ['Bebop']);
});

test('the genre list keeps a comma in the name', () => {
    const list = ['Rock, Pop', 'Bebop'];
    assert.deepStrictEqual(parseGenres(serializeGenres(list)), list);
});

test('one genre with commas stays one', () => {
    assert.deepStrictEqual(parseGenres('Folk, World, & Country'), ['Folk, World, & Country']);
    assert.deepStrictEqual(parseGenres(''), []);
});

test('selecting adds and removes a genre without duplicates', () => {
    assert.deepStrictEqual(toggleGenre(['A'], 'B'), ['A', 'B']);
    assert.deepStrictEqual(toggleGenre(['A', 'B'], 'A'), ['B']);
    assert.deepStrictEqual(toggleGenre(['Bebop'], ' bebop '), []);
    assert.deepStrictEqual(toggleGenre(['A'], '   '), ['A']);
});
