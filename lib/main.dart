import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/storage_service.dart';
import 'services/overlay_coordinator.dart';
import 'sheets_service.dart';
import 'overlay_ui.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SheetsService.initialize();
  runApp(const MyApp());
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

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Setter Assistant',
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF89b4fa),
          surface: Color(0xFF1e1e2e),
          background: Color(0xFF11111b),
        ),
        scaffoldBackgroundColor: const Color(0xFF1e1e2e),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF89b4fa),
            foregroundColor: const Color(0xFF11111b),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _sheetUrlCtrl = TextEditingController();
  final TextEditingController _startRowCtrl = TextEditingController();
  final TextEditingController _targetColCtrl = TextEditingController();

  bool _isLoggedIn = false;
  bool _isConnected = false;
  bool _isLoading = false;
  bool _overlayActive = false;
  bool _botProtection = false;
  String _statusMsg = "Waiting to connect...";

  int _counter = 0;
  int _currentRow = 1;

  final _bg = const Color(0xFF1e1e2e);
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
    _loadInitialState();
    _checkOverlayStatus();
  }

  Future<void> _checkOverlayStatus() async {
    final active = await FlutterOverlayWindow.isActive();
    if (mounted && active != _overlayActive) {
      setState(() { _overlayActive = active; });
    }
  }

  Future<void> _saveState() async {
    await StorageService.setUserCounter(_counter);
    await StorageService.setCurrentRow(_currentRow);
  }

  Future<void> _loadInitialState() async {
    await StorageService.reload();
    _sheetUrlCtrl.text = await StorageService.savedSheetUrl;
    _currentRow = await StorageService.currentRow;
    _startRowCtrl.text = _currentRow.toString();
    _targetColCtrl.text = await StorageService.targetCol;
    _counter = await StorageService.userCounter;
    _botProtection = await StorageService.botProtection;

    if (_sheetUrlCtrl.text.isNotEmpty) {
      if (mounted) setState(() => _isConnected = true);
    }
  }

  void _onCoordinatorStatusUpdate(String status) {
    if (mounted) setState(() => _statusMsg = status);
  }

  void _onCoordinatorStateUpdate(int row, int counter) {
    if (!mounted) return;
    if (_currentRow != row || _counter != counter) {
      setState(() {
        _currentRow = row;
        _counter = counter;
        _startRowCtrl.text = row.toString();
      });
    }
  }

  @override
  void dispose() {
    OverlayCoordinator.stop();
    _sheetUrlCtrl.dispose();
    _startRowCtrl.dispose();
    _targetColCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() { _isLoading = true; _statusMsg = 'Logging in...'; });
    final error = await SheetsService.signIn();
    setState(() {
      _isLoading = false;
      _isLoggedIn = (error == null);
      _statusMsg = error ?? 'Login successful';
    });
  }

  Future<void> _connect() async {
    final rawUrl = _sheetUrlCtrl.text.trim();
    if (rawUrl.isEmpty) return;
    setState(() { _isLoading = true; _statusMsg = "Parsing Spreadsheet..."; });
    try {
      final res = await SheetsService.connectToSheet(rawUrl);
      if (res == null) throw Exception("Invalid sheet URL or permission denied");

      final start = int.tryParse(_startRowCtrl.text) ?? 1;
      final col = _targetColCtrl.text.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');
      
      await StorageService.setSpreadsheetId(res['spreadsheetId']);
      await StorageService.setSheetTitle(res['sheetTitle']);
      if (res['sheetId'] != null) await StorageService.setSheetId(res['sheetId']);
      await StorageService.setTargetCol(col);
      await StorageService.setSavedSheetUrl(rawUrl);
      await StorageService.setCurrentRow(start);
      await StorageService.setCloudCursor(start);

      setState(() {
        _isConnected = true;
        _isLoading = false;
        _statusMsg = "Connected: ${res['sheetTitle']} (Ready for Engine)";
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _statusMsg = "Err: ${e.toString().replaceAll('Exception: ', '')}";
      });
    }
  }

  Future<void> _toggleOverlay() async {
    final start = int.tryParse(_startRowCtrl.text) ?? _currentRow;
    if (start > 0 && start != _currentRow) {
      _currentRow = start;
      await StorageService.setCurrentRow(_currentRow);
      await StorageService.setCloudCursor(_currentRow);
    }

    if (_overlayActive) {
      await FlutterOverlayWindow.closeOverlay();
      OverlayCoordinator.stop();
      setState(() { _overlayActive = false; _statusMsg = "Overlay Closed."; });
    } else {
      final isGranted = await FlutterOverlayWindow.isPermissionGranted();
      if (!isGranted) {
        await FlutterOverlayWindow.requestPermission();
        return;
      }

      OverlayCoordinator.start(_onCoordinatorStatusUpdate, _onCoordinatorStateUpdate);

      await FlutterOverlayWindow.showOverlay(
          enableDrag: true,
          height: 800,
          width: 250,
          overlayTitle: "Setter Assistant SaaS",
          overlayContent: "Engine Active",
          visibility: NotificationVisibility.visibilityPublic,
          flag: OverlayFlag.defaultFlag);

      setState(() { _overlayActive = true; _statusMsg = "Overlay Running."; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text('Setter Assistant Engine', style: TextStyle(color: Color(0xFF89b4fa), fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF11111b),
        actions: [
          if (_isLoggedIn) IconButton(onPressed: () => SheetsService.signOut().then((_) => setState(()=>_isLoggedIn=false)), icon: const Icon(Icons.logout, color: Color(0xFFf38ba8))),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
              const SizedBox(height: 64),
              const Text('Database Connection', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(_statusMsg, style: TextStyle(color: _blue, fontWeight: FontWeight.w600)),
              const SizedBox(height: 24),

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
                      await StorageService.setCurrentRow(newRow);
                      await StorageService.setCloudCursor(newRow);
                    }
                  },
                )),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: _targetColCtrl, decoration: const InputDecoration(labelText: 'Target Column'))),
              ]),
              const SizedBox(height: 24),

              SwitchListTile(
                title: const Text('Bot Protection Mode'),
                value: _botProtection,
                onChanged: (v) async {
                  setState(() => _botProtection = v);
                  await StorageService.setBotProtection(v);
                },
                activeColor: _purple,
                tileColor: _surface,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              const SizedBox(height: 32),

              ElevatedButton(
                onPressed: _isLoading ? null : _connect,
                child: _isLoading ? const CircularProgressIndicator() : Text(_isConnected ? 'RECONNECT' : 'CONNECT TO SHEET'),
              ),

              if (_isConnected) ...[
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _toggleOverlay,
                  icon: Icon(_overlayActive ? Icons.stop : Icons.play_arrow),
                  label: Text(_overlayActive ? 'STOP OVERLAY' : 'START OVERLAY'),
                  style: ElevatedButton.styleFrom(backgroundColor: _overlayActive ? _red : _green),
                ),
              ],
            ],
          ],
        ),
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
