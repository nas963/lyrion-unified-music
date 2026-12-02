package Plugins::UnifiedMusic::Mix::Resolver;

# Turns the model's suggestions into real tracks. The search is injected.

use strict;
use warnings;
use utf8;

use Plugins::UnifiedMusic::Normalize qw(plain_key title_key same_artist_key track_key part_title without_part);
use Plugins::UnifiedMusic::Import::Match qw(title_score artist_ok THRESHOLD);

sub new {
	my ($class, %args) = @_;
	return bless { search => $args{search}, defer => $args{defer} }, $class;
}

# A longer recording is as a rule a whole album in one file. Services do not return a duration, so it is not checked then.
use constant MAX_SECONDS => 30 * 60;

# A deviation from the duration given by the model that still counts as the same version.
sub _off_length {
	my ($version, $minutes) = @_;

	my $seconds = $version->{duration};
	return 0 unless $minutes && $seconds;
	my $expected = $minutes * 60;
	my $diff = abs($seconds - $expected);
	my $tolerance = $expected * 0.35 > 90 ? $expected * 0.35 : 90;
	return $diff <= $tolerance ? 0 : $diff;
}

sub _version_url {
	my ($version) = @_;
	return $version->{url} // ($version->{play} ? $version->{play}{url} : undef);
}

sub suggestion_key {
	my ($artist, $title) = @_;
	return track_key($artist, part_title($title));
}

# The base and the part number from an already cleaned-up title.
sub _split_part {
	my ($key) = @_;
	return ($1, $2) if $key =~ /^(?:(.+) )?part (\d+)(?: to \d+)?$/;
	return ($key);
}

# The best version: the exact title, then the same part on an album of the same name ("Part One" from "Tubular Bells"),
# and for a suggestion without a part label the earliest part. Among equal titles the duration given by the model wins.
sub _find {
	my ($response, $key, $minutes, $used_albums) = @_;

	my ($artist, $wanted) = split /\x1f/, $key, 2;
	my (undef, $part) = _split_part($wanted);
	my ($best, $best_rank);

	for my $group (@{ $response->{tracks} || [] }) {
		next unless same_artist_key($group->{artist}) eq $artist;
		for my $version (@{ $group->{versions} }) {
			next unless defined _version_url($version) && ($version->{duration} // 0) <= MAX_SECONDS;

			my $title = title_key(part_title($version->{title} // $group->{title}));
			my $rank = [0, 0, 0, 0];
			if ($title ne $wanted) {
				my ($base, $own_part) = _split_part($title);
				next unless defined $own_part;
				my $from_album = defined $base ? 0 : 1;
				if ($from_album) {
					next unless defined $version->{album};
					$base = title_key($version->{album});
					$title = "$base $title";
				}
				next unless (defined $part ? $title : $base) eq $wanted;
				$rank = [$own_part, 0, 0, $from_album];
			}
			$rank->[1] = _off_length($version, $minutes);
			# A version from an album that is already in the mix comes only after the others.
			my $album = _album_key($version->{album});
			$rank->[2] = $used_albums && defined $album && $used_albums->{$album} ? 1 : 0;
			next if $best_rank && _compare($best_rank, $rank) <= 0;
			$best_rank = $rank;
			$best = { group => $group, version => $version, key => "$artist\x1f$title" };
		}
	}
	return $best;
}

# Classical: the labels are inconsistent ("Catalani", "Various", "La Wally, Act I: ...", "PUCCINI: ..."), and for a mix
# any performer of the same work will do. The composer must exist in the artist, title or album,
# the title is compared whole and also only the part after the colon.
use constant WORK_MATCH => 0.9;

# The surname exists in the artist, title or album, also without spaces around the characters ("Giacomo Puccini:Gianni Schicchi").
sub _mentions {
	my ($name, $have) = @_;

	my @words = split ' ', plain_key(_spaced($name));
	return 0 unless @words;
	my $text = ' ' . plain_key(_spaced(join ' ', grep { defined } @$have{qw(artist title album)})) . ' ';
	return index($text, " $words[-1] ") >= 0 ? 1 : 0;
}

sub _spaced {
	my ($text) = @_;
	$text //= '';
	$text =~ s/[^\p{L}\p{N}]+/ /g;
	return $text;
}

sub _find_classical {
	my ($response, $suggestion, $used_albums) = @_;

	my @wanted = ($suggestion->{title});
	push @wanted, $1 if $suggestion->{title} =~ /:\s*([^:]*\S)\s*$/;
	my ($best, $best_rank);

	for my $group (@{ $response->{tracks} || [] }) {
		for my $version (@{ $group->{versions} }) {
			next unless defined _version_url($version) && ($version->{duration} // 0) <= MAX_SECONDS;

			my %have = (artist => $version->{artist} // $group->{artist}, title => $version->{title} // $group->{title}, album => $version->{album});
			my $score = 0;
			for my $want (@wanted) {
				for my $title ($have{title}, defined $have{album} ? "$have{album} $have{title}" : ()) {
					my $value = title_score($want, $title);
					$score = $value if $value > $score;
				}
			}
			next unless $score >= THRESHOLD;
			# The work name in the title ("La Wally - Ebben?...") replaces the composer name, which is often not written.
			next unless _mentions($suggestion->{composer}, \%have) || title_score($suggestion->{title}, $have{title}) >= WORK_MATCH;

			my $album = _album_key($version->{album});
			# Every accepted match is the same work, so the suggested performer wins,
			# which is often only in the album name ("La Divina - Maria Callas").
			my $rank = [
				artist_ok($suggestion->{artist}, $have{artist}) || _mentions($suggestion->{artist}, \%have) ? 0 : 1,
				-$score,
				_off_length($version, $suggestion->{minutes}),
				$used_albums && defined $album && $used_albums->{$album} ? 1 : 0,
			];
			next if $best_rank && _compare($best_rank, $rank) <= 0;
			$best_rank = $rank;
			$best = { group => $group, version => $version, key => same_artist_key($have{artist}) . "\x1f" . title_key($have{title}) };
		}
	}
	return $best;
}

sub _compare {
	my ($left, $right) = @_;
	for my $index (0 .. $#$left) {
		my $result = $left->[$index] <=> $right->[$index];
		return $result if $result;
	}
	return 0;
}

sub _album_key {
	my ($album) = @_;
	return undef unless defined $album;
	my $key = title_key($album);
	return length $key ? $key : undef;
}

sub _track {
	my ($found) = @_;

	my ($group, $version) = @$found{qw(group version)};
	my %track = (
		title  => $version->{title} // $group->{title},
		artist => $version->{artist} // $group->{artist},
		source => $version->{source},
		url    => _version_url($version),
	);
	for my $field (qw(album image)) {
		$track{$field} = $version->{$field} if defined $version->{$field};
	}
	return \%track;
}

sub match_track {
	my ($response, $key, $minutes) = @_;

	my $found = _find($response, $key, $minutes);
	return $found ? _track($found) : undef;
}

# At most two tracks by the same artist and one from the same album while there are other suggestions; the excess fills the list only at the end.
use constant MAX_PER_ARTIST => 2;

sub _artist_key {
	my ($artist) = @_;
	my $name = $artist // '';
	$name =~ s/^\s*the\s+//i;
	return same_artist_key($name);
}

sub resolve {
	my ($self, $suggestions, $count, $done) = @_;

	my @queue = @$suggestions;
	my (@tracks, %seen, %taken, %per_artist, %per_album, @overflow, @held);
	my $capped = 1;

	my $next;
	$next = sub {
		while (@tracks < $count) {
			if (!@queue) {
				last unless $capped && (@overflow || @held);
				$capped = 0;
				for my $found (splice @held) {
					push @tracks, _track($found) if @tracks < $count && !$taken{ $found->{key} }++;
				}
				@queue = splice @overflow;
				next;
			}
			my $suggestion = shift @queue;
			my $key = suggestion_key($suggestion->{artist}, $suggestion->{title});
			# For classical music variety is measured by composer, and a search by performer rarely finds a recording.
			my $composer = $suggestion->{composer};
			my $artist = _artist_key($composer // $suggestion->{artist});
			# Only the surname from the composer name: the local search looks for all words, and "Alfredo" is often not written.
			my ($surname) = defined $composer ? $composer =~ /(\S+)\s*$/ : ();
			my $term = (defined $surname ? $surname : $suggestion->{artist}) . ' ' . without_part($suggestion->{title});
			if ($capped && ($per_artist{$artist} // 0) >= MAX_PER_ARTIST) {
				push @overflow, $suggestion;
				next;
			}
			next if $seen{$key}++;

			$self->{search}->($term, sub {
				my ($response) = @_;
				my $used = $capped ? \%per_album : undef;
				my $found = _find($response, $key, $suggestion->{minutes}, $used);
				$found = _find_classical($response, $suggestion, $used) if !$found && defined $composer;
				# "Tubular Bells" and "Tubular Bells (Part One)" can give the same track.
				if ($found && !$taken{ $found->{key} }) {
					my $album = _album_key($found->{version}{album});
					if ($capped && defined $album && $per_album{$album}) {
						push @held, $found;
					}
					else {
						$taken{ $found->{key} }++;
						push @tracks, _track($found);
						$per_artist{$artist}++;
						$per_album{$album}++ if defined $album;
					}
				}
				# The delay keeps the server loop going and avoids deep recursion.
				return $self->{defer}->($next) if $self->{defer};
				$next->();
			}, $key);
			return;
		}
		undef $next;
		$done->(\@tracks);
	};
	$next->();
}

1;
