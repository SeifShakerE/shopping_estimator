import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const ShoppingEstimatorApp());
}

class ShoppingEstimatorApp extends StatelessWidget {
  const ShoppingEstimatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Shopping Estimator',
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: const HomePage(),
    );
  }
}

/* --------------------
   Models
   -------------------- */

@immutable
class Item {
  final String name;
  final double price;
  final int quantity;

  const Item({
    required this.name,
    required this.price,
    required this.quantity,
  });

  double get total => price * quantity;

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'price': price,
      'quantity': quantity,
    };
  }

  factory Item.fromMap(Map<String, dynamic> m) {
    return Item(
      name: m['name'] ?? '',
      price: (m['price'] is int) ? (m['price'] as int).toDouble() : (m['price'] ?? 0.0),
      quantity: m['quantity'] ?? 1,
    );
  }
}

@immutable
class SavedList {
  final String id; // timestamp-based id
  final String title;
  final DateTime savedAt;
  final List<Item> items;

  const SavedList({
    required this.id,
    required this.title,
    required this.savedAt,
    required this.items,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'savedAt': savedAt.toIso8601String(),
      'items': items.map((i) => i.toMap()).toList(),
    };
  }

  factory SavedList.fromMap(Map<String, dynamic> m) {
    return SavedList(
      id: m['id'],
      title: m['title'],
      savedAt: DateTime.parse(m['savedAt']),
      items: (m['items'] as List<dynamic>).map((e) => Item.fromMap(Map<String, dynamic>.from(e))).toList(),
    );
  }
}

/* --------------------
   Home Page
   -------------------- */

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Item> items = [];
  String currentListTitle = 'New List';
  static const String historyKey = 'shopping_history';

  @override
  void initState() {
    super.initState();
    _loadLastSavedIfAny();
  }

  double get totalPrice {
    double t = 0.0;
    for (var it in items) {
      t += it.total;
    }
    return t;
  }

  Future<SharedPreferences> _prefs() => SharedPreferences.getInstance();

  Future<List<SavedList>> _loadHistory() async {
    final p = await _prefs();
    final raw = p.getString(historyKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final arr = jsonDecode(raw) as List<dynamic>;
      return arr.map((e) => SavedList.fromMap(Map<String, dynamic>.from(e))).toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> _saveHistory(List<SavedList> lists) async {
    final p = await _prefs();
    final raw = jsonEncode(lists.map((l) => l.toMap()).toList());
    await p.setString(historyKey, raw);
  }

  Future<void> _saveCurrentList() async {
    if (items.isEmpty) {
      if (!mounted) return;
      _showSnack('لا يوجد عناصر للحفظ');
      return;
    }

    final hist = await _loadHistory();
    final now = DateTime.now();
    final id = now.millisecondsSinceEpoch.toString();
    final saved = SavedList(
      id: id,
      title: currentListTitle,
      savedAt: now,
      items: List.from(items),
    );
    hist.insert(0, saved);
    await _saveHistory(hist);
    if (!mounted) return;
    _showSnack('تم حفظ القائمة');
  }

  Future<void> _deleteSavedList(String id) async {
    final hist = await _loadHistory();
    hist.removeWhere((l) => l.id == id);
    await _saveHistory(hist);
    if (mounted) setState(() {});
  }

  Future<void> _loadSavedListIntoCurrent(SavedList s) async {
    setState(() {
      items = s.items.map((e) => Item(name: e.name, price: e.price, quantity: e.quantity)).toList();
      currentListTitle = s.title;
    });
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _addOrEditItem({Item? editItem, int? editIndex}) async {
    final nameCtrl = TextEditingController(text: editItem?.name ?? '');
    final priceCtrl = TextEditingController(text: editItem != null ? editItem.price.toString() : '');
    final qtyCtrl = TextEditingController(text: editItem != null ? editItem.quantity.toString() : '1');

    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(editItem == null ? 'Add Item' : 'Edit Item'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Item name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter name' : null,
              ),
              TextFormField(
                controller: priceCtrl,
                decoration: const InputDecoration(labelText: 'Estimated price'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter price';
                  final parsed = double.tryParse(v.trim());
                  if (parsed == null) return 'Enter valid number';
                  if (parsed < 0) return 'Price must be >= 0';
                  return null;
                },
              ),
              TextFormField(
                controller: qtyCtrl,
                decoration: const InputDecoration(labelText: 'Quantity'),
                keyboardType: TextInputType.number,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter quantity';
                  final parsed = int.tryParse(v.trim());
                  if (parsed == null || parsed <= 0) return 'Enter valid integer > 0';
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState?.validate() != true) return;
              final name = nameCtrl.text.trim();
              final price = double.parse(priceCtrl.text.trim());
              final qty = int.parse(qtyCtrl.text.trim());
              setState(() {
                if (editIndex != null) {
                  items[editIndex] = Item(name: name, price: price, quantity: qty);
                } else {
                  items.add(Item(name: name, price: price, quantity: qty));
                }
              });
              Navigator.of(context).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _promptForTitleAndSave() async {
    final titleCtrl = TextEditingController(text: currentListTitle);
    final form = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save List'),
        content: Form(
          key: form,
          child: TextFormField(
            controller: titleCtrl,
            decoration: const InputDecoration(labelText: 'List title'),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter title' : null,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (form.currentState?.validate() != true) return;
              currentListTitle = titleCtrl.text.trim();
              await _saveCurrentList();
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _showHistoryPage() async {
    final result = await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => HistoryPage(loadHistory: _loadHistory, onLoad: _loadSavedListIntoCurrent, onDelete: _deleteSavedList)),
    );

    if (result == true) setState(() {});
  }

  Future<void> _clearCurrentListConfirm() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear current list?'),
        content: const Text('ستتم إزالة كل العناصر من القائمة الحالية.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok == true) {
      setState(() {
        items.clear();
        currentListTitle = 'New List';
      });
    }
  }

  Future<void> _loadLastSavedIfAny() async {
    final hist = await _loadHistory();
    if (hist.isNotEmpty) {
      // Logic for auto-load can go here
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = totalPrice;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shopping Estimator'),
        actions: [
          IconButton(
            tooltip: 'History',
            icon: const Icon(Icons.history),
            onPressed: _showHistoryPage,
          ),
          IconButton(
            tooltip: 'Save list',
            icon: const Icon(Icons.save),
            onPressed: _promptForTitleAndSave,
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'clear') _clearCurrentListConfirm();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'clear', child: Text('Clear list')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            width: double.infinity,
            color: Colors.blue.shade50,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    currentListTitle,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Total', style: TextStyle(color: Colors.grey[700])),
                    const SizedBox(height: 4),
                    Text(
                      '${total.toStringAsFixed(2)} EGP',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                )
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const Center(
              child: Text('No items yet.\nاضغط علامة + لإضافة عنصر', textAlign: TextAlign.center, style: TextStyle(fontSize: 16)),
            )
                : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: items.length,
              itemBuilder: (context, idx) {
                final it = items[idx];
                return Dismissible(
                  key: ValueKey('item_${idx}_${it.name}'),
                  background: Container(
                    color: Colors.red,
                    padding: const EdgeInsets.only(left: 16),
                    alignment: Alignment.centerLeft,
                    child: const Icon(Icons.delete, color: Colors.white),
                  ),
                  direction: DismissDirection.startToEnd,
                  onDismissed: (_) {
                    setState(() {
                      items.removeAt(idx);
                    });
                    _showSnack('تم حذف العنصر');
                  },
                  child: ListTile(
                    title: Text(it.name),
                    subtitle: Text('Price: ${it.price.toStringAsFixed(2)} × ${it.quantity} = ${it.total.toStringAsFixed(2)}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () => _addOrEditItem(editItem: it, editIndex: idx),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditItem(),
        icon: const Icon(Icons.add),
        label: const Text('Add Item'),
      ),
    );
  }
}

/* --------------------
   History Page
   -------------------- */

class HistoryPage extends StatefulWidget {
  final Future<List<SavedList>> Function() loadHistory;
  final Future<void> Function(SavedList) onLoad;
  final Future<void> Function(String) onDelete;

  const HistoryPage({
    super.key,
    required this.loadHistory,
    required this.onLoad,
    required this.onDelete,
  });

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<SavedList>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.loadHistory();
  }

  Future<void> _refresh() async {
    setState(() {
      _future = widget.loadHistory();
    });
    await _future;
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved Lists'),
      ),
      body: FutureBuilder<List<SavedList>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          final lists = snap.data ?? [];
          if (lists.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                children: [Container(height: 400, alignment: Alignment.center, child: const Text('No saved lists yet'))],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              itemCount: lists.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, idx) {
                final s = lists[idx];
                final sum = s.items.fold<double>(0.0, (p, e) => p + e.total);
                return ListTile(
                  title: Text(s.title),
                  subtitle: Text('${_formatDate(s.savedAt)} • ${s.items.length} items • Total ${sum.toStringAsFixed(2)}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'load') {
                        await widget.onLoad(s);
                        if (context.mounted) Navigator.of(context).pop(true);
                      } else if (v == 'delete') {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Delete?'),
                            content: const Text('هل تريد حذف هذه القائمة نهائيًا؟'),
                            actions: [
                              TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
                              ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Delete')),
                            ],
                          ),
                        );
                        if (ok == true) {
                          await widget.onDelete(s.id);
                          await _refresh();
                        }
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'load', child: Text('Load')),
                      const PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(s.title),
                        content: SizedBox(
                          width: double.maxFinite,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Saved: ${_formatDate(s.savedAt)}'),
                              const SizedBox(height: 8),
                              Expanded(
                                child: ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: s.items.length,
                                  itemBuilder: (context, iIdx) {
                                    final it = s.items[iIdx];
                                    return ListTile(
                                      dense: true,
                                      title: Text(it.name),
                                      subtitle: Text('${it.quantity} × ${it.price.toStringAsFixed(2)} = ${it.total.toStringAsFixed(2)}'),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onLoad(s).then((_) {
                                if (context.mounted) Navigator.of(context).pop(true);
                              });
                            },
                            child: const Text('Load into current'),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}