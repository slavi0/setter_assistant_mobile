import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  static Future<void> reload() async {
    final prefs = await _prefs;
    await prefs.reload();
  }

  // --- Core State ---
  static Future<int> get currentRow async => (await _prefs).getInt('currentRow') ?? 1;
  static Future<void> setCurrentRow(int v) async => (await _prefs).setInt('currentRow', v);

  static Future<int> get cloudCursor async => (await _prefs).getInt('cloudCursor') ?? 1;
  static Future<void> setCloudCursor(int v) async => (await _prefs).setInt('cloudCursor', v);

  static Future<int> get userCounter async => (await _prefs).getInt('userCounter') ?? 0;
  static Future<void> setUserCounter(int v) async => (await _prefs).setInt('userCounter', v);

  // --- Sheet Config ---
  static Future<String> get spreadsheetId async => (await _prefs).getString('spreadsheetId') ?? '';
  static Future<void> setSpreadsheetId(String v) async => (await _prefs).setString('spreadsheetId', v);

  static Future<String> get sheetTitle async => (await _prefs).getString('sheetTitle') ?? '';
  static Future<void> setSheetTitle(String v) async => (await _prefs).setString('sheetTitle', v);

  static Future<int?> get sheetId async => (await _prefs).getInt('sheetId');
  static Future<void> setSheetId(int v) async => (await _prefs).setInt('sheetId', v);

  static Future<String> get targetCol async => (await _prefs).getString('targetCol') ?? '';
  static Future<void> setTargetCol(String v) async => (await _prefs).setString('targetCol', v);

  static Future<String> get savedSheetUrl async => (await _prefs).getString('savedSheetUrl') ?? '';
  static Future<void> setSavedSheetUrl(String v) async => (await _prefs).setString('savedSheetUrl', v);

  static Future<bool> get botProtection async => (await _prefs).getBool('botProtection') ?? false;
  static Future<void> setBotProtection(bool v) async => (await _prefs).setBool('botProtection', v);

  // --- Overlay Comms ---
  static Future<bool> get plusPending async => (await _prefs).getBool('plus_pending') ?? false;
  static Future<void> setPlusPending(bool v) async => (await _prefs).setBool('plus_pending', v);

  static Future<bool> get nextPending async => (await _prefs).getBool('next_pending') ?? false;
  static Future<void> setNextPending(bool v) async => (await _prefs).setBool('next_pending', v);

  static Future<bool> get prevPending async => (await _prefs).getBool('prev_pending') ?? false;
  static Future<void> setPrevPending(bool v) async => (await _prefs).setBool('prev_pending', v);
}
