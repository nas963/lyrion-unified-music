package Plugins::UnifiedMusic::Import::Album;

# Gets track addresses from an album menu (Qobuz, TIDAL via globalsearch). No dependency on Lyrion.

use strict;
use warnings;
use utf8;

# A service track: qobuz://42100943.flac, tidal://77647304.flc
my $TRACK_URL = qr{^\w+://\d+\.\w+$};

sub _id {
	my ($entry) = @_;
	my $go = $entry->{actions} && $entry->{actions}{go} ? $entry->{actions}{go}{params} : undef;
	return ($go ? $go->{item_id} : undef) // ($entry->{params} ? $entry->{params}{item_id} : undef);
}

sub track_urls {
	my ($menu) = @_;

	my @urls;
	for my $entry (@{ $menu && $menu->{item_loop} || [] }) {
		my $url = $entry->{presetParams} ? $entry->{presetParams}{favorites_url} : undef;
		push @urls, $url if defined $url && $url =~ $TRACK_URL;
	}
	return \@urls;
}

# Albums with several discs sometimes have a submenu per disc.
sub disc_ids {
	my ($menu) = @_;

	return [grep { defined } map { _id($_) } grep { ($_->{text} // '') =~ /^\s*(?:disc|cd|disk)\s*\d+/i } @{ $menu && $menu->{item_loop} || [] }];
}

# Addresses that a service's explodePlaylist returns: single tracks only.
sub only_tracks {
	my ($urls) = @_;
	return [grep { defined && $_ =~ $TRACK_URL } @{ $urls || [] }];
}

1;
