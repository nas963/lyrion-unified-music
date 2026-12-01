use strict;
use warnings;
use utf8;
use Test::More;
use Plugins::UnifiedMusic::Mix::Prompt;

*build = \&Plugins::UnifiedMusic::Mix::Prompt::build;

my $category = { name => 'Jazz', genres => ['Bebop', 'Cool Jazz', 'Fusion'] };

{
	my $p = build({ category => $category, count => 30, rng => sub { 0 } });
	is $p->{requested}, 90, 'tri puta vise predloga';
	like $p->{user}, qr/\b90\b/, 'broj predloga u zahtevu';
	like $p->{user}, qr/Jazz/, 'naziv kategorije';
	like $p->{user}, qr/Bebop/, 'izabrani zanr';
	like $p->{user}, qr/\b19\d0s|\b20\d0s/, 'decenija';
	like $p->{user}, qr/well-known/i, 'odnos poznatih i manje poznatih';
	like $p->{user}, qr/real/i, 'trazi stvarne pesme';
	like $p->{user}, qr/invent/i, 'zabranjuje izmisljanje';
	like $p->{user}, qr/more than two recordings by the same artist/i, 'najvise dve pesme po izvodjacu';
	like $p->{user}, qr/same album/i, 'bez dve pesme sa istog albuma';
	like $p->{user}, qr/never a whole album/i, 'bez celih albuma';
	like $p->{user}, qr/record label/i, 'izdavacka kuca';
	like $p->{user}, qr/minutes/i, 'trazi trajanje';
	like $p->{user}, qr/at least 45 different artists/, 'najmanji broj izvodjaca';
	like $p->{user}, qr/Give all 90 recordings/, 'trazi pun broj predloga';
	like $p->{user}, qr/ignore the decade/, 'decenija samo ako kategorija ima takve snimke';
	like $p->{user}, qr/never add other recordings to follow it/, 'naglasak ne siri kategoriju';
	like $p->{user}, qr/only the recording date: it never means older compositions, standards/, 'decenija je datum snimka, ne standardi';
	like $p->{today}, qr/^more "Bebop", (?:19|20)\d0s$/, 'naglasak i decenija za log';
}

is_deeply build({ category => $category, count => 30, rng => sub { 1 } }),
	build({ category => $category, count => 30, rng => sub { 1 } }), 'fiksan rng daje isti izlaz';

isnt build({ category => $category, count => 30, rng => sub { 0 } })->{user},
	build({ category => $category, count => 30, rng => sub { 1 } })->{user}, 'razlicit rng daje drugi naglasak';

{
	my $p = build({ category => $category, count => 30, rng => sub { 0 } });
	my $m = Plugins::UnifiedMusic::Mix::Prompt::more($p, [{ artist => 'A', title => 'T' }, { artist => 'B', title => 'U' }], 88);
	is $m->{system}, $p->{system}, 'dopuna: isti sistemski zahtev';
	like $m->{user}, qr/^\Q$p->{user}\E/, 'dopuna: isti uslovi';
	like $m->{user}, qr/A - T; B - U\./, 'dopuna: vec predlozene';
	like $m->{user}, qr/88 more/, 'dopuna: koliko jos';
	is $m->{requested}, 88, 'dopuna: broj';
	like $m->{user}, qr/must fit the category exactly as defined above/, 'dopuna: ista kategorija';
	like $m->{user}, qr/Fewer recordings are better than recordings outside the category/, 'dopuna: radije manje nego van kategorije';
}

{
	*reference = \&Plugins::UnifiedMusic::Mix::Prompt::like_reference;
	is reference('Like Ebben? Ne andro lotana  LaVally Alfreda Catalani'), 'Ebben? Ne andro lotana  LaVally Alfreda Catalani', 'Like: referenca';
	is reference('  like: Casta diva '), 'Casta diva', 'Like: mala slova i dvotacka';
	is reference('Likeable'), undef, 'Like: samo kao posebna rec';
	is reference('Jazz'), undef, 'obican zanr';

	my $only = build({ category => { name => 'Diva', genres => ['Like Ebben? Ne andro lontana, La Wally, Catalani'] }, count => 30, rng => sub { 0 } });
	unlike $only->{user}, qr/Allowed genres/, 'samo Like: bez liste zanrova';
	like $only->{user}, qr/All recordings must be similar to: "Ebben\? Ne andro lontana, La Wally, Catalani"/, 'samo Like: sve slicno referenci';
	like $only->{user}, qr/Do not suggest a referenced recording itself/, 'bez same reference';

	my $artist = build({ category => { name => 'Zappa', genres => ['Like Frank Zappa'] }, count => 30, rng => sub { 0 } });
	like $artist->{user}, qr/similar to: "Frank Zappa"/, 'Like izvodjac';
	like $artist->{user}, qr/an artist or a band/, 'referenca moze biti izvodjac';
	like $artist->{user}, qr/most recordings\nmust be by other artists/, 'vecina od drugih izvodjaca';
	like $only->{user}, qr/Emphasis for today: more recordings close to "Ebben/, 'naglasak na referenci';
	like $only->{user}, qr/composer/i, 'trazi kompozitora';
	like $only->{user}, qr/for an opera aria suggest other opera arias/, 'Like: isti zanr i oblik';
	like $only->{user}, qr/Never leave that genre/, 'samo Like: bez skretanja u drugi zanr';
	like $only->{user}, qr/similar mood alone is not enough/, 'raspolozenje samo nije slicnost';

	my $mixed = build({ category => { name => 'Opera', genres => ['Opera', 'like Casta diva'] }, count => 30, rng => sub { 0 } });
	like $mixed->{user}, qr/Allowed genres: "Opera"\.\n/, 'mesano: samo pravi zanrovi u listi';
	like $mixed->{user}, qr/Also include recordings similar to: "Casta diva"/, 'mesano: i slicne referenci';
	like $mixed->{user}, qr/Emphasis for today: more "Opera",/, 'mesano: naglasak na zanru';
	unlike $mixed->{user}, qr/Never leave that genre/, 'mesano: obicni zanrovi su dozvoljeni';
}

{
	*template = \&Plugins::UnifiedMusic::Mix::Prompt::default_template;
	*custom = \&Plugins::UnifiedMusic::Mix::Prompt::custom_template;
	my $args = { category => { name => 'Jazz', genres => ['Bebop'] }, count => 10, rng => sub { 0 } };

	is build({ %$args, template => '' })->{user}, build($args)->{user}, 'prazan sablon je podrazumevani';
	is build({ %$args, template => template() })->{user}, build($args)->{user}, 'podrazumevani sablon daje isti zahtev';
	unlike build($args)->{user}, qr/\{\w+\}/, 'sve oznake popunjene';
	like build($args)->{user}, qr/Allowed genres: "Bebop"\.\nAn entry/, 'bez praznog reda za praznu oznaku';
	like build($args)->{user}, qr/the list\.\n\nSuggest 30/, 'namerni prazan red ostaje';

	my $own = build({ %$args, template => "Give me {count} songs for {category}.\r\n{like}\r\n{genres} Today: {emphasis}, {decade}. {unknown}" });
	is $own->{user}, "Give me 30 songs for Jazz.\nAllowed genres: \"Bebop\". Today: more \"Bebop\", 1950s. {unknown}", 'sopstveni sablon, nepoznata oznaka ostaje';
	is $own->{requested}, 30, 'sopstveni sablon: broj predloga';
	like $own->{system}, qr/requested list/, 'sistemski deo je fiksan';

	is custom(undef), '', 'cuvanje: nista';
	is custom(" \r\n "), '', 'cuvanje: prazno';
	(my $crlf = template()) =~ s/\n/\r\n/g;
	is custom($crlf), '', 'cuvanje: podrazumevani sa CRLF se ne cuva';
	is custom("A\r\nB"), "A\nB", 'cuvanje: izmenjen tekst';

	my $names = join ' ', map { $_->{name} } @{ Plugins::UnifiedMusic::Mix::Prompt::placeholders() };
	for my $name (split ' ', $names) {
		like template(), qr/\{$name\}/, "podrazumevani sablon koristi {$name}";
	}
}

{
	# Zanr sa zarezom ("Jazz, ECM") ostaje jedan unos: ranije ga je spajanje zarezom delilo na "Jazz" i "ECM".
	my $ecm = build({ category => { name => 'ECM', genres => ['ECM', 'ECM Jazz', 'Jazz, ECM'] }, count => 25, rng => sub { 2 } });
	like $ecm->{user}, qr/Allowed genres: "ECM"; "ECM Jazz"; "Jazz, ECM"\./, 'zanr sa zarezom pod navodnicima, odvojeni tackom-zarezom';
	like $ecm->{user}, qr/Emphasis for today: more "Jazz, ECM",/, 'naglasak zadrzava ceo zanr';
	like $ecm->{user}, qr/actually released on that label/, 'izdavacka kuca: samo stvarna izdanja';
	like $ecm->{user}, qr/sounding like the label is not enough/, 'izdavacka kuca: zvuk nije dovoljan';
	unlike $ecm->{user}, qr/typical sound/, 'nema vise "typical sound"';
}

done_testing;
