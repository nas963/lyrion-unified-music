use strict;
use warnings;
use utf8;
use Test::More;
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

done_testing;
