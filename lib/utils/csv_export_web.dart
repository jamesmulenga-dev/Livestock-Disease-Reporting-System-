// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:convert';

/// Returns a short message describing what happened.
Future<String> deliverCsv(String filename, String csv) async {
  // BOM so Excel opens UTF-8 correctly
  final bytes = utf8.encode('﻿$csv');
  final blob = html.Blob([bytes], 'text/csv;charset=utf-8');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final a = html.AnchorElement(href: url)..download = filename;
  html.document.body?.append(a);
  a.click();
  a.remove();
  html.Url.revokeObjectUrl(url);
  return 'Downloaded $filename';
}