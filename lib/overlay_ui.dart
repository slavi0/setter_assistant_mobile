import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OverlayUI extends StatefulWidget {
  const OverlayUI({super.key});

  @override
  State<OverlayUI> createState() => _OverlayUIState();
}

class _OverlayUIState extends State<OverlayUI> {
  int _counter = 0;
  bool _isWaiting = false;

  final Color _bg = const Color(0xFF1e1e2e);
  final Color _blue = const Color(0xFF89b4fa);
  final Color _green = const Color(0xFFa6e3a1);
  final Color _yellow = const Color(0xFFf9e2af);
  final Color _dark = const Color(0xFF11111b);
  final Color _text = const Color(0xFFcdd6f4);

  @override
  void initState() {
    super.initState();
    _initListener();
  }

  void _initListener() {
    FlutterOverlayWindow.overlayListener.listen((data) {
      if (data is Map) {
        if (mounted) {
          setState(() {
            _counter = data['counter'] ?? _counter;
            _isWaiting = data['isWaiting'] ?? false;
          });
        }
      }
    });
  }

  Future<void> _sendAction(String action) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    
    if (action == 'PLUS') {
      await prefs.setBool('plus_pending', true);
    } else if (action == 'NEXT') {
      await prefs.setBool('next_pending', true);
    } else if (action == 'PREV') {
      await prefs.setBool('prev_pending', true);
    }
  }

  Widget _buildBtn(String symbol, Color color, String action) {
    final bool isDisabled = _isWaiting && (action == 'NEXT' || action == 'PREV');
    final Color activeColor = isDisabled ? Colors.grey.shade700 : color;

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        child: Material(
          color: activeColor,
          borderRadius: BorderRadius.circular(16),
          elevation: isDisabled ? 0 : 2,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: isDisabled ? null : () => _sendAction(action),
            splashColor: Colors.black.withOpacity(0.2),
            highlightColor: Colors.black.withOpacity(0.1),
            child: Container(
              padding: const EdgeInsets.all(12.0),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.contain,
                child: Text(
                  symbol,
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.black),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(24), border: Border.all(color: _dark, width: 4)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _dark, width: 2))),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Counter: $_counter', style: TextStyle(color: _text, fontWeight: FontWeight.bold, fontSize: 24)),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildBtn('<', _yellow, 'PREV'),
                    _buildBtn('>', _blue, 'NEXT'),
                    _buildBtn('+', _green, 'PLUS'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
