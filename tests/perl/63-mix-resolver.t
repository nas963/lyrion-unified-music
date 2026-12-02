use strict;
use warnings;
use utf8;
use Test::More;
use Plugins::UnifiedMusic::Mix::Resolver;

sub group {
	my ($title, $artist, @versions) = @_;
	return { title => $title, artist => $artist, sources => [map { $_->{source} } @versions], versions => \@versions };
}
sub v { my ($source, $url, %rest) = @_; return { source => $source, play => $url ? { url => $url } : { item_id => 'x' }, url => $url, %rest } }

sub resolver {
	my ($answers, $log) = @_;
	return Plugins::UnifiedMusic::Mix::Resolver->new(search => sub {
		my ($term, $cb) = @_;
		push @$log, $term;
		$cb->($answers->{$term} // { tracks => [], missing => [] });
	});
}

sub s1 { return { artist => $_[0], title => $_[1] } }

{
	my @log;
	my $r = resolver({
		'Miles Davis So What' => { tracks => [
			group('So What (Live)', 'Miles Davis', v('local', 'file:///a')),
			group('So What', 'Miles Davis', { source => 'qobuz', play => { item_id => 'i' } }, v('tidal', 'tidal://1.flc', album => 'KOB', image => '/i')),
		], missing => ['local'] },
	}, \@log);
	my @done;
	$r->resolve([s1('Miles Davis', 'So What'), s1('Nobody', 'Nothing')], 30, sub { push @done, $_[0] });
	is scalar @done, 1, 'done once';
	is_deeply $done[0], [{ title => 'So What', artist => 'Miles Davis', album => 'KOB', source => 'tidal', url => 'tidal://1.flc', image => '/i' }],
		'exact group, first version with a URL; no match is skipped';
	is_deeply \@log, ['Miles Davis So What', 'Nobody Nothing'], 'terms in order';
}

{
	my @log;
	my %answers = map { ("A T$_" => { tracks => [group("T$_", 'A', v('local', "file:///$_"))] }) } 1 .. 5;
	my @done;
	resolver(\%answers, \@log)->resolve([map { s1('A', "T$_") } 1 .. 5], 2, sub { push @done, $_[0] });
	is scalar @{ $done[0] }, 2, 'stops at the number of tracks';
	is scalar @log, 2, 'does not search further';
}

{
	my @log;
	my @done;
	resolver({ 'A T' => { tracks => [group('T', 'A', v('local', 'file:///t'))] } }, \@log)
		->resolve([s1('A', 'T'), s1('a', 't (Remastered)'), s1('A', 'T')], 10, sub { push @done, $_[0] });
	is scalar @{ $done[0] }, 1, 'duplicate suggestions give one track';
	is scalar @log, 1, 'a duplicate is not searched again';
}

{
	my (@deferred, @done);
	my %answers = map { ("A T$_" => { tracks => [] }) } 1 .. 3;
	my $r = Plugins::UnifiedMusic::Mix::Resolver->new(
		search => sub { $_[1]->($answers{ $_[0] }) },
		defer  => sub { push @deferred, $_[0] },
	);
	$r->resolve([map { s1('A', "T$_") } 1 .. 3], 10, sub { push @done, $_[0] });
	is scalar @done, 0, 'waits for the deferred step';
	(shift @deferred)->() while @deferred;
	is_deeply \@done, [[]], 'finishes through the deferred steps';
}

{
	my @log;
	my %answers = map {
		my ($artist, $title) = @$_;
		("$artist $title" => { tracks => [group($title, $artist, v('local', "file:///$artist$title"))] })
	} (map({ ['Genesis', "G$_"] } 1 .. 4), ['Rush', 'R1'], ['Yes', 'Y1']);
	my @done;
	resolver(\%answers, \@log)->resolve(
		[(map { s1('Genesis', "G$_") } 1 .. 4), s1('Rush', 'R1'), s1('Yes', 'Y1')], 4, sub { push @done, $_[0] });
	is_deeply [map { $_->{title} } @{ $done[0] }], [qw(G1 G2 R1 Y1)], 'at most two tracks by the same artist';
	is_deeply \@log, ['Genesis G1', 'Genesis G2', 'Rush R1', 'Yes Y1'], 'the extra artists are not searched without need';

	@done = ();
	resolver(\%answers, [])->resolve(
		[(map { s1('Genesis', "G$_") } 1 .. 4), s1('Rush', 'R1')], 5, sub { push @done, $_[0] });
	is_deeply [map { $_->{title} } @{ $done[0] }], [qw(G1 G2 R1 G3 G4)], 'the extra ones fill the list when there are no others';
}

{
	my @done;
	resolver({}, [])->resolve([], 10, sub { push @done, $_[0] });
	is_deeply \@done, [[]], 'empty list';
}

{
	my $key = Plugins::UnifiedMusic::Normalize::track_key('Mike Oldfield', 'Tubular Bells');
	my $match = sub {
		return Plugins::UnifiedMusic::Mix::Resolver::match_track({ tracks => [group('Tubular Bells (1973)', 'Mike Oldfield', @_)] }, $key);
	};
	is $match->(v('local', 'file:///cd', duration => 2677)), undef, 'a whole album in one file is skipped';
	is $match->(v('local', 'file:///cd', duration => 2677), v('local', 'file:///t', duration => 280))->{url}, 'file:///t', 'the shorter version is taken';
	is $match->(v('local', 'file:///l', duration => 1713))->{url}, 'file:///l', 'a long track stays';
	is $match->(v('local', 'file:///l', duration => 1800))->{url}, 'file:///l', 'exactly at the limit stays';
	is $match->(v('qobuz', 'qobuz://1.flac'))->{url}, 'qobuz://1.flac', 'an unknown duration does not exclude';
}

{
	my $find = sub {
		my ($artist, $title, @groups) = @_;
		my $t = Plugins::UnifiedMusic::Mix::Resolver::match_track({ tracks => \@groups }, Plugins::UnifiedMusic::Mix::Resolver::suggestion_key($artist, $title));
		return $t ? $t->{url} : undef;
	};
	my $g = sub { my ($title, $url, %rest) = @_; return group($title, 'M', v('local', $url, title => $title, %rest)) };

	for my $form ('TB (Part One)', 'TB {Part One}', 'TB - Part one', 'TB Part 1', 'TB, Pt. I', 'TB (Pt.1)', 'TB Pt 1', 'TB (Part One) [2009 Remaster]') {
		is $find->('M', 'TB', $g->($form, 'u')), 'u', "without a marker it finds: $form";
		is $find->('M', 'TB (Part 1)', $g->($form, 'u')), 'u', "same part: $form";
		is $find->('M', 'TB (Part 2)', $g->($form, 'u')), undef, "another part is not mixed in: $form";
	}
	is $find->('M', 'TB', $g->('TB Part Two', 'u2'), $g->('TB Part One', 'u1')), 'u1', 'the first part is chosen';
	is $find->('M', 'TB', $g->('TB Part Two', 'u2')), 'u2', 'without the first, the earliest';
	is $find->('M', 'TB', $g->('TB Part One', 'u1'), $g->('TB', 'u')), 'u', 'an exact title comes first';
	is $find->('M', 'TB', $g->('TB', 'cd', duration => 2677), $g->('TB Part One', 'u1', duration => 1531)), 'u1', 'the first part instead of the whole album';
	is $find->('M', 'TB', $g->('Part One', 'a', album => 'TB (25th Anniversary Edition)')), 'a', 'a part on the album of the same name';
	is $find->('M', 'TB (Pt. 2)', $g->('Part TWO', 'a', album => 'TB')), 'a', 'the wanted part on the album of the same name';
	is $find->('M', 'TB', $g->('Part One', 'a', album => 'TB II')), undef, 'another album is not taken';
	is $find->('M', 'TB', $g->('Part One', 'a')), undef, 'without an album it is not taken';
	is $find->('M', 'TB', $g->('TB Part One (Excerpt)', 'a')), undef, 'an excerpt is not taken';
	is $find->('M', 'TB', $g->('TB II Part One', 'a')), undef, 'another work is not taken';
	is $find->('X', 'TB', $g->('TB Part One', 'a')), undef, 'another artist is not taken';
	is $find->('M', 'Shine', $g->('Shine, Pts. 6-9', 'u6'), $g->('Shine (Parts I - V)', 'u1')), 'u1', 'range of parts';
	is $find->('M', 'Shine (Parts 1-5)', $g->('Shine, Pts. I-V', 'u')), 'u', 'same range, written differently';
	is $find->('M', 'Shine (Part 1)', $g->('Shine (Parts 1-5)', 'u')), undef, 'a part is not a range';
	is $find->('M', 'X', $g->('X Parti', 'u')), undef, 'Parti is not a part marker';

	is $find->('Jean-Michel Jarre', 'Oxygène (Part IV)', group('Oxygène, Part 4', 'Jean Michel Jarre', v('local', 'j'))), 'j', 'hyphen in the name';

	my (@log, @done);
	resolver({ 'M TB' => { tracks => [$g->('TB Part One', 'u1'), $g->('TB Part Two', 'u2')] } }, \@log)
		->resolve([s1('M', 'TB'), s1('M', 'TB (Pt. I)'), s1('M', 'TB, Part 2')], 10, sub { push @done, $_[0] });
	is_deeply [map { $_->{url} } @{ $done[0] }], ['u1', 'u2'], 'the same part does not go in twice';
	is $log[1], 'M TB', 'search without the part marker';
}

{
	my $key = Plugins::UnifiedMusic::Mix::Resolver::suggestion_key('Vangelis', 'Chariots of Fire');
	my $pick = sub {
		my ($minutes, @versions) = @_;
		my $t = Plugins::UnifiedMusic::Mix::Resolver::match_track({ tracks => [group('Chariots Of Fire', 'Vangelis', @versions)] }, $key, $minutes);
		return $t ? $t->{url} : undef;
	};
	my @cof = (v('local', 'suite', duration => 1239), v('local', 'theme', duration => 210));
	is $pick->(3.5, @cof), 'theme', 'the version closest to the given duration is chosen';
	is $pick->(20, @cof), 'suite', 'and the long one when that is wanted';
	is $pick->(undef, @cof), 'suite', 'without a duration the order stays';
	is $pick->(3.5, v('local', 'a', duration => 230), v('local', 'b', duration => 210)), 'a', 'within the tolerance the order stays';
	is $pick->(3.5, v('local', 'suite', duration => 1239), v('qobuz', 'q')), 'q', 'an unknown duration is better than a wrong one';
	is $pick->(3.5, v('local', 'suite', duration => 1239)), 'suite', 'the only version is taken anyway';

	my $tb = Plugins::UnifiedMusic::Mix::Resolver::suggestion_key('M', 'TB (Part One)');
	my $t = Plugins::UnifiedMusic::Mix::Resolver::match_track({ tracks => [
		group('TB (Part 1)', 'M', v('local', 'edit', duration => 299, title => 'TB (Part 1)')),
		group('TB Part One', 'M', v('local', 'full', duration => 1531, title => 'TB Part One')),
	] }, $tb, 25);
	is $t->{url}, 'full', 'the whole part instead of an excerpt';

	my (@done);
	resolver({ 'Vangelis Chariots of Fire' => { tracks => [group('Chariots Of Fire', 'Vangelis', @cof)] } }, [])
		->resolve([{ artist => 'Vangelis', title => 'Chariots of Fire', minutes => 3.5 }], 10, sub { push @done, $_[0] });
	is $done[0][0]{url}, 'theme', 'resolve passes the duration on';
}

{
	my %answers = (
		'A1 T1' => { tracks => [group('T1', 'A1', v('local', 'box1', album => 'Box'), v('local', 'lp1', album => 'LP 1'))] },
		'A1 T2' => { tracks => [group('T2', 'A1', v('local', 'box2', album => 'Box'))] },
		'B T'   => { tracks => [group('T', 'B', v('local', 'b', album => 'B LP'))] },
		'C T'   => { tracks => [group('T', 'C', v('local', 'c', album => 'Box'), v('local', 'c2', album => 'C LP'))] },
		'D T'   => { tracks => [group('T', 'D', v('tidal', 'd'))] },
		'E T'   => { tracks => [group('T', 'E', v('tidal', 'e'))] },
	);
	my @done;
	resolver(\%answers, [])->resolve([s1('A1', 'T1'), s1('A1', 'T2'), s1('B', 'T'), s1('C', 'T'), s1('D', 'T'), s1('E', 'T')], 5, sub { push @done, $_[0] });
	is_deeply [map { $_->{url} } @{ $done[0] }], [qw(box1 b c2 d e)], 'one track per album, another version from another album';

	@done = ();
	resolver(\%answers, [])->resolve([s1('A1', 'T1'), s1('A1', 'T2'), s1('B', 'T')], 3, sub { push @done, $_[0] });
	is_deeply [map { $_->{url} } @{ $done[0] }], [qw(box1 b box2)], 'the same album fills the list when there are no others';

	@done = ();
	resolver(\%answers, [])->resolve([s1('A1', 'T1'), s1('A1', 'T2')], 1, sub { push @done, $_[0] });
	is_deeply [map { $_->{url} } @{ $done[0] }], [qw(box1)], 'no fill when the list is full';
}

{
	# Real forms from the library: the artist is the composer, "Various" or another singer.
	my %answers = (
		'Catalani La Wally: Ebben? Ne andrò lontana' => { tracks => [
			group('Alfredo Catalani - Ebben? Ne andro Lontana (from La Wally)', 'Katherine Jenkins', v('local', 'jenkins', album => 'Living A Dream', duration => 236)),
			group('La Wally - Ebben? ne andrò lontana', 'Various Artists', v('local', 'callas', album => 'La Divina - Maria Callas (EMI 1992)', duration => 290)),
			group('Ebben? Ne andro lontana', 'Catalani', v('local', 'cello', album => 'Cello Adagios - CD 1', duration => 186)),
		] },
		'Puccini Gianni Schicchi: O mio babbino caro' => { tracks => [
			group('PUCCINI: O MIO BABBINO CARO (Gianni Schicchi)', 'Various', v('local', 'various', album => 'Best Classics 100 CD3', duration => 129)),
			group('Giacomo Puccini:Gianni Schicchi-"O mio babbino caro"', 'Juliane Banse,Soprano', v('local', 'banse', album => 'Accuphase 3', duration => 138)),
		] },
		'Bellini Norma: Casta diva' => { tracks => [
			group('Casta diva', 'Various', v('local', 'wrong', album => 'Divas')),
			group('Norma: Mira, o Norma', 'Bellini', v('local', 'mira', album => 'Norma')),
		] },
	);
	my (@log, @done);
	resolver(\%answers, \@log)->resolve([
		{ artist => 'Maria Callas', title => 'La Wally: Ebben? Ne andrò lontana', composer => 'Alfredo Catalani', minutes => 4.8 },
		{ artist => 'Juliane Banse', title => 'Gianni Schicchi: O mio babbino caro', composer => 'Giacomo Puccini', minutes => 2.3 },
		{ artist => 'Maria Callas', title => 'Norma: Casta diva', composer => 'Vincenzo Bellini' },
	], 10, sub { push @done, $_[0] });
	is_deeply \@log, ['Catalani La Wally: Ebben? Ne andrò lontana', 'Puccini Gianni Schicchi: O mio babbino caro', 'Bellini Norma: Casta diva'],
		'classical is searched by composer and work';
	is_deeply [map { $_->{url} } @{ $done[0] }], [qw(callas banse)], 'classical: any performer, the wanted one first; without a composer there is no match';

	@done = ();
	my %puccini = map { ("Puccini W$_: Aria" => { tracks => [group("Puccini: W$_ - Aria", 'Various', v('local', "p$_", album => "P$_"))] }) } 1 .. 3;
	$puccini{'X T'} = { tracks => [group('T', 'X', v('local', 'x'))] };
	resolver(\%puccini, [])->resolve([(map { { artist => "Singer $_", title => "W$_: Aria", composer => 'Puccini' } } 1 .. 3), s1('X', 'T')], 3, sub { push @done, $_[0] });
	is_deeply [map { $_->{url} } @{ $done[0] }], [qw(p1 p2 x)], 'at most two works by the same composer while there are others';
}

done_testing;
