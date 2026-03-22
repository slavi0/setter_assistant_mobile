import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sheets_service.dart';
import 'overlay_ui.dart';
import 'package:url_launcher/url_launcher.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SheetsService.initialize();
  runApp(const MainApp());
}

@pragma("vm:entry-point")
void overlayMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SheetsService.initialize();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: const OverlayUI(),
    ),
  );
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Setter Assistant',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF89b4fa),
          secondary: Color(0xFFcba6f7),
          surface: Color(0xFF1e1e2e),
        ),
        scaffoldBackgroundColor: const Color(0xFF1e1e2e),
        fontFamily: 'Segoe UI',
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF89b4fa),
            foregroundColor: const Color(0xFF11111b),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
      ),
      home: const ConfigScreen(),
    );
  }
}

class ConfigScreen extends StatefulWidget {
  const ConfigScreen({super.key});

  @override
  State<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends State<ConfigScreen> {
  final _sheetUrlCtrl = TextEditingController();
  final _startRowCtrl = TextEditingController(text: '1');
  final _targetColCtrl = TextEditingController();

  bool _isLoggedIn = false;
  bool _isConnected = false;
  bool _isLoading = false;
  bool _botProtection = false;
  int _counter = 0;
  int _currentRow = 0;
  String _statusMsg = '';
  String _sheetTitle = '';
  bool _overlayActive = false;
  Timer? _syncTimer;

  final _surface = const Color(0xFF313244);
  final _green = const Color(0xFFa6e3a1);
  final _red = const Color(0xFFf38ba8);
  final _yellow = const Color(0xFFf9e2af);
  final _blue = const Color(0xFF89b4fa);
  final _purple = const Color(0xFFcba6f7);

  @override
  void initState() {
    super.initState();
    _isLoggedIn = SheetsService.isSignedIn();
    _loadState();
    _startSync();
    _initMessageListener();
  }

  void _initMessageListener() {
    FlutterOverlayWindow.overlayListener.listen((data) {
      if (data is Map) {
        final action = data['action'];
        if (action == 'PLUS') {
          _incrementCounter();
        } else if (action == 'NEXT') {
          _executeNext();
        } else if (action == 'PREV') {
          _executePrev();
        }
      }
    });
  }

  void _syncToOverlay() {
    FlutterOverlayWindow.shareData({
      'counter': _counter,
      'currentRow': _currentRow,
      'statusMsg': _statusMsg,
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _sheetUrlCtrl.dispose();
    _startRowCtrl.dispose();
    _targetColCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      final savedUrl = prefs.getString('savedSheetUrl') ?? '';
      _sheetUrlCtrl.text = savedUrl;
      
      _counter = prefs.getInt('userCounter') ?? 0;
      _currentRow = prefs.getInt('currentRow') ?? 1;
      _startRowCtrl.text = _currentRow.toString();
      _targetColCtrl.text = prefs.getString('targetCol') ?? '';
      
      _botProtection = prefs.getBool('botProtection') ?? false;
      _sheetTitle = prefs.getString('sheetTitle') ?? '';
      if (savedUrl.isNotEmpty) _isConnected = true;
    });
  }

  void _startSync() {
    _syncTimer = Timer.periodic(const Duration(milliseconds: 500), (timer) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();

      // Check for commands from Overlay
      if (prefs.getBool('plus_pending') == true) {
        await prefs.setBool('plus_pending', false);
        _incrementCounter();
      }
      if (prefs.getBool('next_pending') == true) {
        await prefs.setBool('next_pending', false);
        _executeNext();
      }
      if (prefs.getBool('prev_pending') == true) {
        await prefs.setBool('prev_pending', false);
        _executePrev();
      }

      // Sync state to UI
      _loadStateOnly();
      _checkOverlayStatus();
      _syncToOverlay();
    });
  }

  Future<void> _loadStateOnly() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final c = prefs.getInt('userCounter') ?? 0;
    final r = prefs.getInt('currentRow') ?? 1;
    if (c != _counter || r != _currentRow) {
      setState(() { 
        _counter = c; 
        _currentRow = r; 
        _startRowCtrl.text = _currentRow.toString();
      });
    }
  }

  Future<void> _saveState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('userCounter', _counter);
    await prefs.setInt('currentRow', _currentRow);
    _syncToOverlay();
  }

  void _incrementCounter() {
    setState(() { _counter++; });
    _saveState();
  }

  Future<void> _executePrev() async {
    final prefs = await SharedPreferences.getInstance();
    final spId = prefs.getString('spreadsheetId');
    final sTitle = prefs.getString('sheetTitle');
    final tCol = prefs.getString('targetCol');

    if (spId == null || _currentRow <= 1) return;

    setState(() => _statusMsg = "Backtracking...");
    _syncToOverlay();

    try {
      final prevLink = await SheetsService.fetchPrevLink(spId, sTitle, _currentRow, tCol);

      if (prevLink != null) {
        setState(() {
          _currentRow = prevLink.row;
          _startRowCtrl.text = _currentRow.toString();
          _statusMsg = "Reviewing Row $_currentRow";
        });
        await prefs.setInt('cloudCursor', prevLink.row + 1);
        await _saveState();
        await launchUrl(Uri.parse(prevLink.url), mode: LaunchMode.externalApplication);
      } else {
        setState(() => _statusMsg = "No Previous Links");
      }
    } catch (e) {
      setState(() => _statusMsg = "Err: ${e.toString().replaceAll('Exception: ', '')}");
    }
    _syncToOverlay();
  }

  Future<void> _executeNext() async {
    final prefs = await SharedPreferences.getInstance();
    final spId = prefs.getString('spreadsheetId');
    final shId = prefs.getInt('sheetId');
    final sTitle = prefs.getString('sheetTitle');
    final tCol = prefs.getString('targetCol');

    if (spId == null) return;

    setState(() => _statusMsg = "Processing Next...");
    _syncToOverlay();

    try {
      if (shId != null && _currentRow > 0) {
        await SheetsService.markRowDone(spId, sTitle, shId, _currentRow);
      }

      int cursor = prefs.getInt('cloudCursor') ?? _currentRow;
      final links = await SheetsService.fetchLinks(spId, sTitle, cursor, tCol, count: 1);

      if (links.isNotEmpty) {
        final next = links.first;
        setState(() {
          _currentRow = next.row;
          _startRowCtrl.text = _currentRow.toString();
          _statusMsg = "Opening Row $_currentRow";
        });
        await prefs.setInt('cloudCursor', next.row + 1);
        await _saveState();
        await launchUrl(Uri.parse(next.url), mode: LaunchMode.externalApplication);
      } else {
        setState(() => _statusMsg = "🏁 End of Sheet (No link found)");
      }
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('Unable to parse range')) {
        setState(() => _statusMsg = "🏁 End of Sheet (Bounds Error)");
      } else {
        setState(() => _statusMsg = "Err: ${msg.replaceAll('Exception: ', '')}");
      }
    }
    _syncToOverlay();
  }

  Future<void> _checkOverlayStatus() async {
    final active = await FlutterOverlayWindow.isActive();
    if (active != _overlayActive) {
      setState(() { _overlayActive = active; });
    }
  }

  Future<void> _login() async {
    setState(() { _isLoading = true; _statusMsg = 'Logging in...'; });
    final error = await SheetsService.signIn();
    setState(() {
      _isLoading = false;
      _isLoggedIn = (error == null);
      _statusMsg = error ?? '';
    });
  }

  Future<void> _connect() async {
    final rawUrl = _sheetUrlCtrl.text.trim();
    if (rawUrl.isEmpty) return;
    setState(() { _isLoading = true; _statusMsg = 'Connecting...'; });
    final res = await SheetsService.connectToSheet(rawUrl);
    if (res != null) {
      final start = int.tryParse(_startRowCtrl.text) ?? 1;
      final col = _targetColCtrl.text.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('spreadsheetId', res['spreadsheetId']);
      await prefs.setInt('sheetId', res['sheetId']);
      await prefs.setString('sheetTitle', res['sheetTitle']);
      await prefs.setInt('maxRows', res['maxRows']);
      await prefs.setInt('currentRow', start);
      await prefs.setInt('cloudCursor', start);
      await prefs.setString('savedSheetUrl', rawUrl);
      await prefs.setInt('savedStartRow', start);
      await prefs.setString('targetCol', col);
      
      setState(() {
        _isLoading = false;
        _isConnected = true;
        _sheetTitle = res['sheetTitle'];
        _currentRow = start;
        _statusMsg = 'Connected: $_sheetTitle';
      });
    } else {
      setState(() { _isLoading = false; _statusMsg = 'Connection Failed'; });
    }
  }

  Future<void> _toggleOverlay() async {
    if (_overlayActive) {
      await FlutterOverlayWindow.closeOverlay();
    } else {
      if (!await FlutterOverlayWindow.isPermissionGranted()) {
        await FlutterOverlayWindow.requestPermission();
        return;
      }
      await FlutterOverlayWindow.showOverlay(
          enableDrag: true,
          height: 800,
          width: 250,
          overlayTitle: "Setter Assistant",
          overlayContent: "Controls Active",
          visibility: NotificationVisibility.visibilityPublic,
          flag: OverlayFlag.defaultFlag);
    }
    _checkOverlayStatus();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Setter Assistant', style: TextStyle(color: Color(0xFF89b4fa), fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF11111b),
        actions: [
          if (_isLoggedIn) IconButton(onPressed: () => SheetsService.signOut().then((_) => setState(()=>_isLoggedIn=false)), icon: const Icon(Icons.logout, color: Color(0xFFf38ba8))),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!_isLoggedIn)
            ElevatedButton(onPressed: _isLoading ? null : _login, child: const Text('Login with Google'))
          else ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: _blue)),
              child: Column(children: [
                const Text('COUNTER', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white54)),
                Text('$_counter', style: TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: _blue)),
                const SizedBox(height: 10),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _circleBtn(Icons.remove, _red, () { setState(() => _counter--); _saveState(); }),
                  _circleBtn(Icons.add, _green, () { setState(() => _counter++); _saveState(); }),
                  _circleBtn(Icons.refresh, _yellow, () { setState(() => _counter = 0); _saveState(); }),
                ]),
              ]),
            ),
            const SizedBox(height: 20),
            TextField(controller: _sheetUrlCtrl, decoration: const InputDecoration(labelText: 'Sheet URL')),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(
                controller: _startRowCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Start / Current Row'),
                onChanged: (val) async {
                  final newRow = int.tryParse(val);
                  if (newRow != null && newRow > 0) {
                    _currentRow = newRow;
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setInt('currentRow', newRow);
                    await prefs.setInt('cloudCursor', newRow);
                  }
                },
              )),
              const SizedBox(width: 12),
              Expanded(child: TextField(controller: _targetColCtrl, decoration: const InputDecoration(labelText: 'Target Column'))),
            ]),
            const SizedBox(height: 20),
            SwitchListTile(
              title: const Text('Bot Protection Mode'),
              value: _botProtection,
              onChanged: (v) async {
                setState(() => _botProtection = v);
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool('botProtection', v);
              },
              activeColor: _purple,
              tileColor: _surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _isLoading ? null : _connect,
              child: Text(_isConnected ? 'Reconnect' : 'Connect'),
            ),
            if (_isConnected) ...[
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: _toggleOverlay,
                icon: Icon(_overlayActive ? Icons.stop : Icons.play_arrow),
                label: Text(_overlayActive ? 'Stop Overlay' : 'Start Overlay'),
                style: ElevatedButton.styleFrom(backgroundColor: _overlayActive ? _red : _green),
              ),
              const SizedBox(height: 10),
              Text('Current Target: Row $_currentRow', textAlign: TextAlign.center, style: TextStyle(color: _green, fontWeight: FontWeight.bold)),
            ],
            if (_statusMsg.isNotEmpty) Padding(padding: const EdgeInsets.all(8.0), child: Text(_statusMsg, textAlign: TextAlign.center)),
          ],
        ]),
      ),
    );
  }

  Widget _circleBtn(IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withOpacity(0.2), shape: BoxShape.circle, border: Border.all(color: color, width: 2)),
        child: Icon(icon, color: color, size: 28),
      ),
    );
  }
}
