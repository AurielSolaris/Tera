import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/proxy_store.dart';
import 'models/proxy_settings.dart';

/// Overridden in `main()` with a SQLite-backed store (in-memory in tests).
final proxyStoreProvider = Provider<ProxyStore>(
  (ref) => throw UnimplementedError('proxyStoreProvider must be overridden'),
);

/// The saved proxy. Watched by `aiServiceProvider`, so editing it rebuilds the
/// HTTP client and the next message goes out over the new route.
final proxySettingsProvider =
    NotifierProvider<ProxySettingsNotifier, ProxySettings>(
      ProxySettingsNotifier.new,
    );

class ProxySettingsNotifier extends Notifier<ProxySettings> {
  @override
  ProxySettings build() => ref.read(proxyStoreProvider).load();

  void save(ProxySettings settings) {
    ref.read(proxyStoreProvider).save(settings);
    state = settings;
  }

  /// Turns the proxy off without forgetting how it was configured.
  void setEnabled(bool enabled) =>
      save(state.copyWith(isEnabled: enabled));
}
