import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'services/notification_service.dart';

class NewsPage extends StatefulWidget {
  const NewsPage({super.key, required this.client});

  final SupabaseClient? client;

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  String _category = 'crypto';
  List<Map<String, dynamic>> _articles = [];
  final Set<String> _seenIds = {};
  String? _error;
  bool _loading = false;
  bool _alertsEnabled = false;
  bool _firstLoad = true;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _fetchNews(initial: true);
    // The free news tier is delayed and rate-limited. Poll only every three
    // hours while this page is open; no background polling is claimed.
    _pollTimer = Timer.periodic(const Duration(hours: 3), (_) => _fetchNews());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _enableAlerts() async {
    try {
      final granted = await MarketNotificationService.instance.requestPermission();
      if (!mounted) return;
      setState(() => _alertsEnabled = granted);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(granted
            ? 'News alerts enabled on this device.'
            : 'Notification permission was not granted.')),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _fetchNews({bool initial = false}) async {
    final client = widget.client;
    if (client == null || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await client.functions.invoke(
        'market-news',
        body: {'category': _category, 'limit': 30},
      );
      final envelope = Map<String, dynamic>.from(response.data as Map);
      if (response.status >= 400 || envelope['error'] != null) {
        throw StateError(envelope['message']?.toString() ??
            envelope['error']?.toString() ??
            'News request failed.');
      }
      final payload = Map<String, dynamic>.from(envelope['data'] as Map);
      final rows = payload['data'] as List<dynamic>? ?? const [];
      final parsed = rows.map((item) => Map<String, dynamic>.from(item as Map)).toList();
      final newItems = <Map<String, dynamic>>[];
      for (final article in parsed) {
        final id = _articleId(article);
        if (_seenIds.add(id) && !initial && !_firstLoad) {
          newItems.add(article);
        }
      }
      if (!mounted) return;
      setState(() {
        _articles = parsed;
        _firstLoad = false;
      });
      if (_alertsEnabled && newItems.isNotEmpty) {
        for (final article in newItems.take(3)) {
          await MarketNotificationService.instance.showNews(
            articleId: _articleId(article),
            title: article['title']?.toString() ?? 'New market headline',
            body: article['summary']?.toString() ??
                article['source']?.toString() ??
                'Open MarketPilot AI to read the latest headline.',
          );
        }
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _articleId(Map<String, dynamic> article) =>
      (article['id'] ?? article['url'] ?? article['title'] ?? article.hashCode).toString();

  @override
  Widget build(BuildContext context) {
    if (widget.client == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Market news')),
        body: const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'News needs the optional Supabase market-news gateway and a MarketNewsAPI key stored as a server-side secret. No key is embedded in this app.',
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Market news'),
        actions: [
          IconButton(
            tooltip: 'Refresh news',
            onPressed: _loading ? null : () => _fetchNews(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'crypto', label: Text('Crypto')),
                    ButtonSegment(value: 'stocks', label: Text('Stocks')),
                    ButtonSegment(value: 'forex', label: Text('Forex')),
                    ButtonSegment(value: 'macro', label: Text('Macro')),
                  ],
                  selected: {_category},
                  onSelectionChanged: _loading ? null : (value) {
                    setState(() {
                      _category = value.first;
                      _articles = [];
                      _seenIds.clear();
                      _firstLoad = true;
                    });
                    _fetchNews(initial: true);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'New headlines can trigger device notifications while this page is open.',
                        style: TextStyle(color: Colors.white60, fontSize: 11),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _alertsEnabled ? null : _enableAlerts,
                      icon: Icon(_alertsEnabled ? Icons.notifications_active : Icons.notifications_outlined),
                      label: Text(_alertsEnabled ? 'Enabled' : 'Enable alerts'),
                    ),
                  ],
                ),
                const Text(
                  'Free news access may be delayed by 15 minutes. This page checks every three hours while open.',
                  style: TextStyle(color: Colors.white54, fontSize: 10),
                ),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
            ),
          Expanded(
            child: _articles.isEmpty && !_loading
                ? const Center(child: Text('No headlines available.'))
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _articles.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final article = _articles[index];
                      final title = article['title']?.toString() ?? 'Untitled headline';
                      final summary = article['summary']?.toString() ?? '';
                      final source = article['source']?.toString() ?? 'Unknown source';
                      final published = article['published_at']?.toString() ?? '';
                      final tickers = article['tickers'];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (summary.isNotEmpty) Text(summary),
                              const SizedBox(height: 5),
                              Text(
                                [source, published, tickers?.toString()]
                                    .where((value) => value != null && value.isNotEmpty)
                                    .join(' · '),
                                style: const TextStyle(color: Colors.white54, fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
