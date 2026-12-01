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
	is scalar @$done, 1, 'done jednom';
	is_deeply $done->[0], { ok => ['Jazz', 'Rock'], failed => [] }, 'obe uspele';
	is_deeply [map { $_->{category} } @{ $store->{saved} }], ['Jazz', 'Rock'], 'redom';
	is $store->{saved}[0]{date}, '2026-11-11', 'datum';
	is $store->{saved}[0]{model}, 'claude-haiku-5-5', 'model';
	is $adapter->{calls}[0]{api_key}, 'k', 'kljuc modela';
	is $adapter->{calls}[0]{effort}, 'high', 'miksovi traze veci trud';
	is $resolver->{count}, 30, 'broj pesama';
	is_deeply $store->{pruned}, [['2026-11-11', 7]], 'brisanje starih';
}

{
	my ($store, $adapter, undef, $done) = run_job(categories => [$two[0]],
		script => [{ error => 'x', retryable => 1 }, $SUGGEST]);
	is scalar @{ $adapter->{calls} }, 2, 'ponovljiva greska ponavlja jednom';
	is_deeply $done->[0]{ok}, ['Jazz'], 'uspeh posle ponavljanja';
}

{
	my (undef, $adapter, undef, $done) = run_job(categories => [$two[0]],
		script => [{ error => 'x', retryable => 1 }, { error => 'y', retryable => 1 }]);
	is scalar @{ $adapter->{calls} }, 2, 'najvise jedno ponavljanje';
	is $done->[0]{failed}[0]{name}, 'Jazz', 'neuspeh';
}

{
	my ($store, $adapter, undef, $done, $logged) = run_job(categories => \@two,
		script => [{ error => 'nope', retryable => 0 }, $SUGGEST]);
	is scalar @{ $adapter->{calls} }, 2, 'neponovljiva greska bez ponavljanja, ostale nastavljaju';
	is_deeply [map { $_->{category} } @{ $store->{saved} }], ['Rock'], 'neuspela ne upisuje';
	is_deeply $done->[0]{failed}, [{ name => 'Jazz', error => 'nope' }], 'greska po kategoriji';
	ok scalar @$logged, 'zapis u log';
}

{
	my ($store, $adapter, undef, $done) = run_job(categories => [{ %{ $two[0] }, active => 0 }, { %{ $two[1] }, active => 1 }], script => [$SUGGEST]);
	is scalar @{ $adapter->{calls} }, 1, 'neaktivna kategorija ne zove model';
	is_deeply $done->[0]{ok}, ['Rock'], 'samo aktivna';
	is_deeply [map { $_->{category} } @{ $store->{saved} }], ['Rock'], 'samo aktivna se upisuje';
}

{
	no warnings 'redefine';
	local *FakeStore::save = sub { my ($s, $m) = @_; die "disk\n" if $m->{category} eq 'Jazz'; push @{ $s->{saved} }, $m };
	my ($store, undef, undef, $done, $logged) = run_job(categories => \@two, script => [$SUGGEST, $SUGGEST]);
	is $done->[0]{failed}[0]{name}, 'Jazz', 'neuspeo upis je neuspeh kategorije';
	is_deeply $done->[0]{ok}, ['Rock'], 'ostale nastavljaju posle neuspelog upisa';
	ok scalar @$logged, 'neuspeo upis u log';
}

{
	no warnings 'redefine';
	local *FakeStore::prune = sub { die "disk\n" };
	my (undef, undef, undef, $done) = run_job(categories => [$two[0]], script => [$SUGGEST]);
	is scalar @$done, 1, 'neuspelo brisanje ne zaustavlja kraj posla';
}

{
	my (undef, $adapter, undef, $done) = run_job(categories => [{ %{ $two[0] }, active => 0 }], script => []);
	is scalar @{ $adapter->{calls} }, 0, 'sve neaktivne: bez poziva';
	is_deeply $done->[0], { ok => [], failed => [] }, 'sve neaktivne: prazan ishod';
}

{
	my ($store, undef, undef, $done) = run_job(categories => [$two[0]], script => [$SUGGEST], tracks => []);
	is scalar @{ $store->{saved} }, 0, 'nula pesama ne upisuje';
	is $done->[0]{failed}[0]{name}, 'Jazz', 'nula pesama je neuspeh';
}

{
	my $few = { suggestions => [map { { artist => "F$_", title => 'T' } } 1 .. 12] };
	my $more = { suggestions => [{ artist => 'F1', title => 'T' }, map { { artist => "G$_", title => 'T' } } 1 .. 20] };
	my $rest = { suggestions => [map { { artist => "H$_", title => 'T' } } 1 .. 40] };
	my ($store, $adapter, $resolver, $done, $logged) = run_job(categories => [$two[0]], script => [$few, $more, $rest]);
	is scalar @{ $adapter->{calls} }, 3, 'premalo predloga: dve dopune';
	like $adapter->{calls}[1]{prompt}{user}, qr/do not repeat any of them: F1 - T; .*F12 - T\./, 'dopuna navodi vec predlozene';
	like $adapter->{calls}[1]{prompt}{user}, qr/suggest 78 more/, 'dopuna trazi ostatak';
	is $adapter->{calls}[1]{prompt}{system}, $adapter->{calls}[0]{prompt}{system}, 'isti sistemski zahtev';
	is scalar @{ $resolver->{list} }, 72, 'bez duplikata iz dopune';
	like $logged->[-1], qr/'Jazz': 72 suggestions \(2 extra rounds\), 30 tracks/, 'log broja predloga i dopuna';
}

{
	my $few = { suggestions => [map { { artist => "F$_", title => 'T' } } 1 .. 10] };
	my (undef, $adapter, $resolver, $done) = run_job(categories => [$two[0]], script => [$few, { error => 'x', retryable => 0 }]);
	is scalar @{ $adapter->{calls} }, 2, 'neuspela dopuna se ne ponavlja';
	is scalar @{ $resolver->{list} }, 10, 'neuspela dopuna: radi se sa onim sto postoji';
	is_deeply $done->[0]{ok}, ['Jazz'], 'neuspela dopuna nije neuspeh kategorije';
}

{
	my $few = { suggestions => [map { { artist => "F$_", title => 'T' } } 1 .. 10] };
	my (undef, $adapter) = run_job(categories => [$two[0]], script => [$few, $few]);
	is scalar @{ $adapter->{calls} }, 2, 'dopuna bez novih predloga se ne ponavlja';
}

{
	*only = \&Plugins::UnifiedMusic::Mix::Job::classical_only;
	my @aria = map { { artist => "Singer $_", title => "Opera $_: Aria", composer => "Composer $_" } } 1 .. 28;
	my @pop = map { { artist => "Pop $_", title => "Song $_" } } 1 .. 20;
	my $drift = [@aria[0 .. 25], $pop[0], @aria[26, 27], @pop[1 .. 19]];
	is scalar @{ only($drift, 30) }, 28, 'klasika na pocetku: zabavna pri kraju se odbacuje';
	is scalar @{ only([@pop, @aria], 30) }, 48, 'mesana lista ostaje cela';
	is scalar @{ only([@aria[0 .. 5], @pop[0, 1]], 30) }, 8, 'premalo predloga za procenu';
}

{
	my @songs = map { { title => 'T', artist => "S$_", source => 'local', url => "s$_" } } 1 .. 40;
	my $more = { suggestions => [{ artist => 'A1', title => 'T' }, map { { artist => "M$_", title => 'T' } } 1 .. 30] };
	my $last = { suggestions => [map { { artist => "L$_", title => 'T' } } 1 .. 30] };
	my ($store, $adapter, $resolver, $done, $logged) = run_job(categories => [$two[0]],
		script => [$SUGGEST, $more, $last], batches => [[@songs[0 .. 9]], [@songs[5 .. 19]], [@songs[20 .. 39]]]);
	is scalar @{ $adapter->{calls} }, 3, 'premalo pesama: dve dopune predloga';
	like $adapter->{calls}[1]{prompt}{user}, qr/suggest 60 more/, 'dopuna trazi tri predloga po pesmi koja nedostaje';
	is_deeply $resolver->{counts}, [30, 20, 10], 'trazi se samo ono sto nedostaje';
	is scalar @{ $resolver->{lists}[1] }, 30, 'pretrazuju se samo novi predlozi';
	is $resolver->{lists}[1][0]{artist}, 'M1', 'vec predlozeni se ne ponavljaju';
	my @saved = @{ $store->{saved}[0]{tracks} };
	is scalar @saved, 30, 'pun miks';
	is_deeply [map { $_->{url} } @saved[0 .. 15]], [map { "s$_" } 1 .. 16], 'bez dvostrukih pesama, redom';
	like $logged->[-1], qr/'Jazz': 120 suggestions \(2 extra rounds\), 30 tracks \(today: more "Bebop", 1950s\)$/, 'log sa naglaskom i decenijom';
}

{
	my $short = [map { { title => 'T', artist => "S$_", source => 'local', url => "s$_" } } 1 .. 5];
	my ($store, $adapter) = run_job(categories => [$two[0]], script => [$SUGGEST, $SUGGEST], batches => [$short]);
	is scalar @{ $adapter->{calls} }, 2, 'dopuna bez novih predloga zavrsava';
	is scalar @{ $store->{saved}[0]{tracks} }, 5, 'upisuje se ono sto je nadjeno';
}

{
	my $short = [map { { title => 'T', artist => "S$_", source => 'local', url => "s$_" } } 1 .. 5];
	my $aria = { suggestions => [map { { artist => "Singer $_", title => "Opera $_: Aria", composer => "C$_" } } 1 .. 60] };
	my $mixed = { suggestions => [{ artist => 'Pop', title => 'Song' }, { artist => 'Singer X', title => 'Opera X: Aria', composer => 'CX' }] };
	my (undef, undef, $resolver) = run_job(categories => [$two[0]], script => [$aria, $mixed], batches => [$short, $short]);
	is_deeply [map { $_->{artist} } @{ $resolver->{lists}[1] }], ['Singer X'], 'klasika: i u dopuni bez zabavne muzike';
}

done_testing;
