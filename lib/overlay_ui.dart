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
  int _currentRow = 0;
  String _statusMsg = 'Letter Box Active';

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
        setState(() {
          _counter = data['counter'] ?? _counter;
          _currentRow = data['currentRow'] ?? _currentRow;
          _statusMsg = data['statusMsg'] ?? _statusMsg;
        });
      }
    });
  }

  Future<void> _sendAction(String action) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    
    if (action == 'PLUS') {
      await prefs.setBool('plus_pending', true);
      setState(() => _statusMsg = 'Plus requested...');
    } else if (action == 'NEXT') {
      await prefs.setBool('next_pending', true);
      setState(() => _statusMsg = 'Processing next...');
    } else if (action == 'PREV') {
      await prefs.setBool('prev_pending', true);
      setState(() => _statusMsg = 'Processing prev...');
    }
  }

  Widget _buildBtn(String symbol, Color color, String action) {
    return Expanded(
      child: GestureDetector(
        onTap: () => _sendAction(action),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 4, offset: Offset(0, 4))],
          ),
          child: Padding(
            padding: const EdgeInsets.all(12.0),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: _dark, width: 4),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // BOX 1: Counter
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: _dark, width: 2)),
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Counter: $_counter',
                    style: TextStyle(color: _text, fontWeight: FontWeight.bold, fontSize: 24),
                  ),
                ),
              ),
            ),
            // BOX 2: Buttons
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
