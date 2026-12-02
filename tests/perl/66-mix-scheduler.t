use strict;
use warnings;
use utf8;
use Test::More;
use Plugins::UnifiedMusic::Mix::Scheduler;

sub setup {
	my (%o) = @_;
	my %s = (
		now => { date => $o{date} // '2026-11-11', hhmm => $o{hhmm} // '03:59' },
		last => $o{last} // '2026-11-10', runs => 0, timers => [], cancelled => 0,
		player => $o{player} // 1, runTime => '04:00', hold => $o{hold},
	);
	$s{obj} = Plugins::UnifiedMusic::Mix::Scheduler->new(
		now => sub { $s{now} },
		set_timer => sub { push @{ $s{timers} }, { seconds => $_[0], cb => $_[1] }; return scalar @{ $s{timers} } },
		cancel_timer => sub { $s{cancelled}++ },
		run_job => sub { $s{runs}++; my $cb = shift; if ($s{hold}) { $s{pending} = $cb } else { $cb->({ ok => [], failed => [] }) } },
		has_player => sub { $s{player} },
		last_run => sub { $s{last} },
		set_last_run => sub { $s{last} = $_[0] },
		config => sub { { runTime => $s{runTime} } },
	);
	return \%s;
}

sub fire { my ($s) = @_; my $t = pop @{ $s->{timers} }; $t->{cb}->() }

{
	my $s = setup(hhmm => '03:59');
	$s->{obj}->start;
	is $s->{runs}, 0, 'does not start before the time';
	is $s->{timers}[-1]{seconds}, 60, 'planned in a minute';
	$s->{now}{hhmm} = '04:00';
	fire($s);
	is $s->{runs}, 1, 'starts at the set time';
	is $s->{last}, '2026-11-11', 'day recorded';
	is $s->{timers}[-1]{seconds}, 86400, 'next day';
}

{
	my $s = setup(hhmm => '09:00', last => '2026-11-10');
	$s->{obj}->start;
	is $s->{runs}, 1, 'catch-up at startup';
	my $d = setup(hhmm => '09:00', last => '2026-11-11');
	$d->{obj}->start;
	is $d->{runs}, 0, 'no catch-up if today is done';
	is $d->{timers}[-1]{seconds}, 19 * 3600, 'planned for tomorrow';
}

{
	my $s = setup(hhmm => '09:00', player => 0);
	$s->{obj}->start;
	is $s->{runs}, 0, 'no player, no job';
	for my $try (1 .. 6) {
		is $s->{timers}[-1]{seconds}, 3600, "try $try after an hour";
		fire($s);
	}
	is $s->{runs}, 0, 'still no player';
	is $s->{last}, '2026-11-11', 'gives up until tomorrow';
	isnt $s->{timers}[-1]{seconds}, 3600, 'no new retries';
}

{
	my $s = setup(hhmm => '09:00', last => '2026-11-11', hold => 1);
	$s->{obj}->start;
	my @out;
	$s->{obj}->run_now(sub { push @out, $_[0] });
	is $s->{runs}, 1, 'run_now starts';
	$s->{obj}->run_now(sub { push @out, $_[0] });
	is $s->{runs}, 1, 'a second one does not start';
	is_deeply $out[0], { running => 1 }, 'reports that it is running';
	$s->{pending}->({ ok => ['J'], failed => [] });
	is_deeply $out[1], { ok => ['J'], failed => [] }, 'result';
}

{
	my $s = setup(hhmm => '09:00', last => '2026-11-11', hold => 1);
	$s->{obj}->start;
	ok !$s->{obj}->is_running, 'not running before start';
	$s->{obj}->run_now(sub {});
	ok $s->{obj}->is_running, 'running while it lasts';
	$s->{pending}->({ ok => [], failed => [] });
	ok !$s->{obj}->is_running, 'not running after it finishes';
}

{
	my $s = setup(hhmm => '04:00', last => '2026-11-10', hold => 1);
	$s->{obj}->start;
	is $s->{runs}, 1, 'the scheduled job is running';
	my @out;
	$s->{obj}->run_now(sub { push @out, $_[0] });
	is $s->{runs}, 1, 'run now does not start a second one';
	is_deeply $out[0], { running => 1 }, 'reports that it is running';
}

{
	my $s = setup(hhmm => '09:00', last => '2026-11-11', player => 0);
	$s->{obj}->start;
	my @out;
	$s->{obj}->run_now(sub { push @out, $_[0] });
	is $s->{runs}, 0, 'run_now without a player does not start';
	is_deeply $out[0], { no_player => 1 }, 'run_now reports there is no player';
}

{
	my $s = setup(hhmm => '09:00', last => '2026-11-11');
	$s->{obj}->{run_job} = sub { die "broken\n" };
	$s->{obj}->start;
	my @out;
	$s->{obj}->run_now(sub { push @out, $_[0] });
	ok !$s->{obj}->is_running, 'an exception frees the job';
	is $out[0]{failed}[0]{error}, "broken\n", 'the exception is in the result';
}

{
	my $s = setup(hhmm => '01:00', last => '2026-11-10', hold => 1);
	$s->{obj}->start;
	$s->{obj}->run_now(sub {});
	$s->{pending}->({ ok => [], failed => [{ name => 'J', error => 'x' }] });
	is $s->{last}, '2026-11-10', 'a failed manual job does not mark the day';
	$s->{obj}->run_now(sub {});
	$s->{pending}->({ ok => ['J'], failed => [] });
	is $s->{last}, '2026-11-11', 'a successful manual job marks the day';
}

{
	my $s = setup(hhmm => '09:00', last => '2026-11-10', hold => 1);
	$s->{obj}->start;
	is $s->{runs}, 1, 'the job is running';
	$s->{now} = { date => '2026-11-12', hhmm => '00:10' };
	$s->{obj}->_fire;
	is $s->{timers}[-1]{seconds}, 60, 'while the job runs, check again soon';
}

{
	my $s = setup(hhmm => '03:00', last => '2026-11-11');
	$s->{obj}->start;
	$s->{runTime} = '03:30';
	$s->{obj}->_plan;
	is $s->{cancelled}, 1, 'a new timer cancels the old one';
}

{
	my $s = setup(hhmm => '09:00', player => 0);
	$s->{obj}->start;
	my $before = $s->{timers}[-1]{seconds};
	$s->{obj}->reschedule;
	is $s->{timers}[-1]{seconds}, $before, 'saving does not stop the retries';
}

{
	my $s = setup(hhmm => '03:00', last => '2026-11-11');
	$s->{obj}->start;
	$s->{runTime} = '03:30';
	$s->{obj}->reschedule;
	is $s->{cancelled}, 1, 'old timer cancelled';
	is $s->{timers}[-1]{seconds}, 1800, 'the new time applies';
}

done_testing;
