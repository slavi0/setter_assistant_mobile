import 'dart:async';
import 'dart:math';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:url_launcher/url_launcher.dart';
import 'storage_service.dart';
import '../sheets_service.dart';

class OverlayCoordinator {
  static Timer? _syncTimer;
  static Function(String)? onStatusUpdate;
  static Function(int, int)? onStateUpdate;
  static bool _isActive = false;

  static List<LinkResult> _forwardCache = [];
  static List<LinkResult> _historyStack = [];
  static List<int> _pendingColors = [];

  static DateTime? _lastLaunchTime;
  static int _currentDelayMs = 0;
  static bool _isWaitingForBot = false;
  static bool _isExecuting = false;

  static Future<void> flushColors() async {
    if (_pendingColors.isEmpty) return;
    
    final spId = await StorageService.spreadsheetId;
    final shId = await StorageService.sheetId;
    final sTitle = await StorageService.sheetTitle;
    
    if (shId != null && spId.isNotEmpty) {
      SheetsService.markRowsDone(spId, sTitle, shId, List.from(_pendingColors));
      _pendingColors.clear();
    }
  }

  static void start(Function(String) statusCallback, Function(int, int) stateCallback) {
    if (_isActive) return;
    _isActive = true;
    onStatusUpdate = statusCallback;
    onStateUpdate = stateCallback;

    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(milliseconds: 80), (timer) async {
      await StorageService.reload();

      if (await StorageService.plusPending) {
        await StorageService.setPlusPending(false);
        await StorageService.setUserCounter(await StorageService.userCounter + 1);
        _syncToOverlay();
      }
      if (await StorageService.nextPending) {
        await StorageService.setNextPending(false);
        executeNext();
      }
      if (await StorageService.prevPending) {
        await StorageService.setPrevPending(false);
        executePrev();
      }

      onStateUpdate?.call(await StorageService.currentRow, await StorageService.userCounter);
      _syncToOverlay();
    });
  }

  static void stop() {
    flushColors();
    _syncTimer?.cancel();
    _isActive = false;
  }

  static Future<void> _syncToOverlay() async {
    final c = await StorageService.userCounter;
    final r = await StorageService.currentRow;
    await FlutterOverlayWindow.shareData({
      'counter': c,
      'row': r,
      'isWaiting': _isWaitingForBot,
    });
  }

  static Future<void> _enforceBotProtection() async {
    final botProtection = await StorageService.botProtection;
    if (botProtection && _lastLaunchTime != null) {
      final elapsed = DateTime.now().difference(_lastLaunchTime!).inMilliseconds;
      if (elapsed < _currentDelayMs) {
        _isWaitingForBot = true;
        _syncToOverlay();
        
        final waitTime = _currentDelayMs - elapsed;
        onStatusUpdate?.call("Bot Protection: Waiting ${(waitTime/1000).toStringAsFixed(1)}s");
        await Future.delayed(Duration(milliseconds: waitTime));
        
        _isWaitingForBot = false;
      }
    }
  }

  static Future<void> executePrev() async {
    if (_isExecuting) return;
    _isExecuting = true;

    try {
      final spId = await StorageService.spreadsheetId;
      final sTitle = await StorageService.sheetTitle;
      final tCol = await StorageService.targetCol;
      final row = await StorageService.currentRow;

      if (spId.isEmpty || row <= 1) return;

      await _enforceBotProtection();
      onStatusUpdate?.call("Backtracking...");

      LinkResult? prevLink;

      if (_historyStack.length > 1) {
        _historyStack.removeLast(); 
        prevLink = _historyStack.last; 
      } else {
        prevLink = await SheetsService.fetchPrevLink(spId, sTitle, row, tCol);
        if (prevLink != null) {
          _historyStack.clear();
          _historyStack.add(prevLink);
        }
      }

      if (prevLink != null) {
        _lastLaunchTime = DateTime.now();
        _currentDelayMs = Random().nextInt(2001) + 2500;

        launchUrl(Uri.parse(prevLink.url), mode: LaunchMode.externalApplication);
        await StorageService.setCurrentRow(prevLink.row);
        await StorageService.setCloudCursor(prevLink.row + 1);
      } else {
        onStatusUpdate?.call("No Previous Links");
      }
    } catch (e) {
      onStatusUpdate?.call("Err: ${e.toString().replaceAll('Exception: ', '')}");
    } finally {
      _isExecuting = false;
      _syncToOverlay();
    }
  }

  static Future<void> executeNext() async {
    if (_isExecuting) return;
    _isExecuting = true;

    try {
      final spId = await StorageService.spreadsheetId;
      final shId = await StorageService.sheetId;
      final sTitle = await StorageService.sheetTitle;
      final tCol = await StorageService.targetCol;
      final row = await StorageService.currentRow;

      if (spId.isEmpty) return;

      await _enforceBotProtection();
      onStatusUpdate?.call("Opening Link...");

      if (shId != null && row > 0) {
        if (!_pendingColors.contains(row)) {
          _pendingColors.add(row);
        }
        if (_pendingColors.length >= 10) {
          flushColors();
        }
      }

      int cursor = await StorageService.cloudCursor;
      
      _forwardCache.removeWhere((link) => link.row < cursor);

      LinkResult? nextLink;

      if (_forwardCache.isNotEmpty) {
        nextLink = _forwardCache.first;
      } else {
        final links = await SheetsService.fetchLinks(spId, sTitle, cursor, tCol, count: 50);
        _forwardCache = links;
        if (_forwardCache.isNotEmpty) {
          nextLink = _forwardCache.first;
        }
      }

      if (nextLink != null) {
        _historyStack.add(nextLink);
        if (_historyStack.length > 20) _historyStack.removeAt(0);

        _lastLaunchTime = DateTime.now();
        _currentDelayMs = Random().nextInt(2001) + 2500;

        launchUrl(Uri.parse(nextLink.url), mode: LaunchMode.externalApplication);
        await StorageService.setCurrentRow(nextLink.row);
        await StorageService.setCloudCursor(nextLink.row + 1);
      } else {
        onStatusUpdate?.call("🏁 End of Sheet");
      }
    } catch (e) {
      onStatusUpdate?.call("Err: ${e.toString().replaceAll('Exception: ', '')}");
    } finally {
      _isExecuting = false;
      _syncToOverlay();
    }
  }
}
