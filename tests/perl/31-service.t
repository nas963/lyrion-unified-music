use strict;
use warnings;
use utf8;
use Test::More;
use JSON::PP;
use Plugins::UnifiedMusic::Source::Service;

*parse_text = \&Plugins::UnifiedMusic::Source::Service::parse_text;

sub fixture {
	my ($name) = @_;
	open my $fh, '<:raw', "t/fixtures/$name.json" or die "$name: $!";
	local $/;
	return JSON::PP->new->utf8->decode(scalar <$fh>);
}

sub go_id {
	my ($menu, $text) = @_;
	my ($item) = grep { $_->{text} eq $text } @{ $menu->{item_loop} };
	return $item->{actions}{go}{params}{item_id};
}

sub fake_run {
	my (%opts) = @_;
	my $root = fixture('gs_root');
	my %map;
	for my $service (['Qobuz', 'qobuz', 'Releases'], ['TIDAL', 'tidal', 'Albums']) {
		my ($name, $key, $albums) = @$service;
		my $menu = fixture("${key}_root");
		$map{ go_id($root, $name) } = $menu;
		$map{ go_id($menu, $albums) } = fixture("${key}_albums");
		$map{ go_id($menu, 'Songs') } = fixture("${key}_tracks");
		$map{ go_id($menu, 'Artists') } = fixture("${key}_artists");
		$map{ go_id($menu, 'Playlists') } = fixture("${key}_playlists") unless $opts{no_playlists};
	}
	return sub {
		my ($client, $cmd, $cb) = @_;
		return $cb->(undef) if $opts{fail};
		my ($search) = grep { /^search:/ } @$cmd;
		return $cb->($root) if $search;
		my ($id) = map { /^item_id:(.*)/ ? $1 : () } @$cmd;
		return $cb->($map{$id});
	};
}

sub run_search {
	my ($service, $run, $ctx) = @_;
	my @calls;
	my @logged;
	my $source = Plugins::UnifiedMusic::Source::Service->new(service => $service, run => $run, log => sub { push @logged, $_[0] });
	$source->search('Kind of Blue', $ctx // { client => 'aa:bb' }, sub { push @calls, $_[0] });
	return (\@calls, \@logged);
}

sub by_title {
	my ($items, $kind, $title) = @_;
	my ($found) = grep { $_->{kind} eq $kind && $_->{title} eq $title } @$items;
	return $found;
}

is_deeply parse_text('qobuz', 'track', "So What\nMiles Davis - Kind Of Blue"),
	{ title => 'So What', artist => 'Miles Davis', album => 'Kind Of Blue' }, 'qobuz track';
is_deeply parse_text('qobuz', 'album', "Kind Of Blue\nMiles Davis (1959)"),
	{ title => 'Kind Of Blue', artist => 'Miles Davis', year => 1959 }, 'qobuz album';
is_deeply parse_text('qobuz', 'album', "Kind Of Blue\nMiles Davis"),
	{ title => 'Kind Of Blue', artist => 'Miles Davis' }, 'qobuz album without a year';
is_deeply parse_text('tidal', 'track', "Bitter Blue - Radio Version\nKind Of Blue"),
	{ title => 'Bitter Blue - Radio Version', artist => 'Kind Of Blue' }, 'tidal track';
is_deeply parse_text('tidal', 'album', "Kind Of Blue (Legacy Edition)\nMiles Davis"),
	{ title => 'Kind Of Blue (Legacy Edition)', artist => 'Miles Davis' }, 'tidal album';
is_deeply parse_text('qobuz', 'track', "T\nA - B - C"), { title => "T\nA - B - C" }, 'ambiguous text';
is_deeply parse_text('qobuz', 'track', 'Just a title'), { title => 'Just a title' }, 'one line';

{
	my ($calls) = run_search('qobuz', fake_run());
	is scalar @$calls, 1, 'qobuz: done once';
	is_deeply $calls->[0]{missing}, [], 'qobuz: nothing is missing';
	my $items = $calls->[0]{items};
	my $track = by_title($items, 'track', 'So What');
	is_deeply $track->{play}, { url => 'qobuz://13176083.flac' }, 'qobuz track has a url';
	is $track->{source}, 'qobuz', 'qobuz source';
	is $track->{album}, 'Kind Of Blue', 'qobuz album with the track';
	my $album = by_title($items, 'album', 'Kind Of Blue');
	ok $album->{play}{item_id}, 'qobuz album has an item_id';
	ok !$album->{play}{url}, 'qobuz album has no url';
	is $album->{year}, 1959, 'qobuz year';
	ok $album->{image}, 'qobuz image';
	my ($other) = grep { $_->{kind} eq 'other' } @$items;
	is $other->{list}, 'playlists', 'a playlist goes to the playlists list';
	ok grep({ $_->{kind} eq 'artist' } @$items), 'qobuz artists';
}

{
	my ($calls) = run_search('tidal', fake_run());
	is_deeply $calls->[0]{missing}, [], 'tidal: nothing is missing';
	my $album = by_title($calls->[0]{items}, 'album', 'Kind Of Blue (Legacy Edition)');
	is_deeply $album->{play}, { url => 'tidal://album:2178485' }, 'tidal album has a url';
	my $track = by_title($calls->[0]{items}, 'track', 'Bitter Blue - Radio Version');
	is_deeply $track->{play}, { url => 'tidal://169025.flc' }, 'tidal track has a url';
}

{
	my ($calls, $logged) = run_search('qobuz', fake_run(no_playlists => 1));
	is scalar @$calls, 1, 'failed submenu: done once';
	is_deeply $calls->[0]{missing}, ['qobuz'], 'failed submenu: missing';
	ok scalar @$logged, 'failed submenu: log entry';
	ok scalar @{ $calls->[0]{items} }, 'failed submenu: the other lists are kept';
}

{
	my $menu = fixture('qobuz_root');
	$menu->{item_loop} = [grep { $_->{text} ne 'Playlists' } @{ $menu->{item_loop} }];
	my $root = fixture('gs_root');
	my $albums_id = go_id($menu, 'Releases');
	my $run = sub {
		my ($client, $cmd, $cb) = @_;
		return $cb->($root) if grep { /^search:/ } @$cmd;
		my ($id) = map { /^item_id:(.*)/ ? $1 : () } @$cmd;
		return $cb->($menu) if $id eq go_id($root, 'Qobuz');
		return $cb->($id eq $albums_id ? fixture('qobuz_albums') : { item_loop => [] });
	};
	my ($calls, $logged) = run_search('qobuz', $run);
	is_deeply $calls->[0]{missing}, [], 'an empty category is not an outage';
	is scalar @$logged, 0, 'an empty category without a log entry';
	ok by_title($calls->[0]{items}, 'album', 'Kind Of Blue'), 'the other categories stay';
}

{
	# Qobuz flattens the menu when only one category has hits.
	my $root = fixture('gs_root');
	my $flat = fixture('qobuz_tracks');
	my $run = sub {
		my ($client, $cmd, $cb) = @_;
		return $cb->($root) if grep { /^search:/ } @$cmd;
		return $cb->($flat);
	};
	my ($calls) = run_search('qobuz', $run);
	is_deeply $calls->[0]{missing}, [], 'a flattened menu is not an outage';
	my $track = by_title($calls->[0]{items}, 'track', 'So What');
	is_deeply $track->{play}, { url => 'qobuz://13176083.flac' }, 'a flattened menu gives tracks';
}

{
	my $classify = \&Plugins::UnifiedMusic::Source::Service::classify_flat;
	is $classify->({ text => "A\nB (1999)", type => 'playlist' }), 'album', 'album with a year';
	is $classify->({ text => "List\nQobuz UK", type => 'playlist' }), 'other', 'playlist';
	is $classify->({ text => 'Miles', actions => { go => {} } }), 'artist', 'artist';
	is $classify->({ text => 'Empty', type => 'text' }), undef, 'text is skipped';
	is $classify->({ text => "T\nA - B", presetParams => { favorites_url => 'qobuz://1.flac' } }), 'track', 'track';
}

{
	my $menu = fixture('tidal_root');
	my $root = fixture('gs_root');
	my $run = sub {
		my ($client, $cmd, $cb) = @_;
		return $cb->($root) if grep { /^search:/ } @$cmd;
		my ($id) = map { /^item_id:(.*)/ ? $1 : () } @$cmd;
		return $cb->($menu) if $id eq go_id($root, 'TIDAL');
		return $cb->({ item_loop => [{ text => 'Empty', type => 'text', style => 'itemNoAction', action => 'none' }] });
	};
	my ($calls) = run_search('tidal', $run);
	is_deeply $calls->[0], { items => [], missing => [] }, 'the Empty message is not a result';
}

{
	my ($calls) = run_search('tidal', fake_run(fail => 1));
	is scalar @$calls, 1, 'error: done once';
	is_deeply $calls->[0], { items => [], missing => ['tidal'] }, 'error: missing';
}

{
	my $called = 0;
	my ($calls) = run_search('qobuz', sub { $called++ }, {});
	is_deeply $calls->[0], { items => [], missing => ['qobuz'] }, 'no player: missing';
	is $called, 0, 'no player: no call';
}

done_testing;
