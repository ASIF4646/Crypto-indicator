import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';

import 'services/history_sync_service.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    required this.store,
    required this.localKey,
  });

  final EncryptedHistoryStore store;
  final SecretKey localKey;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<Map<String, dynamic>>> _history;

  @override
  void initState() {
    super.initState();
    _history = widget.store.readAll(widget.localKey);
  }

  Future<void> _reload() async {
    setState(() => _history = widget.store.readAll(widget.localKey));
    await _history;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Private analysis history'),
        actions: [
          IconButton(
            tooltip: 'Refresh history',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _history,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('History could not be opened: \${snapshot.error}'),
              ),
            );
          }
          final records = snapshot.data ?? const <Map<String, dynamic>>[];
          if (records.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No analysis history yet. Forecast snapshots will appear here after the first successful analysis.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: records.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final record = records[records.length - 1 - index];
                final createdAt = DateTime.tryParse(record['created_at']?.toString() ?? '');
                final forecasts = record['forecasts'] as Map<String, dynamic>? ?? {};
                return Card(
                  child: ExpansionTile(
                    leading: const Icon(Icons.query_stats),
                    title: Text(record['symbol']?.toString() ?? 'Market snapshot'),
                    subtitle: Text(createdAt?.toLocal().toString() ?? 'Unknown time'),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: forecasts.entries.map((entry) {
                      final value = Map<String, dynamic>.from(entry.value as Map);
                      final status = value['status']?.toString() ?? 'unknown';
                      final up = value['up_probability'];
                      final down = value['down_probability'];
                      final move = value['expected_move_pct'];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.key),
                        subtitle: Text(
                          status == 'validatedCandidate'
                              ? 'Up \${_percent(up)} · Down \${_percent(down)} · Expected \${_signedPercent(move)}'
                              : 'No reliable signal · $status',
                        ),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  String _percent(dynamic value) =>
      value is num ? '\${(value * 100).toStringAsFixed(1)}%' : '—';

  String _signedPercent(dynamic value) {
    if (value is! num) return '—';
    final sign = value > 0 ? '+' : '';
    return '$sign\${value.toStringAsFixed(2)}%';
  }
}
