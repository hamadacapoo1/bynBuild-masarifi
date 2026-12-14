import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' as intl;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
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

class UpdateReleaseInfo {
  final String tagName;
  final String version;
  final String notes;
  final String apkDownloadUrl;
  final String releasePageUrl;
  const UpdateReleaseInfo({
    required this.tagName,
    required this.version,
    required this.notes,
    required this.apkDownloadUrl,
    required this.releasePageUrl,
  });
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _storageKey = 'masarifi_transactions_v1';
  static const String _currencyKey = 'masarifi_currency_v1';
  static const String _repoKey = 'masarifi_github_repo_v1';
  static const String _defaultGithubRepo = 'hamadacapoo/bynBuild-masarifi';

  List<TransactionItem> _items = [];
  String _currency = 'ج.م';
  String _githubRepo = _defaultGithubRepo;
  String _currentVersion = '1.0.9';
  int _selectedTab = 0;
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _loading = true;
  bool _hasUpdateAvailable = false;

  // وضع التحديد المتعدد والحذف
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted && info.version.isNotEmpty) {
        setState(() => _currentVersion = info.version);
      }
    } catch (_) {}
    await _loadData();
    _silentCheckForUpdate();
  }

  Future<void> _loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      final savedCurrency = prefs.getString(_currencyKey);
      final savedRepo = prefs.getString(_repoKey);

      final List<TransactionItem> loaded = [];
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List;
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
        if (savedRepo != null && savedRepo.trim().isNotEmpty) {
          _githubRepo = savedRepo.trim();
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
    await prefs.setString(_repoKey, _githubRepo);
  }

  bool _isNewerVersion(String remote, String current) {
    final cleanRemote =
        remote.replaceAll(RegExp(r'^[^0-9]+'), '').split('+').first;
    final cleanCurrent =
        current.replaceAll(RegExp(r'^[^0-9]+'), '').split('+').first;
    final rParts =
        cleanRemote.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final cParts =
        cleanCurrent.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final len = rParts.length > cParts.length ? rParts.length : cParts.length;
    for (int i = 0; i < len; i++) {
      final r = i < rParts.length ? rParts[i] : 0;
      final c = i < cParts.length ? cParts[i] : 0;
      if (r > c) return true;
      if (r < c) return false;
    }
    return false;
  }

  Future<UpdateReleaseInfo> _fetchLatestRelease(String repo) async {
    final cleanRepo = repo
        .trim()
        .replaceAll(RegExp(r'^https?://github\.com/'), '')
        .replaceAll(RegExp(r'/$'), '');
    if (!cleanRepo.contains('/')) {
      throw Exception('صيغة المستودع غير صحيحة. اكتبها هكذا: username/repo');
    }

    final headers = {
      'Accept': 'application/vnd.github+json',
      'User-Agent': 'Masarifi-Android-App',
    };

    final uri =
        Uri.parse('https://api.github.com/repos/$cleanRepo/releases?per_page=5');
    final response =
        await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));

    if (response.statusCode == 404) {
      throw Exception('المستودع غير موجود أو خاص (Private)');
    }
    if (response.statusCode != 200) {
      throw Exception('تعذّر الاتصال بـ GitHub (كود ${response.statusCode})');
    }

    final releases = jsonDecode(response.body) as List;
    if (releases.isEmpty) {
      throw Exception('مفيش إصدارات منشورة (Releases) على المستودع ده لسه');
    }

    Map<String, dynamic>? chosen;
    for (final item in releases) {
      final map = item as Map<String, dynamic>;
      if (map['draft'] == true) continue;
      chosen = map;
      break;
    }

    if (chosen == null) {
      throw Exception('مفيش إصدارات منشورة (Releases) على المستودع ده لسه');
    }

    final tagName = (chosen['tag_name'] as String? ?? '').trim();
    final body = (chosen['body'] as String? ?? '').trim();
    final htmlUrl = (chosen['html_url'] as String? ?? '').trim();
    final assets = (chosen['assets'] as List? ?? []);

    String apkUrl = '';
    for (final asset in assets) {
      final map = asset as Map<String, dynamic>;
      final name = (map['name'] as String? ?? '').toLowerCase();
      if (name.endsWith('.apk')) {
        apkUrl = map['browser_download_url'] as String? ?? '';
        break;
      }
    }

    final remoteVersion = tagName.replaceAll(RegExp(r'^[^0-9]+'), '');
    if (remoteVersion.isEmpty) {
      throw Exception('تعذّر قراءة رقم الإصدار من التاج ($tagName)');
    }

    return UpdateReleaseInfo(
      tagName: tagName,
      version: remoteVersion,
      notes: body,
      apkDownloadUrl: apkUrl,
      releasePageUrl: htmlUrl,
    );
  }

  Future<void> _silentCheckForUpdate() async {
    try {
      final info = await _fetchLatestRelease(_githubRepo);
      if (_isNewerVersion(info.version, _currentVersion)) {
        if (mounted) setState(() => _hasUpdateAvailable = true);
      }
    } catch (_) {}
  }

  void _openUpdateDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _AppUpdateDialog(
        currentVersion: _currentVersion,
        initialRepo: _githubRepo,
        fetchRelease: _fetchLatestRelease,
        isNewerVersion: _isNewerVersion,
        onRepoChanged: (newRepo) async {
          setState(() => _githubRepo = newRepo);
          await _saveData();
        },
        onUpdateStatusChanged: (available) {
          if (mounted) setState(() => _hasUpdateAvailable = available);
        },
      ),
    );
  }

  List<TransactionItem> get _monthItems => _items
      .where((e) =>
          e.date.year == _selectedMonth.year &&
          e.date.month == _selectedMonth.month)
      .toList();

  List<TransactionItem> get _filteredItems => _monthItems.where((e) {
        if (_selectedTab == 1) return !e.isIncome;
        if (_selectedTab == 2) return e.isIncome;
        return true;
      }).toList();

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
      _exitSelectionMode();
    });
  }

  void _enterSelectionMode([String? initialId]) {
    setState(() {
      _selectionMode = true;
      _selectedIds.clear();
      if (initialId != null) {
        _selectedIds.add(initialId);
      }
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _toggleSelectAll(List<TransactionItem> visible) {
    setState(() {
      final allSelected =
          visible.isNotEmpty && visible.every((e) => _selectedIds.contains(e.id));
      if (allSelected) {
        for (final e in visible) {
          _selectedIds.remove(e.id);
        }
      } else {
        for (final e in visible) {
          _selectedIds.add(e.id);
        }
      }
    });
  }

  Future<void> _confirmAndDeleteSelected() async {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: Text(
          count == 1
              ? 'هل تريد حذف العملية المحددة؟'
              : 'هل تريد حذف ($count) عمليات محددة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final removedBackup =
        _items.where((e) => _selectedIds.contains(e.id)).toList();
    setState(() {
      _items.removeWhere((e) => _selectedIds.contains(e.id));
      _selectionMode = false;
      _selectedIds.clear();
    });
    await _saveData();

    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count == 1 ? 'تم حذف العملية' : 'تم حذف $count عمليات',
        ),
        action: SnackBarAction(
          label: 'تراجع',
          onPressed: () async {
            setState(() {
              _items.addAll(removedBackup);
              _items.sort((a, b) => b.date.compareTo(a.date));
            });
            await _saveData();
          },
        ),
      ),
    );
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
    setState(() {
      _items.remove(item);
      _selectedIds.remove(item.id);
    });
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
    final filtered = _filteredItems;
    final allVisibleSelected =
        filtered.isNotEmpty && filtered.every((e) => _selectedIds.contains(e.id));

    return PopScope(
      canPop: !_selectionMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectionMode) {
          _exitSelectionMode();
        }
      },
      child: Scaffold(
        appBar: _selectionMode
            ? AppBar(
                backgroundColor: cs.secondaryContainer,
                leading: IconButton(
                  tooltip: 'إلغاء التحديد',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: _exitSelectionMode,
                ),
                title: Text(
                  'محدد: ${_selectedIds.length}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                actions: [
                  TextButton.icon(
                    onPressed:
                        filtered.isEmpty ? null : () => _toggleSelectAll(filtered),
                    icon: Icon(
                      allVisibleSelected
                          ? Icons.deselect_rounded
                          : Icons.select_all_rounded,
                    ),
                    label: Text(allVisibleSelected ? 'إلغاء الكل' : 'تحديد الكل'),
                  ),
                  IconButton(
                    tooltip: 'حذف المحدد',
                    icon: Icon(
                      Icons.delete_rounded,
                      color: _selectedIds.isEmpty ? null : Colors.red.shade600,
                    ),
                    onPressed:
                        _selectedIds.isEmpty ? null : _confirmAndDeleteSelected,
                  ),
                ],
              )
            : AppBar(
                title: const Text('مصاريفي',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                centerTitle: false,
                actions: [
                  if (filtered.isNotEmpty)
                    IconButton(
                      tooltip: 'تحديد للحذف',
                      icon: const Icon(Icons.checklist_rounded),
                      onPressed: () => _enterSelectionMode(),
                    ),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      IconButton(
                        tooltip: 'تحديثات التطبيق',
                        icon: const Icon(Icons.system_update_rounded),
                        onPressed: _openUpdateDialog,
                      ),
                      if (_hasUpdateAvailable)
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            width: 9,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: Colors.redAccent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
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
                  if (!_selectionMode)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 6),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [cs.primary, cs.primary.withOpacity(0.8)],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          children: [
                            Text(
                              'الصافي المتبقي',
                              style: TextStyle(
                                color: cs.onPrimary.withOpacity(0.85),
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _formatMoney(_balance),
                              style: TextStyle(
                                color: cs.onPrimary,
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: _SummaryPill(
                                    label: 'الدخل',
                                    value: _formatMoney(_totalIncome),
                                    icon: Icons.arrow_downward_rounded,
                                    iconColor: const Color(0xFF4ADE80),
                                    textColor: cs.onPrimary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _SummaryPill(
                                    label: 'المصاريف',
                                    value: _formatMoney(_totalExpense),
                                    icon: Icons.arrow_upward_rounded,
                                    iconColor: const Color(0xFFFCA5A5),
                                    textColor: cs.onPrimary,
                                  ),
                                ),
                              ],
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
                                const SizedBox(height: 12),
                                Text(
                                  'لا توجد عمليات مسجلة في هذا الشهر',
                                  style: TextStyle(color: cs.onSurfaceVariant),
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
                              final dateStr = intl.DateFormat('d MMM', 'ar')
                                  .format(item.date);
                              final isSelected = _selectedIds.contains(item.id);

                              final card = Card(
                                elevation: 0,
                                color: isSelected
                                    ? cs.primaryContainer.withOpacity(0.55)
                                    : null,
                                margin: const EdgeInsets.only(bottom: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: BorderSide(
                                    color: isSelected
                                        ? cs.primary
                                        : cs.outlineVariant.withOpacity(0.5),
                                    width: isSelected ? 1.5 : 1,
                                  ),
                                ),
                                child: ListTile(
                                  onLongPress: () {
                                    if (!_selectionMode) {
                                      _enterSelectionMode(item.id);
                                    } else {
                                      _toggleSelection(item.id);
                                    }
                                  },
                                  onTap: () {
                                    if (_selectionMode) {
                                      _toggleSelection(item.id);
                                    } else {
                                      _openAddSheet(existing: item);
                                    }
                                  },
                                  leading: _selectionMode
                                      ? Checkbox(
                                          value: isSelected,
                                          onChanged: (_) =>
                                              _toggleSelection(item.id),
                                        )
                                      : CircleAvatar(
                                          backgroundColor:
                                              meta.color.withOpacity(0.14),
                                          child: Icon(meta.icon,
                                              color: meta.color, size: 22),
                                        ),
                                  title: Text(
                                    item.title,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text('${item.category} • $dateStr'),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '${item.isIncome ? '+' : '-'} ${_formatMoney(item.amount)}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: item.isIncome
                                              ? const Color(0xFF16A34A)
                                              : const Color(0xFFDC2626),
                                        ),
                                      ),
                                      if (!_selectionMode) ...[
                                        const SizedBox(width: 4),
                                        IconButton(
                                          tooltip: 'حذف',
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            Icons.delete_outline_rounded,
                                            size: 20,
                                            color: cs.error,
                                          ),
                                          onPressed: () => _deleteItem(item),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );

                              if (_selectionMode) return card;

                              return Dismissible(
                                key: ValueKey(item.id),
                                direction: DismissDirection.endToStart,
                                background: Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  decoration: BoxDecoration(
                                    color: Colors.red.shade600,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  alignment: Alignment.centerLeft,
                                  padding: const EdgeInsets.only(left: 20),
                                  child: const Icon(Icons.delete_rounded,
                                      color: Colors.white),
                                ),
                                onDismissed: (_) => _deleteItem(item),
                                child: card,
                              );
                            },
                          ),
                  ),
                ],
              ),
        floatingActionButton: _selectionMode
            ? (_selectedIds.isNotEmpty
                ? FloatingActionButton.extended(
                    backgroundColor: Colors.red.shade600,
                    foregroundColor: Colors.white,
                    onPressed: _confirmAndDeleteSelected,
                    icon: const Icon(Icons.delete_rounded),
                    label: Text('حذف المحدد (${_selectedIds.length})'),
                  )
                : null)
            : FloatingActionButton.extended(
                onPressed: () => _openAddSheet(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('إضافة عملية'),
              ),
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;
  final Color textColor;

  const _SummaryPill({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                      color: textColor.withOpacity(0.8), fontSize: 12),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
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
  late TextEditingController _titleCtrl;
  late TextEditingController _amountCtrl;
  late bool _isIncome;
  late String _category;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _titleCtrl = TextEditingController(text: ex?.title ?? '');
    _amountCtrl = TextEditingController(
        text: ex != null ? ex.amount.toStringAsFixed(0) : '');
    _isIncome = ex?.isIncome ?? false;
    _category = ex?.category ??
        (_isIncome
            ? incomeCategories.first.name
            : expenseCategories.first.name);
    _date = ex?.date ?? DateTime.now();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cats = _isIncome ? incomeCategories : expenseCategories;
    if (!cats.any((c) => c.name == _category)) {
      _category = cats.first.name;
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
                widget.existing == null ? 'عملية جديدة' : 'تعديل العملية',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                      value: false,
                      label: Text('مصروف'),
                      icon: Icon(Icons.remove_circle_outline)),
                  ButtonSegment(
                      value: true,
                      label: Text('دخل'),
                      icon: Icon(Icons.add_circle_outline)),
                ],
                selected: {_isIncome},
                onSelectionChanged: (s) {
                  setState(() {
                    _isIncome = s.first;
                    _category = (_isIncome
                            ? incomeCategories
                            : expenseCategories)
                        .first
                        .name;
                  });
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'الوصف (مثال: غداء، بنزين، مرتب)',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'اكتب وصف العملية' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'المبلغ (${widget.currency})',
                  border: const OutlineInputBorder(),
                ),
                validator: (v) {
                  final val = double.tryParse((v ?? '').trim());
                  if (val == null || val <= 0) return 'ادخل مبلغ صحيح أكبر من صفر';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              const Text('الفئة', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: cats.map((c) {
                  final selected = c.name == _category;
                  return ChoiceChip(
                    avatar: Icon(c.icon, size: 18, color: c.color),
                    label: Text(c.name),
                    selected: selected,
                    onSelected: (_) => setState(() => _category = c.name),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_rounded, size: 18),
                label: Text(
                  'التاريخ: ${intl.DateFormat('yyyy/MM/dd').format(_date)}',
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (!_formKey.currentState!.validate()) return;
                  final item = TransactionItem(
                    id: widget.existing?.id ??
                        DateTime.now().microsecondsSinceEpoch.toString(),
                    title: _titleCtrl.text.trim(),
                    amount: double.parse(_amountCtrl.text.trim()),
                    isIncome: _isIncome,
                    category: _category,
                    date: _date,
                  );
                  Navigator.pop(context, item);
                },
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('حفظ', style: TextStyle(fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppUpdateDialog extends StatefulWidget {
  final String currentVersion;
  final String initialRepo;
  final Future<UpdateReleaseInfo> Function(String repo) fetchRelease;
  final bool Function(String remote, String current) isNewerVersion;
  final Future<void> Function(String newRepo) onRepoChanged;
  final void Function(bool available) onUpdateStatusChanged;

  const _AppUpdateDialog({
    required this.currentVersion,
    required this.initialRepo,
    required this.fetchRelease,
    required this.isNewerVersion,
    required this.onRepoChanged,
    required this.onUpdateStatusChanged,
  });

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  late TextEditingController _repoCtrl;
  bool _checking = false;
  bool _downloading = false;
  double _progress = 0.0;
  String? _error;
  String? _statusText;
  UpdateReleaseInfo? _release;
  bool _updateAvailable = false;
  bool _editingRepo = false;

  @override
  void initState() {
    super.initState();
    _repoCtrl = TextEditingController(text: widget.initialRepo);
    _checkUpdate();
  }

  @override
  void dispose() {
    _repoCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkUpdate() async {
    setState(() {
      _checking = true;
      _error = null;
      _statusText = null;
      _release = null;
    });
    try {
      final info = await widget.fetchRelease(_repoCtrl.text);
      final newer = widget.isNewerVersion(info.version, widget.currentVersion);
      if (!mounted) return;
      setState(() {
        _release = info;
        _updateAvailable = newer;
        _checking = false;
      });
      widget.onUpdateStatusChanged(newer);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _checking = false;
      });
    }
  }

  Future<Directory> _resolveDownloadDirectory() async {
    try {
      final ext = await getExternalStorageDirectory();
      if (ext != null) return ext;
    } catch (_) {}
    return getApplicationDocumentsDirectory();
  }

  Future<void> _downloadAndInstall() async {
    final rel = _release;
    if (rel == null) return;
    if (rel.apkDownloadUrl.isEmpty) {
      setState(() => _error =
          'الإصدار ${rel.tagName} منشور على GitHub لكن لا يحتوي على ملف .apk مرفق داخل Assets');
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0.0;
      _error = null;
      _statusText = 'جاري الاتصال بالسيرفر...';
    });

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(rel.apkDownloadUrl));
      request.headers['User-Agent'] = 'Masarifi-Android-App';
      request.headers['Accept'] = 'application/octet-stream';

      final response =
          await client.send(request).timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw Exception('فشل تحميل الملف من GitHub (كود ${response.statusCode})');
      }

      final totalBytes = response.contentLength ?? 0;
      int received = 0;

      final dir = await _resolveDownloadDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final file = File('${dir.path}/masarifi_${rel.version}.apk');
      if (await file.exists()) {
        await file.delete();
      }
      final sink = file.openWrite();

      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (mounted) {
          setState(() {
            if (totalBytes > 0) {
              _progress = received / totalBytes;
              _statusText =
                  'جاري التحميل... ${(_progress * 100).toStringAsFixed(0)}%';
            } else {
              final mb = (received / (1024 * 1024)).toStringAsFixed(1);
              _statusText = 'تم تحميل $mb ميجابايت...';
            }
          });
        }
      }
      await sink.flush();
      await sink.close();

      final fileSize = await file.length();
      if (fileSize < 100000) {
        throw Exception('الملف المحمّل غير مكتمل أو تالف');
      }

      if (!mounted) return;
      setState(() {
        _downloading = false;
        _statusText = 'اكتمل التحميل، جاري فتح شاشة التثبيت...';
      });

      final result = await OpenFilex.open(
        file.path,
        type: 'application/vnd.android.package-archive',
      );

      if (result.type != ResultType.done && mounted) {
        setState(() {
          _error =
              'تعذّر فتح المثبّت تلقائياً (${result.message}). تأكد من تفعيل "تثبيت التطبيقات غير المعروفة" لتطبيق مصاريفي من إعدادات الهاتف.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _statusText = null;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      client.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.system_update_rounded, color: cs.primary),
          const SizedBox(width: 8),
          const Expanded(child: Text('تحديثات التطبيق')),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('الإصدار الحالي: ${widget.currentVersion}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            if (!_editingRepo)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'المستودع: ${_repoCtrl.text}',
                      style:
                          TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: _downloading
                        ? null
                        : () => setState(() => _editingRepo = true),
                    child: const Text('تغيير'),
                  ),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _repoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'مستودع GitHub (username/repo)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FilledButton.tonal(
                    onPressed: () async {
                      await widget.onRepoChanged(_repoCtrl.text.trim());
                      setState(() => _editingRepo = false);
                      _checkUpdate();
                    },
                    child: const Text('حفظ وفحص'),
                  ),
                ],
              ),
            const Divider(height: 20),
            if (_checking)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 10),
                    Text('جاري البحث عن تحديثات...'),
                  ],
                ),
              )
            else ...[
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _error!,
                        style: TextStyle(color: cs.onErrorContainer),
                      ),
                      if (_release != null &&
                          _release!.apkDownloadUrl.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(
                                ClipboardData(text: _release!.apkDownloadUrl));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content:
                                        Text('تم نسخ رابط التحميل المباشر')),
                              );
                            }
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('نسخ رابط الـ APK'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_release != null && _updateAvailable) ...[
                Text(
                  'يتوفر إصدار جديد: ${_release!.tagName}',
                  style: TextStyle(
                    color: cs.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                if (_release!.notes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _release!.notes,
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
                if (_downloading) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                      value: _progress > 0 ? _progress : null),
                  const SizedBox(height: 6),
                  Text(
                    _statusText ?? 'جاري التحميل...',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                  ),
                ] else if (_statusText != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _statusText!,
                    style: TextStyle(fontSize: 12, color: cs.primary),
                  ),
                ],
              ] else if (_release != null && _error == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: Colors.green),
                      SizedBox(width: 8),
                      Expanded(child: Text('أنت تستخدم أحدث إصدار بالفعل')),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _downloading ? null : () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
        if (!_checking && !_downloading)
          TextButton(
            onPressed: _checkUpdate,
            child: const Text('إعادة الفحص'),
          ),
        if (_updateAvailable && !_downloading)
          FilledButton.icon(
            onPressed: _downloadAndInstall,
            icon: const Icon(Icons.download_rounded),
            label: const Text('تحديث الآن'),
          ),
      ],
    );
  }
}
