use strict;
use warnings;
use utf8;
use Test::More;
use File::Temp qw(tempdir);
use Plugins::UnifiedMusic::MaterialBridge;

*merge = \&Plugins::UnifiedMusic::MaterialBridge::merge_custom_js;
*remove = \&Plugins::UnifiedMusic::MaterialBridge::remove_custom_js;

my $empty = merge('');
like $empty, qr{/plugins/UnifiedMusic/material/unified-material\.js}, 'loads the script';
is merge($empty), $empty, 'merging again does not add a block';

my $user = "console.log('mine');\n";
my $merged = merge($user);
like $merged, qr/console\.log\('mine'\);/, 'keeps the existing content';
is remove($merged), $user, 'removing gives back the existing content';
is remove($empty), '', 'removing from empty';
is remove($user), $user, 'no block, no change';

my $old = merge('') =~ s/unified-material\.js/old.js/r;
my $updated = merge($old);
unlike $updated, qr/old\.js/, 'the old block is replaced';
is(() = $updated =~ /UnifiedMusic start/g, 1, 'only one block');
like $empty, qr/unified-material\.js\?v=" \+ Date\.now\(\);/, 'the script is always loaded fresh after an update';

# Material 6.5.1 and newer loads the script itself; an older one through custom.js
{
	no warnings 'once';
	my $dir = tempdir(CLEANUP => 1);
	my $read = sub { open my $in, '<:raw', "$dir/custom.js" or return undef; local $/; return scalar <$in> };
	my $load = Plugins::UnifiedMusic::MaterialBridge->can('load');
	$load->($dir);
	ok !-e "$dir/custom.js", 'no Material: nothing is written';
	*Plugins::MaterialSkin::Plugin::initPlugin = sub {};
	$load->($dir);
	like $read->(), qr{UnifiedMusic start.*unified-material\.js}s, 'an older Material: the block in custom.js';
	my @got;
	*Plugins::MaterialSkin::Plugin::registerPluginJS = sub { push @got, @_ };
	open my $out, '>>:raw', "$dir/custom.js" or die $!;
	print $out "// mine\n";
	close $out;
	$load->($dir);
	is scalar @got, 1, 'a new Material: registered once';
	like $got[0], qr{\Aplugins/UnifiedMusic/material/unified-material\.js\?v=[1-9]\d+\z}, 'with the time of the file';
	is $read->(), "// mine\n", 'the old block is gone, the rest stays';
}

done_testing;
