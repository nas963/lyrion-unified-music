package Plugins::UnifiedMusic::Mix::Prompt;

# Zahtev za model i dnevni naglasak kategorije. Bez zavisnosti od Lyrion-a.

use strict;
use warnings;
use utf8;

my @DECADES = qw(1950s 1960s 1970s 1980s 1990s 2000s 2010s 2020s);
my @BALANCE = (
	'mostly well-known recordings',
	'an even mix of well-known and lesser-known recordings',
	'mostly lesser-known recordings',
);

my $SYSTEM = <<'END';
You recommend music for a personal playlist. Suggest only real, commercially released recordings.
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
END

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

	my $artists = int($requested / 2);
	my $user = "Suggest $requested different recordings for the category \"$category->{name}\".\n";
	$user .= 'Allowed genres: ' . join(', ', @plain) . ".\n" if @plain;
	if (@like) {
		$user .= (@plain ? 'Also include recordings similar to' : 'All recordings must be similar to') . ': '
			. join('; ', map { "\"$_\"" } @like) . ".\n"
			. "Similar means close in style, mood, period, form and instrumentation, by various artists or composers.\n"
			. "Do not suggest the reference recordings themselves.\n";
	}
	my $reference = like_reference($genre);
	my $more = defined $reference ? "more recordings close to \"$reference\"" : "more $genre";
	$user .= "An entry that is a record label (for example ECM, Blue Note or Deutsche Grammophon) means recordings\n"
		. "released on that label, in its typical sound; treat the category name the same way.\n"
		. "Use at least $artists different artists, at most two recordings per artist, each from a different album.\n"
		. "Emphasis for today: $more, recordings from the $decade where that fits, $balance.";

	return { system => $SYSTEM, user => $user, requested => $requested };
}

# Stavka "Like <pesma>" umesto zanra trazi snimke slicne navedenom.
sub like_reference {
	my ($entry) = @_;
	return $1 if ($entry // '') =~ /^\s*like\b[\s:]*(\S.*?)\s*$/i;
	return undef;
}

# Dopunski zahtev kada je model vratio premalo predloga: isti uslovi, bez vec predlozenih.
sub more {
	my ($prompt, $previous, $missing) = @_;

	my $known = join '; ', map { "$_->{artist} - $_->{title}" } @$previous;
	my $user = "$prompt->{user}\n\n"
		. "You already suggested these recordings, do not repeat any of them: $known.\n"
		. "Now suggest $missing more different recordings that follow all the rules above.";
	return { system => $prompt->{system}, user => $user, requested => $missing };
}

1;
