package Plugins::UnifiedMusic::MaterialBridge;

# The block through which Material's custom.js loads our script. No dependency on Lyrion.

use strict;
use warnings;
use utf8;

my $START = '// UnifiedMusic start';
my $END   = '// UnifiedMusic end';

my $BLOCK = <<"END_BLOCK";
$START
(function () {
    var script = document.createElement("script");
    script.src = "/plugins/UnifiedMusic/material/unified-material.js?v=" + Date.now();
    document.body.appendChild(script);
})();
$END
END_BLOCK

sub remove_custom_js {
	my ($text) = @_;

	$text //= '';
	$text =~ s/\Q$START\E.*?\Q$END\E\n?//s;
	return $text;
}

sub merge_custom_js {
	my ($text) = @_;

	return remove_custom_js($text) . $BLOCK;
}

# Writes our block to <prefs>/material-skin/custom.js (creates the folder if needed); the rest of the file is not touched.
# The file is not written if the text does not change. Throws an exception on an I/O error.
sub install {
	my ($dir) = @_;

	return _rewrite("$dir/custom.js", \&merge_custom_js, 1);
}

# Removes our block from custom.js (a file that does not exist is not created).
sub uninstall {
	my ($dir) = @_;

	return _rewrite("$dir/custom.js", \&remove_custom_js, 0);
}

# load($dir) - has Material Skin load our script; for postinitPlugin, when Material is loaded too.
# Material 6.5.1 and newer: registerPluginJS, and our block from an older version is removed from custom.js.
# An older Material: the block in custom.js. No Material: nothing.
# ?v= is the time of the script file: browsers keep the script for 7 days, so an update needs a new address.
sub load {
	my ($dir) = @_;

	my $material = 'Plugins::MaterialSkin::Plugin';
	return 0 unless $material->can('initPlugin');
	my $register = $material->can('registerPluginJS') or return install($dir);
	(my $file = __FILE__) =~ s{[^/\\]*\z}{HTML/EN/plugins/UnifiedMusic/material/unified-material.js};
	$register->('plugins/UnifiedMusic/material/unified-material.js?v=' . ((stat $file)[9] // 0));
	return uninstall($dir);
}

# Only ENOENT means "no file"; any other read error throws an exception (an existing file is never
# overwritten unless it was read). The write is atomic: a temporary file in the same folder, then rename;
# on an error the temporary file is deleted and the original stays.
sub _rewrite {
	my ($file, $fn, $create) = @_;

	my $current = '';
	my $mode;
	if (open my $in, '<:raw', $file) {
		local $/;
		$current = <$in>;
		defined $current or die "$file: $!";
		close $in or die "$file: $!";
		$mode = (stat $file)[2];
		$mode = $mode & 07777 if defined $mode;
	}
	elsif ($!{ENOENT}) {
		return 0 unless $create;
	}
	else {
		die "$file: $!";
	}
	my $new = $fn->($current);
	return 0 if $new eq $current;

	(my $parent = $file) =~ s{/[^/]*\z}{};
	require File::Path;
	File::Path::make_path($parent) unless -d $parent;

	my $tmp = "$file.unifiedmusic.$$";
	my $ok = eval {
		open my $out, '>:raw', $tmp or die "$tmp: $!\n";
		print {$out} $new or die "$tmp: $!\n";
		close $out or die "$tmp: $!\n";
		chmod $mode, $tmp if defined $mode;
		rename $tmp, $file or die "$file: $!\n";
		1;
	};
	unless ($ok) {
		my $err = $@;
		unlink $tmp;
		die $err;
	}
	return 1;
}

1;
