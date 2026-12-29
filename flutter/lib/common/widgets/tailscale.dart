import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../../common.dart';
import '../../consts.dart';
import '../../models/platform_model.dart';

enum TailscaleStatus { notInstalled, off, on }

/// Tailscale gives each device an address in 100.64.0.0/10. Mobile carriers use that range too,
/// so the interface has to be a VPN one as well.
bool isTailscaleAddress(String interfaceName, String address) {
  final parts = address.split('.').map(int.tryParse).toList();
  return parts.length == 4 &&
      parts[0] == 100 &&
      (parts[1] ?? 0) >= 64 &&
      (parts[1] ?? 0) <= 127 &&
      RegExp(r'^(utun|tun|tailscale)', caseSensitive: false)
          .hasMatch(interfaceName);
}

class Tailscale {
  static String? _firstExisting(List<String> paths) {
    for (final path in paths) {
      if (File(path).existsSync()) return path;
    }
    return null;
  }

  static String get _windowsDir =>
      '${Platform.environment['ProgramFiles'] ?? r'C:\Program Files'}\\Tailscale';

  static String? get _cli {
    if (isMacOS) {
      return _firstExisting([
        '/Applications/Tailscale.app/Contents/MacOS/Tailscale',
        '/opt/homebrew/bin/tailscale',
        '/usr/local/bin/tailscale',
      ]);
    }
    if (isWindows) return _firstExisting(['$_windowsDir\\tailscale.exe']);
    return _firstExisting([
      '/usr/bin/tailscale',
      '/usr/sbin/tailscale',
      '/usr/local/bin/tailscale',
      '/snap/bin/tailscale',
    ]);
  }

  static Future<String?> address() async {
    for (final interface
        in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final address in interface.addresses) {
        if (isTailscaleAddress(interface.name, address.address)) {
          return address.address;
        }
      }
    }
    return null;
  }

  static Future<bool> isInstalled() async {
    if (isAndroid) return gFFI.invokeMethod('is_tailscale_installed');
    if (isIOS) return canLaunchUrlString('tailscale://');
    return _cli != null;
  }

  static Future<(TailscaleStatus, String?)> status() async {
    final address = await Tailscale.address();
    if (address != null) return (TailscaleStatus.on, address);
    return (
      await isInstalled() ? TailscaleStatus.off : TailscaleStatus.notInstalled,
      null
    );
  }

  static Future<void> install() async {
    await launchUrlString(
        isAndroid
            ? 'https://play.google.com/store/apps/details?id=com.tailscale.ipn'
            : isIOS
                ? 'https://apps.apple.com/app/tailscale/id1470499037'
                : 'https://tailscale.com/download',
        mode: LaunchMode.externalApplication);
  }

  // The Linux package has no window to open.
  static bool get canOpen => !isLinux;

  static Future<void> open() async {
    if (isAndroid) {
      await gFFI.invokeMethod('open_tailscale');
    } else if (isIOS) {
      await launchUrlString('tailscale://');
    } else if (isMacOS) {
      await Process.run('/usr/bin/open', ['-a', 'Tailscale']);
    } else if (isWindows) {
      await Process.start('$_windowsDir\\tailscale-ipn.exe', [],
          mode: ProcessStartMode.detached);
    }
  }

  /// Returns what went wrong, or null.
  static Future<String?> turnOn() async {
    if (isAndroid) {
      await gFFI.invokeMethod('connect_tailscale');
      return null;
    }
    // iOS lets only Tailscale itself, or the user, turn its VPN on.
    if (isIOS) {
      await open();
      return null;
    }
    // The command needs the app running; `-g` leaves its window in the background.
    if (isMacOS) {
      await Process.run('/usr/bin/open', ['-g', '-a', 'Tailscale']);
    }
    // Without flags, `up` keeps the user's Tailscale settings.
    final process = await Process.start(_cli!, ['up'],
        environment: {'TAILSCALE_BE_CLI': '1'});
    final output = StringBuffer();
    var signingIn = false;
    void onLine(String line) {
      output.writeln(line);
      final url = RegExp(r'^\s*(https://\S+)\s*$').firstMatch(line)?.group(1);
      if (url != null && !signingIn) {
        signingIn = true;
        launchUrlString(url);
      }
    }

    for (final stream in [process.stdout, process.stderr]) {
      stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(onLine);
    }
    // It keeps running until the user has signed in.
    final exitCode = await process.exitCode
        .timeout(const Duration(seconds: 20), onTimeout: () => 0);
    return exitCode == 0 ? null : output.toString().trim();
  }
}

/// Without one, devices can only be reached by address.
bool hasIdServer() =>
    bind.mainGetOptionSync(key: 'custom-rendezvous-server').isNotEmpty;

bool isDirectAccessOn() => option2bool(
    kOptionDirectServer, bind.mainGetOptionSync(key: kOptionDirectServer));

bool isLanAddress(String interfaceName, String address) =>
    RegExp(r'^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)').hasMatch(address) &&
    !RegExp(r'^(utun|tun|bridge|vmnet|docker|veth|virbr|vethernet)',
            caseSensitive: false)
        .hasMatch(interfaceName);

/// The address other devices can use for this one: Tailscale's, which works from anywhere, or
/// else the one on the local network.
Future<String?> directAddress() async {
  final tailscale = await Tailscale.address();
  if (tailscale != null) return tailscale;
  for (final interface
      in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    for (final address in interface.addresses) {
      if (isLanAddress(interface.name, address.address)) return address.address;
    }
  }
  return null;
}

void showTailscaleDialog() {
  gFFI.dialogManager.show((setState, close, context) => CustomAlertDialog(
        title: const Text('Tailscale'),
        content: const TailscalePanel(),
        actions: [dialogButton('Close', onPressed: close)],
        onCancel: close,
      ));
}

String _statusText(TailscaleStatus status) => translate(switch (status) {
      TailscaleStatus.on => 'Tailscale is on',
      TailscaleStatus.off => 'Tailscale is off',
      TailscaleStatus.notInstalled => 'Tailscale is not installed',
    });

/// Shows whether Tailscale is on, and opens [TailscalePanel].
class TailscaleStatusButton extends StatefulWidget {
  const TailscaleStatusButton({Key? key}) : super(key: key);

  @override
  State<TailscaleStatusButton> createState() => _TailscaleStatusButtonState();
}

class _TailscaleStatusButtonState extends State<TailscaleStatusButton> {
  TailscaleStatus? _status;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final (status, _) = await Tailscale.status();
    if (mounted && status != _status) setState(() => _status = status);
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null) return const SizedBox.shrink();
    return TextButton.icon(
      onPressed: showTailscaleDialog,
      icon: Icon(Icons.circle,
          size: 10,
          color: status == TailscaleStatus.on ? Colors.green : Colors.orange),
      label: Text(_statusText(status)),
    );
  }
}

class TailscalePanel extends StatefulWidget {
  const TailscalePanel({Key? key}) : super(key: key);

  @override
  State<TailscalePanel> createState() => _TailscalePanelState();
}

class _TailscalePanelState extends State<TailscalePanel> {
  TailscaleStatus? _status;
  String _address = '';
  String? _error;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final (status, address) = await Tailscale.status();
    if (!mounted) return;
    setState(() {
      _status = status;
      _address = address ?? '';
      if (status == TailscaleStatus.on) _error = null;
    });
  }

  Future<void> _run(Future<String?> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      error = await action();
    } catch (e) {
      error = e.toString();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    await _refresh();
  }

  Widget _button(String label, Future<String?> Function() action) =>
      ElevatedButton(
        onPressed: _busy ? null : () => _run(action),
        child: Text(translate(label)),
      );

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null) return const LinearProgressIndicator();
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(translate('tailscale-about-tip')),
        const SizedBox(height: 12),
        Row(children: [
          Icon(Icons.circle,
              size: 10,
              color:
                  status == TailscaleStatus.on ? Colors.green : Colors.orange),
          const SizedBox(width: 8),
          Flexible(
            child: Text(_statusText(status)),
          ),
          if (_address.isNotEmpty) ...[
            const SizedBox(width: 12),
            SelectableText(_address),
            IconButton(
              icon: const Icon(Icons.copy, size: 16),
              tooltip: translate('Copy'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _address));
                showToast(translate('Copied'));
              },
            ),
          ],
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 8, children: [
          if (status == TailscaleStatus.notInstalled)
            _button('Install Tailscale', () async {
              await Tailscale.install();
              return null;
            }),
          if (status == TailscaleStatus.off)
            _button('Turn on Tailscale', Tailscale.turnOn),
          if (status != TailscaleStatus.notInstalled && Tailscale.canOpen)
            _button('Open Tailscale', () async {
              await Tailscale.open();
              return null;
            }),
        ]),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text('${translate('tailscale-failed-tip')}\n$error',
              style: const TextStyle(color: Colors.red)),
        ],
        const SizedBox(height: 12),
        if (status == TailscaleStatus.notInstalled) ...[
          Text(translate('tailscale-install-tip')),
          const SizedBox(height: 8),
        ],
        Text(translate('tailscale-steps-tip')),
      ],
    );
  }
}
