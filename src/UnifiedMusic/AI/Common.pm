package Plugins::UnifiedMusic::AI::Common;

# Shared parts of the AI adapters. No dependency on Lyrion.

use strict;
use warnings;
use utf8;

use Exporter qw(import);
use JSON::PP;

our @EXPORT_OK = qw(parse_suggestions redact schema encode_body decode_body http_error http_response MAX_OUTPUT_TOKENS);

use constant MAX_OUTPUT_TOKENS => 16000;

my $JSON = JSON::PP->new->utf8->canonical;

sub schema {
	return {
		type => 'object',
		additionalProperties => JSON::PP::false,
		required => ['suggestions'],
		properties => {
			suggestions => {
				type => 'array',
				items => {
					type => 'object',
					additionalProperties => JSON::PP::false,
					required => ['artist', 'title', 'composer', 'minutes'],
					properties => {
						artist   => { type => 'string' },
						title    => { type => 'string' },
						composer => { type => 'string' },
						minutes  => { type => 'number' },
					},
				},
			},
		},
	};
}

sub encode_body {
	return $JSON->encode($_[0]);
}

sub decode_body {
	my ($text) = @_;
	return undef unless defined $text;
	return eval { $JSON->decode($text) };
}

sub parse_suggestions {
	my ($text) = @_;

	return undef unless defined $text;
	$text =~ s/^\s*```(?:json)?\s*//i;
	$text =~ s/\s*```\s*$//;

	my $data = eval { JSON::PP->new->decode($text) };
	return undef unless ref $data eq 'HASH' && ref $data->{suggestions} eq 'ARRAY';

	my @list;
	for my $item (@{ $data->{suggestions} }) {
		next unless ref $item eq 'HASH';
		next unless defined $item->{artist} && $item->{artist} =~ /\S/ && defined $item->{title} && $item->{title} =~ /\S/;
		my %suggestion = (artist => $item->{artist}, title => $item->{title});
		# The usual duration helps choose the right one among versions with the same name.
		$suggestion{minutes} = $item->{minutes} + 0 if defined $item->{minutes} && $item->{minutes} =~ /^\d+(?:\.\d+)?$/ && $item->{minutes} > 0;
		# The composer exists only for classical music; it is used to look for any performer of the same work.
		$suggestion{composer} = $item->{composer} if defined $item->{composer} && !ref $item->{composer} && $item->{composer} =~ /\S/;
		push @list, \%suggestion;
	}
	return \@list;
}

sub redact {
	my ($text, @keys) = @_;

	for my $key (grep { defined && length } @keys) {
		$text =~ s/\Q$key\E/<key>/g;
	}
	return $text;
}

# Builds the adapter answer from the status, body and error text of the HTTP client.
sub http_response {
	my ($code, $body, $error) = @_;

	return { status => $code, body => $body } if $code;
	return { error => length($error // '') ? $error : 'Network error.' };
}

# Returns an error for a failed HTTP answer, or undef if the answer succeeded.
sub http_error {
	my ($response, $key) = @_;

	return { error => redact($response->{error}, $key), retryable => 1 } if defined $response->{error};

	my $status = $response->{status} // 0;
	return undef if $status >= 200 && $status < 300;

	my $retryable = ($status == 429 || $status >= 500) ? 1 : 0;
	return { error => substr(redact("HTTP $status: " . ($response->{body} // ''), $key), 0, 300), retryable => $retryable };
}

1;
