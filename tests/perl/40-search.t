use strict;
use warnings;
use utf8;
use Test::More;
use Plugins::UnifiedMusic::Search;

sub album { my ($source, $title) = @_; return { kind => 'album', source => $source, title => $title, artist => 'A', play => {} } }

package FakeSource {
	sub new { my ($class, %args) = @_; return bless { %args, calls => 0 }, $class }
	sub search {
		my ($self, $term, $ctx, $done) = @_;
		$self->{calls}++;
		$self->{done} = $done;
		$self->respond if $self->{immediate};
	}
	sub respond {
		my ($self) = @_;
		$self->{done}->({ items => $self->{items} || [], missing => $self->{missing} || [] });
	}
}

sub build {
	my (%sources) = @_;
	my %timer;
	my $search = Plugins::UnifiedMusic::Search->new(
		sources      => \%sources,
		source_order => [qw(local qobuz tidal)],
		set_timer    => sub { $timer{seconds} = $_[0]; $timer{cb} = $_[1]; return 'handle' },
		cancel_timer => sub { $timer{cancelled} = $_[0] },
		timeout      => 5,
	);
	return ($search, \%timer);
}

{
	my ($search, $timer) = build(
		local => FakeSource->new(immediate => 1, items => [album('local', 'X'), { kind => 'other', list => 'works', source => 'local', title => 'W', play => {} }]),
		qobuz => FakeSource->new(immediate => 1, items => [album('qobuz', 'X'), { kind => 'track', source => 'qobuz', title => 'T', artist => 'A', play => {} }]),
		tidal => FakeSource->new(immediate => 1, items => [{ kind => 'other', list => 'playlists', source => 'tidal', title => 'P', play => {} }, { kind => 'artist', source => 'tidal', title => 'A', play => {} }]),
	);
	my @out;
	$search->run('x', {}, sub { push @out, $_[0] });
	is scalar @out, 1, 'done once';
	is $timer->{seconds}, 5, 'limit 5 s';
	is $timer->{cancelled}, 'handle', 'timer cancelled';
	my $r = $out[0];
	is_deeply $r->{missing}, [], 'nothing missing';
	is scalar @{ $r->{albums} }, 1, 'albums merged';
	is scalar @{ $r->{albums}[0]{versions} }, 2, 'both versions';
	is scalar @{ $r->{tracks} }, 1, 'tracks';
	is scalar @{ $r->{artists} }, 1, 'artists';
	is scalar @{ $r->{works} }, 1, 'works';
	is scalar @{ $r->{playlists} }, 1, 'playlists';
	ok !exists $r->{works}[0]{versions}[0]{list}, 'list is not returned';
}

{
	my $silent = FakeSource->new(items => [album('tidal', 'Late')]);
	my ($search, $timer) = build(local => FakeSource->new(immediate => 1, items => [album('local', 'X')]), tidal => $silent);
	my @out;
	$search->run('x', {}, sub { push @out, $_[0] });
	is scalar @out, 0, 'waits for the slow source';
	$timer->{cb}->();
	is scalar @out, 1, 'the timer finishes';
	is_deeply $out[0]{missing}, ['tidal'], 'the slow source is missing';
	is scalar @{ $out[0]{albums} }, 1, 'the other results exist';

	$silent->respond;
	is scalar @out, 1, 'a late answer does not finish again';
	is scalar @{ $out[0]{albums} }, 1, 'a late answer does not change the result';
}

{
	my ($search) = build(
		qobuz => FakeSource->new(immediate => 1, missing => ['qobuz']),
		tidal => FakeSource->new(immediate => 1, missing => ['qobuz']),
	);
	my @out;
	$search->run('x', {}, sub { push @out, $_[0] });
	is_deeply $out[0]{missing}, ['qobuz'], 'missing is unique';
}

{
	*parse_source_order = \&Plugins::UnifiedMusic::Search::parse_source_order;
	is_deeply parse_source_order(undef), [qw(local qobuz tidal)], 'undef gives the default order';
	is_deeply parse_source_order(''), [qw(local qobuz tidal)], 'empty gives the default order';
	is_deeply parse_source_order('tidal,qobuz,local'), [qw(tidal qobuz local)], 'given order';
	is_deeply parse_source_order(' tidal , qobuz'), [qw(tidal qobuz local)], 'a left out source goes to the end';
	is_deeply parse_source_order('spotify,qobuz,qobuz'), [qw(qobuz local tidal)], 'unknown and duplicate are ignored';
}

{
	*order_for = \&Plugins::UnifiedMusic::Search::source_order_for_primary;
	*primary_from = \&Plugins::UnifiedMusic::Search::primary_from_order;
	is_deeply order_for('local'), [qw(local qobuz tidal)], 'primary local';
	is_deeply order_for('qobuz'), [qw(qobuz local tidal)], 'primary qobuz';
	is_deeply order_for('tidal'), [qw(tidal local qobuz)], 'primary tidal';
	is_deeply order_for('xyz'), [qw(local qobuz tidal)], 'unknown primary';
	is primary_from('tidal,qobuz,local'), 'tidal', 'order migration';
	is primary_from(undef), 'local', 'migration without a value';
}

for my $term ('', '   ') {
	my $source = FakeSource->new(immediate => 1);
	my ($search, $timer) = build(local => $source);
	my @out;
	$search->run($term, {}, sub { push @out, $_[0] });
	is $source->{calls}, 0, 'an empty search does not call the sources';
	is_deeply $out[0], { albums => [], tracks => [], artists => [], works => [], playlists => [], missing => [] }, 'empty answer';
	ok !$timer->{seconds}, 'an empty search without a timer';
}

{
	my %loaded = ('Plugins::TIDAL::Plugin' => 1);
	is_deeply Plugins::UnifiedMusic::Search::available_services(sub { $loaded{ $_[0] } }), ['tidal'], 'only loaded services';
	is_deeply Plugins::UnifiedMusic::Search::available_services(sub { 0 }), [], 'no services';

	my $names = sub { [map { "$_->{id}=$_->{name}" } @{ Plugins::UnifiedMusic::Search::source_options(@_) }] };
	is_deeply $names->(['tidal'], 'local'), ['local=Local', 'tidal=TIDAL'], 'offers local and the loaded ones';
	is_deeply $names->([], 'qobuz'), ['local=Local', 'qobuz=Qobuz (not installed)'], 'a saved choice stays visible';
	is_deeply $names->([qw(qobuz tidal)], undef), ['local=Local', 'qobuz=Qobuz', 'tidal=TIDAL'], 'all sources';
}

done_testing;
