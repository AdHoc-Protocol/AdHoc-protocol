#!/bin/sh
# AdHoc: addresses banned for a time, on the router. The same file lies beside the network code of the runtime of every
# language: the router does not care what language the server is written in.
#
# A server decides that an address is to be kept away for a while - for any reason of its own: logins that fail one after
# another, a peer that does not speak its protocol, a rule of its business. It bans nobody itself, and it names nobody to
# ban: behind a NAT a server does not always see whose address it talks to. It names the connection to its router, exactly
# as it sees it itself ( one datagram ); the router finds in its table of connections where that connection really came
# from, and drops what comes from that address next, on every port, for the time asked - then forgets it. Nobody lifts a
# ban: it ends. This
# script puts on the
# router what hears the server: a table of nftables whose elements time out, a listener, a service that keeps both, this
# command, and - on OpenWrt with LuCI - a page with the addresses banned now and a button to let one in again.
#
# The router is an OpenWrt ( the listener is ucode, the service is procd ) or any Linux with nftables ( perl, systemd ): the
# machine in front of the server, or the server's own machine when it has the public address itself ( from=127.0.0.1 ).
#
# Put it on the router and run it there as root:
#
#   ssh root@router 'cat > /tmp/adhoc-ban.sh && sh /tmp/adhoc-ban.sh install from=192.168.1.10' < adhoc-ban.sh
#
# A server with the public address itself, no router in front: the same on its own machine, the server's router 127.0.0.1:8699
#
#   sudo sh adhoc-ban.sh install from=127.0.0.1
#
#   install [port=8699] [token=<32 hex>] from=<address> ... [never=<address> ...]
#                        from   - the machines of the servers: only they are heard
#                        token  - what the servers sign their word with; none given - one is made and printed: set it in the server
#                        never  - addresses never banned: the other routers and machines of the network
#                        port   - UDP, where the listener hears; the same number in the server
#   install -            the same settings, a line each, from the standard input ( the token then is in no command line )
#   list                 the addresses banned now and how long each has left
#   count                two numbers: banned now, banned in the last 24 hours
#   recent               the bans of the last 24 hours, the newest first: the moment, the address, the seconds
#   unban <address>      lets an address in again ( an IPv6 one - its /64 )
#   ban <address> [seconds]   bans one by hand, 600 s unless said
#   status               is it installed, does the listener run, how many are banned
#   uninstall            takes everything off the router
#
# After `install` the same commands are `adhoc-ban list`, `adhoc-ban unban 203.0.113.9` and so on.
#
# The word of a server, UDP, 55 bytes, integers alone, each the high byte first:
#     token 16 | own address 16 | peer address 16 | own port 2 | peer port 2 | seconds 2 | protocol 1
# The four values are those of a connection as the server has it: its own address and port, the peer's address and port. An
# address is 16 bytes always - an IPv4 one as the IPv4-mapped ::ffff:a.b.c.d; an own address of zeros - the server could not
# know it ( a listener bound to every address ), the other three values find the connection. The protocol: 6 - TCP, 17 - UDP.
# The answer:
#     1 byte: 1 - the source of that connection is in the set for that time, 0 - it is not
# The four values are the key the kernel keeps the connection under in its table ( conntrack: the side that answers ), so one
# connection is found, or none. Where it really came from is what is banned. No such connection - nothing is banned; a closed
# one stays in the table for some seconds. An IPv6 address is banned as the /64 it sits in. No longer than an hour, whatever
# is asked. Only an address of the outside is ever banned, never one of `never`.

SELF=/usr/sbin/adhoc-ban
# the bans of the last day, a line each - epoch seconds, the address banned, the seconds: in memory, for `count`, `recent`
# and the page
STATE=/run/adhoc-ban; [ -f /etc/openwrt_release ] && STATE=/tmp/adhoc-ban
LIB=/usr/libexec/adhoc-ban
CONF=/etc/adhoc-ban
LUCI="/usr/share/luci/menu.d/luci-app-adhoc-ban.json /usr/share/rpcd/acl.d/luci-app-adhoc-ban.json /usr/libexec/rpcd/adhoc-ban /www/luci-static/resources/view/adhoc-ban.js"

openwrt() { [ -f /etc/openwrt_release ]; }
running() { pgrep -f '[a]dhoc-ban/listen' >/dev/null 2>&1; }
fail() { echo "adhoc-ban: $*" >&2; exit 1; }

# an address as nftables takes it, and its set: digits, hex, dots, colons, a slash - nothing a shell or nft would read otherwise
element() {
	case "$1" in ''|*[!0-9a-fA-F:./]*) return 1 ;; esac
	case "$1" in *:*/*) SET=v6; ELEMENT=$1 ;; *:*) SET=v6; ELEMENT=$1/64 ;; *) SET=v4; ELEMENT=$1 ;; esac
}

# the bans of the last 24 hours, the oldest first; the older ones are dropped from the file on the way
day() {
	[ -f $STATE/log ] || return 0
	awk -v t=$(($(date +%s) - 86400)) '$1 > t' $STATE/log > $STATE/log.new 2>/dev/null && mv -f $STATE/log.new $STATE/log
	cat $STATE/log
}

# banned now and banned in the last 24 hours, two numbers
counts() {
	echo "$(bans | wc -l | tr -d ' ') $(day | wc -l | tr -d ' ')"
}

# the addresses banned now, a line each: the address, the time it has left
bans() {
	for set in v4 v6; do
		nft list set inet adhoc_ban $set 2>/dev/null | tr '\n\t' '  ' | awk '{
			a = index($0, "elements = {"); if (!a) exit
			s = substr($0, a + 12); s = substr(s, 1, index(s, "}") - 1)
			n = split(s, e, ",")
			for (i = 1; i <= n; i++) {
				m = split(e[i], w, " "); left = "-"
				for (j = 1; j <= m; j++) if (w[j] == "expires") left = w[j + 1]
				sub(/[0-9]+ms$/, "", left); if (left == "") left = "0s"
				if (m) print w[1], left
			}
		}'
	done
}

table() {
	cat > $LIB/table.nft <<'ADHOC_BAN_NFT'
# AdHoc: the addresses banned for a time. A table of its own: no firewall of the machine touches it. A new connection from
# an address of the sets is dropped before the forwards of the router; what a machine behind the router started itself goes
# on. The elements time out by themselves. Loaded again as it is: the bans there are stay.
add table inet adhoc_ban
add set inet adhoc_ban v4 { type ipv4_addr; flags timeout; size 65536; }
add set inet adhoc_ban v6 { type ipv6_addr; flags interval, timeout; }
add chain inet adhoc_ban pre { type filter hook prerouting priority -150; policy accept; }
flush chain inet adhoc_ban pre
add rule inet adhoc_ban pre ct state new ip saddr @v4 counter drop
add rule inet adhoc_ban pre ct state new ip6 saddr @v6 counter drop
ADHOC_BAN_NFT
}

listener_ucode() {
	cat > $LIB/listen.uc <<'ADHOC_BAN_UC'
// AdHoc: the listener of the bans on OpenWrt. What it hears and answers - in /usr/sbin/adhoc-ban, which wrote this file.
import * as socket from 'socket';
import { readfile, open, mkdir } from 'fs';

const LONGEST = 3600, WORD = 55, MOMENTS = '/tmp/adhoc-ban/log';
mkdir('/tmp/adhoc-ban');
let port = 8699, token = '', from = {}, never = {};
for (let line in split(readfile('/etc/adhoc-ban') ?? '', '\n')) {
	const at = index(line, '=');
	if (at < 1)
		continue;
	const name = substr(line, 0, at), value = trim(substr(line, at + 1));
	if (name == 'port')
		port = +value;
	else if (name == 'token')
		token = hexdec(value);
	else if (name == 'from')
		from[value] = true;
	else if (name == 'never')
		never[value] = true;
}
if (length(token) != 16) {
	warn('adhoc-ban: /etc/adhoc-ban has no token\n');
	exit(1);
}

// the 16 bytes of an address at `at` of the word, as the kernel writes an address in its table of connections: a.b.c.d for
// an IPv4-mapped one, the eight groups in full for an IPv6 one
function written(data, at) {
	let mapped = ord(data, at + 10) == 0xff && ord(data, at + 11) == 0xff;
	for (let i = 0; mapped && i < 10; i++)
		mapped = ord(data, at + i) == 0;
	if (mapped)
		return sprintf('%d.%d.%d.%d', ord(data, at + 12), ord(data, at + 13), ord(data, at + 14), ord(data, at + 15));
	const g = [];
	for (let i = 0; i < 16; i += 2)
		push(g, sprintf('%04x', ord(data, at + i) << 8 | ord(data, at + i + 1)));
	return join(':', g);
}

// Whose connection it is. The kernel keeps a connection ( conntrack ) as the side that began and the side that answers; the
// four values of the word are the side that answers, and a connection has only one such. Where it really came from - the
// source of the side that began -, or null: no such connection. An own address of zeros is one the server could not know
// ( a listener bound to every address of its machine ): the other three values find the connection then.
function source(proto, own, sport, peer, dport) {
	const any = own == '0.0.0.0' || own == '0000:0000:0000:0000:0000:0000:0000:0000';
	for (let line in split(readfile('/proc/net/nf_conntrack') ?? '', '\n')) {
		const f = split(trim(line), /[ \t]+/);
		if (f[2] != proto)
			continue;
		const src = [], dst = [], sp = [], dp = [];
		for (let x in f) {
			if (substr(x, 0, 4) == 'src=')
				push(src, substr(x, 4));
			else if (substr(x, 0, 4) == 'dst=')
				push(dst, substr(x, 4));
			else if (substr(x, 0, 6) == 'sport=')
				push(sp, +substr(x, 6));
			else if (substr(x, 0, 6) == 'dport=')
				push(dp, +substr(x, 6));
		}
		if (length(src) == 2 && (any || src[1] == own) && dst[1] == peer && sp[1] == sport && dp[1] == dport)
			return src[0];
	}
	return null;
}

// an address as the set takes it, when it is of the outside and not one of `never`: [ set, element ]; null - not to be banned
function banned(address) {
	if (index(address, ':') < 0) {
		const b = map(split(address, '.'), (x) => +x);
		if (length(b) != 4 || never[address] || b[0] == 0 || b[0] == 10 || b[0] == 127 || b[0] >= 224 || (b[0] == 172 && b[1] >= 16 && b[1] < 32) ||
			(b[0] == 192 && b[1] == 168) || (b[0] == 169 && b[1] == 254) || (b[0] == 100 && b[1] >= 64 && b[1] < 128))
			return null;
		return [ 'v4', address ];
	}
	const g = split(address, ':');
	if (length(g) != 8 || (hex(g[0]) & 0xe000) != 0x2000)
		return null;
	return [ 'v6', sprintf('%x:%x:%x:%x::/64', hex(g[0]), hex(g[1]), hex(g[2]), hex(g[3])) ];
}

function add(set, element, seconds) {
	return system([ 'nft', 'add', 'element', 'inet', 'adhoc_ban', set, `{ ${element} timeout ${seconds}s }` ]) == 0;
}

const s = socket.create(socket.AF_INET, socket.SOCK_DGRAM);
if (!s?.setopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, true) || !s.bind({ address: '0.0.0.0', port })) {
	warn(`adhoc-ban: the UDP port ${port} is not open: ${socket.error()}\n`);
	exit(1);
}

for (;;) {
	const got = s.recvmsg(64);
	if (!got) {
		sleep(100);
		continue;
	}
	const data = got.data, who = got.address;
	if (!who || !from[who.address] || length(data) != WORD || substr(data, 0, 16) !== token)
		continue;
	const sport = ord(data, 48) << 8 | ord(data, 49), dport = ord(data, 50) << 8 | ord(data, 51);
	const seconds = min(ord(data, 52) << 8 | ord(data, 53), LONGEST);
	const proto = ord(data, 54) == 6 ? 'tcp' : ord(data, 54) == 17 ? 'udp' : null;
	const address = seconds > 0 && proto ? source(proto, written(data, 16), sport, written(data, 32), dport) : null;
	const to = address ? banned(address) : null;
	let ok = !!to;
	// the table is gone - somebody flushed the rules: it is loaded again, the bans of before are lost with it
	if (ok && !add(to[0], to[1], seconds))
		ok = system([ 'nft', '-f', '/usr/libexec/adhoc-ban/table.nft' ]) == 0 && add(to[0], to[1], seconds);
	if (ok) {
		// the ban for the history of a day: the moment, the address banned, the seconds ( `adhoc-ban recent` keeps one day of them )
		const f = open(MOMENTS, 'a');
		if (f) {
			f.write(`${time()} ${to[1]} ${seconds}\n`);
			f.close();
		}
	}
	s.send(ok ? '\x01' : '\x00', 0, who);
}
ADHOC_BAN_UC
}

listener_perl() {
	cat > $LIB/listen.pl <<'ADHOC_BAN_PL'
#!/usr/bin/perl
# AdHoc: the listener of the bans on a Linux. What it hears and answers - in /usr/sbin/adhoc-ban, which wrote this file. Only
# perl and its own modules, those of perl-base of Debian too.
use strict;
use warnings;
use IO::Socket::INET;
use Socket qw(sockaddr_in inet_ntoa inet_pton AF_INET AF_INET6);

my ($LONGEST, $WORD) = (3600, 55);
my ($port, $token, %from, %never) = (8699, '');
open(my $conf, '<', $ENV{ADHOC_BAN_CONF} || '/etc/adhoc-ban') or die "adhoc-ban: no settings: $!\n";
while (my $line = <$conf>) {
	next unless $line =~ /^(\w+)=\s*(.*?)\s*$/;
	if ($1 eq 'port') { $port = $2 + 0 }
	elsif ($1 eq 'token') { $token = pack('H*', $2) }
	elsif ($1 eq 'from') { $from{$2} = 1 }
	elsif ($1 eq 'never') { $never{$2} = 1 }
}
close($conf);
die "adhoc-ban: the settings have no token\n" unless length($token) == 16;
my @nft = split(' ', $ENV{ADHOC_BAN_NFT} || 'nft');
my $TABLE = $ENV{ADHOC_BAN_TABLE} || '/proc/net/nf_conntrack';
my $STATE = $ENV{ADHOC_BAN_STATE} || '/run/adhoc-ban';
mkdir($STATE);

# the 16 bytes of an address of the word as the bytes the kernel's own writing of it gives: 4 for an IPv4-mapped one
sub bytes {
	my ($a) = @_;
	return substr($a, 0, 12) eq ("\0" x 10) . "\xff\xff" ? substr($a, 12) : $a;
}

# an address written in the table of connections, as its bytes; '' - not an address
sub read_address {
	my ($text) = @_;
	return (inet_pton($text =~ /:/ ? AF_INET6 : AF_INET, $text) // '');
}

# Whose connection it is. The kernel keeps a connection ( conntrack ) as the side that began and the side that answers; the
# four values of the word are the side that answers, and a connection has only one such. Where it really came from - the
# source of the side that began -, or undef: no such connection. An own address of zeros is one the server could not know
# ( a listener bound to every address of its machine ): the other three values find the connection then. The table is the
# file of the kernel, or what the command conntrack lists where the kernel gives no file.
sub source {
	my ($proto, $own, $sport, $peer, $dport) = @_;
	my $any = $own =~ /^\0+$/;
	my $table;
	open($table, '<', $TABLE) or open($table, '-|', "conntrack -L -p $proto 2>/dev/null") or return undef;
	my $found;
	while (my $line = <$table>) {
		next unless $line =~ /(?:^|\s)$proto\s/;
		my (@src, @dst, @sp, @dp);
		for (split(' ', $line)) {
			if (/^src=(.+)/) { push @src, $1 }
			elsif (/^dst=(.+)/) { push @dst, $1 }
			elsif (/^sport=(\d+)/) { push @sp, $1 }
			elsif (/^dport=(\d+)/) { push @dp, $1 }
		}
		next unless @src == 2 && @dst == 2 && @sp == 2 && @dp == 2 && $sp[1] == $sport && $dp[1] == $dport
			&& ($any || read_address($src[1]) eq $own) && read_address($dst[1]) eq $peer;
		$found = $src[0];
		last;
	}
	close($table);
	return $found;
}

# an address as the set takes it, when it is of the outside and not one of `never`: ( set, element ); nothing - not to be banned
sub banned {
	my ($address) = @_;
	if ($address !~ /:/) {
		my @b = split(/\./, $address);
		return () if @b != 4 || $never{$address} || $b[0] == 0 || $b[0] == 10 || $b[0] == 127 || $b[0] >= 224 || ($b[0] == 172 && $b[1] >= 16 && $b[1] < 32) ||
			($b[0] == 192 && $b[1] == 168) || ($b[0] == 169 && $b[1] == 254) || ($b[0] == 100 && $b[1] >= 64 && $b[1] < 128);
		return ('v4', $address);
	}
	my @g = unpack('n8', read_address($address));
	return () if @g != 8 || ($g[0] & 0xe000) != 0x2000;
	return ('v6', sprintf('%x:%x:%x:%x::/64', @g[0 .. 3]));
}

sub add {
	my ($set, $element, $seconds) = @_;
	return system(@nft, 'add', 'element', 'inet', 'adhoc_ban', $set, "{ $element timeout ${seconds}s }") == 0;
}

my $s = IO::Socket::INET->new(Proto => 'udp', LocalAddr => '0.0.0.0', LocalPort => $port, ReuseAddr => 1)
	or die "adhoc-ban: the UDP port $port is not open: $!\n";

for (;;) {
	my $who = $s->recv(my $data, 64);
	if (!defined $who) {
		select(undef, undef, undef, 0.1);
		next;
	}
	my (undef, $ip) = sockaddr_in($who);
	next unless $from{inet_ntoa($ip)} && length($data) == $WORD && substr($data, 0, 16) eq $token;
	my ($sport, $dport, $seconds, $number) = unpack('n3 C', substr($data, 48));
	$seconds = $LONGEST if $seconds > $LONGEST;
	my $proto = $number == 6 ? 'tcp' : $number == 17 ? 'udp' : undef;
	my $address = $seconds > 0 && $proto ? source($proto, bytes(substr($data, 16, 16)), $sport, bytes(substr($data, 32, 16)), $dport) : undef;
	my ($set, $element) = defined $address ? banned($address) : ();
	my $ok = defined $set;
	# the table is gone - somebody flushed the rules: it is loaded again, the bans of before are lost with it
	$ok = system(@nft, '-f', '/usr/libexec/adhoc-ban/table.nft') == 0 && add($set, $element, $seconds) if $ok && !add($set, $element, $seconds);
	# the ban for the history of a day: the moment, the address banned, the seconds ( `adhoc-ban recent` keeps one day of them )
	if ($ok && open(my $moments, '>>', "$STATE/log")) {
		print $moments time(), " $element $seconds\n";
		close($moments);
	}
	$s->send($ok ? "\x01" : "\x00", 0, $who);
}
ADHOC_BAN_PL
}

service_procd() {
	cat > /etc/init.d/adhoc-ban <<'ADHOC_BAN_INIT'
#!/bin/sh /etc/rc.common
# AdHoc: addresses banned for a time - the table of nftables with its sets, and the listener that fills them by the word of
# the servers behind this router. /usr/sbin/adhoc-ban wrote it.

START=96
STOP=10
USE_PROCD=1

start_service() {
	nft -f /usr/libexec/adhoc-ban/table.nft || return 1
	procd_open_instance
	procd_set_param command /usr/bin/ucode /usr/libexec/adhoc-ban/listen.uc
	# its settings or its code changed - it starts again
	procd_set_param file /etc/adhoc-ban /usr/libexec/adhoc-ban/listen.uc
	# started again whenever it ends, with no end to the tries: 5 s between them
	procd_set_param respawn 3600 5 0
	procd_set_param stderr 1
	procd_close_instance
}

stop_service() {
	nft delete table inet adhoc_ban 2>/dev/null
}

# loading leaves the bans there are; procd starts the listener again only when its files changed
restart() {
	start
}
ADHOC_BAN_INIT
	chmod 755 /etc/init.d/adhoc-ban
	mkdir -p /lib/upgrade/keep.d
	printf '%s\n' $SELF $LIB $CONF /etc/init.d/adhoc-ban /lib/upgrade/keep.d/adhoc-ban $LUCI > /lib/upgrade/keep.d/adhoc-ban
}

service_systemd() {
	cat > /etc/systemd/system/adhoc-ban.service <<ADHOC_BAN_UNIT
# AdHoc: addresses banned for a time - the table of nftables with its sets, and the listener that fills them by the word of
# the servers. /usr/sbin/adhoc-ban wrote it.
[Unit]
Description=AdHoc: addresses banned for a time
After=network.target

[Service]
ExecStartPre=$(command -v nft) -f $LIB/table.nft
ExecStart=$(command -v perl) $LIB/listen.pl
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
ADHOC_BAN_UNIT
}

# the page of LuCI: the addresses banned now, a button to let one in again
luci() {
	mkdir -p /usr/share/luci/menu.d /usr/share/rpcd/acl.d /usr/libexec/rpcd /www/luci-static/resources/view
	cat > /usr/share/luci/menu.d/luci-app-adhoc-ban.json <<'ADHOC_BAN_MENU'
{
	"admin/services/adhoc-ban": {
		"title": "AdHoc Ban",
		"order": 91,
		"action": { "type": "view", "path": "adhoc-ban" },
		"depends": { "acl": [ "luci-app-adhoc-ban" ] }
	}
}
ADHOC_BAN_MENU
	cat > /usr/share/rpcd/acl.d/luci-app-adhoc-ban.json <<'ADHOC_BAN_ACL'
{
	"luci-app-adhoc-ban": {
		"description": "Grant access to AdHoc Ban",
		"read": { "ubus": { "adhoc-ban": [ "bans" ] } },
		"write": { "ubus": { "adhoc-ban": [ "unban" ] } }
	}
}
ADHOC_BAN_ACL
	cat > /usr/libexec/rpcd/adhoc-ban <<'ADHOC_BAN_RPCD'
#!/bin/sh
# AdHoc Ban for the page of LuCI: `ubus call adhoc-ban bans` - the addresses banned now; `ubus call adhoc-ban unban
# '{ "address": "203.0.113.9" }'` - lets one in again. Both by /usr/sbin/adhoc-ban.
case "$1" in
list) echo '{ "bans": {}, "unban": { "address": "" } }' ;;
call)
	case "$2" in
	bans) exec /usr/sbin/adhoc-ban json ;;
	unban)
		. /usr/share/libubox/jshn.sh
		json_load "$(cat)" 2>/dev/null
		json_get_var address address
		if /usr/sbin/adhoc-ban unban "$address" >/dev/null 2>&1; then echo '{ "done": true }'; else echo '{ "done": false }'; fi
		;;
	esac
	;;
esac
ADHOC_BAN_RPCD
	chmod 755 /usr/libexec/rpcd/adhoc-ban
	cat > /www/luci-static/resources/view/adhoc-ban.js <<'ADHOC_BAN_VIEW'
'use strict';
'require view';
'require rpc';
'require poll';
'require ui';
'require dom';

// The page of AdHoc Ban: the addresses the servers behind this router had banned, how long each has left, a button to let
// one in again. Nothing to set here: the bans come from the servers and end by themselves.

var callBans = rpc.declare({ object: 'adhoc-ban', method: 'bans' });
var callUnban = rpc.declare({ object: 'adhoc-ban', method: 'unban', params: [ 'address' ] });

// Where an address is looked up: what the world knows of it - the country and the city, the network that holds it, whether
// it is reported for abuse. A click opens the one chosen last; the right button lists them all, and the one taken there is
// the one of the next click ( kept by this browser ).
var GEO = [
	[ 'DNSlytics', 'https://search.dnslytics.com/ip/%s' ],
	[ 'ipinfo.io', 'https://ipinfo.io/%s' ],
	[ 'AbuseIPDB', 'https://www.abuseipdb.com/check/%s' ],
	[ 'IP2Location', 'https://www.ip2location.com/demo/%s' ],
	[ 'Shodan', 'https://www.shodan.io/host/%s' ],
	[ 'Censys', 'https://search.censys.io/hosts/%s' ],
	[ 'BGP of Hurricane Electric', 'https://bgp.he.net/ip/%s' ]
];

function geoChosen() {
	try {
		var i = +window.localStorage.getItem('adhoc-ban.geo');
		return GEO[i] ? i : 0;
	} catch (e) { return 0; }
}

function geoOpen(i, address) {
	try { window.localStorage.setItem('adhoc-ban.geo', String(i)); } catch (e) {}
	window.open(GEO[i][1].format(address), '_blank', 'noopener');
}

// the address as a link to the service chosen last; the right button - the menu of them all. An IPv6 one is banned as its
// /64: its first address is looked up
function geo(address) {
	// digits, hex, dots and colons alone: as it is in the path of a link, a colon of IPv6 not escaped - services read it so
	var ip = address.replace(/\/\d+$/, '').replace(/::$/, '::1').replace(/[^0-9a-fA-F:.]/g, '');
	return E('a', {
		'href': GEO[geoChosen()][1].format(ip),
		'target': '_blank',
		'rel': 'noopener',
		'title': _('Where is it: %s; the right button - another service').format(GEO[geoChosen()][0]),
		'click': function(ev) { ev.preventDefault(); geoOpen(geoChosen(), ip); },
		'contextmenu': function(ev) {
			ev.preventDefault();
			var old = document.getElementById('adhoc-ban-geo');
			if (old) old.remove();
			var menu = E('div', {
				'id': 'adhoc-ban-geo',
				'style': 'position:fixed;left:%dpx;top:%dpx;z-index:1000;background:var(--background-color-high, #fff);color:var(--text-color-high, #000);border:1px solid #888;border-radius:4px;padding:4px 0;box-shadow:0 2px 8px rgba(0,0,0,.4);min-width:14em'.format(ev.clientX, ev.clientY)
			}, [ E('div', { 'style': 'padding:2px 10px;opacity:.7' }, ip) ].concat(GEO.map(function(g, i) {
				return E('div', {
					'style': 'padding:3px 10px;cursor:pointer' + (i == geoChosen() ? ';font-weight:bold' : ''),
					'mouseover': function(e) { e.target.style.background = 'rgba(128,128,128,.3)'; },
					'mouseout': function(e) { e.target.style.background = ''; },
					'click': function() { menu.remove(); geoOpen(i, ip); }
				}, g[0]);
			})));
			document.body.appendChild(menu);
			var away = function(e) {
				if (!menu.contains(e.target)) {
					menu.remove();
					document.removeEventListener('mousedown', away, true);
				}
			};
			document.addEventListener('mousedown', away, true);
		}
	}, address);
}

function table(r, again) {
	var bans = (r && r.bans) || [], day = ((r && r.day) || []).slice().reverse();
	var rows = bans.map(function(b) {
		return E('tr', { 'class': 'tr' }, [
			E('td', { 'class': 'td' }, geo(b.address)),
			E('td', { 'class': 'td' }, b.left),
			E('td', { 'class': 'td right' }, E('button', { 'class': 'btn cbi-button', 'click': function(ev) {
				ev.target.disabled = true;
				return callUnban(b.address).then(function(done) {
					if (!done || !done.done)
						ui.addNotification(null, E('p', _('The address was not let in: %s').format(b.address)), 'warning');
					return again();
				});
			} }, _('Unban')))
		]);
	});
	// the bans of the last 24 hours, the newest first: when, which address, for how long - those over already too
	var past = day.map(function(b) {
		return E('tr', { 'class': 'tr' }, [
			E('td', { 'class': 'td' }, new Date(b.at * 1000).toLocaleString()),
			E('td', { 'class': 'td' }, geo(b.address)),
			E('td', { 'class': 'td' }, b.seconds >= 60 && b.seconds % 60 == 0 ? _('%d min').format(b.seconds / 60) : _('%d s').format(b.seconds))
		]);
	});
	return E('div', {}, [
		E('p', {}, r && r.running ? _('The listener runs. Banned now: %d, in the last 24 hours: %d').format(bans.length, day.length) : E('strong', {}, _('The listener does not run: nothing is banned.'))),
		E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr table-titles' }, [ E('th', { 'class': 'th' }, _('Address')), E('th', { 'class': 'th' }, _('Left')), E('th', { 'class': 'th' }, '') ])
		].concat(rows.length ? rows : [ E('tr', { 'class': 'tr placeholder' }, E('td', { 'class': 'td' }, E('em', {}, _('No address is banned now.')))) ])),
		E('h3', {}, _('The last 24 hours')),
		E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr table-titles' }, [ E('th', { 'class': 'th' }, _('When')), E('th', { 'class': 'th' }, _('Address')), E('th', { 'class': 'th' }, _('For')) ])
		].concat(past.length ? past : [ E('tr', { 'class': 'tr placeholder' }, E('td', { 'class': 'td' }, E('em', {}, _('No ban in the last 24 hours.')))) ]))
	]);
}

return view.extend({
	load: function() { return callBans(); },
	render: function(first) {
		var body = E('div', {});
		var draw = function(r) { dom.content(body, table(r, again)); };
		var again = function() { return callBans().then(draw); };
		draw(first);
		poll.add(again, 5);
		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, _('AdHoc Ban')),
			E('div', { 'class': 'cbi-map-descr' }, _('Addresses of the outside the servers behind this router asked to keep away. A server tells the address, this router drops what comes from it for the time asked and then forgets it. An address of IPv6 is banned as its /64.')),
			body
		]);
	},
	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});
ADHOC_BAN_VIEW
	rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache 2>/dev/null
	/etc/init.d/rpcd reload >/dev/null 2>&1 || true
}

install() {
	umask 022 # what is written here is for the services of the router to read; the settings alone are for root only
	[ "$(id -u)" = 0 ] || fail "as root"
	command -v nft >/dev/null || fail "no nft here: nftables is what keeps the bans"
	case "$0" in */*) [ -f "$0" ] || fail "run it from a file: sh /tmp/adhoc-ban.sh install ..." ;; *) fail "run it from a file: sh /tmp/adhoc-ban.sh install ..." ;; esac
	port=8699 token= from= never=
	if [ "$1" = - ]; then set -- $(cat); fi
	for arg in "$@"; do
		value=${arg#*=}
		case "$value" in *[!0-9a-fA-F:.]*) fail "not a value: $arg" ;; esac
		case "$arg" in
		port=*) port=$value ;;
		token=*) token=$value ;;
		from=*) from="$from $value" ;;
		never=*) never="$never $value" ;;
		*) fail "not a setting: $arg" ;;
		esac
	done
	[ -n "$from" ] || fail "from=<the address of the server's machine> is needed: only it is heard"
	made=
	if [ -z "$token" ]; then
		token=$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')
		made=1
	fi
	[ ${#token} = 32 ] || fail "the token is 32 hex digits"
	if openwrt; then
		{ ucode -e 'import * as socket from "socket";' 2>/dev/null || apk add ucode-mod-socket >/dev/null 2>&1 || opkg install ucode-mod-socket >/dev/null 2>&1; } </dev/null ||
			fail "the socket module of ucode ( ucode-mod-socket ) is missing and does not install"
	else
		command -v perl >/dev/null || fail "no perl here: the listener is perl"
		# a server's own machine forwards nothing: its table of connections may be not loaded yet ( the rules of the table load it )
		modprobe nf_conntrack 2>/dev/null
		[ -r /proc/net/nf_conntrack ] || command -v conntrack >/dev/null || fail "the table of connections of the kernel is not readable here: install conntrack"
		command -v systemctl >/dev/null || fail "no systemd here: the service is a unit of systemd"
	fi
	mkdir -p $LIB
	[ "$0" -ef $SELF ] || cp "$0" $SELF
	chmod 755 $SELF
	( umask 077; { echo "port=$port"; echo "token=$token"; for a in $from; do echo "from=$a"; done; for a in $never; do echo "never=$a"; done; } > $CONF )
	table
	if openwrt; then
		rm -f $LIB/listen.pl
		listener_ucode
		service_procd
		[ -d /usr/share/luci ] && luci
		/etc/init.d/adhoc-ban enable
		/etc/init.d/adhoc-ban restart
	else
		rm -f $LIB/listen.uc
		listener_perl
		service_systemd
		systemctl daemon-reload
		systemctl enable adhoc-ban >/dev/null 2>&1
		systemctl restart adhoc-ban
	fi
	sleep 1
	if ! running; then
		echo "adhoc-ban: the listener did not start:" >&2
		if openwrt; then logread -e adhoc-ban 2>/dev/null | tail -n 3 >&2; else journalctl -u adhoc-ban -n 3 --no-pager 2>/dev/null >&2; fi
		exit 1
	fi
	echo "adhoc-ban: installed; UDP $port hears$from"
	[ -z "$made" ] || echo "adhoc-ban: the token, for the setting of the server: $token"
}

uninstall() {
	[ "$(id -u)" = 0 ] || fail "as root"
	if openwrt; then
		/etc/init.d/adhoc-ban stop >/dev/null 2>&1
		/etc/init.d/adhoc-ban disable >/dev/null 2>&1
		rm -f /etc/init.d/adhoc-ban /lib/upgrade/keep.d/adhoc-ban $LUCI
		rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache 2>/dev/null
		/etc/init.d/rpcd reload >/dev/null 2>&1
	else
		systemctl disable --now adhoc-ban >/dev/null 2>&1
		rm -f /etc/systemd/system/adhoc-ban.service
		systemctl daemon-reload 2>/dev/null
	fi
	nft delete table inet adhoc_ban 2>/dev/null
	rm -rf $LIB $CONF $SELF $STATE
	echo "adhoc-ban: taken off"
}

case "$1" in
install) shift; install "$@" ;;
uninstall) uninstall ;;
list) bans ;;
count) counts ;;
recent) day | awk 'NF == 3 { l[++n] = $0 } END { for (i = n; i > 0; i--) print l[i] }' | awk '{ printf "%s %s %s s\n", strftime("%Y-%m-%d %H:%M:%S", $1), $2, $3 }' ;;
json)
	printf '{ "running": %s, "bans": [' "$(running && echo true || echo false)"
	# the comma in parentheses: a bare `>` among the arguments of printf is a redirection for awk
	bans | awk '{ printf "%s{ \"address\": \"%s\", \"left\": \"%s\" }", (NR > 1 ? ", " : " "), $1, $2 }'
	printf ' ], "day": ['
	# a moment without an address and its time ( a line of an older version of this script ) is counted, not listed
	day | awk 'NF == 3' | tail -n 100 | awk '{ printf "%s{ \"at\": %s, \"address\": \"%s\", \"seconds\": %s }", (NR > 1 ? ", " : " "), $1, $2, $3 }'
	printf ' ] }\n'
	;;
unban)
	element "$2" || fail "not an address: $2"
	nft delete element inet adhoc_ban $SET "{ $ELEMENT }" || fail "$ELEMENT is not banned"
	echo "adhoc-ban: $ELEMENT is let in again"
	;;
ban)
	element "$2" || fail "not an address: $2"
	case "${3:-600}" in *[!0-9]*) fail "not seconds: $3" ;; esac
	nft add element inet adhoc_ban $SET "{ $ELEMENT timeout ${3:-600}s }" || fail "$ELEMENT is not banned: is adhoc-ban installed?"
	echo "adhoc-ban: $ELEMENT is banned for ${3:-600} s"
	;;
status)
	[ -f $CONF ] || { echo "not installed"; exit 1; }
	set -- $(counts)
	echo "installed; the listener $(running && echo runs || echo "does not run"), UDP $(sed -n 's/^port=//p' $CONF), hears $(sed -n 's/^from=//p' $CONF | tr '\n' ' '); banned now: $1, in 24 hours: $2"
	running
	;;
*)
	sed -n '2,/^$/{s/^# \{0,1\}//;p}' "$0"
	exit 1
	;;
esac
