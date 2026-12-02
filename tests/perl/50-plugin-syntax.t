use strict;
use warnings;
use Test::More;

my $dir = 'lib/Plugins/UnifiedMusic';

ok -f "$dir/install.xml", 'install.xml exists';
my $read = q{import sys,xml.etree.ElementTree as E; r=E.parse(sys.argv[1]).getroot(); print(r.find('module').text, r.find('name').text, r.find('optionsURL').text)};
my $out = `python3 -c "$read" $dir/install.xml`;
is $?, 0, 'install.xml is valid XML';
like $out, qr/^Plugins::UnifiedMusic::Plugin PLUGIN_UNIFIEDMUSIC plugins\/UnifiedMusic\/settings\/basic\.html/, 'module, name and settings';

for my $module (qw(Normalize Grouper Search Source/Local Source/Service)) {
	is system("perl -I lib -c $dir/$module.pm 2>/dev/null"), 0, "$module compiles";
}

open my $strings, '<', "$dir/strings.txt" or die $!;
my $text = do { local $/; <$strings> };
like $text, qr/^PLUGIN_UNIFIEDMUSIC\n\tEN\t/m, 'plugin name string';
ok -f "$dir/HTML/EN/plugins/UnifiedMusic/settings/basic.html", 'settings page';

{
	open my $page, '<', "$dir/HTML/EN/plugins/UnifiedMusic/settings/basic.html" or die $!;
	my $html = do { local $/; <$page> };
	unlike $html, qr/<option[^>]*disabled/, 'a model without a key must be sendable from the form';
	unlike $html, qr/umRunNow/, 'Run now does not depend on submitting the form';
	like $html, qr/id="umRun"/, 'Run now button';
	like $html, qr/id="umRefresh"/, 'Refresh button';
	like $html, qr/"mix",\s*"status"/, 'status through a CLI command';
	like $html, qr/"mix",\s*"run"/, 'run through a CLI command';
	like $html, qr/settings\/genres\.js/, 'genre control';
	like $html, qr/class="umGenres"/, 'place for the genre control';
	like $html, qr/no_player/, 'message when there is no player';
	like $html, qr/name="umCategoryOriginal\[% loop\.index %\]"/, 'the form remembers the previous name';
	like $html, qr/name="umCategoryActive\[% loop\.index %\]"/, 'checkbox for an active category';
}

done_testing;
