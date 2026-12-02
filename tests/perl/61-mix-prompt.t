use strict;
use warnings;
use utf8;
use Test::More;
use Plugins::UnifiedMusic::Mix::Prompt;

*build = \&Plugins::UnifiedMusic::Mix::Prompt::build;

my $category = { name => 'Jazz', genres => ['Bebop', 'Cool Jazz', 'Fusion'] };

{
	my $p = build({ category => $category, count => 30, rng => sub { 0 } });
	is $p->{requested}, 90, 'three times as many suggestions';
	like $p->{user}, qr/\b90\b/, 'number of suggestions in the request';
	like $p->{user}, qr/Jazz/, 'category name';
	like $p->{user}, qr/Bebop/, 'chosen genre';
	like $p->{user}, qr/\b19\d0s|\b20\d0s/, 'decade';
	like $p->{user}, qr/well-known/i, 'mix of well-known and lesser-known';
	like $p->{user}, qr/real/i, 'asks for real tracks';
	like $p->{user}, qr/invent/i, 'forbids inventing';
	like $p->{user}, qr/more than two recordings by the same artist/i, 'at most two tracks per artist';
	like $p->{user}, qr/same album/i, 'no two tracks from the same album';
	like $p->{user}, qr/never a whole album/i, 'no whole albums';
	like $p->{user}, qr/record label/i, 'record label';
	like $p->{user}, qr/minutes/i, 'asks for the duration';
	like $p->{user}, qr/at least 45 different artists/, 'minimum number of artists';
	like $p->{user}, qr/Give all 90 recordings/, 'asks for the full number of suggestions';
	like $p->{user}, qr/ignore the decade/, 'decade only if the category has such recordings';
	like $p->{user}, qr/never add other recordings to follow it/, 'the emphasis does not widen the category';
	like $p->{user}, qr/only the recording date: it never means older compositions, standards/, 'the decade is the recording date, not standards';
	like $p->{today}, qr/^more "Bebop", (?:19|20)\d0s$/, 'emphasis and decade for the log';
}

is_deeply build({ category => $category, count => 30, rng => sub { 1 } }),
	build({ category => $category, count => 30, rng => sub { 1 } }), 'a fixed rng gives the same output';

isnt build({ category => $category, count => 30, rng => sub { 0 } })->{user},
	build({ category => $category, count => 30, rng => sub { 1 } })->{user}, 'a different rng gives another emphasis';

{
	my $p = build({ category => $category, count => 30, rng => sub { 0 } });
	my $m = Plugins::UnifiedMusic::Mix::Prompt::more($p, [{ artist => 'A', title => 'T' }, { artist => 'B', title => 'U' }], 88);
	is $m->{system}, $p->{system}, 'follow-up: same system request';
	like $m->{user}, qr/^\Q$p->{user}\E/, 'follow-up: same conditions';
	like $m->{user}, qr/A - T; B - U\./, 'follow-up: already suggested';
	like $m->{user}, qr/88 more/, 'follow-up: how many more';
	is $m->{requested}, 88, 'follow-up: count';
	like $m->{user}, qr/must fit the category exactly as defined above/, 'follow-up: same category';
	like $m->{user}, qr/Fewer recordings are better than recordings outside the category/, 'follow-up: rather fewer than outside the category';
}

{
	*reference = \&Plugins::UnifiedMusic::Mix::Prompt::like_reference;
	is reference('Like Ebben? Ne andro lotana  LaVally Alfreda Catalani'), 'Ebben? Ne andro lotana  LaVally Alfreda Catalani', 'Like: reference';
	is reference('  like: Casta diva '), 'Casta diva', 'Like: lower case and colon';
	is reference('Likeable'), undef, 'Like: only as a separate word';
	is reference('Jazz'), undef, 'plain genre';

	my $only = build({ category => { name => 'Diva', genres => ['Like Ebben? Ne andro lontana, La Wally, Catalani'] }, count => 30, rng => sub { 0 } });
	unlike $only->{user}, qr/Allowed genres/, 'Like only: no genre list';
	like $only->{user}, qr/All recordings must be similar to: "Ebben\? Ne andro lontana, La Wally, Catalani"/, 'Like only: everything similar to the reference';
	like $only->{user}, qr/Do not suggest a referenced recording itself/, 'not the reference itself';

	my $artist = build({ category => { name => 'Zappa', genres => ['Like Frank Zappa'] }, count => 30, rng => sub { 0 } });
	like $artist->{user}, qr/similar to: "Frank Zappa"/, 'Like an artist';
	like $artist->{user}, qr/an artist or a band/, 'the reference can be an artist';
	like $artist->{user}, qr/most recordings\nmust be by other artists/, 'most by other artists';
	like $only->{user}, qr/Emphasis for today: more recordings close to "Ebben/, 'emphasis on the reference';
	like $only->{user}, qr/composer/i, 'asks for the composer';
	like $only->{user}, qr/for an opera aria suggest other opera arias/, 'Like: same genre and form';
	like $only->{user}, qr/Never leave that genre/, 'Like only: no drifting into another genre';
	like $only->{user}, qr/similar mood alone is not enough/, 'mood alone is not similarity';

	my $mixed = build({ category => { name => 'Opera', genres => ['Opera', 'like Casta diva'] }, count => 30, rng => sub { 0 } });
	like $mixed->{user}, qr/Allowed genres: "Opera"\.\n/, 'mixed: only real genres in the list';
	like $mixed->{user}, qr/Also include recordings similar to: "Casta diva"/, 'mixed: also similar to the reference';
	like $mixed->{user}, qr/Emphasis for today: more "Opera",/, 'mixed: emphasis on the genre';
	unlike $mixed->{user}, qr/Never leave that genre/, 'mixed: plain genres are allowed';
}

{
	*template = \&Plugins::UnifiedMusic::Mix::Prompt::default_template;
	*custom = \&Plugins::UnifiedMusic::Mix::Prompt::custom_template;
	my $args = { category => { name => 'Jazz', genres => ['Bebop'] }, count => 10, rng => sub { 0 } };

	is build({ %$args, template => '' })->{user}, build($args)->{user}, 'an empty template is the default';
	is build({ %$args, template => template() })->{user}, build($args)->{user}, 'the default template gives the same request';
	unlike build($args)->{user}, qr/\{\w+\}/, 'all placeholders filled';
	like build($args)->{user}, qr/Allowed genres: "Bebop"\.\nAn entry/, 'no empty line for an empty placeholder';
	like build($args)->{user}, qr/the list\.\n\nSuggest 30/, 'an intended empty line stays';

	my $own = build({ %$args, template => "Give me {count} songs for {category}.\r\n{like}\r\n{genres} Today: {emphasis}, {decade}. {unknown}" });
	is $own->{user}, "Give me 30 songs for Jazz.\nAllowed genres: \"Bebop\". Today: more \"Bebop\", 1950s. {unknown}", 'own template, an unknown placeholder stays';
	is $own->{requested}, 30, 'own template: number of suggestions';
	like $own->{system}, qr/requested list/, 'the system part is fixed';

	is custom(undef), '', 'saving: nothing';
	is custom(" \r\n "), '', 'saving: empty';
	(my $crlf = template()) =~ s/\n/\r\n/g;
	is custom($crlf), '', 'saving: the default with CRLF is not saved';
	is custom("A\r\nB"), "A\nB", 'saving: changed text';

	my $names = join ' ', map { $_->{name} } @{ Plugins::UnifiedMusic::Mix::Prompt::placeholders() };
	for my $name (split ' ', $names) {
		like template(), qr/\{$name\}/, "the default template uses {$name}";
	}
}

{
	# A genre with a comma ("Jazz, ECM") stays one entry: joining with commas used to split it into "Jazz" and "ECM".
	my $ecm = build({ category => { name => 'ECM', genres => ['ECM', 'ECM Jazz', 'Jazz, ECM'] }, count => 25, rng => sub { 2 } });
	like $ecm->{user}, qr/Allowed genres: "ECM"; "ECM Jazz"; "Jazz, ECM"\./, 'genre with a comma in quotes, separated by semicolons';
	like $ecm->{user}, qr/Emphasis for today: more "Jazz, ECM",/, 'the emphasis keeps the whole genre';
	like $ecm->{user}, qr/actually released on that label/, 'record label: only actual releases';
	like $ecm->{user}, qr/sounding like the label is not enough/, 'record label: the sound is not enough';
	unlike $ecm->{user}, qr/typical sound/, 'no more "typical sound"';
}

done_testing;
