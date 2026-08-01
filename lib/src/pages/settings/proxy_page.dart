import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/proxy_settings.dart';
import '../../proxy_providers.dart';
import '../../services/proxy_http_client.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';

/// Outbound proxy settings — `/settings/proxy`.
///
/// Only the BYOK AI layer opens a socket, so this page governs the whole of
/// Tera's network behaviour. Leaving it untouched keeps the direct
/// connections every earlier release used.
class ProxyPage extends ConsumerStatefulWidget {
  const ProxyPage({super.key});

  @override
  ConsumerState<ProxyPage> createState() => _ProxyPageState();
}

class _ProxyPageState extends ConsumerState<ProxyPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _username;
  late final TextEditingController _password;

  late bool _enabled;
  late bool _bypassLocal;
  late bool _allowBadCertificates;
  bool _obscurePassword = true;
  bool _probing = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(proxySettingsProvider);
    _host = TextEditingController(text: settings.host);
    _port = TextEditingController(text: settings.port.toString());
    _username = TextEditingController(text: settings.username ?? '');
    _password = TextEditingController(text: settings.password ?? '');
    _enabled = settings.isEnabled;
    _bypassLocal = settings.bypassLocal;
    _allowBadCertificates = settings.allowBadCertificates;
  }

  @override
  void dispose() {
    for (final controller in [_host, _port, _username, _password]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// The form as it stands, whether or not it has been saved.
  ProxySettings get _draft => ProxySettings(
    isEnabled: _enabled,
    host: _host.text.trim(),
    port: int.tryParse(_port.text.trim()) ?? 0,
    username: _username.text.trim().isEmpty ? null : _username.text.trim(),
    password: _password.text.isEmpty ? null : _password.text,
    bypassLocal: _bypassLocal,
    allowBadCertificates: _allowBadCertificates,
  );

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    ref.read(proxySettingsProvider.notifier).save(_draft);
    showTeraToast(
      context,
      _enabled ? 'Proxy saved. New requests will use it.' : 'Proxy saved.',
      success: true,
    );
  }

  Future<void> _test() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final draft = _draft;
    if (draft.host.isEmpty) {
      showTeraToast(context, 'Enter the proxy address first.');
      return;
    }
    setState(() => _probing = true);
    try {
      await probeProxy(draft);
      if (!mounted) return;
      showTeraToast(
        context,
        '${draft.authority} answered. It is reachable.',
        success: true,
      );
    } on SocketException catch (e) {
      if (!mounted) return;
      showTeraToast(context, 'No answer from ${draft.authority} — ${e.message}');
    } catch (e) {
      if (!mounted) return;
      showTeraToast(context, 'Could not reach ${draft.authority} — $e');
    } finally {
      if (mounted) setState(() => _probing = false);
    }
  }

  void _confirmClear() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: const Text(
          'Forget this proxy? Tera will connect directly again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              ref
                  .read(proxySettingsProvider.notifier)
                  .save(const ProxySettings());
              setState(() {
                _enabled = false;
                _bypassLocal = true;
                _allowBadCertificates = false;
                _host.clear();
                _port.text = '8080';
                _username.clear();
                _password.clear();
              });
              showTeraToast(context, 'Proxy cleared.', success: true);
            },
            child: const Text('Forget'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Proxy'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                children: [
                  Text(
                    'Tera only opens a connection for AI messaging. Everything '
                    'else — your partners, worlds, lore, and pictures — stays '
                    'on this device either way.',
                    style: TextStyle(fontSize: 13, color: colors.textMuted),
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _enabled,
                    onChanged: (value) => setState(() => _enabled = value),
                    title: Text(
                      'Route AI requests through a proxy',
                      style: TextStyle(fontSize: 15, color: colors.text),
                    ),
                    subtitle: Text(
                      'Off means direct connections.',
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          controller: _host,
                          enabled: _enabled,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Address',
                            helperText: 'Host or IP — no http:// prefix.',
                          ),
                          validator: (value) {
                            if (!_enabled) return null;
                            final host = (value ?? '').trim();
                            if (host.isEmpty) {
                              return 'An enabled proxy needs an address.';
                            }
                            if (host.contains('://') || host.contains('/')) {
                              return 'Address only — no scheme or path.';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _port,
                          enabled: _enabled,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Port',
                          ),
                          validator: (value) {
                            if (!_enabled) return null;
                            final port = int.tryParse((value ?? '').trim());
                            if (port == null || port < 1 || port > 65535) {
                              return '1–65535';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Sign-in (optional)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Only if your proxy asks for it. Stored in the same local '
                    'database as your API keys and sent nowhere else.',
                    style: TextStyle(fontSize: 12, color: colors.textMuted),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _username,
                    enabled: _enabled,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Username'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    enabled: _enabled,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword ? 'Show' : 'Hide',
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Divider(color: colors.border),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _bypassLocal,
                    onChanged: _enabled
                        ? (value) => setState(() => _bypassLocal = value)
                        : null,
                    title: Text(
                      'Skip the proxy for local servers',
                      style: TextStyle(fontSize: 15, color: colors.text),
                    ),
                    subtitle: Text(
                      'Keeps a llama.cpp server on this machine or your home '
                      'network reachable. Leave this on unless you know you '
                      'need it off.',
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _allowBadCertificates,
                    onChanged: _enabled
                        ? (value) =>
                              setState(() => _allowBadCertificates = value)
                        : null,
                    title: Text(
                      'Accept untrusted certificates',
                      style: TextStyle(fontSize: 15, color: colors.text),
                    ),
                    subtitle: Text(
                      'Some workplace proxies re-sign encrypted traffic. This '
                      'lets those through — and also means Tera can no longer '
                      'tell a real provider from an impostor. Off unless the '
                      'proxy demands it.',
                      style: TextStyle(
                        fontSize: 12,
                        color: _allowBadCertificates
                            ? colors.error
                            : colors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  OutlinedButton.icon(
                    onPressed: _probing || !_enabled ? null : _test,
                    icon: _probing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_tethering),
                    label: const Text('Test Proxy'),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Checks that the proxy is listening. To check that a '
                    'provider answers through it, use Test Connection in a '
                    'conversation\u{2019}s settings.',
                    style: TextStyle(fontSize: 12, color: colors.textMuted),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _save,
                    child: const Text('Save Proxy'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _confirmClear,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Color.lerp(colors.error, colors.text, 0.3),
                    ),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Forget Proxy'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
