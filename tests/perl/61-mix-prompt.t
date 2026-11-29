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
	like $p->{system}, qr/real/i, 'trazi stvarne pesme';
	like $p->{system}, qr/invent/i, 'zabranjuje izmisljanje';
	like $p->{system}, qr/more than two recordings by the same artist/i, 'najvise dve pesme po izvodjacu';
	like $p->{system}, qr/same album/i, 'bez dve pesme sa istog albuma';
	like $p->{system}, qr/never a whole album/i, 'bez celih albuma';
	like $p->{user}, qr/record label/i, 'izdavacka kuca';
	like $p->{system}, qr/minutes/i, 'trazi trajanje';
	like $p->{user}, qr/at least 45 different artists/, 'najmanji broj izvodjaca';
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
	like $only->{user}, qr/Do not suggest the reference/, 'bez same reference';
	like $only->{user}, qr/Emphasis for today: more recordings close to "Ebben/, 'naglasak na referenci';
	like $only->{system}, qr/composer/i, 'trazi kompozitora';

	my $mixed = build({ category => { name => 'Opera', genres => ['Opera', 'like Casta diva'] }, count => 30, rng => sub { 0 } });
	like $mixed->{user}, qr/Allowed genres: Opera\.\n/, 'mesano: samo pravi zanrovi u listi';
	like $mixed->{user}, qr/Also include recordings similar to: "Casta diva"/, 'mesano: i slicne referenci';
	like $mixed->{user}, qr/Emphasis for today: more Opera,/, 'mesano: naglasak na zanru';
}

done_testing;
