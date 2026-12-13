import 'dart:io';

import 'package:flutter/foundation.dart';

/// Discovers a PocketBase server on the local LAN by probing likely
/// addresses on port 8091.
///
/// Only intended for testing / first-launch use. Once a server URL is cached
/// in `shared_preferences`, discovery never runs again — the cached URL wins.
///
/// Returns the first address that answers `200` on `/api/health`, or `null`
/// if no server is found within [totalTimeout]. On web this always returns
/// `null` because browsers can't reliably scan the local network from inside
/// a page.
Future<String?> discoverPocketBaseServer({
  Duration totalTimeout = const Duration(seconds: 5),
}) async {
  if (kIsWeb) {
    // For web, the app is served from PocketBase itself, so the page origin
    // IS the server URL. Try it first.
    final origin = Uri.base.origin;
    try {
      final client = HttpClient()..connectionTimeout = Duration(seconds: 3);
      final request = await client.getUrl(Uri.parse('$origin/api/health'));
      final response = await request.close();
      if (response.statusCode == 200) return origin;
    } catch (_) {}
    return null;
  }

  try {
    final interfaces = await NetworkInterface.list();
    final candidates = <String>[];

    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (addr.type != InternetAddressType.IPv4 || addr.isLoopback) continue;

        final parts = addr.address.split('.');
        if (parts.length != 4) continue;

        final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';
        final ownLast = int.tryParse(parts[3]) ?? 0;

        // 1. Gateway candidate (.1) — most common router/server address.
        candidates.add('http://$prefix.1:8091');

        // 2. The device's own IP — server might be running on this machine.
        if (ownLast >= 1 && ownLast <= 254) {
          candidates.add(
            'http://${parts[0]}.${parts[1]}.${parts[2]}.$ownLast:8091',
          );
        }

        // 3. Rest of the /24 subnet.
        for (var last = 1; last <= 254; last++) {
          if (last == ownLast || last == 1) continue;
          candidates.add('http://$prefix.$last:8091');
        }
      }
    }

    // Deduplicate while preserving order (gateway first, own IP second).
    final seen = <String>{};
    final uniqueCandidates = <String>[];
    for (final c in candidates) {
      if (seen.add(c)) uniqueCandidates.add(c);
    }

    const probeTimeout = Duration(milliseconds: 300);
    const batchSize = 40;

    // Race the whole discovery against a total timeout so init() never hangs.
    return await Future.any([
      _scanBatch(uniqueCandidates, probeTimeout, batchSize),
      Future.delayed(totalTimeout, () => null),
    ]);
  } catch (_) {
    return null;
  }
}

/// Probes candidates in parallel batches, returning the first URL that answers
/// /api/health with 200, or null if none do.
Future<String?> _scanBatch(
  List<String> candidates,
  Duration probeTimeout,
  int batchSize,
) async {
  for (var i = 0; i < candidates.length; i += batchSize) {
    final batch = candidates.skip(i).take(batchSize).toList();
    final results = await Future.wait(
      batch.map((url) => _probeHealth(url, probeTimeout)),
    );
    for (final result in results) {
      if (result != null) return result;
    }
  }
  return null;
}

/// Probes a single address for a healthy PocketBase. Returns the URL on
/// success (status 200 on /api/health), or null on any failure.
Future<String?> _probeHealth(String url, Duration timeout) async {
  HttpClient? client;
  try {
    client = HttpClient()..connectionTimeout = timeout;
    final uri = Uri.parse('$url/api/health');
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode == 200) return url;
    return null;
  } catch (_) {
    return null;
  } finally {
    client?.close();
  }
}
