package Plugins::UnifiedMusic::Mix::Job;

# One pass through all categories: model, finding tracks, writing.

use strict;
use warnings;
use utf8;

use Plugins::UnifiedMusic::Mix::Config;
use Plugins::UnifiedMusic::Mix::Prompt;
use Plugins::UnifiedMusic::Mix::Resolver;

use constant KEEP_DAYS => 7;
# The model sometimes returns far fewer suggestions than asked; then it is asked at most two more times.
use constant TOP_UPS => 2;
use constant SUGGESTIONS_PER_TRACK => 2;
# The share of classical music among the first suggestions above which the rest (without a composer) are dropped.
use constant CLASSICAL_SHARE => 0.8;
# How many times new suggestions are asked for when the search finds too few tracks.
use constant SEARCH_TOP_UPS => 2;

# After a run of arias the model can drift into popular music (Piaf, Mina), and the search finds such tracks easily.
# The kind of music is judged by the first suggestions, because the drift comes only near the end of the list.
sub classical_only {
	my ($suggestions, $head) = @_;

	# A slice past the end would, through grep, extend the array with empty members.
	my $last = $head < @$suggestions ? $head - 1 : $#$suggestions;
	my @head = @$suggestions[0 .. $last];
	my $classical = grep { defined $_->{composer} } @head;
	return $suggestions unless @head >= 10 && $classical >= CLASSICAL_SHARE * @head;
	return [grep { defined $_->{composer} } @$suggestions];
}

sub run {
	my ($args, $done) = @_;

	my ($config, $adapter, $resolver, $store, $rng, $date, $log) = @$args{qw(config adapter resolver store rng date log)};
	my @queue = grep { $_->{active} // 1 } @{ $config->{categories} };
	my (@ok, @failed);

	my $fail = sub {
		my ($name, $error) = @_;
		push @failed, { name => $name, error => $error };
		$log->("UnifiedMusic: category '$name' not created: $error");
	};

	my $next;
	$next = sub {
		my $category = shift @queue;
		if (!$category) {
			undef $next;
			eval { $store->prune($date, KEEP_DAYS); 1 } or $log->("UnifiedMusic: deleting old mixes failed: $@");
			return $done->({ ok => \@ok, failed => \@failed });
		}

		my $name = $category->{name};
		my $count = $config->{trackCount};
		my $first = Plugins::UnifiedMusic::Mix::Prompt::build({ category => $category, count => $count, rng => $rng, template => $config->{mixPrompt} });
		my (@suggestions, %known, @tracks, %have);
		my ($rounds, $searches, $dropped, $classical) = (0, 0, 0);

		my $finish = sub {
			$log->("UnifiedMusic: category '$name': " . scalar(@suggestions) . ' suggestions'
				. ($rounds > 1 ? ' (' . ($rounds - 1) . ' extra rounds)' : '')
				. ($dropped ? ", $dropped outside classical dropped" : '') . ', ' . scalar(@tracks) . ' tracks'
				. (defined $first->{today} ? " (today: $first->{today})" : ''));
			if (@tracks) {
				if (eval { $store->save({ category => $name, date => $date, model => $config->{model}, tracks => [@tracks] }); 1 }) {
					push @ok, $name;
				}
				else {
					$fail->($name, "Could not save the mix: $@");
				}
			}
			else {
				$fail->($name, 'No tracks were found.');
			}
			$next->();
		};

		# Request to the model; a retryable error is tried once more.
		my $call = sub {
			my ($prompt, $done) = @_;
			$rounds++;
			my $request = {
				model   => $config->{model},
				api_key => Plugins::UnifiedMusic::Mix::Config::key_for_model($config),
				prompt  => $prompt,
				no_thinking => 1,
				effort  => 'high',
			};
			$adapter->suggest($request, sub {
				my ($answer) = @_;
				return $done->($answer) unless $answer && $answer->{error} && $answer->{retryable};
				$adapter->suggest($request, sub { $done->($_[0] || { error => 'No answer.' }) });
			});
		};

		my $add = sub {
			my ($answer) = @_;
			my @new = grep { !$known{ Plugins::UnifiedMusic::Mix::Resolver::suggestion_key($_->{artist}, $_->{title}) }++ }
				@{ $answer->{suggestions} || [] };
			push @suggestions, @new;
			return \@new;
		};

		# Finds tracks for the suggestions; if the library and services have too few, the model gives new suggestions.
		my $search;
		$search = sub {
			my ($batch) = @_;
			$classical //= classical_only(\@suggestions, $count) != \@suggestions;
			my $list = $classical ? [grep { defined $_->{composer} } @$batch] : $batch;
			$dropped += @$batch - @$list;
			$resolver->resolve($list, $count - @tracks, sub {
				my ($found) = @_;
				for my $track (@$found) {
					last if @tracks >= $count;
					push @tracks, $track unless $have{ $track->{url} // "$track->{artist}\x1f$track->{title}" }++;
				}
				if (@tracks >= $count || $searches >= SEARCH_TOP_UPS) {
					undef $search;
					return $finish->();
				}
				$searches++;
				my $missing = ($count - @tracks) * 3;
				$call->(Plugins::UnifiedMusic::Mix::Prompt::more($first, \@suggestions, $missing), sub {
					my ($answer) = @_;
					my $new = $answer->{error} ? [] : $add->($answer);
					if (!@$new) {
						undef $search;
						return $finish->();
					}
					$search->($new);
				});
			});
		};

		my $ask;
		$ask = sub {
			my ($prompt) = @_;
			$call->($prompt, sub {
				my ($answer) = @_;
				if ($answer->{error}) {
					# A failed addition does not spoil what has already arrived.
					undef $ask;
					return $search->([@suggestions]) if @suggestions;
					undef $search;
					$fail->($name, $answer->{error});
					return $next->();
				}
				my $new = $add->($answer);
				if (@suggestions < $count * SUGGESTIONS_PER_TRACK && $rounds <= TOP_UPS && @$new) {
					return $ask->(Plugins::UnifiedMusic::Mix::Prompt::more($first, \@suggestions, $first->{requested} - @suggestions));
				}
				undef $ask;
				$search->([@suggestions]);
			});
		};
		$ask->($first);
	};
	$next->();
}

1;
