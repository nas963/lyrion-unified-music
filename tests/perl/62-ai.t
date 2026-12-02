use strict;
use warnings;
use utf8;
use Test::More;
use JSON::PP;
use Plugins::UnifiedMusic::AI::Common;
use Plugins::UnifiedMusic::AI::Anthropic;
use Plugins::UnifiedMusic::AI::OpenAI;

*parse = \&Plugins::UnifiedMusic::AI::Common::parse_suggestions;
*redact = \&Plugins::UnifiedMusic::AI::Common::redact;

my $json = JSON::PP->new->utf8->canonical;
my $good = '{"suggestions":[{"artist":"Miles Davis","title":"So What"}]}';

is_deeply parse($good), [{ artist => 'Miles Davis', title => 'So What' }], 'valid JSON';
is_deeply parse("```json\n$good\n```"), [{ artist => 'Miles Davis', title => 'So What' }], 'Markdown block';
is_deeply parse('{"suggestions":[{"artist":"A","title":"B","year":1959},{"artist":"","title":"C"},{"title":"D"}]}'),
	[{ artist => 'A', title => 'B' }], 'extra fields and empty items';
is parse('not json'), undef, 'invalid JSON';
is parse('{"x":1}'), undef, 'no list';
is redact('error sk-token end', 'sk-token', undef, ''), 'error <key> end', 'the key is hidden';

{
	my $http_response = \&Plugins::UnifiedMusic::AI::Common::http_response;
	is_deeply $http_response->(401, 'no', 'Unauthorized'), { status => 401, body => 'no' }, 'the status from the error is kept';
	is_deeply $http_response->(undef, undef, 'timeout'), { error => 'timeout' }, 'no status means a network error';
	is_deeply $http_response->(0, '', ''), { error => 'Network error.' }, 'no error text';
	my $long = ('x' x 295) . 'sk-token';
	unlike Plugins::UnifiedMusic::AI::Common::http_error({ status => 400, body => $long }, 'sk-token')->{error}, qr/sk-t/, 'a key at the boundary is hidden';
}

sub call {
	my ($class, $model, $response) = @_;
	my (@requests, @done);
	my $adapter = $class->new(http => sub { push @requests, $_[0]; $_[1]->($response) });
	$adapter->suggest({ model => $model, api_key => 'sk-token', prompt => { system => 'S', user => 'U' }, %{ $_[3] || {} } }, sub { push @done, $_[0] });
	return (\@requests, \@done);
}

sub body { return JSON::PP->new->utf8->decode($_[0]{body}) }

my $a = 'Plugins::UnifiedMusic::AI::Anthropic';
{
	my $ok = { status => 200, body => $json->encode({ stop_reason => 'end_turn', content => [{ type => 'text', text => $good }] }) };
	my ($requests, $done) = call($a, 'claude-haiku-5-5', $ok);
	my $request = $requests->[0];
	is $request->{url}, 'https://api.anthropic.com/v1/messages', 'anthropic address';
	is $request->{headers}{'x-api-key'}, 'sk-token', 'anthropic key in the header';
	is $request->{headers}{'anthropic-version'}, '2026-10-21', 'anthropic version';
	unlike $request->{body}, qr/sk-token/, 'the key is not in the body';
	my $body = body($request);
	is $body->{model}, 'claude-haiku-5-5', 'model';
	is $body->{max_tokens}, 16000, 'output limit';
	ok !exists $body->{temperature}, 'no temperature';
	is $body->{system}, 'S', 'system';
	is $body->{output_config}{effort}, 'low', 'effort';
	ok !exists $body->{thinking}, 'thinking left to the model';
	my ($plain) = call($a, 'claude-haiku-5-5', $ok, { no_thinking => 1 });
	is_deeply body($plain->[0])->{thinking}, { type => 'disabled' }, 'mixes without thinking';
	my ($high) = call($a, 'claude-haiku-5-5', $ok, { effort => 'high' });
	is body($high->[0])->{output_config}{effort}, 'high', 'effort on request';
	is $body->{output_config}{format}{type}, 'json_schema', 'sema';
	is scalar @$done, 1, 'done once';
	is $done->[0]{suggestions}[0]{title}, 'So What', 'suggestions';
}

my %cases = (
	'refusal'      => [{ status => 200, body => $json->encode({ stop_reason => 'refusal', content => [] }) }, 0],
	'max_tokens'   => [{ status => 200, body => $json->encode({ stop_reason => 'max_tokens', content => [{ type => 'text', text => '{' }] }) }, 1],
	'bad JSON'     => [{ status => 200, body => $json->encode({ stop_reason => 'end_turn', content => [{ type => 'text', text => 'xx' }] }) }, 1],
	'401'          => [{ status => 401, body => '{"error":"sk-token"}' }, 0],
	'500'          => [{ status => 500, body => 'x' }, 1],
	'network'      => [{ error => 'timeout sk-token' }, 1],
);
for my $name (sort keys %cases) {
	my ($response, $retryable) = @{ $cases{$name} };
	my (undef, $done) = call($a, 'claude-haiku-5-5', $response);
	is scalar @$done, 1, "$name: done once";
	ok defined $done->[0]{error}, "$name: error";
	is $done->[0]{retryable}, $retryable, "$name: retryable";
	unlike $done->[0]{error}, qr/sk-token/, "$name: no key";
}

my $o = 'Plugins::UnifiedMusic::AI::OpenAI';
{
	my $ok = { status => 200, body => $json->encode({ status => 'completed', output => [{ type => 'message', content => [{ type => 'output_text', text => $good }] }] }) };
	my ($requests, $done) = call($o, 'gpt-6-luna', $ok);
	my $request = $requests->[0];
	is $request->{url}, 'https://api.openai.com/v1/responses', 'openai address';
	is $request->{headers}{Authorization}, 'Bearer sk-token', 'openai key';
	my $body = body($request);
	is $body->{model}, 'gpt-6-luna', 'openai model';
	is $body->{max_output_tokens}, 16000, 'openai limit';
	ok !exists $body->{temperature}, 'openai no temperature';
	is $body->{text}{format}{type}, 'json_schema', 'openai sema';
	ok $body->{text}{format}{strict}, 'openai strict';
	is $body->{input}[0]{role}, 'system', 'openai system';
	is $done->[0]{suggestions}[0]{artist}, 'Miles Davis', 'openai suggestions';

	my (undef, $incomplete) = call($o, 'gpt-6-luna', { status => 200, body => $json->encode({ status => 'incomplete', output => [] }) });
	is $incomplete->[0]{retryable}, 1, 'openai incomplete answer';
	my (undef, $refused) = call($o, 'gpt-6-luna', { status => 200, body => $json->encode({ status => 'completed', output => [{ type => 'message', content => [{ type => 'refusal', refusal => 'ne' }] }] }) });
	is $refused->[0]{retryable}, 0, 'openai refusal';
}

is_deeply parse('{"suggestions":[{"artist":"A","title":"T","minutes":3.5},{"artist":"B","title":"U","minutes":0},{"artist":"C","title":"V","minutes":"x"},{"artist":"D","title":"W"}]}'),
	[{ artist => 'A', title => 'T', minutes => 3.5 }, { artist => 'B', title => 'U' }, { artist => 'C', title => 'V' }, { artist => 'D', title => 'W' }],
	'duration only when it is a positive number';
is_deeply Plugins::UnifiedMusic::AI::Common::schema()->{properties}{suggestions}{items}{required}, ['artist', 'title', 'composer', 'minutes'], 'the schema asks for composer and duration';
is_deeply parse('{"suggestions":[{"artist":"Callas","title":"Norma: Casta diva","composer":"Bellini","minutes":6},{"artist":"A","title":"T","composer":" "}]}'),
	[{ artist => 'Callas', title => 'Norma: Casta diva', composer => 'Bellini', minutes => 6 }, { artist => 'A', title => 'T' }],
	'composer only when not empty';

done_testing;
