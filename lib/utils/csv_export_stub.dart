import 'package:flutter/services.dart';

/// Returns a short message describing what happened.
Future<String> deliverCsv(String filename, String csv) async {
  await Clipboard.setData(ClipboardData(text: csv));
  return 'CSV copied to clipboard. Paste it into Excel or Google Sheets.';
}