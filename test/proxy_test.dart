import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tera/src/data/proxy_store.dart';
import 'package:tera/src/data/tera_database.dart';
import 'package:tera/src/models/proxy_settings.dart';
import 'package:tera/src/services/ai_service.dart';
import 'package:tera/src/services/proxy_http_client.dart';

void main() {
  group('ProxySettings', () {
    test('is unusable until enabled with a host and a sane port', () {
      expect(const ProxySettings().isUsable, isFalse);
      expect(
        const ProxySettings(host: 'proxy.local', port: 8080).isUsable,
        isFalse,
        reason: 'configured but switched off',
      );
      expect(
        const ProxySettings(isEnabled: true, port: 8080).isUsable,
        isFalse,
        reason: 'enabled with no host',
      );
      expect(
        const ProxySettings(
          isEnabled: true,
          host: '  ',
          port: 8080,
        ).isUsable,
        isFalse,
      );
      expect(
        const ProxySettings(
          isEnabled: true,
          host: 'proxy.local',
          port: 70000,
        ).isUsable,
        isFalse,
      );
      expect(
        const ProxySettings(
          isEnabled: true,
          host: 'proxy.local',
          port: 8080,
        ).isUsable,
        isTrue,
      );
    });

    test('copyWith keeps the fields it is not given', () {
      const original = ProxySettings(
        isEnabled: true,
        host: 'proxy.local',
        port: 3128,
        username: 'auriel',
        allowBadCertificates: true,
      );
      final off = original.copyWith(isEnabled: false);
      expect(off.isEnabled, isFalse);
      expect(off.host, 'proxy.local');
      expect(off.port, 3128);
      expect(off.username, 'auriel');
      expect(off.allowBadCertificates, isTrue);
    });
  });

  group('isLocalHost', () {
    test('recognises loopback and private ranges', () {
      for (final host in [
        'localhost',
        'LOCALHOST',
        'printer.local',
        '127.0.0.1',
        '127.5.5.5',
        '10.0.0.8',
        '192.168.1.20',
        '172.16.0.1',
        '172.31.255.255',
        '169.254.1.1',
        '::1',
        '[::1]',
      ]) {
        expect(isLocalHost(host), isTrue, reason: host);
      }
    });

    test('treats public hosts as remote', () {
      for (final host in [
        'openrouter.ai',
        'api.deepseek.com',
        'api.moonshot.ai',
        'api.z.ai',
        'generativelanguage.googleapis.com',
        '8.8.8.8',
        '172.32.0.1',
        '11.0.0.1',
      ]) {
        expect(isLocalHost(host), isFalse, reason: host);
      }
    });
  });

  group('buildHttpClient', () {
    test('always returns a usable client, proxy or not', () {
      for (final settings in const [
        ProxySettings(),
        ProxySettings(isEnabled: true, host: 'proxy.local', port: 3128),
        ProxySettings(isEnabled: true, host: '', port: 3128),
      ]) {
        final client = buildHttpClient(settings);
        addTearDown(client.close);
        expect(client, isA<http.Client>());
      }
    });
  });

  /// [proxyRouteFor] is the decision `buildHttpClient` installs on
  /// `HttpClient.findProxy`, so this exercises the real routing rule.
  group('proxyRouteFor', () {
    const settings = ProxySettings(
      isEnabled: true,
      host: 'proxy.local',
      port: 3128,
    );

    /// Every provider endpoint Tera can be pointed at, including the
    /// mainland-China hosts that are the reason a proxy is wanted at all.
    final endpoints = [
      for (final provider in AiProvider.values) provider.defaultEndpoint,
      ...AiProvider.glm.alternateEndpoints.values,
      ...AiProvider.kimi.alternateEndpoints.values,
      ...AiProvider.deepSeek.alternateEndpoints.values,
    ];

    test('sends every remote provider through the proxy', () {
      for (final endpoint in endpoints) {
        final uri = Uri.parse(endpoint);
        if (isLocalHost(uri.host)) continue; // llama.cpp, covered below
        expect(
          proxyRouteFor(settings, uri),
          'PROXY proxy.local:3128',
          reason: endpoint,
        );
      }
    });

    test('covers GLM, Kimi, DeepSeek and Gemini by name', () {
      for (final provider in [
        AiProvider.glm,
        AiProvider.kimi,
        AiProvider.deepSeek,
        AiProvider.gemini,
      ]) {
        expect(
          proxyRouteFor(settings, Uri.parse(provider.defaultEndpoint)),
          'PROXY proxy.local:3128',
          reason: provider.name,
        );
      }
    });

    test('leaves a local llama.cpp server alone by default', () {
      expect(
        proxyRouteFor(
          settings,
          Uri.parse(AiProvider.llamaCpp.defaultEndpoint),
        ),
        'DIRECT',
      );
      expect(proxyRouteFor(settings, Uri.parse('http://localhost:8080')),
          'DIRECT');
    });

    test('bypassLocal off sends even localhost through the proxy', () {
      const strict = ProxySettings(
        isEnabled: true,
        host: 'proxy.local',
        port: 3128,
        bypassLocal: false,
      );
      expect(
        proxyRouteFor(strict, Uri.parse('http://127.0.0.1:8080')),
        'PROXY proxy.local:3128',
      );
    });

    test('an unusable proxy routes everything direct', () {
      for (final settings in const [
        ProxySettings(),
        ProxySettings(host: 'proxy.local', port: 3128),
        ProxySettings(isEnabled: true, host: '', port: 3128),
        ProxySettings(isEnabled: true, host: 'proxy.local', port: 0),
      ]) {
        expect(
          proxyRouteFor(settings, Uri.parse('https://api.z.ai')),
          'DIRECT',
        );
      }
    });
  });

  group('probeProxy', () {
    test('succeeds against a listening socket', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      await expectLater(
        probeProxy(
          ProxySettings(
            isEnabled: true,
            host: '127.0.0.1',
            port: server.port,
          ),
        ),
        completes,
      );
    });

    test('reports a closed port instead of hanging', () async {
      // Bind, note the port, then release it so nothing is listening.
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = server.port;
      await server.close();
      await expectLater(
        probeProxy(
          ProxySettings(isEnabled: true, host: '127.0.0.1', port: port),
          timeout: const Duration(seconds: 2),
        ),
        throwsA(isA<SocketException>()),
      );
    });
  });

  group('SqliteProxyStore', () {
    test('round-trips every field', () {
      final db = TeraDatabase.inMemory();
      addTearDown(db.close);
      final store = SqliteProxyStore(db);

      expect(store.load().isEnabled, isFalse, reason: 'default is no proxy');

      store.save(
        const ProxySettings(
          isEnabled: true,
          host: ' proxy.local ',
          port: 3128,
          username: 'auriel',
          password: 'secret',
          bypassLocal: false,
          allowBadCertificates: true,
        ),
      );

      final loaded = store.load();
      expect(loaded.isEnabled, isTrue);
      expect(loaded.host, 'proxy.local', reason: 'trimmed on the way in');
      expect(loaded.port, 3128);
      expect(loaded.username, 'auriel');
      expect(loaded.password, 'secret');
      expect(loaded.bypassLocal, isFalse);
      expect(loaded.allowBadCertificates, isTrue);
    });

    test('saving twice updates the single row rather than adding one', () {
      final db = TeraDatabase.inMemory();
      addTearDown(db.close);
      final store = SqliteProxyStore(db)
        ..save(const ProxySettings(isEnabled: true, host: 'a', port: 1))
        ..save(const ProxySettings(isEnabled: true, host: 'b', port: 2));

      expect(
        db.db.select('SELECT COUNT(*) AS n FROM proxy_settings').first['n'],
        1,
      );
      expect(store.load().host, 'b');
    });

    test('empty credentials are stored as absent, not as empty strings', () {
      final db = TeraDatabase.inMemory();
      addTearDown(db.close);
      final store = SqliteProxyStore(db)
        ..save(
          const ProxySettings(
            isEnabled: true,
            host: 'proxy.local',
            port: 8080,
            username: '',
            password: '',
          ),
        );
      expect(store.load().username, isNull);
      expect(store.load().hasCredentials, isFalse);
    });
  });

  group('resolveEndpoint', () {
    test('falls back to each provider default', () {
      expect(
        resolveEndpoint(AiProvider.deepSeek, null),
        'https://api.deepseek.com/v1/chat/completions',
      );
      expect(
        resolveEndpoint(AiProvider.kimi, ''),
        'https://api.moonshot.ai/v1/chat/completions',
      );
      expect(
        resolveEndpoint(AiProvider.glm, '   '),
        'https://api.z.ai/api/paas/v4/chat/completions',
      );
      expect(
        resolveEndpoint(AiProvider.anthropic, null),
        'https://api.anthropic.com/v1/messages',
      );
    });

    test('accepts a bare host, a /v1 base, or the full endpoint', () {
      const full = 'https://api.moonshot.cn/v1/chat/completions';
      expect(resolveEndpoint(AiProvider.kimi, full), full);
      expect(resolveEndpoint(AiProvider.kimi, 'https://api.moonshot.cn'), full);
      expect(
        resolveEndpoint(AiProvider.kimi, 'https://api.moonshot.cn/v1'),
        full,
      );
      expect(
        resolveEndpoint(AiProvider.kimi, 'https://api.moonshot.cn/v1/'),
        full,
      );
      expect(resolveEndpoint(AiProvider.kimi, 'api.moonshot.cn'), full);
    });

    test('routes GLM to the mainland deployment when asked', () {
      expect(
        resolveEndpoint(AiProvider.glm, 'https://open.bigmodel.cn'),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
      expect(
        resolveEndpoint(
          AiProvider.glm,
          AiProvider.glm.alternateEndpoints['Mainland (bigmodel.cn)'],
        ),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
    });

    test('keeps only the origin for Gemini, whose model is in the path', () {
      expect(
        resolveEndpoint(AiProvider.gemini, 'https://gemini-mirror.example/v1'),
        'https://gemini-mirror.example',
      );
      expect(
        resolveEndpoint(AiProvider.gemini, null),
        'https://generativelanguage.googleapis.com',
      );
    });

    test('assumes http for a local server and https for anything else', () {
      expect(
        resolveEndpoint(AiProvider.llamaCpp, '127.0.0.1:8080'),
        'http://127.0.0.1:8080/v1/chat/completions',
      );
      expect(
        resolveEndpoint(AiProvider.llamaCpp, 'localhost:9000'),
        'http://localhost:9000/v1/chat/completions',
      );
      expect(
        resolveEndpoint(AiProvider.deepSeek, 'gateway.example.com'),
        'https://gateway.example.com/v1/chat/completions',
      );
    });
  });

  group('AiProvider', () {
    test('every provider has a reachable default endpoint', () {
      for (final provider in AiProvider.values) {
        final uri = Uri.parse(provider.defaultEndpoint);
        expect(uri.hasScheme, isTrue, reason: provider.name);
        expect(uri.host, isNotEmpty, reason: provider.name);
      }
    });

    test('the Chinese providers offer both regional endpoints', () {
      expect(AiProvider.glm.alternateEndpoints, hasLength(2));
      expect(AiProvider.kimi.alternateEndpoints, hasLength(2));
      expect(
        AiProvider.glm.alternateEndpoints.values.join(),
        contains('bigmodel.cn'),
      );
      expect(
        AiProvider.kimi.alternateEndpoints.values.join(),
        contains('moonshot.cn'),
      );
    });

    test('only llama.cpp is keyless, and only it demands a base URL', () {
      for (final provider in AiProvider.values) {
        expect(
          provider.requiresKey,
          provider != AiProvider.llamaCpp,
          reason: provider.name,
        );
        expect(
          provider.requiresBaseUrl,
          provider == AiProvider.llamaCpp,
          reason: provider.name,
        );
      }
    });

    test('providers added in 0.3.0 keep their stored names stable', () {
      // The enum name is what lands in the database; renaming one would
      // orphan every conversation and saved key pointing at it.
      expect(AiProvider.values.map((p) => p.name), [
        'anthropic',
        'deepSeek',
        'gemini',
        'glm',
        'kimi',
        'llamaCpp',
        'openAi',
        'openRouter',
      ]);
    });
  });
}
