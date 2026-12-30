import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../api/problem.dart';
import '../theme.dart';
import '../widgets.dart';

/// What happened with a code, to show over the camera.
typedef ScanAnswer = ({String message, bool ok});

typedef CameraView = Widget Function(void Function(String code) onCode);

/// The camera with its reader. A test puts something else here.
final cameraProvider = Provider<CameraView>(
  (_) =>
      (onCode) => _Camera(onCode),
);

/// Reads one code after the other, so a whole shelf needs the camera only once.
class ScannerPage extends ConsumerStatefulWidget {
  const ScannerPage({super.key, required this.title, required this.onCode});

  final String title;
  final Future<ScanAnswer> Function(String code) onCode;

  @override
  ConsumerState<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends ConsumerState<ScannerPage> {
  /// The camera sees the same code many times each second. It counts again after it was out of sight.
  static const _sameCode = Duration(seconds: 2);

  bool _busy = false;
  String? _last;
  DateTime _seenAt = DateTime(0);
  ScanAnswer? _answer;

  Future<void> _read(String code) async {
    final now = DateTime.now();
    final again = code == _last && now.difference(_seenAt) < _sameCode;
    if (code == _last) _seenAt = now;
    if (again || _busy) return;
    _busy = true;
    _last = code;
    _seenAt = now;
    unawaited(HapticFeedback.mediumImpact());
    ScanAnswer answer;
    try {
      answer = await widget.onCode(code);
    } catch (error) {
      answer = (message: errorMessage(error), ok: false);
      // The same code can be tried again at once.
      _last = null;
    }
    _busy = false;
    if (mounted) setState(() => _answer = answer);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final answer = _answer;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, style: Theme.of(context).textTheme.titleLarge)),
      bottomNavigationBar: BottomActions(
        children: [
          Semantics(
            liveRegion: true,
            child: Row(
              spacing: 10,
              children: [
                Icon(
                  answer == null
                      ? Icons.qr_code_scanner
                      : answer.ok
                      ? Icons.check_circle
                      : Icons.error_outline,
                  color: answer == null
                      ? colors.mutedForeground
                      : answer.ok
                      ? colors.success
                      : colors.destructive,
                ),
                Expanded(
                  child: Text(answer?.message ?? 'Aponte a câmera para o código de barras.'),
                ),
              ],
            ),
          ),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Pronto')),
        ],
      ),
      body: ref.watch(cameraProvider)(_read),
    );
  }
}

class _Camera extends StatefulWidget {
  const _Camera(this.onCode);

  final void Function(String code) onCode;

  @override
  State<_Camera> createState() => _CameraState();
}

class _CameraState extends State<_Camera> {
  final _controller = MobileScannerController(
    // Those used on products and boxes. Fewer formats read faster and with fewer mistakes.
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.itf14,
      BarcodeFormat.qrCode,
    ],
  );

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final window = Rect.fromCenter(
        center: box.biggest.center(Offset.zero),
        width: box.maxWidth * 0.84,
        height: (box.maxHeight * 0.4).clamp(120, 220),
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            // Only what is inside the frame, because shelves have many codes side by side.
            scanWindow: window,
            onDetect: (capture) {
              final code = capture.barcodes.firstOrNull?.rawValue?.trim();
              if (code != null && code.isNotEmpty) widget.onCode(code);
            },
            errorBuilder: (_, error) => ColoredBox(
              color: context.colors.muted,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ErrorText(
                    error.errorCode == MobileScannerErrorCode.permissionDenied
                        ? 'O aplicativo não tem permissão para usar a câmera. Libere a câmera para o '
                              'Overstock nas configurações do celular, ou busque o produto pelo nome.'
                        : 'A câmera não abriu. Volte e busque o produto pelo nome ou pelo código.',
                  ),
                ),
              ),
            ),
          ),
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (_, state, _) => !state.isRunning
                ? const SizedBox.shrink()
                : Stack(
                    children: [
                      Positioned.fromRect(
                        rect: window,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.white, width: 3),
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      if (state.torchState != TorchState.unavailable)
                        Positioned(
                          right: 16,
                          bottom: 16,
                          child: IconButton.filled(
                            tooltip: state.torchState == TorchState.on
                                ? 'Apagar a lanterna'
                                : 'Acender a lanterna',
                            iconSize: 28,
                            padding: const EdgeInsets.all(14),
                            onPressed: _controller.toggleTorch,
                            icon: Icon(
                              state.torchState == TorchState.on
                                  ? Icons.flashlight_off_outlined
                                  : Icons.flashlight_on_outlined,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      );
    },
  );
}
