import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../theme.dart';

enum ViewerState { loading, ready, failed }

final floorViewerProvider = NotifierProvider<FloorViewer, ViewerState>(FloorViewer.new);

/// The 3D view of the web, as an offline page. It opens with the order list, so an order does not
/// wait for it. It has no access to the network and never receives the session token.
class FloorViewer extends Notifier<ViewerState> {
  WebViewController? controller;
  Timer? _timeout;

  @override
  ViewerState build() {
    ref.onDispose(() => _timeout?.cancel());
    _timeout = Timer(const Duration(seconds: 5), _fail);
    unawaited(Future(_open));
    return ViewerState.loading;
  }

  Future<void> _open() async {
    try {
      final view = controller = WebViewController();
      await view.setJavaScriptMode(JavaScriptMode.unrestricted);
      await view.setBackgroundColor(AppColors.primarySoft);
      await view.addJavaScriptChannel(
        'Overstock',
        onMessageReceived: (message) {
          if (message.message != 'ready') return _fail();
          _timeout?.cancel();
          // Also when it is late: the page works, so it is shown.
          state = ViewerState.ready;
        },
      );
      await view.loadFlutterAsset('assets/viewer/viewer.html');
    } catch (error) {
      _failWith(error);
    }
  }

  Future<void> show(Map<String, Object?> scene) => _run('showFloor(${jsonEncode(scene)})');

  Future<void> look({required bool fromAbove}) => _run('lookAtFloor($fromAbove)');

  Future<void> _run(String script) async {
    if (state != ViewerState.ready) return;
    try {
      await controller!.runJavaScript(script);
    } catch (error) {
      _failWith(error);
    }
  }

  void _failWith(Object error) {
    debugPrint('3D view unavailable: $error');
    _fail();
  }

  void _fail() {
    _timeout?.cancel();
    if (ref.mounted) state = ViewerState.failed;
  }
}
