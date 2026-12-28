import 'package:flutter_hbb/common/widgets/tailscale.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recognizes Tailscale addresses on VPN interfaces only', () {
    for (final name in ['utun4', 'tun0', 'tailscale0', 'Tailscale']) {
      expect(isTailscaleAddress(name, '100.101.102.103'), isTrue);
    }
    expect(isTailscaleAddress('rmnet_data0', '100.101.102.103'), isFalse);
    expect(isTailscaleAddress('utun4', '100.128.0.1'), isFalse);
    expect(isTailscaleAddress('utun4', '10.0.0.2'), isFalse);
  });
}
