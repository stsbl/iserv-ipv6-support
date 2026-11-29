use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use File::Path qw(make_path);
my $dir = tempdir(CLEANUP => 1);
make_path("$dir/bin");
sub write_file {
  my ($file, $text) = @_;
  open my $fh, '>', $file or die $!;
  print $fh $text;
  close $fh or die $!;
}
sub read_file {
  my ($file) = @_;
  open my $fh, '<', $file or die $!;
  return do { local $/; <$fh> };
}
write_file("$dir/functions", <<'SH');
iservpkginstalled() { [ "$1" = iserv-regdns ]; }
ipv6_requires() { :; }
ipv6_watch() { :; }
ipv6_action() { :; }
ipv6_always() { printf '%s\n' "$*" >> "$TEST_ACTION_LOG"; }
SH
my $hook = read_file('lib/ipv6chdetectd.d/50ipv6-support');
$hook =~ s{/usr/lib/iserv/ipv6chdetectd-functions}{$dir/functions}g;
$hook =~ s{/usr/lib/iserv/cfg}{$dir/cfg}g;
write_file("$dir/hook", $hook);
local $ENV{IPV6CHDETECTD_PHASE} = 'configure';
local $ENV{TEST_ACTION_LOG} = "$dir/actions";
for my $flag ('', '0', '1') {
  write_file("$dir/cfg", "UpdateProtocolDNS='$flag'\nUpdateIPv6Regdns=1\nExternalIPs=(1.2.3.4)\n");
  unlink "$dir/actions";
  is(system('/bin/bash', "$dir/hook"), 0, "hook succeeds with opt-in '$flag'");
  if ($flag eq '1') {
    like(read_file("$dir/actions"), qr/^\@protocol-dns chkdnspsr -r$/m, 'enabled protocol DNS is registered');
  } else {
    ok(!-e "$dir/actions", "protocol DNS is not registered with opt-in '$flag'");
  }
}
# The script itself must also respect the opt-in, including direct callers.
write_file("$dir/bin/ipv6_defif", "#!/bin/sh\nexit 9\n");
chmod 0755, "$dir/bin/ipv6_defif";
my $script = read_file('sbin/chkdnspsr');
$script =~ s{/usr/lib/iserv/cfg}{$dir/cfg}g;
$script =~ s{/usr/lib/iserv/ipv6_defif}{$dir/bin/ipv6_defif}g;
write_file("$dir/script", $script);
for my $flag ('', '0') {
  write_file("$dir/cfg", "UpdateProtocolDNS='$flag'\nUpdateIPv6Regdns=1\nExternalIPs=(1.2.3.4)\n");
  is(system('/bin/bash', '-e', "$dir/script", '-r'), 0, "disabled script exits before querying network with opt-in '$flag'");
}
done_testing;
