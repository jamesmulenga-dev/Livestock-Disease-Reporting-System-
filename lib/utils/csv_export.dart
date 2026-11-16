// Delivers a CSV file to the user.
// Web: browser download. Other platforms: copies the CSV to the clipboard.
export 'csv_export_stub.dart' if (dart.library.html) 'csv_export_web.dart';