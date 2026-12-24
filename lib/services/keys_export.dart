import 'dart:convert';

import 'package:share_plus/share_plus.dart';

/// Builds and shares (.txt / .csv) lists of activation keys, one key per line.
class KeysExport {
  /// 12-char key -> "N23-XXXX-XXXX-XXXX".
  static String display(String key) => key.length < 12
      ? key
      : 'N23-${key.substring(0, 4)}-${key.substring(4, 8)}-${key.substring(8, 12)}';

  static String _csvCell(Object? value) {
    final s = '${value ?? ''}';
    return (s.contains(',') || s.contains('"') || s.contains('\n'))
        ? '"${s.replaceAll('"', '""')}"'
        : s;
  }

  /// One key per line.
  static String toTxt(List<Map<String, Object?>> rows) =>
      rows.map((r) => display('${r['key']}')).join('\n');

  /// One key per line, with its details. Columns: cle, formule, jours, statut,
  /// active_le, fin_le, compte.
  static String toCsv(List<Map<String, Object?>> rows) {
    const header = ['cle', 'formule', 'jours', 'statut', 'active_le', 'fin_le', 'compte'];
    final lines = <String>[header.join(',')];
    for (final r in rows) {
      lines.add([
        display('${r['key']}'),
        r['plan'],
        r['days'],
        r['status'],
        r['usedAt'],
        r['expiresAt'],
        r['email'],
      ].map(_csvCell).join(','));
    }
    return lines.join('\n');
  }

  /// Opens the system share sheet with [content] as a file (WhatsApp, Drive,
  /// e-mail, "Enregistrer"...). Built in memory, so it works on the web too.
  static Future<void> share(String fileName, String content, String mimeType) async {
    final file = XFile.fromData(utf8.encode(content), name: fileName, mimeType: mimeType);
    await SharePlus.instance.share(
      ShareParams(files: [file], fileNameOverrides: [fileName], subject: fileName),
    );
  }
}
