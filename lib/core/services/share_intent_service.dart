import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:share_handler/share_handler.dart';

class ShareIntentService {
  static final ShareIntentService _instance = ShareIntentService._internal();
  factory ShareIntentService() => _instance;
  ShareIntentService._internal();

  StreamSubscription<SharedMedia>? _intentDataStreamSubscription;
  SharedMedia? initialSharedMedia;
  
  /// Called with the shared text and the first link in it, if there is one.
  void Function(String? url, String text)? onShared;

  Future<void> init() async {
    // Avoid missing plugin crash on Web/Desktop
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    // For sharing images coming from outside the app while the app is in the memory
    _intentDataStreamSubscription = ShareHandlerPlatform.instance.sharedMediaStream.listen((SharedMedia media) {
      _processSharedMedia(media);
    });

    // For sharing images coming from outside the app while the app is closed
    initialSharedMedia = await ShareHandlerPlatform.instance.getInitialSharedMedia();
    if (initialSharedMedia != null) {
      _processSharedMedia(initialSharedMedia!);
    }
  }

  void _processSharedMedia(SharedMedia media) {
    final text = media.content?.trim() ?? '';
    if (text.isEmpty) return;
    final match = RegExp(r'https?://\S+', caseSensitive: false).firstMatch(text);
    // Links at the end of a sentence arrive with its punctuation.
    final url = match?.group(0)!.replaceFirst(RegExp(r'''[.,;:!?)\]}'"]+$'''), '');
    onShared?.call(url, text);
  }

  void dispose() {
    _intentDataStreamSubscription?.cancel();
  }
}
