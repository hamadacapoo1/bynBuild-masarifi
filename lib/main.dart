import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MasarifiApp());
}

class MasarifiApp extends StatelessWidget {
  const MasarifiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مصاريفي',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0D9488),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F6F9),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF14B8A6),
          brightness: Brightness.dark,
        ),
      ),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}

class TransactionItem {
  final String id;
  final String title;
  final double amount;
  final bool isIncome;
  final String category;
  final DateTime date;

  TransactionItem({
    required this.id,
    required this.title,
    required this.amount,
    required this.isIncome,
    required this.category,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'isIncome': isIncome,
        'category': category,
        'date': date.toIso8601String(),
      };

  factory TransactionItem.fromJson(Map<String, dynamic> json) =>
      TransactionItem(
        id: json['id'] as String,
        title: json['title'] as String,
        amount: (json['amount'] as num).toDouble(),
        isIncome: json['isIncome'] as bool,
        category: json['category'] as String,
        date: DateTime.parse(json['date'] as String),
      );
}

class CategoryMeta {
  final String name;
  final IconData icon;
  final Color color;
  const CategoryMeta(this.name, this.icon, this.color);
}

const List<CategoryMeta> expenseCategories = [
  CategoryMeta('طعام وشراب', Icons.restaurant_rounded, Color(0xFFEF4444)),
  CategoryMeta('مواصلات', Icons.directions_car_rounded, Color(0xFF3B82F6)),
  CategoryMeta('فواتير وإنترنت', Icons.receipt_long_rounded, Color(0xFFF59E0B)),
  CategoryMeta('تسوق', Icons.shopping_bag_rounded, Color(0xFF8B5CF6)),
  CategoryMeta('صحة', Icons.medical_services_rounded, Color(0xFFEC4899)),
  CategoryMeta('أخرى', Icons.category_rounded, Color(0xFF64748B)),
];

const List<CategoryMeta> incomeCategories = [
  CategoryMeta('راتب', Icons.payments_rounded, Color(0xFF10B981)),
  CategoryMeta('شغل حر', Icons.work_rounded, Color(0xFF06B6D4)),
  CategoryMeta('أرباح', Icons.trending_up_rounded, Color(0xFF22C55E)),
  CategoryMeta('أخرى', Icons.add_circle_outline_rounded, Color(0xFF64748B)),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _storageKey = 'masarifi_transactions_v1';
  static const String _currencyKey = 'masarifi_currency_v1';

  List<TransactionItem> _items = [];
  String _currency = 'ج.م';
  int _selectedTab = 0; // 0: الكل، 1: مصاريف، 2: دخل
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      final savedCurrency = prefs.getString(_currencyKey);
      final List<TransactionItem> loaded = [];
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final entry in decoded) {
          loaded.add(TransactionItem.fromJson(entry as Map<String, dynamic>));
        }
      }
      loaded.sort((a, b) => b.date.compareTo(a.date));
      if (!mounted) return;
      setState(() {
        _items = loaded;
        if (savedCurrency != null && savedCurrency.isNotEmpty) {
          _currency = savedCurrency;
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_items.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
    await prefs.setString(_currencyKey, _currency);
  }

  List<TransactionItem> get _monthItems => _items
      .where((e) =>
          e.date.year == _selectedMonth.year &&
          e.date.month == _selectedMonth.month)
      .toList();

  double get _totalIncome => _monthItems
      .where((e) => e.isIncome)
      .fold(0.0, (sum, e) => sum + e.amount);

  double get _totalExpense => _monthItems
      .where((e) => !e.isIncome)
      .fold(0.0, (sum, e) => sum + e.amount);

  double get _balance => _totalIncome - _totalExpense;

  String _formatMoney(double val) {
    final f = intl.NumberFormat('#,##0.##', 'en');
    return '${f.format(val)} $_currency';
  }

  CategoryMeta _metaFor(String category, bool isIncome) {
    final list = isIncome ? incomeCategories : expenseCategories;
    return list.firstWhere(
      (c) => c.name == category,
      orElse: () => list.last,
    );
  }

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    });
  }

  Future<void> _openAddSheet({TransactionItem? existing}) async {
    final result = await showModalBottomSheet<TransactionItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _TransactionSheet(existing: existing, currency: _currency),
    );
    if (result == null) return;
    setState(() {
      if (existing != null) {
        final idx = _items.indexWhere((e) => e.id == existing.id);
        if (idx != -1) _items[idx] = result;
      } else {
        _items.insert(0, result);
      }
      _items.sort((a, b) => b.date.compareTo(a.date));
    });
    await _saveData();
  }

  Future<void> _deleteItem(TransactionItem item) async {
    final idx = _items.indexOf(item);
    setState(() => _items.remove(item));
    await _saveData();
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم حذف "${item.title}"'),
        action: SnackBarAction(
          label: 'تراجع',
          onPressed: () async {
            setState(() {
              _items.insert(idx.clamp(0, _items.length), item);
            });
            await _saveData();
          },
        ),
      ),
    );
  }

  void _showReportsDialog() {
    final expenses = _monthItems.where((e) => !e.isIncome).toList();
    final Map<String, double> byCat = {};
    for (final e in expenses) {
      byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
    }
    final sorted = byCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'تقرير المصاريف حسب الفئة',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (sorted.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: Text('مفيش مصاريف مسجلة في الشهر ده')),
                )
              else
                ...sorted.map((entry) {
                  final meta = _metaFor(entry.key, false);
                  final pct = _totalExpense > 0
                      ? (entry.value / _totalExpense).clamp(0.0, 1.0)
                      : 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(meta.icon, color: meta.color, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                entry.key,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                            Text(
                              '${_formatMoney(entry.value)} (${(pct * 100).toStringAsFixed(0)}%)',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 8,
                            color: meta.color,
                            backgroundColor: meta.color.withOpacity(0.15),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  void _pickCurrency() {
    const currencies = ['ج.م', 'ر.س', 'د.إ', '\$', '€'];
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('اختر العملة'),
        children: currencies
            .map(
              (c) => SimpleDialogOption(
                onPressed: () async {
                  setState(() => _currency = c);
                  await _saveData();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(c, style: const TextStyle(fontSize: 16)),
                      if (c == _currency)
                        Icon(Icons.check,
                            color: Theme.of(context).colorScheme.primary),
                    ],
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final monthLabel = intl.DateFormat('MMMM yyyy', 'ar').format(_selectedMonth);
    final filtered = _monthItems.where((e) {
      if (_selectedTab == 1) return !e.isIncome;
      if (_selectedTab == 2) return e.isIncome;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('مصاريفي',
            style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: 'تقرير الفئات',
            icon: const Icon(Icons.pie_chart_rounded),
            onPressed: _showReportsDialog,
          ),
          IconButton(
            tooltip: 'تغيير العملة',
            icon: const Icon(Icons.currency_exchange_rounded),
            onPressed: _pickCurrency,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => _changeMonth(-1),
                      ),
                      Text(
                        monthLabel,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: () => _changeMonth(1),
                      ),
                    ],
                  ),
                ),
                // بطاقة الصافي المتبقي مستقلة في منتصف الشاشة فوق بانل الدخل والمصاريف
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Center(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 18),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [cs.primary, cs.primary.withOpacity(0.82)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: cs.primary.withOpacity(0.22),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            'الصافي المتبقي',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: cs.onPrimary.withOpacity(0.88),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _formatMoney(_balance),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: cs.onPrimary,
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // بانل الدخل والمصاريف أسفل بطاقة الصافي المتبقي
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: cs.outlineVariant.withOpacity(0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SummaryPill(
                            label: 'الدخل',
                            value: _formatMoney(_totalIncome),
                            icon: Icons.arrow_downward_rounded,
                            iconColor: Colors.green.shade600,
                            cardColor: cs.surface,
                            textColor: cs.onSurface,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _SummaryPill(
                            label: 'المصاريف',
                            value: _formatMoney(_totalExpense),
                            icon: Icons.arrow_upward_rounded,
                            iconColor: Colors.red.shade600,
                            cardColor: cs.surface,
                            textColor: cs.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 0, label: Text('الكل')),
                      ButtonSegment(value: 1, label: Text('مصاريف')),
                      ButtonSegment(value: 2, label: Text('دخل')),
                    ],
                    selected: {_selectedTab},
                    onSelectionChanged: (s) =>
                        setState(() => _selectedTab = s.first),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.account_balance_wallet_outlined,
                                  size: 56, color: cs.outline),
                              const SizedBox(height: 10),
                              Text(
                                'مفيش معاملات مسجلة هنا',
                                style:
                                    TextStyle(color: cs.outline, fontSize: 15),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'اضغط على + لإضافة مصروف أو دخل جديد',
                                style:
                                    TextStyle(color: cs.outline, fontSize: 13),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            final meta =
                                _metaFor(item.category, item.isIncome);
                            final dateStr =
                                intl.DateFormat('d MMM', 'ar').format(item.date);
                            return Dismissible(
                              key: ValueKey(item.id),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 20),
                                alignment: Alignment.centerLeft,
                                decoration: BoxDecoration(
                                  color: Colors.red.shade600,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Icon(Icons.delete_outline,
                                    color: Colors.white),
                              ),
                              onDismissed: (_) => _deleteItem(item),
                              child: Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: ListTile(
                                  onTap: () => _openAddSheet(existing: item),
                                  leading: CircleAvatar(
                                    backgroundColor:
                                        meta.color.withOpacity(0.15),
                                    child: Icon(meta.icon, color: meta.color),
                                  ),
                                  title: Text(
                                    item.title,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle:
                                      Text('${item.category} • $dateStr'),
                                  trailing: Text(
                                    '${item.isIncome ? '+' : '-'} ${_formatMoney(item.amount)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                      color: item.isIncome
                                          ? Colors.green.shade700
                                          : Colors.red.shade700,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddSheet(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('إضافة معاملة'),
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;
  final Color cardColor;
  final Color textColor;

  const _SummaryPill({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    required this.cardColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        color: textColor.withOpacity(0.7), fontSize: 12)),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TransactionSheet extends StatefulWidget {
  final TransactionItem? existing;
  final String currency;
  const _TransactionSheet({this.existing, required this.currency});

  @override
  State<_TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends State<_TransactionSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late bool _isIncome;
  late String _category;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _isIncome = e?.isIncome ?? false;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _amountCtrl = TextEditingController(
        text: e != null
            ? e.amount.toString().replaceAll(RegExp(r'\.0$'), '')
            : '');
    _category = e?.category ??
        (_isIncome
            ? incomeCategories.first.name
            : expenseCategories.first.name);
    _date = e?.date ?? DateTime.now();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.parse(_amountCtrl.text.trim().replaceAll(',', '.'));
    final item = TransactionItem(
      id: widget.existing?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      title: _titleCtrl.text.trim(),
      amount: amount,
      isIncome: _isIncome,
      category: _category,
      date: _date,
    );
    Navigator.pop(context, item);
  }

  @override
  Widget build(BuildContext context) {
    final categories = _isIncome ? incomeCategories : expenseCategories;
    if (!categories.any((c) => c.name == _category)) {
      _category = categories.first.name;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'معاملة جديدة' : 'تعديل المعاملة',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                      value: false,
                      label: Text('مصروف'),
                      icon: Icon(Icons.arrow_upward_rounded)),
                  ButtonSegment(
                      value: true,
                      label: Text('دخل'),
                      icon: Icon(Icons.arrow_downward_rounded)),
                ],
                selected: {_isIncome},
                onSelectionChanged: (s) => setState(() {
                  _isIncome = s.first;
                  _category = (_isIncome ? incomeCategories : expenseCategories)
                      .first
                      .name;
                }),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'المبلغ (${widget.currency})',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.attach_money_rounded),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'اكتب المبلغ';
                  final parsed = double.tryParse(v.trim().replaceAll(',', '.'));
                  if (parsed == null || parsed <= 0) {
                    return 'اكتب رقم صحيح أكبر من صفر';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'الوصف (مثال: غداء، مواصلات، راتب)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.edit_note_rounded),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'اكتب وصف المعاملة' : null,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: categories.map((c) {
                  final selected = c.name == _category;
                  return ChoiceChip(
                    label: Text(c.name),
                    avatar: Icon(c.icon, size: 18, color: c.color),
                    selected: selected,
                    onSelected: (_) => setState(() => _category = c.name),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_rounded, size: 18),
                label: Text(
                  'التاريخ: ${intl.DateFormat('yyyy/MM/dd', 'ar').format(_date)}',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _submit,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('حفظ', style: TextStyle(fontSize: 16)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
