package Plugins::UnifiedMusic::Mix::Prompt;

# The request for the model and the daily emphasis of a category. No dependency on Lyrion.
# The request text is a template that the user can change in the settings; the {} placeholders are filled in.

use strict;
use warnings;
use utf8;

my @DECADES = qw(1950s 1960s 1970s 1980s 1990s 2000s 2010s 2020s);
my @BALANCE = (
	'mostly well-known recordings',
	'an even mix of well-known and lesser-known recordings',
	'mostly lesser-known recordings',
);

# The answer shape (artist, title, composer, minutes) is set by the schema in AI::Common, so the template cannot break it.
my $SYSTEM = 'You recommend music for a personal playlist and answer only with the requested list.';

my $DEFAULT = <<'END';
Suggest only real, commercially released recordings.
Never invent an artist or a title. Give the artist name and the recording title exactly as released,
without album names, track numbers or comments.
The playlist must be varied: spread the suggestions across many different artists and albums.
Never suggest more than two recordings by the same artist, and never two recordings from the same album.
Suggest individual tracks only, never a whole album, a full album side or a continuous full-album recording,
and no recording longer than 30 minutes. If a work is split into parts, give the work title
followed by one specific part, for example "Tubular Bells (Part One)", never the part name alone.
For each recording give minutes: the usual length of that recording as released, so the right version can be chosen
(for example about 3.5 for the "Chariots of Fire" theme, not the 20-minute album suite).
Give composer only for classical music, otherwise an empty string. For classical music the artist is the main
performer and the title names the work and the piece, for example "La Wally: Ebben? Ne andrò lontana";
never more than two works by the same composer.
Do not group recordings by artist; mix the artists throughout the list.

Suggest {count} different recordings for the category "{category}".
{genres}
{like}
An entry that is a record label (for example ECM, Blue Note or Deutsche Grammophon) means only recordings
actually released on that label (the original release); sounding like the label is not enough.
An entry that combines a label and a style (for example "ECM Jazz" or "Jazz, ECM") means that style on that label only.
Each quoted genre is one entry, even when it contains a comma. Treat the category name the same way.
Use at least {artists} different artists, at most two recordings per artist, each from a different album.
Give all {count} recordings. If you run out of well-known ones, add lesser-known recordings that fit
the category, never recordings outside it.
Emphasis for today: {emphasis}, {balance}.
Prefer recordings made in the {decade} if the category has enough of them; otherwise ignore the decade.
The decade is only the recording date: it never means older compositions, standards or other music from that time.
The emphasis only chooses among recordings that fit the category; never add other recordings to follow it.
END

# Placeholders the template can use, with a description for the settings page.
my @PLACEHOLDERS = (
	[count    => 'number of suggestions requested (three times the tracks per mix)'],
	[category => 'category name'],
	[genres   => '"Allowed genres: ..." line (each genre quoted), empty when the category has only "Like" entries'],
	[like     => 'instructions for "Like" entries, empty when there are none'],
	[artists  => 'minimum number of different artists'],
	[emphasis => 'today\'s emphasis: one genre or "Like" entry, chosen at random'],
	[decade   => 'a decade chosen at random, for example 1970s'],
	[balance  => 'share of well-known and lesser-known recordings, chosen at random'],
);

sub default_template {
	return $DEFAULT;
}

sub placeholders {
	return [map { { name => $_->[0], desc => $_->[1] } } @PLACEHOLDERS];
}

# An empty or default text is not saved, so a new plugin version also brings a new default request.
sub custom_template {
	my ($text) = @_;

	return '' unless defined $text;
	$text =~ s/\r\n?/\n/g;
	return '' unless $text =~ /\S/;
	(my $plain = $text) =~ s/\s+/ /g;
	(my $default = $DEFAULT) =~ s/\s+/ /g;
	s/^ | $//g for $plain, $default;
	return $plain eq $default ? '' : $text;
}

sub build {
	my ($args) = @_;

	my ($category, $count, $rng) = @$args{qw(category count rng)};
	my @genres = @{ $category->{genres} };
	my $requested = $count * 3;
	my $genre = $genres[ $rng->(scalar @genres) ];
	my $decade = $DECADES[ $rng->(scalar @DECADES) ];
	my $balance = $BALANCE[ $rng->(scalar @BALANCE) ];
	my (@plain, @like);
	for my $entry (@genres) {
		my $reference = like_reference($entry);
		if (defined $reference) { push @like, $reference } else { push @plain, $entry }
	}

	my $like = '';
	if (@like) {
		$like = (@plain ? 'Also include recordings similar to' : 'All recordings must be similar to') . ': '
			. join('; ', map { "\"$_\"" } @like) . ".\n"
			. "A reference can be a recording, a work, an album, an artist or a band, or a style.\n"
			. "Similar means the same genre and form, close in style, period and instrumentation, by various artists\n"
			. "or composers: for an opera aria suggest other opera arias, for a jazz ballad other jazz ballads,\n"
			. "for a rock band other rock bands. A similar mood alone is not enough.\n"
			. "Do not suggest a referenced recording itself; a referenced artist may appear, but most recordings\n"
			. "must be by other artists.";
		# Without ordinary genres the model easily drifts after well-known examples into a related mood (aria -> canzone).
		$like .= "\nNever leave that genre to reach the number of recordings: suggest lesser-known pieces and other\n"
			. "performers of the same genre instead. Today's emphasis below never permits another genre."
			unless @plain;
	}
	my $reference = like_reference($genre);
	my %value = (
		count    => $requested,
		category => $category->{name},
		genres   => @plain ? 'Allowed genres: ' . join('; ', map { "\"$_\"" } @plain) . '.' : '',
		like     => $like,
		artists  => int($requested / 2),
		emphasis => defined $reference ? "more recordings close to \"$reference\"" : "more \"$genre\"",
		decade   => $decade,
		balance  => $balance,
	);

	my $template = length($args->{template} // '') ? $args->{template} : $DEFAULT;
	$template =~ s/\r\n?/\n/g;
	# An empty placeholder alone on its line does not leave an empty line.
	for my $name (grep { !length $value{$_} } keys %value) {
		$template =~ s/^[ \t]*\{\Q$name\E\}[ \t]*(?:\n|\z)//mg;
	}
	(my $user = $template) =~ s/\{(\w+)\}/exists $value{$1} ? $value{$1} : "{$1}"/ge;
	$user =~ s/^\s+|\s+$//g;

	# For the log: when a mix drifts, it shows which emphasis and decade were chosen that day.
	return { system => $SYSTEM, user => $user, requested => $requested, today => "$value{emphasis}, $decade" };
}

# A "Like <track>" item instead of a genre asks for recordings similar to the given one.
sub like_reference {
	my ($entry) = @_;
	return $1 if ($entry // '') =~ /^\s*like\b[\s:]*(\S.*?)\s*$/i;
	return undef;
}

# A follow-up request when the model returned too few suggestions: the same conditions, without the ones already suggested.
sub more {
	my ($prompt, $previous, $missing) = @_;

	my $known = join '; ', map { "$_->{artist} - $_->{title}" } @$previous;
	my $user = "$prompt->{user}\n\n"
		. "You already suggested these recordings, do not repeat any of them: $known.\n"
		. "Now suggest $missing more different recordings that follow all the rules above.\n"
		# After many suggestions the model fills the list with well-known works of a related genre (ECM -> bebop standards).
		. "Each one must fit the category exactly as defined above, as well as the first recordings did.\n"
		. "Fewer recordings are better than recordings outside the category: if you run out, return fewer.";
	return { system => $prompt->{system}, user => $user, requested => $missing };
}

1;
