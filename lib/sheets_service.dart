import 'package:googleapis/sheets/v4.dart' as sheets;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

class LinkResult {
  final String url;
  final int row;
  LinkResult({required this.url, required this.row});
}

class SheetsService {
  static GoogleSignInAccount? _currentAccount;
  static const _sheetsScope = 'https://www.googleapis.com/auth/spreadsheets';

  static Future<void> initialize() async {
    await GoogleSignIn.instance.initialize(
      clientId: '584078862960-6mp6lh0s36lhj4pp6e7q9iclsbotm52v.apps.googleusercontent.com',
      serverClientId: '584078862960-eqe2m197ed4f8oj9p8a7hm9r1o7tgm01.apps.googleusercontent.com',
    );
    GoogleSignIn.instance.authenticationEvents.listen((event) {
      if (event is GoogleSignInAuthenticationEventSignIn) {
        _currentAccount = event.user;
      } else if (event is GoogleSignInAuthenticationEventSignOut) {
        _currentAccount = null;
      }
    });
    try {
      await GoogleSignIn.instance.attemptLightweightAuthentication();
    } catch (_) {}
  }

  static Future<String?> signIn() async {
    try {
      await GoogleSignIn.instance.authenticate();
      if (_currentAccount != null) {
        await _currentAccount!.authorizationClient.authorizeScopes([_sheetsScope]);
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  static Future<void> signOut() async {
    await GoogleSignIn.instance.signOut();
    _currentAccount = null;
  }

  static bool isSignedIn() => _currentAccount != null;

  static Future<sheets.SheetsApi?> _getApi() async {
    final account = _currentAccount;
    if (account == null) return null;
    final authorization = await account.authorizationClient.authorizationForScopes([_sheetsScope]);
    if (authorization == null) return null;
    return sheets.SheetsApi(_BearerTokenClient(authorization.accessToken));
  }

  static Future<Map<String, dynamic>?> connectToSheet(String urlOrId) async {
    try {
      final api = await _getApi();
      if (api == null) return null;

      // Extract spreadsheetId and gid
      final idMatch = RegExp(r'/d/([a-zA-Z0-9\-_]+)').firstMatch(urlOrId);
      final spreadsheetId = idMatch?.group(1) ?? urlOrId;
      final gidMatch = RegExp(r'gid=([0-9]+)').firstMatch(urlOrId);
      final String? targetGid = gidMatch?.group(1);

      final spreadsheet = await api.spreadsheets.get(spreadsheetId, includeGridData: false);
      sheets.Sheet? selectedSheet;

      if (targetGid != null) {
        final gidInt = int.tryParse(targetGid);
        selectedSheet = spreadsheet.sheets?.firstWhere(
          (s) => s.properties?.sheetId == gidInt,
          orElse: () => spreadsheet.sheets!.first,
        );
      } else {
        selectedSheet = spreadsheet.sheets?.first;
      }

      if (selectedSheet == null) return null;

      return {
        'spreadsheetId': spreadsheetId,
        'sheetId': selectedSheet.properties!.sheetId,
        'sheetTitle': selectedSheet.properties!.title,
        'maxRows': selectedSheet.properties!.gridProperties!.rowCount,
      };
    } catch (e) {
      return null;
    }
  }

  static String _formatPrefix(String title) {
    if (title.isEmpty) return "";
    final escaped = title.replaceAll("'", "''");
    if (RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(title)) {
      return "$escaped!";
    } else {
      return "'$escaped'!";
    }
  }

  static Future<List<LinkResult>> fetchLinks(
      String spreadsheetId, String? sheetTitle, int startRow, String? targetCol,
      {int count = 5}) async {
    final api = await _getApi();
    if (api == null) return [];

    List<LinkResult> results = [];
    int cursor = startRow;
    final prefix = _formatPrefix(sheetTitle ?? "");

    String range1 = (targetCol != null && targetCol.isNotEmpty)
        ? '$prefix$targetCol:$targetCol'
        : '${prefix}A:Z';
        
    String range2 = prefix.isNotEmpty ? prefix.substring(0, prefix.length - 1) : 'A:Z';
    String range3 = (targetCol != null && targetCol.isNotEmpty) ? '$targetCol 1:$targetCol 5000'.replaceAll(' ', '') : 'A1:Z5000';

    List<String> rangesToTry = [range1, range2, range3];
    dynamic response;
    
    for (String r in rangesToTry) {
      try {
        response = await api.spreadsheets.values.get(
          spreadsheetId, r,
          majorDimension: 'ROWS',
          valueRenderOption: 'FORMULA',
        );
        break; // Success!
      } catch (e) {
        if (r == rangesToTry.last) {
          throw Exception("API Rejected Range: $r. Error: ${e.toString()}");
        }
      }
    }

    final rows = response?.values ?? [];
    for (int i = cursor - 1; i < rows.length; i++) {
        if (i < 0) continue;
        final rowData = rows[i] as List<dynamic>;
        final actualRow = i + 1;
        String? link;

        String? extractUrl(dynamic raw, {bool strict = true}) {
          final s = (raw ?? '').toString().trim();
          if (s.isEmpty) return null;
          
          final lower = s.toLowerCase();
          final match = RegExp(r'=HYPERLINK\("([^"]+)"', caseSensitive: false).firstMatch(s);
          if (match != null) return match.group(1);
          
          if (!strict) {
            return s.startsWith('http') ? s : 'https://$s';
          }
          
          if (lower.contains('http') || lower.contains('www.') || lower.contains('.com')) {
            return s.startsWith('http') ? s : 'https://$s';
          }
          return null;
        }

        if (targetCol != null && targetCol.isNotEmpty) {
          // If we fell back to a generic range that includes all columns, we might need to find targetCol index.
          // But values.get with 'A:A' or 'A1:Z' preserves order.
          // If rows contains everything, targetCol indexing requires calculating A=0, B=1...
          // For safety, let's just search the whole row if we used fallback!
          if (response != null && range1 != rangesToTry.first) {
            for (final cell in rowData) {
              link = extractUrl(cell, strict: false);
              if (link != null) break;
            }
          } else {
             link = rowData.isNotEmpty ? extractUrl(rowData[0], strict: false) : null;
          }
        } else {
          for (final cell in rowData) {
            link = extractUrl(cell, strict: true);
            if (link != null) break;
          }
        }

        if (link != null) {
          results.add(LinkResult(url: link, row: actualRow));
          if (results.length >= count) break;
        }
    }
    
    return results;
  }

  static Future<LinkResult?> fetchPrevLink(
      String spreadsheetId, String? sheetTitle, int startRow, String? targetCol) async {
    if (startRow <= 1) return null;
    
    final api = await _getApi();
    if (api == null) return null;

    final prefix = _formatPrefix(sheetTitle ?? "");
    int endFetch = startRow - 1;

    String range1 = (targetCol != null && targetCol.isNotEmpty)
        ? '$prefix$targetCol 1:$targetCol$endFetch'.replaceAll(' ', '')
        : '${prefix}A1:Z$endFetch';
        
    String range2 = prefix.isNotEmpty ? prefix.substring(0, prefix.length - 1) : 'A1:Z$endFetch';
    String range3 = (targetCol != null && targetCol.isNotEmpty) 
        ? '$targetCol 1:$targetCol$endFetch'.replaceAll(' ', '') 
        : 'A1:Z$endFetch';

    List<String> rangesToTry = [range1, range2, range3];
    dynamic response;
    
    for (String r in rangesToTry) {
      try {
        response = await api.spreadsheets.values.get(
          spreadsheetId, r,
          majorDimension: 'ROWS',
          valueRenderOption: 'FORMULA',
        );
        break; 
      } catch (e) {
        if (r == rangesToTry.last) return null; // Fail silently if no previous data
      }
    }

    final rows = response?.values ?? [];
    
    int searchStartIndex = endFetch - 1; 
    if (searchStartIndex >= rows.length) {
      searchStartIndex = rows.length - 1;
    }

    // Search backwards (upwards in the sheet)
    for (int i = searchStartIndex; i >= 0; i--) {
        if (i >= rows.length) continue;
        final rowData = rows[i] as List<dynamic>;
        final actualRow = i + 1;
        String? link;

        String? extractUrl(dynamic raw, {bool strict = true}) {
          final s = (raw ?? '').toString().trim();
          if (s.isEmpty) return null;
          
          final lower = s.toLowerCase();
          final match = RegExp(r'=HYPERLINK\("([^"]+)"', caseSensitive: false).firstMatch(s);
          if (match != null) return match.group(1);
          
          if (!strict) {
            return s.startsWith('http') ? s : 'https://$s';
          }
          
          if (lower.contains('http') || lower.contains('www.') || lower.contains('.com')) {
            return s.startsWith('http') ? s : 'https://$s';
          }
          return null;
        }

        if (targetCol != null && targetCol.isNotEmpty) {
          if (response != null && range1 != rangesToTry.first) {
            for (final cell in rowData) {
              link = extractUrl(cell, strict: false);
              if (link != null) break;
            }
          } else {
             link = rowData.isNotEmpty ? extractUrl(rowData[0], strict: false) : null;
          }
        } else {
          for (final cell in rowData) {
            link = extractUrl(cell, strict: true);
            if (link != null) break;
          }
        }

        if (link != null) {
           return LinkResult(url: link, row: actualRow);
        }
    }
    
    return null;
  }

  static Future<void> markRowDone(String spreadsheetId, String? sheetTitle, int sheetId, int row) async {
    try {
      final api = await _getApi();
      if (api == null) return;

      final request = sheets.BatchUpdateSpreadsheetRequest(requests: [
        sheets.Request(
          repeatCell: sheets.RepeatCellRequest(
            range: sheets.GridRange(
              sheetId: sheetId,
              startRowIndex: row - 1,
              endRowIndex: row,
            ),
            cell: sheets.CellData(
              userEnteredFormat: sheets.CellFormat(
                backgroundColor: sheets.Color(red: 1.0, green: 0.8, blue: 0.8),
              ),
            ),
            fields: 'userEnteredFormat.backgroundColor',
          ),
        )
      ]);

      await api.spreadsheets.batchUpdate(request, spreadsheetId);
    } catch (_) {}
  }
}

class _BearerTokenClient extends http.BaseClient {
  final String _token;
  final http.Client _inner = http.Client();
  _BearerTokenClient(this._token);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['Authorization'] = 'Bearer $_token';
    return _inner.send(request);
  }
}
