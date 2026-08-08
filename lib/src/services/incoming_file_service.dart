import 'package:flutter/services.dart';

/// Files handed to Tera from outside — a `.trbz` or `.dexpack` tapped in a
/// file manager.
///
/// The Android side copies the document into cache and keeps the path until
/// it is collected; see `MainActivity.kt`. Collection is a pull rather than a
/// push because a cold start has no engine to deliver to yet and a warm one
/// may be mid-frame, and pulling is the only ordering that works for both.
///
/// Every other platform has no channel behind this, which surfaces as a
/// [MissingPluginException] and reads here as "nothing was opened".
abstract final class IncomingFileService {
  static const MethodChannel _channel = MethodChannel(
    'app.auriel.tera/incoming_file',
  );

  /// Collects the waiting file's path, clearing it. Null when there is none.
  static Future<String?> take() async {
    try {
      final path = await _channel.invokeMethod<String>('takeOpenedFile');
      return (path == null || path.isEmpty) ? null : path;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Runs [onArrival] when a file arrives while the app is already open.
  ///
  /// The callback is a nudge with no payload: it should call [take], so that
  /// both the cold-start and already-running paths collect the same way and
  /// a file cannot be handled twice.
  static void listen(Future<void> Function() onArrival) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'fileOpened') await onArrival();
      return null;
    });
  }

  static void stopListening() => _channel.setMethodCallHandler(null);

  /// What kind of file [path] looks like, by extension.
  static IncomingFileKind kindOf(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.trbz')) return IncomingFileKind.backup;
    if (lower.endsWith('.dexpack')) return IncomingFileKind.characterPack;
    // An unrecognised extension is still worth opening: the character
    // importer accepts other apps' backup archives too, and it validates
    // properly before touching anything.
    return IncomingFileKind.characterPack;
  }
}

enum IncomingFileKind { backup, characterPack }
