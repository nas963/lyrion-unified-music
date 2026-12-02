use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use Cwd qw(abs_path);

my $script = abs_path('packaging/get.sh');
ok -f $script, 'get.sh exists';

sub make_release {
	my ($uninstall_text) = @_;
	my $dir = tempdir(CLEANUP => 1);
	my $build = tempdir(CLEANUP => 1);
	mkdir "$build/unifiedmusic-9.9.9";
	for my $name ('install.sh', 'uninstall.sh') {
		open my $fh, '>', "$build/unifiedmusic-9.9.9/$name" or die $!;
		print {$fh} "echo RAN-$name\n";
		close $fh;
	}
	system("cd $build && python3 -m zipfile -c $dir/unifiedmusic.zip unifiedmusic-9.9.9") == 0 or die 'zip';
	system("cd $dir && sha256sum unifiedmusic.zip > unifiedmusic.zip.sha256") == 0 or die 'sha';
	return $dir;
}

sub run_get {
	my ($dir, @args) = @_;
	my $out = `UNIFIED_BASE_URL=file://$dir bash $script @args 2>&1`;
	return ($out, $? >> 8);
}

{
	my $dir = make_release();
	my ($out, $code) = run_get($dir);
	is $code, 0, 'successful install';
	like $out, qr/RAN-install\.sh/, 'runs install.sh';
}

{
	my $dir = make_release();
	my ($out, $code) = run_get($dir, 'uninstall');
	is $code, 0, 'successful removal';
	like $out, qr/RAN-uninstall\.sh/, 'runs uninstall.sh';
	unlike $out, qr/RAN-install\.sh/, 'does not run install.sh';
}

{
	my $dir = make_release();
	open my $fh, '>', "$dir/unifiedmusic.zip.sha256" or die $!;
	print {$fh} ('0' x 64) . "  unifiedmusic.zip\n";
	close $fh;
	my ($out, $code) = run_get($dir);
	isnt $code, 0, 'a wrong checksum stops the run';
	like $out, qr/check/i, 'message about the check';
	unlike $out, qr/RAN-/, 'nothing runs';
}

{
	my $dir = tempdir(CLEANUP => 1);
	my ($out, $code) = run_get($dir);
	isnt $code, 0, 'an unavailable package stops the run';
	like $out, qr/download/i, 'message about the download';
	unlike $out, qr/RAN-/, 'nothing runs';
}

{
	my $dir = make_release();
	my ($out, $code) = run_get($dir, 'bogus');
	isnt $code, 0, 'unknown action';
	like $out, qr/Usage/, 'usage';
}

done_testing;
