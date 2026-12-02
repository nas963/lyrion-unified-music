use strict;
use warnings;
use utf8;
use Test::More;
use Plugins::UnifiedMusic::Normalize qw(title_key artist_key album_key track_key plain_key same_artist_key);

is title_key('Kind Of Blue (Legacy Edition)'), 'kind of blue', 'Legacy Edition';
is title_key('Kind of Blue (Remastered)'),     'kind of blue', 'Remastered';
is title_key('So What - Remastered 2009'),     'so what',      'suffix after a dash';
is title_key('Abbey Road [2019]'),             'abbey road',   'year in brackets';
is title_key('Album (Deluxe) [Bonus Tracks]'), 'album',        'several segments';
is title_key('Blues (Live Remastered)'),       'blues live remastered', 'Live stays';
is title_key('Bitter Blue - Radio Version'),   'bitter blue radio version', 'Radio Version stays';
is title_key('Song (Mono)'),                   'song mono', 'Mono stays';

is artist_key('Đorđe Balašević'),   'djordje balasevic', 'dj and diacritics';
is artist_key('Djordje Balasevic'), 'djordje balasevic', 'Latin without diacritics';
is artist_key('Đorđe') , artist_key('ĐORĐE'), 'capital Dj';
is artist_key('Ђорђе'), 'ђорђе', 'Cyrillic stays';
is artist_key('Чайковский'), 'чайковский', 'Cyrillic short i stays';
is artist_key('Simon & Garfunkel'),      'simon and garfunkel', 'ampersand';
is artist_key('Santana feat. Rob Thomas'), 'santana', 'feat.';
is artist_key('Santana ft. Rob Thomas'),   'santana', 'ft.';
is artist_key('Santana featuring Rob'),    'santana', 'featuring';

is album_key('Miles Davis', 'Kind of Blue'), album_key('MILES DAVIS', 'Kind Of Blue (Deluxe)'), 'album_key merges';
isnt album_key('A', 'B C'), album_key('A B', 'C'), 'key parts do not mix';
is track_key('Miles Davis', 'So What'), track_key('Miles Davis', 'So What - Remastered'), 'track_key merges';

isnt title_key('(Remastered)'), '', 'a title made only of a suffix is not empty';
isnt title_key('(Remastered)'), title_key('[Deluxe]'), 'nor with another suffix';
is plain_key('(Remastered)'), 'remastered', 'plain_key without removing segments';
is title_key(undef), '', 'undef is an empty key';

is title_key('÷'), '÷', 'a symbol title stays';
isnt title_key('÷'), title_key('×'), 'different symbols are not merged';
is title_key(' ÷ '), title_key('÷'), 'spaces around a symbol are removed';
is artist_key('!!!'), '!!!', 'a symbol artist stays';
isnt artist_key('+/-'), artist_key('***'), 'different symbol artists';

for my $pair (['Jean-Michel Jarre', 'Jean Michel Jarre'], ['AC/DC', 'AC-DC'], ['a-ha', 'aha'], ['Jay-Z', 'Jay Z']) {
	is same_artist_key($pair->[0]), same_artist_key($pair->[1]), "same artist: $pair->[0]";
	is track_key($pair->[0], 'T'), track_key($pair->[1], 'T'), "same track: $pair->[0]";
	is album_key($pair->[0], 'T'), album_key($pair->[1], 'T'), "same album: $pair->[0]";
}
isnt same_artist_key('Jean-Michel Jarre'), same_artist_key('Jean Jarre'), 'different artists stay different';

done_testing;
