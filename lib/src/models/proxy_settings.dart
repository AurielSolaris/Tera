/// The outbound HTTP proxy every BYOK request is routed through.
///
/// Tera is offline-first: the AI messaging layer is the only thing in the app
/// that opens a socket, so this is the only place a proxy can matter. A
/// disabled or incomplete proxy means direct connections, which is exactly
/// what every release before 0.3.0 did.
class ProxySettings {
  const ProxySettings({
    this.isEnabled = false,
    this.host = '',
    this.port = 8080,
    this.username,
    this.password,
    this.bypassLocal = true,
    this.allowBadCertificates = false,
  });

  /// The off switch. Everything below is remembered while it is false, so
  /// turning the proxy back on doesn't mean retyping it.
  final bool isEnabled;

  /// Hostname or IP of the proxy. No scheme — Dart's `HttpClient` speaks to
  /// HTTP proxies and tunnels HTTPS through them with CONNECT.
  final String host;
  final int port;

  /// Optional Basic credentials. Stored beside the API keys, in the same
  /// local database, and sent nowhere else.
  final String? username;
  final String? password;

  /// Skip the proxy for localhost and private-range addresses. On by default
  /// so a local llama.cpp server keeps working the moment a proxy is turned
  /// on — corporate proxies refuse to route to 127.0.0.1.
  final bool bypassLocal;

  /// Accept TLS certificates that don't validate. Needed for the MITM
  /// proxies common on corporate networks, and a genuine downgrade in
  /// security everywhere else, so it defaults off and is labelled as such.
  final bool allowBadCertificates;

  /// Whether this configuration can actually route a request. A proxy that is
  /// switched on but has no host is treated as absent rather than as an
  /// error — the request goes direct instead of failing.
  bool get isUsable =>
      isEnabled && host.trim().isNotEmpty && port > 0 && port <= 65535;

  bool get hasCredentials => (username ?? '').isNotEmpty;

  /// `host:port`, the form Dart's `findProxy` wants.
  String get authority => '${host.trim()}:$port';

  ProxySettings copyWith({
    bool? isEnabled,
    String? host,
    int? port,
    String? username,
    String? password,
    bool? bypassLocal,
    bool? allowBadCertificates,
  }) {
    return ProxySettings(
      isEnabled: isEnabled ?? this.isEnabled,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      password: password ?? this.password,
      bypassLocal: bypassLocal ?? this.bypassLocal,
      allowBadCertificates: allowBadCertificates ?? this.allowBadCertificates,
    );
  }
}

/// Hosts that never go through the proxy when [ProxySettings.bypassLocal] is
/// on: loopback, link-local, and the three private IPv4 ranges.
bool isLocalHost(String host) {
  final name = host.toLowerCase();
  if (name == 'localhost' || name.endsWith('.local')) return true;
  final address = _parseIpv4(name);
  if (address == null) {
    // IPv6 loopback, with or without brackets.
    return name == '::1' || name == '[::1]';
  }
  final [a, b, _, _] = address;
  if (a == 127 || a == 10) return true;
  if (a == 169 && b == 254) return true;
  if (a == 192 && b == 168) return true;
  if (a == 172 && b >= 16 && b <= 31) return true;
  return false;
}

/// The four octets of a dotted-quad address, or null if [value] isn't one.
List<int>? _parseIpv4(String value) {
  final parts = value.split('.');
  if (parts.length != 4) return null;
  final octets = <int>[];
  for (final part in parts) {
    final octet = int.tryParse(part);
    if (octet == null || octet < 0 || octet > 255) return null;
    octets.add(octet);
  }
  return octets;
}
