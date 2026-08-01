import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../models/proxy_settings.dart';

/// Builds the [http.Client] the AI layer sends requests through.
///
/// With no usable proxy this is a plain client and behaves exactly as Tera
/// did before 0.3.0. With one, requests go out over `dart:io`'s `HttpClient`,
/// which speaks to HTTP proxies directly and tunnels HTTPS through them with
/// CONNECT.
///
/// The caller owns the returned client and must close it.
http.Client buildHttpClient(ProxySettings settings) {
  if (!settings.isUsable) return http.Client();

  final inner = HttpClient()
    ..findProxy = (uri) => proxyRouteFor(settings, uri);

  if (settings.hasCredentials) {
    // The realm is unknown until the proxy challenges us; an empty realm
    // makes these credentials the fallback for whatever it asks for.
    inner.addProxyCredentials(
      settings.host.trim(),
      settings.port,
      '',
      HttpClientBasicCredentials(
        settings.username!,
        settings.password ?? '',
      ),
    );
  }

  if (settings.allowBadCertificates) {
    // Opt-in, for MITM proxies that re-sign TLS with a certificate this
    // device doesn't trust. Scoped to this client, which only ever talks to
    // the AI provider the user configured.
    inner.badCertificateCallback = (_, _, _) => true;
  }

  return IOClient(inner);
}

/// Where a request to [uri] should go, in the form `HttpClient.findProxy`
/// expects: `PROXY host:port`, or `DIRECT` to skip the proxy.
///
/// An unusable proxy routes everything direct, which is the behaviour Tera
/// had before there was a proxy at all.
String proxyRouteFor(ProxySettings settings, Uri uri) {
  if (!settings.isUsable) return 'DIRECT';
  if (settings.bypassLocal && isLocalHost(uri.host)) return 'DIRECT';
  return 'PROXY ${settings.authority}';
}

/// Opens and immediately closes a socket to the proxy itself.
///
/// This only ever touches the address the user typed — no third-party
/// "is the internet up" endpoint, which would be a poor fit for an app that
/// otherwise never phones home. It proves the proxy is listening and
/// reachable; whether it will *authorise* a request is what Test Connection
/// on a conversation answers.
Future<void> probeProxy(
  ProxySettings settings, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  final socket = await Socket.connect(
    settings.host.trim(),
    settings.port,
    timeout: timeout,
  );
  socket.destroy();
}
