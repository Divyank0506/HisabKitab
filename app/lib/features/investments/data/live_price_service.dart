import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/investment_model.dart';
import 'investments_repository.dart';

class LivePriceResult {
  const LivePriceResult({
    required this.updated,
    required this.skipped,
    required this.failed,
  });

  final int updated;
  final List<String> skipped;
  final List<String> failed;

  String toSummaryMessage() {
    final parts = <String>[
      if (updated > 0) 'Updated $updated price${updated == 1 ? '' : 's'}',
      if (skipped.isNotEmpty) 'Skipped: ${skipped.join(', ')}',
      if (failed.isNotEmpty) 'Unavailable: ${failed.join(', ')}',
    ];
    return parts.isEmpty ? 'No holdings to update.' : parts.join(' • ');
  }
}

/// Fetches latest market prices for listed Indian stocks (NSE/BSE via Yahoo
/// Finance) and official daily NAVs for Mutual Funds / SIPs (via AMFI India).
///
/// Unlisted stocks (e.g. `NSE`) and Gold are safely skipped without altering
/// their stored values.
class LivePriceService {
  const LivePriceService._();

  static const _unlistedSymbols = <String>{'NSE'};
  static const _timeout = Duration(seconds: 12);

  static const _headers = <String, String>{
    'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36',
    'Accept': 'application/json, text/plain, */*',
  };

  static Future<LivePriceResult> refreshAll({
    required List<InvestmentSummary> holdings,
    required InvestmentsRepository repository,
  }) async {
    int updated = 0;
    final skipped = <String>[];
    final failed = <String>[];

    final hasSip = holdings.any((h) => h.investment.assetType == 'sip');
    Map<String, double> amfiNavByIsin = const {};
    if (hasSip) {
      amfiNavByIsin = await _fetchAmfiNavMap();
    }

    for (final summary in holdings) {
      final inv = summary.investment;
      final symbol = inv.symbol?.trim().toUpperCase() ?? '';

      if (inv.assetType == 'stock') {
        if (symbol.isEmpty || _unlistedSymbols.contains(symbol)) {
          skipped.add(symbol.isEmpty ? inv.name : symbol);
          continue;
        }
        final price = await _fetchStockPrice(symbol);
        if (price != null && price > 0) {
          await repository.updateCurrentPrice(
            investmentId: inv.id,
            currentPrice: price,
          );
          updated++;
        } else {
          failed.add(symbol);
        }
      } else if (inv.assetType == 'sip') {
        if (symbol.isEmpty) {
          skipped.add(inv.name);
          continue;
        }
        final nav = amfiNavByIsin[symbol];
        if (nav != null && nav > 0) {
          await repository.updateCurrentPrice(
            investmentId: inv.id,
            currentPrice: nav,
          );
          updated++;
        } else {
          failed.add(symbol);
        }
      } else {
        skipped.add(symbol.isEmpty ? inv.name : symbol);
      }
    }

    return LivePriceResult(
      updated: updated,
      skipped: skipped,
      failed: failed,
    );
  }

  /// Fetches stock LTP from Yahoo Finance (tries `.NS` first, falls back to `.BO`).
  static Future<double?> _fetchStockPrice(String symbol) async {
    for (final suffix in const ['.NS', '.BO']) {
      try {
        final uri = Uri.parse(
          'https://query1.finance.yahoo.com/v8/finance/chart/$symbol$suffix?interval=1d&range=1d',
        );
        final res = await http.get(uri, headers: _headers).timeout(_timeout);
        if (res.statusCode != 200) continue;

        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final chart = json['chart'] as Map<String, dynamic>?;
        final results = chart?['result'] as List<dynamic>?;
        if (results == null || results.isEmpty) continue;

        final meta = (results.first as Map<String, dynamic>)['meta']
            as Map<String, dynamic>?;
        final rawPrice = meta?['regularMarketPrice'];
        if (rawPrice is num && rawPrice > 0) {
          return double.parse(rawPrice.toStringAsFixed(4));
        }
      } catch (_) {
        // Try next exchange suffix
      }
    }
    return null;
  }

  /// Downloads official AMFI daily NAV file once and indexes by ISIN.
  /// Format: SchemeCode;ISIN_Growth;ISIN_Reinv;SchemeName;NAV;Date
  static Future<Map<String, double>> _fetchAmfiNavMap() async {
    final map = <String, double>{};
    try {
      final uri = Uri.parse('https://www.amfiindia.com/spages/NAVAll.txt');
      final res = await http.get(uri, headers: _headers).timeout(_timeout);
      if (res.statusCode != 200) return map;

      for (final line in const LineSplitter().convert(res.body)) {
        if (!line.contains(';')) continue;
        final parts = line.split(';');
        if (parts.length < 5) continue;

        final nav = double.tryParse(parts[4].trim());
        if (nav == null || nav <= 0) continue;

        final isin1 = parts[1].trim().toUpperCase();
        final isin2 = parts[2].trim().toUpperCase();
        if (isin1.isNotEmpty && isin1 != '-') {
          map[isin1] = nav;
        }
        if (isin2.isNotEmpty && isin2 != '-') {
          map[isin2] = nav;
        }
      }
    } catch (_) {
      // Return whatever we have (empty map if offline)
    }
    return map;
  }
}
