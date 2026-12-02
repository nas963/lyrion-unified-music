use strict;
use warnings;
use utf8;
use Test::More;
use File::Temp qw(tempdir);
use File::Find;
use Plugins::UnifiedMusic::Mix::Store;

*slug = \&Plugins::UnifiedMusic::Mix::Store::slug;

my $dir = tempdir(CLEANUP => 1);
my $store = Plugins::UnifiedMusic::Mix::Store->new(dir => $dir);

sub mix { my ($date, $category) = @_; return { category => $category, date => $date, model => 'm', tracks => [{ title => 'Ђаз ñ', url => 'u' }] } }

$store->save(mix('2026-11-10', 'Džez'));
is_deeply $store->load('2026-11-10', 'Džez'), mix('2026-11-10', 'Džez'), 'save and load, UTF-8';
is $store->load('2026-11-11', 'Džez'), undef, 'a day that does not exist';

for my $name ('../a/b', '"Jazz"', 'Džez', 'Ђаз', 'a/b', 'a b') {
	unlike slug($name), qr{[/\\]|\.\.}, "slug is safe: $name";
	like slug($name), qr/^[\w.-]+$/a, "slug is ASCII: $name";
}
isnt slug('Ђаз'), slug('Рок'), 'Cyrillic categories differ';
isnt slug('a/b'), slug('a b'), 'similar names differ';

$store->save(mix('2026-11-08', 'Džez'));
$store->save(mix('2026-11-09', 'Džez'));
is_deeply $store->dates('Džez'), ['2026-11-10', '2026-11-09', '2026-11-08'], 'dates newest first';
is $store->latest('Džez')->{date}, '2026-11-10', 'latest';

{
	my $bad = "$dir/2026-11-12";
	mkdir $bad;
	open my $fh, '>', "$bad/" . slug('Džez') . '.json' or die $!;
	print $fh '{brok';
	close $fh;
	is $store->latest('Džez')->{date}, '2026-11-10', 'latest skips a damaged one';
}

{
	my @tmp;
	find(sub { push @tmp, $_ if /\.tmp$/ }, $dir);
	is scalar @tmp, 0, 'no temporary files';
}

{
	my $s = Plugins::UnifiedMusic::Mix::Store->new(dir => tempdir(CLEANUP => 1));
	$s->save(mix($_, 'Ambiemt')) for qw(2026-11-09 2026-11-10);
	$s->save(mix('2026-11-10', 'Ambient'));
	is $s->rename_category('Ambiemt', 'Ambient'), 1, 'moves only days without a conflict';
	is $s->load('2026-11-09', 'Ambient')->{category}, 'Ambient', 'the mix has the new name';
	is $s->load('2026-11-09', 'Ambiemt'), undef, 'the old file is removed';
	ok $s->load('2026-11-10', 'Ambiemt'), 'an existing mix under the new name is not deleted, the old one stays';
	is $s->rename_category('Missing', 'Other'), 0, 'category that does not exist';
	is $s->rename_category('Ambient', 'Ambient'), 0, 'same name';
}

{
	my $s = Plugins::UnifiedMusic::Mix::Store->new(dir => tempdir(CLEANUP => 1));
	$s->save(mix($_, 'J')) for qw(2026-11-03 2026-11-04 2026-11-10);
	$s->prune('2026-11-11', 7);
	is_deeply $s->dates('J'), ['2026-11-10', '2026-11-04'], 'prune 7 days';
}

done_testing;
