import 'dart:io';

// iPhone Personal Hotspot may be bridge100. Android names vary by vendor.
final _ignored = RegExp(
  r'^(lo\d*$|utun|tun|tap|vpn|awdl|llw|anpi|apipa|docker|veth|vmnet|vbox|virbr|br-|pdp_ip|rmnet|ccmni|clat|ipsec|wg\d|p2p|dummy|tailscale)',
  caseSensitive: false,
);

List<String> candidates(Iterable<(String, String)> entries) {
  final result = <String>{};
  for (final (name, value) in entries) {
    final ip = InternetAddress.tryParse(value);
    if (_ignored.hasMatch(name) ||
        ip == null ||
        ip.type != InternetAddressType.IPv4 ||
        ip.isLoopback ||
        ip.isLinkLocal ||
        ip.rawAddress[0] == 0 ||
        ip.rawAddress[0] >= 224) {
      continue;
    }
    result.add(ip.address);
  }
  return result.toList();
}

Future<List<String>> localAddresses() async {
  final networks = await NetworkInterface.list(type: InternetAddressType.IPv4);
  return candidates([
    for (final net in networks)
      for (final ip in net.addresses) (net.name, ip.address),
  ]);
}
