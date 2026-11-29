use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use File::Path qw(make_path);
use IPC::Open3;
use Symbol qw(gensym);

my $dir = tempdir(CLEANUP => 1);
make_path("$dir/bin", "$dir/ula", "$dir/Stsbl/IServ/Net");
sub write_file {
  my ($file, $text) = @_;
  open my $fh, '>', $file or die $!;
  print $fh $text;
  close $fh or die $!;
}
write_file("$dir/Stsbl/IServ/Net/IPv6.pm", <<'MODULE');
package Stsbl::IServ::Net::IPv6;
use Exporter 'import';
our @EXPORT = qw(join_prefix_and_suffix);
sub join_prefix_and_suffix { return $_[0] . '::' . $_[2]; }
1;
MODULE
write_file("$dir/bin/netquery6", "#!/bin/sh\nprintf 'empty0\\t64\\nblank0\\t64\\nvalid0\\t64\\n'\n");
write_file("$dir/bin/ipv6_iid", "#!/bin/sh\nprintf 1\n");
chmod 0755, glob "$dir/bin/*";
write_file("$dir/dhcp", '');
write_file("$dir/static", '');
write_file("$dir/ula/empty0.uln", '');
write_file("$dir/ula/blank0.uln", "\n");
write_file("$dir/ula/valid0.uln", 'fd12:3456:789a:1::');
open my $fh, '<', 'iconf/etc/network/interfaces.d/ipv6-ula/20ipv6-support_nics.pl' or die $!;
my $source = do { local $/; <$fh> };
$source =~ s{/usr/lib/iserv/ipv6_iid}{$dir/bin/ipv6_iid}g;
$source =~ s{/var/lib/iserv/config/ipv6-dhcp-interfaces.list}{$dir/dhcp}g;
$source =~ s{/etc/network/interfaces.d/ipv6}{$dir/static}g;
$source =~ s{/var/lib/iserv/ipv6-support/ula}{$dir/ula}g;
write_file("$dir/generator", $source);
local $ENV{PERL5LIB} = $dir;
local $ENV{PATH} = "$dir/bin:$ENV{PATH}";
my $err = gensym;
my $pid = open3(undef, my $out, $err, $^X, '-CSDAL', "$dir/generator");
my $stdout = do { local $/; <$out> } // '';
my $stderr = do { local $/; <$err> } // '';
waitpid $pid, 0;
is($?, 0, 'generator accepts empty ULA definitions');
is($stderr, '', 'empty definitions produce no uninitialized-value warnings');
unlike($stdout, qr/iface (?:empty0|blank0) /, 'empty definitions produce no interface stanza');
like($stdout, qr/iface valid0 inet6 static\n\taddress fd12:3456:789a:1::1\/64\n/, 'valid ULA definition is still generated');
done_testing;
