import 'dart:convert';
import 'merchant.dart';
import 'smart_data.dart';

typedef MerchantTags = Map<String, Set<String>>;
const maxTagsPerMerchant = 12;

MerchantTags decodeTags(String raw) {
  final value = jsonDecode(raw);
  if (value is! Map || value.length > 10000) throw const FormatException('tags');
  final tags = <String, Set<String>>{};
  for (final entry in value.entries) {
    final id = entry.key;
    final list = entry.value;
    if (id is! String || id.isEmpty || list is! List || list.length > maxTagsPerMerchant) {
      throw const FormatException('tags');
    }
    final row = <String>{};
    for (final name in list) {
      if (name is! String || validGroup(name) != name || !row.add(name)) {
        throw const FormatException('tag');
      }
    }
    if (row.isNotEmpty) tags[id] = row;
  }
  return tags;
}

String encodeTags(MerchantTags tags) => jsonEncode({
  for (final row in tags.entries) row.key: row.value.toList()..sort(),
});

MerchantTags changeTags(MerchantTags original, Set<String> ids, String label, {required bool add}) {
  final tag = validGroup(label);
  if (tag == null) throw const FormatException('tag');
  final next = Map<String, Set<String>>.of(original);
  for (final id in ids) {
    final labels = {...?original[id]};
    if (add) {
      labels.add(tag);
      if (labels.length > maxTagsPerMerchant) throw const FormatException('limit');
    } else {
      labels.remove(tag);
    }
    if (labels.isEmpty) {
      next.remove(id);
    } else {
      next[id] = labels;
    }
  }
  if (next.length > 10000) throw const FormatException('limit');
  return next;
}

bool hasTags(Set<String>? merchantTags, Set<String> selected) =>
    selected.isEmpty || (merchantTags?.containsAll(selected) ?? false);

List<MapEntry<String?, int>> usageBreakdown(List<Merchant> merchants, Map<String, int> counts,
    Map<String, String> groups, {required bool byGroup}) {
  final totals = <String?, int>{};
  for (final merchant in merchants) {
    final count = counts[merchant.id] ?? 0;
    if (count <= 0) continue;
    final key = byGroup ? groups[merchant.id] : merchant.category;
    totals.update(key, (old) => old + count, ifAbsent: () => count);
  }
  return totals.entries.toList()..sort((a, b) {
    final descending = b.value.compareTo(a.value);
    return descending != 0 ? descending : (a.key ?? '').compareTo(b.key ?? '');
  });
}
