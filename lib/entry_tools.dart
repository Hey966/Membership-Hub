import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'help_center.dart';
import 'hub_language.dart';
import 'merchant.dart';

const manualOrderKey = 'manual_merchant_order_v1';

Map<String, int> merchantRanks(Iterable<String> ids) {
  final ranks = <String, int>{};
  for (final id in ids) {
    ranks.putIfAbsent(id, () => ranks.length);
  }
  return ranks;
}

int compareMerchantOrder(Merchant a, Merchant b, Map<String, int> ranks) {
  final position = (ranks[a.id] ?? ranks.length).compareTo(ranks[b.id] ?? ranks.length);
  if (position != 0) return position;
  final name = a.name.compareTo(b.name);
  return name != 0 ? name : a.id.compareTo(b.id);
}

bool hasDuplicateMerchant(List<Merchant> merchants, Merchant candidate) {
  final name = Merchant.normalize(candidate.name);
  return name.isNotEmpty && merchants.any(
    (merchant) => merchant.id != candidate.id && Merchant.normalize(merchant.name) == name,
  );
}

class MerchantOrderPage extends StatefulWidget {
  MerchantOrderPage({super.key, required List<Merchant> merchants, required List<String> savedOrder})
      : merchants = List.of(merchants),
        ranks = merchantRanks(savedOrder);

  final List<Merchant> merchants;
  final Map<String, int> ranks;

  @override
  State<MerchantOrderPage> createState() => _MerchantOrderPageState();
}

class _MerchantOrderPageState extends State<MerchantOrderPage> {
  late final rows = List.of(widget.merchants)..sort((a,b) => compareMerchantOrder(a,b,widget.ranks));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(bi('自訂排序', 'Custom order')),
      actions: [helpAction(context,'entry-tools')],
    ),
    body: ReorderableListView.builder(
      header: Padding(padding: const EdgeInsets.all(16),
        child: Text(bi('拖曳調整顯示順序。搜尋時仍以相符程度優先。','Drag entries into order. Search still prioritizes the best matches.'))),
      itemCount: rows.length,
      buildDefaultDragHandles: false,
      onReorder: (oldIndex,newIndex) => setState(() {
        rows.insert(newIndex > oldIndex ? newIndex - 1 : newIndex, rows.removeAt(oldIndex));
      }),
      itemBuilder: (context,index) => ListTile(
        key: ValueKey(rows[index].id),
        title: Text(rows[index].name),
        subtitle: Text(categoryLabel(rows[index].category)),
        trailing: ReorderableDragStartListener(index: index, child: const Icon(Icons.drag_handle)),
      ),
    ),
    bottomNavigationBar: SafeArea(child: Padding(
      padding: const EdgeInsets.all(12),
      child: FilledButton(onPressed: () => Navigator.pop(context,rows.map((m)=>m.id).toList()),child: Text(t('儲存'))),
    )),
  );
}

enum RouteHealth { reachable, moved, unavailable, unknown }

Future<RouteHealth> checkPublicEntry(String url, http.Client client) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !Merchant.validHttps(url) || uri.hasPort) return RouteHealth.unknown;
  try {
    final request = http.Request('GET',uri)
      ..followRedirects = false
      ..headers['Range'] = 'bytes=0-0';
    final response = await client.send(request).timeout(const Duration(seconds: 8));
    final status = response.statusCode;
    await response.stream.listen((_){}).cancel().timeout(const Duration(seconds: 2));
    return switch(status) {
      >= 200 && < 300 => RouteHealth.reachable,
      301 || 302 || 303 || 307 || 308 => RouteHealth.moved,
      404 || 410 => RouteHealth.unavailable,
      _ => RouteHealth.unknown,
    };
  } catch (_) {
    return RouteHealth.unknown;
  }
}

class EntryHealthPage extends StatefulWidget {
  const EntryHealthPage({super.key, required this.urls});
  final Map<String,String> urls;

  @override
  State<EntryHealthPage> createState() => _EntryHealthPageState();
}

class _EntryHealthPageState extends State<EntryHealthPage> {
  final _client = http.Client();
  final results = <String,RouteHealth>{};

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    for (final url in widget.urls.values.toSet()) {
      final value = await checkPublicEntry(url,_client);
      if (!mounted) return;
      setState(() => results[url] = value);
    }
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  String _status(RouteHealth? health) => switch(health) {
    RouteHealth.reachable => bi('連結有回應','Link responded'),
    RouteHealth.moved => bi('轉址，請開啟確認','Redirects. Open to verify.'),
    RouteHealth.unavailable => bi('連結可能失效','Link may be unavailable'),
    RouteHealth.unknown => bi('暫時無法確認','Could not verify'),
    null => bi('檢查中…','Checking…'),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(bi('檢查公開入口','Check public links')),actions: [helpAction(context,'entry-tools')]),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(bi('檢查公開網址是否有回應。會員資格、登入和實際跳轉請在商家服務確認。','Checks whether public URLs respond. Check membership, sign-in and navigation in the merchant service.')),
        for (final entry in widget.urls.entries)
          ListTile(title: Text(entry.key),subtitle: Text(_status(results[entry.value]))),
      ],
    ),
  );
}
