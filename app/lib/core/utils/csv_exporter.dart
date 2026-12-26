class CsvExporter {
  const CsvExporter._();

  static String escapeCell(String value) {
    final needsQuotes =
        value.contains(',') || value.contains('"') || value.contains('\n');
    if (!needsQuotes) return value;
    return '"${value.replaceAll('"', '""')}"';
  }

  static String buildCsv({
    required List<String> headers,
    required List<List<String>> rows,
  }) {
    final buffer = StringBuffer()
      ..writeln(headers.map(escapeCell).join(','));
    for (final row in rows) {
      buffer.writeln(row.map(escapeCell).join(','));
    }
    return buffer.toString();
  }
}
