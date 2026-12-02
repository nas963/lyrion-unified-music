use strict;
use warnings;
use utf8;
use Test::More;
use Plugins::UnifiedMusic::Mix::Job;

package FakeStore {
	sub new { bless { saved => [], pruned => [] }, shift }
	sub save { my ($s, $m) = @_; push @{ $s->{saved} }, $m }
	sub prune { my ($s, @a) = @_; push @{ $s->{pruned} }, [@a] }
}
package FakeAdapter {
	sub new { my ($c, %a) = @_; bless { %a, calls => [] }, $c }
	sub suggest {
		my ($s, $req, $done) = @_;
		push @{ $s->{calls} }, $req;
		my $next = shift @{ $s->{script} };
		$done->($next // { error => 'no script', retryable => 0 });
	}
}
package FakeResolver {
	sub new { my ($c, %a) = @_; bless { %a }, $c }
	sub resolve {
		my ($s, $list, $count, $done) = @_;
		push @{ $s->{lists} }, [@$list];
		push @{ $s->{counts} }, $count;
		($s->{count}, $s->{list}) = ($count, [@$list]);
		$done->($s->{batches} ? shift(@{ $s->{batches} }) // [] : $s->{tracks});
	}
}
package main;

my $SUGGEST = { suggestions => [map { { artist => "A$_", title => 'T' } } 1 .. 60] };
my $TRACKS = [map { { title => 'T', artist => "A$_", source => 'local', url => "u$_" } } 1 .. 30];

sub run_job {
	my (%args) = @_;
	my $store = FakeStore->new;
	my $adapter = FakeAdapter->new(script => $args{script});
	my $resolver = FakeResolver->new(tracks => $args{tracks} // $TRACKS, batches => $args{batches});
	my (@done, @logged);
	Plugins::UnifiedMusic::Mix::Job::run({
		config   => { categories => $args{categories}, trackCount => 30, model => 'claude-haiku-5-5', anthropicKey => 'k' },
		adapter  => $adapter, resolver => $resolver, store => $store, rng => sub { 0 },
		date     => '2026-11-11', log => sub { push @logged, $_[0] },
	}, sub { push @done, $_[0] });
	return ($store, $adapter, $resolver, \@done, \@logged);
}

my @two = ({ name => 'Jazz', genres => ['Bebop'] }, { name => 'Rock', genres => ['Punk'] });

{
	my ($store, $adapter, $resolver, $done) = run_job(categories => \@two, script => [$SUGGEST, $SUGGEST]);
	is scalar @$done, 1, 'done once';
	is_deeply $done->[0], { ok => ['Jazz', 'Rock'], failed => [] }, 'both succeeded';
	is_deeply [map { $_->{category} } @{ $store->{saved} }], ['Jazz', 'Rock'], 'in order';
	is $store->{saved}[0]{date}, '2026-11-11', 'datum';
	is $store->{saved}[0]{model}, 'claude-haiku-5-5', 'model';
	is $adapter->{calls}[0]{api_key}, 'k', 'model key';
	is $adapter->{calls}[0]{effort}, 'high', 'mixes ask for more effort';
	is $resolver->{count}, 30, 'number of tracks';
	is_deeply $store->{pruned}, [['2026-11-11', 7]], 'old ones deleted';
}

{
	my ($store, $adapter, undef, $done) = run_job(categories => [$two[0]],
		script => [{ error => 'x', retryable => 1 }, $SUGGEST]);
	is scalar @{ $adapter->{calls} }, 2, 'a retryable error is retried once';
	is_deeply $done->[0]{ok}, ['Jazz'], 'success after the retry';
}

{
	my (undef, $adapter, undef, $done) = run_job(categories => [$two[0]],
		script => [{ error => 'x', retryable => 1 }, { error => 'y', retryable => 1 }]);
	is scalar @{ $adapter->{calls} }, 2, 'at most one retry';
	is $done->[0]{failed}[0]{name}, 'Jazz', 'failure';
}

{
	my ($store, $adapter, undef, $done, $logged) = run_job(categories => \@two,
		script => [{ error => 'nope', retryable => 0 }, $SUGGEST]);
	is scalar @{ $adapter->{calls} }, 2, 'a non-retryable error is not retried, the others continue';
	is_deeply [map { $_->{category} } @{ $store->{saved} }], ['Rock'], 'a failed one is not saved';
	is_deeply $done->[0]{failed}, [{ name => 'Jazz', error => 'nope' }], 'error per category';
	ok scalar @$logged, 'log entry';
}

{
	my ($store, $adapter, undef, $done) = run_job(categories => [{ %{ $two[0] }, active => 0 }, { %{ $two[1] }, active => 1 }], script => [$SUGGEST]);
	is scalar @{ $adapter->{calls} }, 1, 'an inactive category does not call the model';
	is_deeply $done->[0]{ok}, ['Rock'], 'only the active one';
	is_deeply [map { $_->{category} } @{ $store->{saved} }], ['Rock'], 'only the active one is saved';
}

{
	no warnings 'redefine';
	local *FakeStore::save = sub { my ($s, $m) = @_; die "disk\n" if $m->{category} eq 'Jazz'; push @{ $s->{saved} }, $m };
	my ($store, undef, undef, $done, $logged) = run_job(categories => \@two, script => [$SUGGEST, $SUGGEST]);
	is $done->[0]{failed}[0]{name}, 'Jazz', 'a failed save is a category failure';
	is_deeply $done->[0]{ok}, ['Rock'], 'the others continue after a failed save';
	ok scalar @$logged, 'failed save is logged';
}

{
	no warnings 'redefine';
	local *FakeStore::prune = sub { die "disk\n" };
	my (undef, undef, undef, $done) = run_job(categories => [$two[0]], script => [$SUGGEST]);
	is scalar @$done, 1, 'a failed delete does not stop the end of the job';
}

{
	my (undef, $adapter, undef, $done) = run_job(categories => [{ %{ $two[0] }, active => 0 }], script => []);
	is scalar @{ $adapter->{calls} }, 0, 'all inactive: no calls';
	is_deeply $done->[0], { ok => [], failed => [] }, 'all inactive: empty result';
}

{
	my ($store, undef, undef, $done) = run_job(categories => [$two[0]], script => [$SUGGEST], tracks => []);
	is scalar @{ $store->{saved} }, 0, 'zero tracks are not saved';
	is $done->[0]{failed}[0]{name}, 'Jazz', 'zero tracks is a failure';
}

{
	my $few = { suggestions => [map { { artist => "F$_", title => 'T' } } 1 .. 12] };
	my $more = { suggestions => [{ artist => 'F1', title => 'T' }, map { { artist => "G$_", title => 'T' } } 1 .. 20] };
	my $rest = { suggestions => [map { { artist => "H$_", title => 'T' } } 1 .. 40] };
	my ($store, $adapter, $resolver, $done, $logged) = run_job(categories => [$two[0]], script => [$few, $more, $rest]);
	is scalar @{ $adapter->{calls} }, 3, 'too few suggestions: two follow-ups';
	like $adapter->{calls}[1]{prompt}{user}, qr/do not repeat any of them: F1 - T; .*F12 - T\./, 'the follow-up lists those already suggested';
	like $adapter->{calls}[1]{prompt}{user}, qr/suggest 78 more/, 'the follow-up asks for the rest';
	is $adapter->{calls}[1]{prompt}{system}, $adapter->{calls}[0]{prompt}{system}, 'same system request';
	is scalar @{ $resolver->{list} }, 72, 'no duplicates from the follow-up';
	like $logged->[-1], qr/'Jazz': 72 suggestions \(2 extra rounds\), 30 tracks/, 'log of suggestion count and follow-ups';
}

{
	my $few = { suggestions => [map { { artist => "F$_", title => 'T' } } 1 .. 10] };
	my (undef, $adapter, $resolver, $done) = run_job(categories => [$two[0]], script => [$few, { error => 'x', retryable => 0 }]);
	is scalar @{ $adapter->{calls} }, 2, 'a failed follow-up is not retried';
	is scalar @{ $resolver->{list} }, 10, 'failed follow-up: work with what exists';
	is_deeply $done->[0]{ok}, ['Jazz'], 'a failed follow-up is not a category failure';
}

{
	my $few = { suggestions => [map { { artist => "F$_", title => 'T' } } 1 .. 10] };
	my (undef, $adapter) = run_job(categories => [$two[0]], script => [$few, $few]);
	is scalar @{ $adapter->{calls} }, 2, 'a follow-up without new suggestions is not repeated';
}

{
	*only = \&Plugins::UnifiedMusic::Mix::Job::classical_only;
	my @aria = map { { artist => "Singer $_", title => "Opera $_: Aria", composer => "Composer $_" } } 1 .. 28;
	my @pop = map { { artist => "Pop $_", title => "Song $_" } } 1 .. 20;
	my $drift = [@aria[0 .. 25], $pop[0], @aria[26, 27], @pop[1 .. 19]];
	is scalar @{ only($drift, 30) }, 28, 'classical at the start: popular music near the end is dropped';
	is scalar @{ only([@pop, @aria], 30) }, 48, 'a mixed list stays whole';
	is scalar @{ only([@aria[0 .. 5], @pop[0, 1]], 30) }, 8, 'too few suggestions to judge';
}

{
	my @songs = map { { title => 'T', artist => "S$_", source => 'local', url => "s$_" } } 1 .. 40;
	my $more = { suggestions => [{ artist => 'A1', title => 'T' }, map { { artist => "M$_", title => 'T' } } 1 .. 30] };
	my $last = { suggestions => [map { { artist => "L$_", title => 'T' } } 1 .. 30] };
	my ($store, $adapter, $resolver, $done, $logged) = run_job(categories => [$two[0]],
		script => [$SUGGEST, $more, $last], batches => [[@songs[0 .. 9]], [@songs[5 .. 19]], [@songs[20 .. 39]]]);
	is scalar @{ $adapter->{calls} }, 3, 'too few tracks: two suggestion follow-ups';
	like $adapter->{calls}[1]{prompt}{user}, qr/suggest 60 more/, 'the follow-up asks for three suggestions per missing track';
	is_deeply $resolver->{counts}, [30, 20, 10], 'only what is missing is searched';
	is scalar @{ $resolver->{lists}[1] }, 30, 'only the new suggestions are searched';
	is $resolver->{lists}[1][0]{artist}, 'M1', 'those already suggested are not repeated';
	my @saved = @{ $store->{saved}[0]{tracks} };
	is scalar @saved, 30, 'full mix';
	is_deeply [map { $_->{url} } @saved[0 .. 15]], [map { "s$_" } 1 .. 16], 'no duplicate tracks, in order';
	like $logged->[-1], qr/'Jazz': 120 suggestions \(2 extra rounds\), 30 tracks \(today: more "Bebop", 1950s\)$/, 'log with emphasis and decade';
}

{
	my $short = [map { { title => 'T', artist => "S$_", source => 'local', url => "s$_" } } 1 .. 5];
	my ($store, $adapter) = run_job(categories => [$two[0]], script => [$SUGGEST, $SUGGEST], batches => [$short]);
	is scalar @{ $adapter->{calls} }, 2, 'a follow-up without new suggestions finishes';
	is scalar @{ $store->{saved}[0]{tracks} }, 5, 'what was found is saved';
}

{
	my $short = [map { { title => 'T', artist => "S$_", source => 'local', url => "s$_" } } 1 .. 5];
	my $aria = { suggestions => [map { { artist => "Singer $_", title => "Opera $_: Aria", composer => "C$_" } } 1 .. 60] };
	my $mixed = { suggestions => [{ artist => 'Pop', title => 'Song' }, { artist => 'Singer X', title => 'Opera X: Aria', composer => 'CX' }] };
	my (undef, undef, $resolver) = run_job(categories => [$two[0]], script => [$aria, $mixed], batches => [$short, $short]);
	is_deeply [map { $_->{artist} } @{ $resolver->{lists}[1] }], ['Singer X'], 'classical: no popular music in the follow-up either';
}

done_testing;
