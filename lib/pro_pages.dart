import 'dart:io';
import 'package:flutter/material.dart';
import 'help_center.dart';
import 'hub_language.dart';
import 'merchant.dart';
import 'pro_access.dart';
import 'pro_data.dart';
import 'smart_data.dart';

String shortcutLabel(String route) => switch (route) {
  'favorites' => t('我的收藏'),
  'usage' => t('使用統計'),
  _ => t('到期提醒'),
};

class ProPage extends StatelessWidget {
  const ProPage({super.key, required this.openBatch});
  final VoidCallback openBatch;

  @override
  Widget build(BuildContext context) {
    final access = ProScope.of(context);
    if (access == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final status = switch (access.storeResult) {
      StoreAccess.verified => bi('已驗證測試版 Pro 資格。', 'Test Pro entitlement verified.'),
      StoreAccess.absent => bi('此商店帳號沒有可恢復的 Pro 測試購買。', 'No eligible test purchase was found for this store account.'),
      StoreAccess.unavailable => bi('無法完成商店驗證。請確認測試環境與連線，再試一次。', 'Verification unavailable. Check the test environment and connection, then retry.'),
      null => '',
    };
    Future<void> save(Future<void> Function() action) async {
      try {
        await action();
      } catch (_) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(bi('設定儲存失敗，請重試。', 'Could not save the setting. Please retry.')),
        ));
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Membership Hub Pro'), actions: [helpAction(context, 'pro')]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(bi('免費使用現有功能。Pro 增加卡片外觀、多標籤、批次整理、分類統計及自選提醒時間。',
          'Free includes the existing features. Pro adds card styles, tags, batch editing, usage breakdowns and custom reminder times.')),
        const SizedBox(height: 12),
        if (!access.isStore)
          SwitchListTile(
            title: Text(bi('試用 Pro 功能', 'Try Pro features')),
            subtitle: Text(bi('此裝置免費預覽。可隨時關閉。', 'Free preview on this device. Turn it off at any time.')),
            value: access.preview,
            onChanged: access.busy ? null : (value) => save(() => access.setPreview(value)),
          )
        else ...[
          Text(bi('此候選版只恢復測試資格。Android 會將測試購買憑證送至驗證服務。', 'This candidate restores test entitlements only. Android sends the test purchase token to the verifier.')),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: access.busy ? null : () => access.refresh(restore: true),
            icon: const Icon(Icons.restore), label: Text(bi('恢復購買', 'Restore purchases'))),
          if (status.isNotEmpty) Text(status),
        ],
        if (access.busy) const LinearProgressIndicator(),
        if (access.enabled) ...[
          const Divider(),
          ListTile(leading: const Icon(Icons.label_outline), title: Text(bi('標籤與批次管理', 'Tags and batch management')),
            trailing: const Icon(Icons.chevron_right), onTap: openBatch),
          if (Platform.isAndroid) ...[
            const Divider(),
            Text(bi('桌面小工具的第二個按鈕', 'Second widget shortcut'), style: Theme.of(context).textTheme.titleMedium),
            Wrap(spacing: 8, children: [
              for (final route in widgetChoices)
                ChoiceChip(label: Text(shortcutLabel(route)), selected: access.widgetChoice == route,
                  onSelected: access.busy ? null : (_) => save(() => access.setWidgetChoice(route))),
            ]),
          ],
        ],
      ]),
    );
  }
}

enum BatchAction { favorite, unfavorite, addTag, removeTag }

class BatchPage extends StatefulWidget {
  const BatchPage({super.key, required this.merchants, required this.tags, required this.favorites,
    required this.apply, this.initialId});
  final List<Merchant> merchants;
  final MerchantTags Function() tags;
  final Set<String> Function() favorites;
  final String? initialId;
  final Future<void> Function(BatchAction, Set<String>, String) apply;

  @override
  State<BatchPage> createState() => _BatchPageState();
}

class _BatchPageState extends State<BatchPage> {
  late final selected = <String>{if (widget.initialId != null) widget.initialId!};
  String query = '';
  String? filter;
  bool busy = false;

  Future<void> apply(BatchAction action) async {
    if (busy || selected.isEmpty || ProScope.of(context)?.enabled != true) return;
    final ids = Set.of(selected);
    String label = '';
    if (action == BatchAction.addTag || action == BatchAction.removeTag) {
      final names = {for (final id in ids) ...?widget.tags()[id]}.toList()..sort();
      final form = GlobalKey<FormState>();
      String input = '';
      final value = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
        title: Text(action == BatchAction.addTag ? bi('加入標籤', 'Add tag') : bi('移除標籤', 'Remove tag')),
        content: Form(key: form, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Autocomplete<String>(optionsBuilder: (value) => names.where((name) => name.contains(value.text)), onSelected: (name) => input = name, fieldViewBuilder: (_, controller, focus, submit) => TextFormField(controller: controller, focusNode: focus, onChanged: (value) => input = value, maxLength: 24, decoration: InputDecoration(labelText: bi('標籤名稱', 'Tag name')),
            validator: (v) => validGroup(v ?? '') == null ? bi('請輸入有效標籤', 'Enter a valid tag') : null)),
        ]))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('取消'))),
          FilledButton(onPressed: () { if (form.currentState!.validate()) Navigator.pop(ctx, input.trim()); },
            child: Text(t('儲存')))],
      ));
      if (value == null || !mounted) return;
      label = value;
    }
    if (!mounted || ProScope.of(context)?.enabled != true) return;
    setState(() => busy = true);
    try {
      await widget.apply(action, ids, label);
      if (!mounted) return;
      setState(() { selected.clear(); if (!widget.tags().values.any((v) => v.contains(filter))) filter = null; });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(bi('已套用到 ${ids.length} 個入口。', 'Applied to ${ids.length} entries.'))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is FormatException
        ? bi('每個入口最多 12 個標籤。', 'Each entry supports up to 12 tags.')
        : bi('無法儲存。選取項目已保留。', 'Could not save. Your selection was kept.'))));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ProScope.of(context)?.enabled == true;
    final tags = widget.tags();
    final favorites = widget.favorites();
    final tagNames = tags.values.expand((v) => v).toSet().toList()..sort();
    final rows = widget.merchants.where((m) => m.matches(query) && (filter == null || (tags[m.id]?.contains(filter) ?? false))).toList();
    final actions = {
      BatchAction.favorite: t('收藏'), BatchAction.unfavorite: t('取消收藏'),
      BatchAction.addTag: bi('加入標籤', 'Add tag'), BatchAction.removeTag: bi('移除標籤', 'Remove tag'),
    };
    return Scaffold(appBar: AppBar(title: Text(bi('標籤與批次管理', 'Tags and batch management')), actions: [helpAction(context, 'pro-tags')]),
      body: SafeArea(child: !enabled ? Center(child: Text(bi('請先開啟 Pro。','Enable Pro first.'))) :
        ListView.builder(padding: const EdgeInsets.all(12), itemCount: rows.length + 1, itemBuilder: (context, index) {
          if (index == 0) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(enabled: !busy, onChanged: (v) => setState(() => query = v),
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: t('搜尋商家或會員名稱'))),
            if (tagNames.isNotEmpty) DropdownButton<String>(isExpanded: true, value: filter,
              hint: Text(bi('所有標籤', 'All tags')),
              items: [DropdownMenuItem<String>(value: null, child: Text(bi('所有標籤', 'All tags'))),
                for (final tag in tagNames) DropdownMenuItem(value: tag, child: Text(tag))],
              onChanged: busy ? null : (v) => setState(() => filter = v)),
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(bi('已選 ${selected.length} 個', '${selected.length} selected')),
              TextButton(onPressed: busy ? null : () => setState(() => selected.addAll(rows.map((m) => m.id))),
                child: Text(bi('全選搜尋結果', 'Select matching'))),
              TextButton(onPressed: busy || selected.isEmpty ? null : () => setState(selected.clear),
                child: Text(bi('清除選取', 'Clear selection'))),
              PopupMenuButton<BatchAction>(enabled: !busy && selected.isNotEmpty, onSelected: apply,
                itemBuilder: (_) => [for (final entry in actions.entries) PopupMenuItem(value: entry.key, child: Text(entry.value))],
                child: Padding(padding: const EdgeInsets.all(8), child: Text(bi('套用操作 ▾', 'Apply action ▾')))),
            ]),
            if (busy) const LinearProgressIndicator(),
            if (rows.isEmpty) Text(t('找不到符合的商家')),
          ]);
          final m = rows[index - 1];
          return CheckboxListTile(key: ValueKey(m.id), title: Text(m.name),
            secondary: favorites.contains(m.id) ? const Icon(Icons.star) : null,
            subtitle: Text([categoryLabel(m.category), ...?tags[m.id]].join(' · ')),
            value: selected.contains(m.id), onChanged: busy ? null : (v) => setState(() {
              if (v == true) { selected.add(m.id); } else { selected.remove(m.id); }
            }));
        })));
  }
}
