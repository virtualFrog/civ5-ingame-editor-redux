# Lists tag/attribute pairs and control names in the mod that nothing in the game or the original mod uses.
use strict; use File::Find; my ($mod, @ref) = @ARGV; my %ok;
sub pairs { my $s = shift; $s =~ s/<!--.*?-->//gs; my @r; while ($s =~ /<(\w+)((?:\s+[\w:]+\s*=\s*(?:"[^"]*"|'[^']*'))*)\s*\/?>/g) { my ($t, $a) = ($1, $2); push @r, "$t.$1" while $a =~ /([\w:]+)\s*=\s*["']/g; } return @r }
sub slurp { local $/; open my $f, '<', $_[0] or return ''; <$f> }
find(sub { return unless /\.xml$/i && $File::Find::name =~ m{/UI/}i || $File::Find::name =~ /Editor.*\.xml$/i; $ok{$_} = 1 for pairs(slurp($_)) }, @ref);
my %seen; find(sub { return unless /\.xml$/i && $File::Find::name !~ /Localization/; my $n = $_; for (pairs(slurp($n))) { $seen{$_}{$n} = 1 unless $ok{$_} } }, $mod);
print "unused by the game: $_ in @{[sort keys %{$seen{$_}}]}\n" for sort keys %seen;
find(sub { return unless /^(IGR_\w+)\.lua$/i; my $x = "$1.xml"; return unless -e $x; my ($l, $s) = (slurp($_), slurp($x)); my %id; $id{$1} = 1 while $s =~ /\bID\s*=\s*"(\w+)"/g; my %m; while ($l =~ /^(.*?)\bControls\.(\w+)/mg) { next if $1 =~ /--/; $m{$2} = 1 unless $id{$2} } print "$_: no control $_\n" for (); print "$x lacks: @{[sort keys %m]}\n" if %m }, $mod);
