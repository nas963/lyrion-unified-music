use strict;
use warnings;
use utf8;
use Test::More;
use Plugins::UnifiedMusic::Grouper qw(group_items);

sub a { my ($source, $title) = @_; return { kind => 'album', source => $source, title => $title, artist => 'Miles Davis', play => {} } }
sub o { my ($source, $title) = @_; return { kind => 'other', source => $source, title => $title, play => {} } }
sub f { my ($format, $rate, $size) = @_; return { %{ a('local', 'X') }, format => $format, samplerate => $rate, samplesize => $size } }
sub mark { my ($item, $n) = @_; $item->{n} = $n; return $item }

my @order = qw(local qobuz tidal);

{
	my $g = group_items([a('tidal', 'Kind Of Blue (Legacy Edition)'), a('qobuz', 'Kind Of Blue'), a('local', 'Kind of Blue')], 'kind of blue', \@order);
	is scalar @$g, 1, 'versions are one group';
	is scalar @{ $g->[0]{versions} }, 3, 'nothing is lost';
	is_deeply $g->[0]{sources}, ['local', 'qobuz', 'tidal'], 'sources per setting';
	is $g->[0]{title}, 'Kind of Blue', 'title from the first version';
	is $g->[0]{artist}, 'Miles Davis', 'artist from the first version';
	ok !exists $g->[0]{versions}[0]{kind}, 'kind is not returned';
}

is scalar @{ group_items([a('local', 'X'), a('local', 'X (Live)')], 'x', \@order) }, 2, 'Live is a separate group';

{
	my $v = group_items([f('flc', 44100, 16), f('flc', 96000, 24), f('flc', 96000, 16), f('dsf', 2822400, 1)], 'x', \@order)->[0]{versions};
	is_deeply [map { "$_->{format}/$_->{samplerate}/$_->{samplesize}" } @$v],
		['dsf/2822400/1', 'flc/96000/24', 'flc/96000/16', 'flc/44100/16'], 'local quality';
}

{
	my $s = group_items([a('tidal', 'X'), mark(a('qobuz', 'X'), 1), mark(a('qobuz', 'X'), 2)], 'x', ['tidal', 'qobuz']);
	is $s->[0]{versions}[0]{source}, 'tidal', 'source per setting';
	is $s->[0]{versions}[1]{n}, 1, 'the service keeps its order';
	is $s->[0]{versions}[2]{n}, 2, 'the service keeps its order 2';
}

{
	my $r = group_items([a('qobuz', 'Say So What'), a('tidal', 'So What Now'), a('tidal', 'So What')], 'so what', \@order);
	is_deeply [map { $_->{title} } @$r], ['So What', 'So What Now', 'Say So What'], 'rank: exact, starts with, other';
}

{
	my $r = group_items([a('tidal', 'Blue'), a('qobuz', 'Blue Two'), a('local', 'Blue Three'), a('local', 'Blue Alpha')], 'zzz', \@order);
	is_deeply [map { $_->{title} } @$r], ['Blue Alpha', 'Blue Three', 'Blue Two', 'Blue'], 'within a level, source then title';
}

is scalar @{ group_items([o('local', 'P'), o('qobuz', 'P')], 'p', \@order) }, 2, 'other is not merged';
is_deeply group_items([], 'x', \@order), [], 'empty input';

done_testing;
