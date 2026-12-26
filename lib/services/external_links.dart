import 'package:flutter/services.dart';

const MethodChannel _linkChannel = MethodChannel('chess_tracker/links');

/// Opens a web URL with the default browser or matching app.
Future<bool> openUrl(String url) async {
  try {
    final opened = await _linkChannel.invokeMethod<bool>('openUrl', {'url': url});
    return opened ?? false;
  } catch (_) {
    return false;
  }
}

/// Opens Google Drive. If a spreadsheet is linked, opens that sheet instead.
Future<bool> openDrive(String? spreadsheetId) {
  if (spreadsheetId == null || spreadsheetId.isEmpty) {
    return openUrl('https://drive.google.com/drive/my-drive');
  }
  return openUrl('https://docs.google.com/spreadsheets/d/$spreadsheetId/edit');
}
