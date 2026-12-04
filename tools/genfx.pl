# Leest de effect-parametertabel uit de MI (platte tekst) en schrijft src/uVmFxData.pas
use strict;
my ($in,$out)=@ARGV;
open(F,"<",$in) or die; my @l=<F>; close F;
my @algname; my @rows; my $alg=-1; my $pend;
sub hx { hex($_[0]) }
sub pq { my $s=shift; $s=~s/'/''/g; "'$s'" }
for (my $i=0;$i<@l;$i++){
  my $s=$l[$i]; chomp $s; $s=~s/\r//;
  if($s=~/^Algorithm (\d+) (.+?)\s*$/){ $alg=$1; $alg=51 if $alg==23; push @algname,[$alg,$2]; $pend=undef; next; }
  next if $alg<0;
  next unless $s=~/^\|\s*cc ([0-9A-F]{2})(#?)\s*\|\s*([^|]*?)\s*\|\s*(.*?)\s*\|\s*$/;
  my($off,$hash,$rng,$txt)=($1,$2,$3,$4);
  next if $txt=~/Reserved/ || $txt eq '';
  if($hash){ # tweede byte van een brede waarde
    next unless $pend;
    $txt=~/^(-?\d+),+(-?\d+)\s*=\s*(-?[\d.]+),+(-?[\d.]+)(\S*)/ or $txt=~/^(-?\d+),+(-?\d+)()()([A-Za-z]*)/;
    $pend->{min}=$1;$pend->{max}=$2;$pend->{dmin}=($3 ne "")?$3:undef;$pend->{dmax}=($4 ne "")?$4:undef;$pend->{unit}=$5;
    push @rows,$pend; $pend=undef; next;
  }
  $pend=undef;
  if($rng=~/^0aaaaaaa/){ $pend={alg=>$alg,off=>hx($off),wide=>1,name=>$txt}; $pend->{name}=~s/\s+$//; next; }
  next unless $rng=~/^([0-9A-F]{2}) - ([0-9A-F]{2})$/;
  my($a,$b)=(hx($1),hx($2)); my $signed=0;
  if($a>$b){ $signed=1; $a-=128; }
  my $r={alg=>$alg,off=>hx($off),wide=>0,signed=>$signed,min=>$a,max=>$b};
  my $N='[+-]?\d+(?:\.\d+)?';
  if($txt=~/^(.*?)\s+($N(?:,+$N[A-Za-z%\/]*)*)\s*(?:=\s*(.*))?$/){
    my($n,$spec,$eq)=($1,$2,$3); $r->{name}=$n;
    if($spec=~/^$N,$N\s*$/ && defined $eq && $eq!~/,,/){ my @c=split /,/,$eq; $r->{choices}=join('|',@c); }
    elsif(defined $eq && $spec=~/^$N,+$N$/ && $eq=~/^($N),+($N)(\S*)/){ $r->{dmin}=$1;$r->{dmax}=$2;$r->{unit}=$3; }
    elsif(defined $eq && $spec=~/^$N(?:,$N)+$/){ $r->{choices}=join('|',split /,/,$eq); }
    elsif(!defined $eq && $spec=~/^($N),+($N)([A-Za-z%\/]*)$/){ $r->{unit}=$3; }
    elsif(defined $eq){ $r->{choices}=join('|',split /,/,$eq); }
  } else { $r->{name}=$txt; }
  push @rows,$r;
}
my $names=join(",
    ",map{pq($_->[1])}@algname);
open(O,">",$out) or die;
print O "unit uVmFxData;\n\n{\$mode objfpc}{\$H+}\n\n{ GEGENEREERD door tools/genfx.pl uit de MIDI Implementation - niet met de hand wijzigen.\n  De effectalgoritmen van de VM-3100Pro en per algoritme de parameters (adres cc 0B..3F van de effectblokken). }\n\ninterface\n\ntype\n  TFxParam = record\n    Alg, Off: Byte;\n    Wide: Boolean;      // twee bytes van 7 bit (Off en Off+1), eerste byte de hoogste\n    Signed: Boolean;\n    Min, Max: Integer;  // de waarde van het apparaat (na het teken)\n    Name: string;\n    Choices: string;    // 'Off|On' of leeg\n    DispMin, DispMax: Double;\n    HasDisp: Boolean;\n    UnitText: string;\n  end;\n\nconst\n  FX_ALG_COUNT = ".scalar(@algname).";\n  FxAlgNumber: array[0..".($#algname)."] of Byte = (".join(', ',map{$_->[0]}@algname).");\n  FxAlgName: array[0..".($#algname)."] of string = (\n    ".join(",\n    ",map{pq($_->[1])}@algname)."\n  );\n  FX_PARAM_COUNT = ".scalar(@rows).";\n\n  FxParams: array[0..".($#rows)."] of TFxParam = (\n";
my @e;
for my $r(@rows){
  my $hd=(defined $r->{dmin} && defined $r->{dmax})?1:0;
  push @e, sprintf("    (Alg: %d; Off: \$%02X; Wide: %s; Signed: %s; Min: %d; Max: %d; Name: %s; Choices: %s; DispMin: %s; DispMax: %s; HasDisp: %s; UnitText: %s)",
   $r->{alg},$r->{off},$r->{wide}?'True':'False',$r->{signed}?'True':'False',$r->{min},$r->{max},pq($r->{name}),pq($r->{choices}//''),
   $hd?$r->{dmin}:'0',$hd?$r->{dmax}:'0',$hd?'True':'False',pq($r->{unit}//''));
}
print O join(",\n",@e),"\n  );\n\nimplementation\n\nend.\n";
close O;
print scalar(@rows)," parameters, ",scalar(@algname)," algorithms\n";
