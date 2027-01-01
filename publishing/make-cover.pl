# Draws the cover as a web page with one SVG: a map tile that is lifted into its place.
#   perl make-cover.pl > cover.html         with the title
#   perl make-cover.pl icon > icon.html     without it
# A browser turns it into a picture: msedge --headless=new --window-size=1024,1024 --screenshot=cover.png cover.html
use strict;
my $icon = ($ARGV[0] || '') eq 'icon';
my $o = '';
my $q = 0.58;		# how flat the tiles lie

sub hexpts { my ($x, $y, $r) = @_; my $w = $r * 0.8660; my $h = $r * $q;
	return ([$x, $y-$h], [$x+$w, $y-$h/2], [$x+$w, $y+$h/2], [$x, $y+$h], [$x-$w, $y+$h/2], [$x-$w, $y-$h/2]) }
sub pp { join ' ', map { sprintf '%.1f,%.1f', @$_ } @_ }
sub poly { my ($f, $x, @p) = @_; $o .= "<polygon points=\"" . pp(@p) . "\" fill=\"$f\" $x/>\n" }
sub slab { my ($x, $y, $r, $t, $top, $l, $d, $x2) = @_; my @p = hexpts($x, $y, $r); my $dn = sub { [$_[0][0], $_[0][1]+$t] };
	poly($l, '', $p[4], $p[3], $dn->($p[3]), $dn->($p[4])); poly($d, '', $p[3], $p[2], $dn->($p[2]), $dn->($p[3])); poly($top, $x2 || '', @p) }
sub tree { my ($x, $y, $s) = @_;
	for my $k (0..2) { my $w = (15-$k*3.4)*$s; my $b = $y-$k*11*$s;
		poly('#1f5a33', '', [$x-$w, $b], [$x, $b-21*$s], [$x, $b+3*$s]); poly('#12391f', '', [$x+$w, $b], [$x, $b-21*$s], [$x, $b+3*$s]) } }
sub mount { my ($x, $y, $w, $h) = @_; my @pk = ($x, $y-$h); my $f = 0.36;
	poly('url(#rl)', '', [$x-$w, $y], [@pk], [$x+$w*0.08, $y+$w*0.20]); poly('url(#rd)', '', [@pk], [$x+$w, $y], [$x+$w*0.08, $y+$w*0.20]);
	poly('#ffffff', '', [@pk], [$x-$w*$f, $y-$h*(1-$f)], [$x-$w*0.20, $y-$h*0.70], [$x-$w*0.10, $y-$h*0.56], [$x+$w*0.02, $y-$h*0.68]);
	poly('#b9cfdd', '', [@pk], [$x+$w*$f, $y-$h*(1-$f)], [$x+$w*0.22, $y-$h*0.70], [$x+$w*0.12, $y-$h*0.55], [$x+$w*0.02, $y-$h*0.68]) }

my ($cx, $fy, $hy) = $icon ? (512, 700, 400) : (512, 606, 338);
my $R = 222; my $W = $R * 0.8660;

# Rays of light
for my $i (0..35) { my $a = $i*3.14159265/18; my $b = $a+0.075;
	$o .= sprintf "<polygon points=\"%d,%d %.0f,%.0f %.0f,%.0f\" fill=\"url(#ray)\" opacity=\"%.2f\"/>\n", $cx, $hy, $cx+1100*cos($a), $hy+1100*sin($a), $cx+1100*cos($b), $hy+1100*sin($b), $i%2 ? 0.30 : 0.60 }

# The map: six neighbours around a gap
my @n = ([-1,-1,'sn'], [1,-1,'fo'], [-2,0,'se'], [2,0,'de'], [-1,1,'gr'], [1,1,'pl']);
my %c = (sn => ['#dfe9ee','#8fa3ad','#6d818c'], fo => ['#3f7d3a','#2a5427','#1e3f1d'], se => ['#1f7f95','#135565','#0c3c49'],
	de => ['#d9b365','#94743a','#6f5427'], gr => ['#6aa23f','#456e28','#31511c'], pl => ['#b4a548','#796d2a','#584f1e']);
for my $n (@n) { my ($i, $j, $k) = @$n; my $x = $cx+$i*$W; my $y = $fy+$j*1.5*$R*$q;
	slab($x, $y, $R-7, 44, @{$c{$k}}, 'stroke="#000" stroke-opacity=".25" stroke-width="2"');
	if ($k eq 'fo') { tree($x+$$_[0], $y+$$_[1], 1.15) for sort { $$a[1] <=> $$b[1] } ([-20,-50],[60,-40],[105,-5],[20,-10],[70,28],[-15,40]) }
	if ($k eq 'se') { $o .= sprintf "<path d=\"M%.0f %.0f q14 -10 28 0 t28 0 t28 0\" stroke=\"#8fdbe6\" stroke-width=\"5\" fill=\"none\" opacity=\".7\" stroke-linecap=\"round\"/>", $x+$$_[0], $y+$$_[1] for ([-10,-48],[40,0],[-20,45]) }
	if ($k eq 'de') { $o .= sprintf "<path d=\"M%.0f %.0f q35 -26 78 0\" stroke=\"#a98341\" stroke-width=\"6\" fill=\"none\" stroke-linecap=\"round\"/>", $x+$$_[0], $y+$$_[1] for ([-105,-25],[-50,25],[-125,45]) }
	if ($k eq 'sn') { mount($x-40, $y+5, 62, 92); mount($x+28, $y+30, 46, 62) }
	if ($k eq 'gr') { tree($x+$$_[0], $y+$$_[1], 0.9) for ([-70,-20],[-40,8]) } }

# The gap, and the light between it and the tile
my @g = hexpts($cx, $fy, $R-7); my @t = hexpts($cx, $hy+40, $R);
poly('#070f10', '', @g); poly('url(#glow)', '', @g);
poly('url(#beam)', '', $t[5], $t[4], $t[3], $t[2], $t[1], $g[1], $g[2], $g[3], $g[4], $g[5]);
poly('none', 'stroke="#ffd66b" stroke-width="9" stroke-linejoin="round" filter="url(#soft)"', @g);
poly('none', 'stroke="#fff0b8" stroke-width="4" stroke-linejoin="round"', @g);

# The lifted tile with a river, mountains, trees and a town
my $B = $R+8; my @h = hexpts($cx, $hy, $B);
$o .= '<g filter="url(#drop)">'; slab($cx, $hy, $B, 54, 'url(#land)', 'url(#sl)', 'url(#sd)'); $o .= '</g>';
$o .= '<clipPath id="top"><polygon points="' . pp(@h) . '"/></clipPath><g clip-path="url(#top)">';
my $river = sprintf 'M%d %d C%d %d %d %d %d %d S%d %d %d %d', $cx+18, $hy-10, $cx+70, $hy+28, $cx-50, $hy+40, $cx-4, $hy+78, $cx+30, $hy+110, $cx+22, $hy+150;
$o .= "<path d=\"$river\" stroke=\"#1a7c93\" stroke-width=\"34\" fill=\"none\"/><path d=\"$river\" stroke=\"#4cc3d6\" stroke-width=\"20\" fill=\"none\"/></g>";
mount($cx+58, $hy-38, 82, 120); mount($cx-62, $hy-20, 104, 186); mount($cx+12, $hy+2, 70, 98);
tree($cx+$$_[0], $hy+$$_[1], 1.25) for sort { $$a[1] <=> $$b[1] } ([-150,18],[-118,38],[-86,26],[-96,62],[-58,58],[-52,88]);
for my $b ([124,24,20,34],[92,40,24,46],[134,52,26,30],[64,58,22,26]) { my ($x, $y, $w, $h) = ($cx+$$b[0], $hy+$$b[1], $$b[2], $$b[3]);
	poly('#f4e3b8', '', [$x-$w/2, $y-$h], [$x, $y-$h+6], [$x, $y+6], [$x-$w/2, $y]); poly('#b99a62', '', [$x, $y-$h+6], [$x+$w/2, $y-$h], [$x+$w/2, $y], [$x, $y+6]);
	poly('#c4512d', '', [$x-$w/2-4, $y-$h], [$x, $y-$h-$w*0.85], [$x, $y-$h+7]); poly('#87331b', '', [$x+$w/2+4, $y-$h], [$x, $y-$h-$w*0.85], [$x, $y-$h+7]) }
poly('none', 'stroke="#8a6420" stroke-width="13" stroke-linejoin="round"', @h);
poly('none', 'stroke="url(#gold)" stroke-width="8" stroke-linejoin="round"', @h);
# The mountains stand in front of the far edge
mount($cx+58, $hy-38, 82, 120); mount($cx-62, $hy-20, 104, 186); mount($cx+12, $hy+2, 70, 98);
tree($cx+$$_[0], $hy+$$_[1], 1.25) for ([-150,18],[-86,26],[-118,38]);

my $T = $icon ? '' : <<'E';
<rect x="0" y="690" width="1024" height="334" fill="url(#fade)"/>
<g text-anchor="middle" font-family="Bahnschrift" font-weight="700" style="font-stretch:75%">
<text x="512" y="889" font-size="136" textLength="860" fill="#000" opacity=".8">INGAME EDITOR</text>
<text x="512" y="884" font-size="136" textLength="860" fill="url(#gold)">INGAME EDITOR</text>
<text x="523" y="967" font-size="64" letter-spacing="22" fill="#e9f3ee">REDUX</text></g>
<path d="M82 940 H352 M672 940 H942" stroke="url(#line)" stroke-width="5"/><path d="M140 953 H352 M672 953 H884" stroke="url(#line)" stroke-width="2"/>
E
print <<"E";
<!doctype html><meta charset="utf-8"><style>body{margin:0;background:#000}svg{display:block}</style>
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><defs>
<radialGradient id="bg" cx=".5" cy=".34" r=".8"><stop offset="0" stop-color="#2c7f7c"/><stop offset=".45" stop-color="#10403f"/><stop offset="1" stop-color="#051314"/></radialGradient>
<radialGradient id="ray" gradientUnits="userSpaceOnUse" cx="$cx" cy="$hy" r="760"><stop offset="0" stop-color="#ffe9a8" stop-opacity=".75"/><stop offset="1" stop-color="#e0a93c" stop-opacity="0"/></radialGradient>
<linearGradient id="gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff3c0"/><stop offset=".5" stop-color="#eebf55"/><stop offset="1" stop-color="#b67b22"/></linearGradient>
<linearGradient id="line" gradientUnits="userSpaceOnUse" x1="0" y1="930" x2="0" y2="960"><stop offset="0" stop-color="#f3cd6e"/><stop offset="1" stop-color="#c48a2c"/></linearGradient>
<linearGradient id="land" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#8ecb52"/><stop offset="1" stop-color="#4f8f34"/></linearGradient>
<linearGradient id="sl" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9b6c3c"/><stop offset="1" stop-color="#5a3a1e"/></linearGradient>
<linearGradient id="sd" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#6d4825"/><stop offset="1" stop-color="#3a2412"/></linearGradient>
<linearGradient id="rl" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#a9b4ba"/><stop offset="1" stop-color="#6f7a78"/></linearGradient>
<linearGradient id="rd" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5d6c77"/><stop offset="1" stop-color="#3a4647"/></linearGradient>
<radialGradient id="glow"><stop offset="0" stop-color="#fff2b0" stop-opacity=".95"/><stop offset="1" stop-color="#f0a92e" stop-opacity=".35"/></radialGradient>
<linearGradient id="beam" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe08a" stop-opacity=".10"/><stop offset="1" stop-color="#ffd35c" stop-opacity=".62"/></linearGradient>
<linearGradient id="fade" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#051314" stop-opacity="0"/><stop offset=".36" stop-color="#051314" stop-opacity=".90"/><stop offset="1" stop-color="#030b0c"/></linearGradient>
<filter id="soft" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="9"/></filter>
<filter id="drop" x="-30%" y="-30%" width="160%" height="180%"><feDropShadow dx="0" dy="16" stdDeviation="14" flood-color="#000" flood-opacity=".5"/></filter></defs>
<rect width="1024" height="1024" fill="url(#bg)"/>
$o$T<rect x="7" y="7" width="1010" height="1010" fill="none" stroke="#dba945" stroke-width="14"/><rect x="21" y="21" width="982" height="982" fill="none" stroke="#3a2708" stroke-width="3"/></svg>
E
