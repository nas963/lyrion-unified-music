use strict;
use warnings;
use utf8;
use Test::More;
use Plugins::UnifiedMusic::Mix::Config;

*validate = \&Plugins::UnifiedMusic::Mix::Config::validate;
*key_for_model = \&Plugins::UnifiedMusic::Mix::Config::key_for_model;
*provider_for_model = \&Plugins::UnifiedMusic::Mix::Config::provider_for_model;
*available_models = \&Plugins::UnifiedMusic::Mix::Config::available_models;

sub good {
	return {
		primarySource => 'local',
		categories => [{ name => 'Jazz', genres => ['Bebop'] }],
		model => 'claude-haiku-5-5',
		anthropicKey => 'sk-token',
		%{ $_[0] || {} },
	};
}

{
	my $r = validate(good());
	ok $r->{ok}, 'valid settings';
	is $r->{config}{trackCount}, 30, 'default number of tracks';
	is $r->{config}{runTime}, '04:00', 'default time';
	is $r->{config}{timeZone}, 'Europe/Belgrade', 'default zone';
}

ok validate(good({ trackCount => 5 }))->{ok}, 'lower limit';
ok validate(good({ trackCount => 100 }))->{ok}, 'upper limit';
ok !validate(good({ trackCount => 4 }))->{ok}, 'below the limit';
ok !validate(good({ trackCount => 101 }))->{ok}, 'above the limit';
ok !validate(good({ trackCount => 'a' }))->{ok}, 'the number is not a number';
ok !validate(good({ model => 'gpt-5' }))->{ok}, 'unsupported model';

{
	my $r = validate(good({ model => 'gpt-6-luna', anthropicKey => 'sk-token' }));
	ok !$r->{ok}, 'model without its own key';
	ok !grep({ /sk-token/ } @{ $r->{errors} }), 'the error does not contain the key';
}
ok validate(good({ anthropicKey => 'sk-a', openaiKey => undef }))->{ok}, 'the other key is not required';

ok !validate(good({ categories => [{ name => '  ', genres => ['a'] }] }))->{ok}, 'empty name';
ok !validate(good({ categories => [{ name => 'Jazz', genres => ['a'] }, { name => ' jazz ', genres => ['b'] }] }))->{ok}, 'duplicate name';
ok !validate(good({ categories => [{ name => 'Jazz', genres => [] }] }))->{ok}, 'no genres';
ok !validate(good({ runTime => '25:00' }))->{ok}, 'invalid time';
ok !validate(good({ primarySource => 'spotify' }))->{ok}, 'unknown primary source';

{
	my $from_form = \&Plugins::UnifiedMusic::Mix::Config::categories_from_form;
	is_deeply $from_form->({ umCategoryRows => 2, umCategoryName0 => 'Prog', umCategoryGenres0 => "Prog\nProg rock", umCategoryActive0 => 'on', umCategoryName1 => '  ', umCategoryGenres1 => 'x', umCategoryName2 => 'Jazz', umCategoryGenres2 => 'Bebop' }),
		[{ name => 'Prog', genres => ['Prog', 'Prog rock'], active => 1 }, { name => 'Jazz', genres => ['Bebop'], active => 0 }], 'categories from the form, empty rows are skipped';
	is_deeply $from_form->({}), [], 'empty form';
	my $renames = \&Plugins::UnifiedMusic::Mix::Config::category_renames;
	is_deeply $renames->({ umCategoryRows => 2,
		umCategoryName0 => 'Ambient', umCategoryOriginal0 => 'Ambiemt',
		umCategoryName1 => 'Jazz', umCategoryOriginal1 => 'Jazz',
		umCategoryName2 => 'New', umCategoryOriginal2 => '' }),
		[['Ambiemt', 'Ambient']], 'only actual name changes';
	is_deeply $renames->({ umCategoryRows => 0, umCategoryName0 => '  ', umCategoryOriginal0 => 'Old' }), [], 'deleting is not a rename';
	is $from_form->({ umCategoryRows => 0, umCategoryName0 => 'A', umCategoryGenres0 => 'x', umCategoryOriginal0 => 'B' })->[0]{original}, 'B', 'the form remembers the old name';
	is_deeply $from_form->({ umCategoryRows => 0, umCategoryName0 => 'F', umCategoryGenres0 => 'Folk, World, & Country', umCategoryActive0 => 'on' })->[0]{genres},
		['Folk, World, & Country'], 'one genre with commas stays one';
	is_deeply $from_form->({ umCategoryRows => 0, umCategoryName0 => 'R', umCategoryGenres0 => "Rock, Pop\nBebop\n", umCategoryActive0 => 'on' }),
		[{ name => 'R', genres => ['Rock, Pop', 'Bebop'], active => 1 }], 'a new row keeps the comma in the genre name';
	is validate(good({ categories => [{ name => 'J', genres => ['a'] }] }))->{config}{categories}[0]{active}, 1, 'an old category is active';
	is validate(good({ categories => [{ name => 'J', genres => ['a'], active => 0 }] }))->{config}{categories}[0]{active}, 0, 'an inactive one stays inactive';
}

is key_for_model({ model => 'gpt-6-luna', openaiKey => 'o' }), 'o', 'key for openai';
is provider_for_model('claude-haiku-5-5'), 'anthropic', 'provider anthropic';
is provider_for_model('gpt-6-luna'), 'openai', 'provider openai';
is_deeply available_models({ anthropicKey => 'a' }),
	[{ id => 'claude-haiku-5-5', available => 1 }, { id => 'gpt-6-luna', available => 0 }], 'available models';

done_testing;
