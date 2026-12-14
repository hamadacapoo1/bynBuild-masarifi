import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' as intl;
import 'package:local_auth/local_auth.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final savedTheme = prefs.getString('masarifi_theme_mode_v1') ?? 'system';
  final appLock = prefs.getBool('masarifi_app_lock_v1') ?? false;
  runApp(MasarifiApp(
    initialThemeMode: _parseThemeMode(savedTheme),
    initialAppLock: appLock,
  ));
}

ThemeMode _parseThemeMode(String mode) {
  switch (mode) {
    case 'light':
      return ThemeMode.light;
    case 'dark':
      return ThemeMode.dark;
    default:
      return ThemeMode.system;
  }
}

class MasarifiApp extends StatefulWidget {
  final ThemeMode initialThemeMode;
  final bool initialAppLock;

  const MasarifiApp({
    super.key,
    required this.initialThemeMode,
    required this.initialAppLock,
  });

  @override
  State<MasarifiApp> createState() => _MasarifiAppState();
}

class _MasarifiAppState extends State<MasarifiApp> {
  late ThemeMode _themeMode;
  late bool _appLockEnabled;
  late bool _unlocked;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode;
    _appLockEnabled = widget.initialAppLock;
    _unlocked = !widget.initialAppLock;
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    final prefs = await SharedPreferences.getInstance();
    final str = mode == ThemeMode.light
        ? 'light'
        : mode == ThemeMode.dark
            ? 'dark'
            : 'system';
    await prefs.setString('masarifi_theme_mode_v1', str);
  }

  Future<void> _setAppLock(bool enabled) async {
    setState(() => _appLockEnabled = enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('masarifi_app_lock_v1', enabled);
  }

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
      themeMode: _themeMode,
      home: _unlocked
          ? HomeScreen(
              themeMode: _themeMode,
              onThemeChanged: _setThemeMode,
              appLockEnabled: _appLockEnabled,
              onAppLockChanged: _setAppLock,
            )
          : LockScreen(
              onUnlocked: () => setState(() => _unlocked = true),
            ),
    );
  }
}

class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const LockScreen({super.key, required this.onUnlocked});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final LocalAuthentication _auth = LocalAuthentication();
  String _status = 'التطبيق مقفل لحماية بياناتك المالية';
  bool _authenticating = false;

  @override
  void initState() {
    super.initState();
    _authenticate();
  }

  Future<void> _authenticate() async {
    if (_authenticating) return;
    setState(() {
      _authenticating = true;
      _status = 'جاري التحقق من الهوية...';
    });
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      if (!canCheck && !isSupported) {
        widget.onUnlocked();
        return;
      }
      final didAuth = await _auth.authenticate(
        localizedReason: 'افتح تطبيق مصاريفي باستخدام البصمة أو رمز الجهاز',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
      if (!mounted) return;
      if (didAuth) {
        widget.onUnlocked();
      } else {
        setState(() {
          _authenticating = false;
          _status = 'لم يتم التحقق. اضغط للمحاولة مرة أخرى';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _authenticating = false;
        _status = 'تعذّر التحقق بالبصمة، اضغط لإعادة المحاولة';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 42,
                backgroundColor: cs.primaryContainer,
                child: Icon(Icons.lock_rounded, size: 42, color: cs.primary),
              ),
              const SizedBox(height: 20),
              const Text(
                'مصاريفي',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                _status,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _authenticate,
                icon: const Icon(Icons.fingerprint_rounded),
                label: const Text('فتح التطبيق'),
              ),
            ],
          ),
        ),
      ),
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

class RecurringRule {
  final String id;
  final String title;
  final double amount;
  final bool isIncome;
  final String category;
  final int dayOfMonth;
  final String lastAppliedMonth; // format: YYYY-MM

  RecurringRule({
    required this.id,
    required this.title,
    required this.amount,
    required this.isIncome,
    required this.category,
    required this.dayOfMonth,
    required this.lastAppliedMonth,
  });

  RecurringRule copyWith({String? lastAppliedMonth}) => RecurringRule(
        id: id,
        title: title,
        amount: amount,
        isIncome: isIncome,
        category: category,
        dayOfMonth: dayOfMonth,
        lastAppliedMonth: lastAppliedMonth ?? this.lastAppliedMonth,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'isIncome': isIncome,
        'category': category,
        'dayOfMonth': dayOfMonth,
        'lastAppliedMonth': lastAppliedMonth,
      };

  factory RecurringRule.fromJson(Map<String, dynamic> json) => RecurringRule(
        id: json['id'] as String,
        title: json['title'] as String,
        amount: (json['amount'] as num).toDouble(),
        isIncome: json['isIncome'] as bool,
        category: json['category'] as String,
        dayOfMonth: (json['dayOfMonth'] as num).toInt(),
        lastAppliedMonth: json['lastAppliedMonth'] as String? ?? '',
      );
}

class CategoryModel {
  final String name;
  final int iconCode;
  final int colorValue;
  final bool isIncome;

  const CategoryModel({
    required this.name,
    required this.iconCode,
    required this.colorValue,
    required this.isIncome,
  });

  IconData get icon => IconData(iconCode, fontFamily: 'MaterialIcons');
  Color get color => Color(colorValue);

  Map<String, dynamic> toJson() => {
        'name': name,
        'iconCode': iconCode,
        'colorValue': colorValue,
        'isIncome': isIncome,
      };

  factory CategoryModel.fromJson(Map<String, dynamic> json) => CategoryModel(
        name: json['name'] as String,
        iconCode: (json['iconCode'] as num).toInt(),
        colorValue: (json['colorValue'] as num).toInt(),
        isIncome: json['isIncome'] as bool,
      );
}

final List<CategoryModel> defaultCategories = [
  CategoryModel(
      name: 'طعام وشراب',
      iconCode: Icons.restaurant_rounded.codePoint,
      colorValue: 0xFFEF4444,
      isIncome: false),
  CategoryModel(
      name: 'مواصلات',
      iconCode: Icons.directions_car_rounded.codePoint,
      colorValue: 0xFF3B82F6,
      isIncome: false),
  CategoryModel(
      name: 'فواتير وإنترنت',
      iconCode: Icons.receipt_long_rounded.codePoint,
      colorValue: 0xFFF59E0B,
      isIncome: false),
  CategoryModel(
      name: 'تسوق',
      iconCode: Icons.shopping_bag_rounded.codePoint,
      colorValue: 0xFF8B5CF6,
      isIncome: false),
  CategoryModel(
      name: 'صحة',
      iconCode: Icons.medical_services_rounded.codePoint,
      colorValue: 0xFFEC4899,
      isIncome: false),
  CategoryModel(
      name: 'أخرى',
      iconCode: Icons.category_rounded.codePoint,
      colorValue: 0xFF64748B,
      isIncome: false),
  CategoryModel(
      name: 'راتب',
      iconCode: Icons.payments_rounded.codePoint,
      colorValue: 0xFF10B981,
      isIncome: true),
  CategoryModel(
      name: 'شغل حر',
      iconCode: Icons.work_rounded.codePoint,
      colorValue: 0xFF06B6D4,
      isIncome: true),
  CategoryModel(
      name: 'أرباح',
      iconCode: Icons.trending_up_rounded.codePoint,
      colorValue: 0xFF22C55E,
      isIncome: true),
  CategoryModel(
      name: 'أخرى',
      iconCode: Icons.add_circle_outline_rounded.codePoint,
      colorValue: 0xFF64748B,
      isIncome: true),
];

const List<IconData> availableCategoryIcons = [
  Icons.restaurant_rounded,
  Icons.directions_car_rounded,
  Icons.receipt_long_rounded,
  Icons.shopping_bag_rounded,
  Icons.medical_services_rounded,
  Icons.home_rounded,
  Icons.school_rounded,
  Icons.sports_esports_rounded,
  Icons.fitness_center_rounded,
  Icons.pets_rounded,
  Icons.flight_rounded,
  Icons.phone_android_rounded,
  Icons.payments_rounded,
  Icons.work_rounded,
  Icons.trending_up_rounded,
  Icons.savings_rounded,
  Icons.card_giftcard_rounded,
  Icons.category_rounded,
];

const List<int> availableCategoryColors = [
  0xFFEF4444,
  0xFFF97316,
  0xFFF59E0B,
  0xFF10B981,
  0xFF0D9488,
  0xFF06B6D4,
  0xFF3B82F6,
  0xFF6366F1,
  0xFF8B5CF6,
  0xFFEC4899,
  0xFF64748B,
];

class UpdateReleaseInfo {
  final String tagName;
  final String version;
  final String notes;
  final String apkDownloadUrl;

  const UpdateReleaseInfo({
    required this.tagName,
    required this.version,
    required this.notes,
    required this.apkDownloadUrl,
  });
}

class HomeScreen extends StatefulWidget {
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode) onThemeChanged;
  final bool appLockEnabled;
  final Future<void> Function(bool) onAppLockChanged;

  const HomeScreen({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
    required this.appLockEnabled,
    required this.onAppLockChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _storageKey = 'masarifi_transactions_v1';
  static const String _currencyKey = 'masarifi_currency_v1';
  static const String _repoKey = 'masarifi_github_repo_v1';
  static const String _budgetKey = 'masarifi_monthly_budget_v1';
  static const String _categoriesKey = 'masarifi_categories_v1';
  static const String _recurringKey = 'masarifi_recurring_v1';
  static const String _defaultGithubRepo = 'hamadacapoo/bynBuild-masarifi';

  List<TransactionItem> _items = [];
  List<CategoryModel> _categories = List.of(defaultCategories);
  List<RecurringRule> _recurringRules = [];
  String _currency = 'ج.م';
  String _githubRepo = _defaultGithubRepo;
  double _monthlyBudget = 0.0;
  String _currentVersion = '1.0.5';

  int _selectedTab = 0; // 0: الكل، 1: مصاريف، 2: دخل
  String _searchQuery = '';
  String? _filterCategory;
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _loading = true;
  bool _hasUpdateAvailable = false;
  bool _showSearchBar = false;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _initApp() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted && info.version.isNotEmpty) {
        setState(() => _currentVersion = info.version);
      }
    } catch (_) {}
    await _loadData();
    await _processRecurringRules();
    _silentCheckForUpdate();
  }

  Future<void> _loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      final savedCurrency = prefs.getString(_currencyKey);
      final savedRepo = prefs.getString(_repoKey);
      final savedBudget = prefs.getDouble(_budgetKey) ?? 0.0;
      final savedCats = prefs.getString(_categoriesKey);
      final savedRec = prefs.getString(_recurringKey);

      final List<TransactionItem> loaded = [];
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final entry in decoded) {
          loaded.add(TransactionItem.fromJson(entry as Map<String, dynamic>));
        }
      }
      loaded.sort((a, b) => b.date.compareTo(a.date));

      List<CategoryModel> loadedCats = List.of(defaultCategories);
      if (savedCats != null && savedCats.isNotEmpty) {
        final decodedCats = jsonDecode(savedCats) as List<dynamic>;
        loadedCats = decodedCats
            .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      List<RecurringRule> loadedRec = [];
      if (savedRec != null && savedRec.isNotEmpty) {
        final decodedRec = jsonDecode(savedRec) as List<dynamic>;
        loadedRec = decodedRec
            .map((e) => RecurringRule.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      if (!mounted) return;
      setState(() {
        _items = loaded;
        _categories = loadedCats;
        _recurringRules = loadedRec;
        _monthlyBudget = savedBudget;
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
    await prefs.setString(
        _storageKey, jsonEncode(_items.map((e) => e.toJson()).toList()));
    await prefs.setString(_categoriesKey,
        jsonEncode(_categories.map((e) => e.toJson()).toList()));
    await prefs.setString(_recurringKey,
        jsonEncode(_recurringRules.map((e) => e.toJson()).toList()));
    await prefs.setString(_currencyKey, _currency);
    await prefs.setString(_repoKey, _githubRepo);
    await prefs.setDouble(_budgetKey, _monthlyBudget);
  }

  Future<void> _processRecurringRules() async {
    if (_recurringRules.isEmpty) return;
    final now = DateTime.now();
    final monthKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';
    bool changed = false;
    final updatedRules = <RecurringRule>[];

    for (final rule in _recurringRules) {
      if (rule.lastAppliedMonth != monthKey && now.day >= rule.dayOfMonth) {
        final maxDay = DateTime(now.year, now.month + 1, 0).day;
        final safeDay = rule.dayOfMonth.clamp(1, maxDay);
        _items.insert(
          0,
          TransactionItem(
            id: '${rule.id}_$monthKey',
            title: '${rule.title} (تلقائي)',
            amount: rule.amount,
            isIncome: rule.isIncome,
            category: rule.category,
            date: DateTime(now.year, now.month, safeDay),
          ),
        );
        updatedRules.add(rule.copyWith(lastAppliedMonth: monthKey));
        changed = true;
      } else {
        updatedRules.add(rule);
      }
    }

    if (changed) {
      _items.sort((a, b) => b.date.compareTo(a.date));
      if (mounted) {
        setState(() {
          _recurringRules = updatedRules;
        });
      }
      await _saveData();
    }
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

  Future<UpdateReleaseInfo?> _fetchLatestRelease(String repo) async {
    final cleanRepo = repo
        .trim()
        .replaceAll(RegExp(r'^https?://github\.com/'), '')
        .replaceAll(RegExp(r'/$'), '');
    if (!cleanRepo.contains('/')) {
      throw Exception('صيغة المستودع غير صحيحة. اكتبها هكذا: username/repo');
    }
    final uri =
        Uri.parse('https://api.github.com/repos/$cleanRepo/releases/latest');
    final response = await http.get(
      uri,
      headers: {'Accept': 'application/vnd.github+json'},
    ).timeout(const Duration(seconds: 12));

    if (response.statusCode == 404) {
      throw Exception('مفيش إصدارات منشورة (Releases) على المستودع ده لسه');
    }
    if (response.statusCode != 200) {
      throw Exception('تعذّر الاتصال بالسيرفر (كود ${response.statusCode})');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final tagName = (data['tag_name'] as String? ?? '').trim();
    final body = (data['body'] as String? ?? '').trim();
    final assets = (data['assets'] as List<dynamic>? ?? []);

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
      throw Exception('تعذّر قراءة رقم الإصدار الجديد');
    }

    return UpdateReleaseInfo(
      tagName: tagName,
      version: remoteVersion,
      notes: body,
      apkDownloadUrl: apkUrl,
    );
  }

  Future<void> _silentCheckForUpdate() async {
    try {
      final info = await _fetchLatestRelease(_githubRepo);
      if (info != null && _isNewerVersion(info.version, _currentVersion)) {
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

  List<TransactionItem> get _prevMonthItems {
    final prev = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
    return _items
        .where((e) => e.date.year == prev.year && e.date.month == prev.month)
        .toList();
  }

  double get _totalIncome => _monthItems
      .where((e) => e.isIncome)
      .fold(0.0, (sum, e) => sum + e.amount);

  double get _totalExpense => _monthItems
      .where((e) => !e.isIncome)
      .fold(0.0, (sum, e) => sum + e.amount);

  double get _prevMonthExpense => _prevMonthItems
      .where((e) => !e.isIncome)
      .fold(0.0, (sum, e) => sum + e.amount);

  double get _balance => _totalIncome - _totalExpense;

  String _formatMoney(double val) {
    final f = intl.NumberFormat('#,##0.##', 'en');
    return '${f.format(val)} $_currency';
  }

  CategoryModel _metaFor(String category, bool isIncome) {
    final list = _categories.where((c) => c.isIncome == isIncome).toList();
    if (list.isEmpty) {
      return CategoryModel(
        name: category,
        iconCode: Icons.category_rounded.codePoint,
        colorValue: 0xFF64748B,
        isIncome: isIncome,
      );
    }
    return list.firstWhere(
      (c) => c.name == category,
      orElse: () => list.last,
    );
  }

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth =
          DateTime(_selectedMonth.year, _selectedMonth.month + delta);
      _filterCategory = null;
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
      builder: (_) => _TransactionSheet(
        existing: existing,
        currency: _currency,
        categories: _categories,
      ),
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

  // 1. إعداد الميزانية الشهرية
  void _openBudgetDialog() {
    final ctrl = TextEditingController(
      text: _monthlyBudget > 0
          ? _monthlyBudget.toString().replaceAll(RegExp(r'\.0$'), '')
          : '',
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('الحد الأقصى للمصاريف الشهرية'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'حدد سقف مصاريفك في الشهر عشان التطبيق ينبّهك لو قربت تتجاوزه (اكتب 0 لإلغاء الحد).',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'الميزانية الشهرية ($_currency)',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              final val =
                  double.tryParse(ctrl.text.trim().replaceAll(',', '.')) ?? 0.0;
              setState(() => _monthlyBudget = val < 0 ? 0.0 : val);
              await _saveData();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  // 2. التقارير ومقارنة الأشهر
  void _showReportsDialog() {
    final expenses = _monthItems.where((e) => !e.isIncome).toList();
    final Map<String, double> byCat = {};
    for (final e in expenses) {
      byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
    }
    final sorted = byCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final diff = _totalExpense - _prevMonthExpense;
    final diffPercent = _prevMonthExpense > 0
        ? ((diff / _prevMonthExpense) * 100).abs().toStringAsFixed(0)
        : null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.68,
          maxChildSize: 0.9,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'التقارير ومقارنة الأشهر',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // بطاقة مقارنة الشهر الحالي بالشهر السابق
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'مقارنة المصاريف بالشهر السابق',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('الشهر الحالي: ${_formatMoney(_totalExpense)}'),
                        Text('الشهر السابق: ${_formatMoney(_prevMonthExpense)}'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          diff > 0
                              ? Icons.trending_up_rounded
                              : diff < 0
                                  ? Icons.trending_down_rounded
                                  : Icons.trending_flat_rounded,
                          color: diff > 0
                              ? Colors.red.shade600
                              : diff < 0
                                  ? Colors.green.shade600
                                  : cs.outline,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _prevMonthExpense == 0
                                ? 'لا توجد مصاريف مسجلة في الشهر السابق للمقارنة'
                                : diff > 0
                                    ? 'مصاريفك زادت بمقدار ${_formatMoney(diff)} ($diffPercent%)'
                                    : diff < 0
                                        ? 'ممتاز! وفّرت ${_formatMoney(diff.abs())} ($diffPercent% أقل)'
                                        : 'نفس معدل مصاريف الشهر السابق تماماً',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: diff > 0
                                  ? Colors.red.shade700
                                  : diff < 0
                                      ? Colors.green.shade700
                                      : cs.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'توزيع المصاريف حسب الفئة (اضغط للفلترة)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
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
                  return InkWell(
                    onTap: () {
                      setState(() {
                        _selectedTab = 1;
                        _filterCategory = entry.key;
                      });
                      Navigator.pop(ctx);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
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
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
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
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }

  // 3. إدارة الفئات المخصصة
  void _openManageCategoriesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            maxChildSize: 0.92,
            builder: (_, scrollCtrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'تخصيص الفئات',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      FilledButton.icon(
                        onPressed: () async {
                          final created = await _showAddCategoryDialog();
                          if (created != null) {
                            setState(() => _categories.add(created));
                            setModalState(() {});
                            await _saveData();
                          }
                        },
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('فئة جديدة'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _categories.length,
                    itemBuilder: (_, i) {
                      final cat = _categories[i];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: cat.color.withOpacity(0.15),
                          child: Icon(cat.icon, color: cat.color),
                        ),
                        title: Text(cat.name),
                        subtitle: Text(cat.isIncome ? 'فئة دخل' : 'فئة مصروف'),
                        trailing: _categories
                                    .where((c) => c.isIncome == cat.isIncome)
                                    .length >
                                1
                            ? IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: Colors.red),
                                onPressed: () async {
                                  setState(() => _categories.removeAt(i));
                                  setModalState(() {});
                                  await _saveData();
                                },
                              )
                            : null,
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<CategoryModel?> _showAddCategoryDialog() {
    final nameCtrl = TextEditingController();
    bool isIncome = false;
    int selectedIcon = availableCategoryIcons.first.codePoint;
    int selectedColor = availableCategoryColors.first;

    return showDialog<CategoryModel>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('إضافة فئة جديدة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('مصروف')),
                    ButtonSegment(value: true, label: Text('دخل')),
                  ],
                  selected: {isIncome},
                  onSelectionChanged: (s) =>
                      setDlgState(() => isIncome = s.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الفئة',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('اختر اللون:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: availableCategoryColors.map((c) {
                    return GestureDetector(
                      onTap: () => setDlgState(() => selectedColor = c),
                      child: CircleAvatar(
                        radius: 15,
                        backgroundColor: Color(c),
                        child: selectedColor == c
                            ? const Icon(Icons.check,
                                size: 16, color: Colors.white)
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                const Text('اختر الأيقونة:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: availableCategoryIcons.map((ic) {
                    final active = ic.codePoint == selectedIcon;
                    return InkWell(
                      onTap: () =>
                          setDlgState(() => selectedIcon = ic.codePoint),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: active
                              ? Color(selectedColor).withOpacity(0.2)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: active
                                ? Color(selectedColor)
                                : Colors.grey.withOpacity(0.3),
                          ),
                        ),
                        child: Icon(ic,
                            size: 20,
                            color: active ? Color(selectedColor) : null),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.pop(
                  ctx,
                  CategoryModel(
                    name: nameCtrl.text.trim(),
                    iconCode: selectedIcon,
                    colorValue: selectedColor,
                    isIncome: isIncome,
                  ),
                );
              },
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
  }

  // 4. المعاملات المتكررة تلقائياً
  void _openRecurringSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, scrollCtrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'المعاملات المتكررة شهرياً',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    FilledButton.icon(
                      onPressed: () async {
                        final rule = await _showAddRecurringDialog();
                        if (rule != null) {
                          setState(() => _recurringRules.add(rule));
                          await _saveData();
                          await _processRecurringRules();
                          setModalState(() {});
                        }
                      },
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('إضافة'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _recurringRules.isEmpty
                    ? const Center(
                        child: Text(
                            'أضف الراتب أو الاشتراكات الثابتة ليتم تسجيلها تلقائياً كل شهر'),
                      )
                    : ListView.builder(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _recurringRules.length,
                        itemBuilder: (_, i) {
                          final r = _recurringRules[i];
                          return Card(
                            child: ListTile(
                              title: Text(r.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                  '${r.category} • يوم ${r.dayOfMonth} من كل شهر'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${r.isIncome ? '+' : '-'} ${_formatMoney(r.amount)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: r.isIncome
                                          ? Colors.green.shade700
                                          : Colors.red.shade700,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.red),
                                    onPressed: () async {
                                      setState(
                                          () => _recurringRules.removeAt(i));
                                      setModalState(() {});
                                      await _saveData();
                                    },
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
        ),
      ),
    );
  }

  Future<RecurringRule?> _showAddRecurringDialog() {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    bool isIncome = false;
    int day = 1;
    final expCats = _categories.where((c) => !c.isIncome).toList();
    final incCats = _categories.where((c) => c.isIncome).toList();
    String category =
        expCats.isNotEmpty ? expCats.first.name : 'أخرى';

    return showDialog<RecurringRule>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final cats = isIncome ? incCats : expCats;
          if (!cats.any((c) => c.name == category) && cats.isNotEmpty) {
            category = cats.first.name;
          }
          return AlertDialog(
            title: const Text('معاملة متكررة شهرياً'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('مصروف ثابت')),
                      ButtonSegment(value: true, label: Text('دخل ثابت')),
                    ],
                    selected: {isIncome},
                    onSelectionChanged: (s) => setDlgState(() {
                      isIncome = s.first;
                      final list = isIncome ? incCats : expCats;
                      category = list.isNotEmpty ? list.first.name : 'أخرى';
                    }),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'الوصف (مثال: اشتراك إنترنت، راتب)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'المبلغ ($_currency)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: category,
                    decoration: const InputDecoration(
                      labelText: 'الفئة',
                      border: OutlineInputBorder(),
                    ),
                    items: cats
                        .map((c) =>
                            DropdownMenuItem(value: c.name, child: Text(c.name)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlgState(() => category = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: day,
                    decoration: const InputDecoration(
                      labelText: 'يوم الإضافة من كل شهر',
                      border: OutlineInputBorder(),
                    ),
                    items: List.generate(28, (i) => i + 1)
                        .map((d) => DropdownMenuItem(
                            value: d, child: Text('يوم $d في الشهر')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlgState(() => day = v);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  final amt = double.tryParse(
                      amountCtrl.text.trim().replaceAll(',', '.'));
                  if (titleCtrl.text.trim().isEmpty || amt == null || amt <= 0) {
                    return;
                  }
                  Navigator.pop(
                    ctx,
                    RecurringRule(
                      id: DateTime.now().microsecondsSinceEpoch.toString(),
                      title: titleCtrl.text.trim(),
                      amount: amt,
                      isIncome: isIncome,
                      category: category,
                      dayOfMonth: day,
                      lastAppliedMonth: '',
                    ),
                  );
                },
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      ),
    );
  }

  // 5. النسخ الاحتياطي والاستعادة (JSON & CSV)
  Future<void> _exportBackupJson() async {
    try {
      final dir = await getTemporaryDirectory();
      final dateTag = intl.DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final file = File('${dir.path}/masarifi_backup_$dateTag.json');
      final payload = {
        'app': 'masarifi',
        'version': _currentVersion,
        'exportedAt': DateTime.now().toIso8601String(),
        'currency': _currency,
        'monthlyBudget': _monthlyBudget,
        'categories': _categories.map((e) => e.toJson()).toList(),
        'recurringRules': _recurringRules.map((e) => e.toJson()).toList(),
        'transactions': _items.map((e) => e.toJson()).toList(),
      };
      await file.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'نسخة احتياطية من بيانات تطبيق مصاريفي',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر التصدير: $e')),
      );
    }
  }

  Future<void> _exportCsvExcel() async {
    try {
      final dir = await getTemporaryDirectory();
      final dateTag = intl.DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final file = File('${dir.path}/masarifi_report_$dateTag.csv');
      final sb = StringBuffer('\uFEFF'); // UTF-8 BOM for Arabic Excel
      sb.writeln('التاريخ,النوع,الفئة,الوصف,المبلغ,العملة');
      for (final item in _items) {
        final d = intl.DateFormat('yyyy-MM-dd').format(item.date);
        final type = item.isIncome ? 'دخل' : 'مصروف';
        final cleanTitle = item.title.replaceAll(',', ' ');
        sb.writeln('$d,$type,${item.category},$cleanTitle,${item.amount},$_currency');
      }
      await file.writeAsString(sb.toString(), encoding: utf8);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'تقرير معاملات مصاريفي (Excel CSV)',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر تصدير Excel: $e')),
      );
    }
  }

  Future<void> _importBackupJson() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (res == null || res.files.single.path == null) return;
      final content = await File(res.files.single.path!).readAsString();
      final decoded = jsonDecode(content) as Map<String, dynamic>;
      if (decoded['app'] != 'masarifi') {
        throw Exception('ملف النسخة الاحتياطية غير صالح');
      }
      final txList = (decoded['transactions'] as List<dynamic>? ?? [])
          .map((e) => TransactionItem.fromJson(e as Map<String, dynamic>))
          .toList();
      final catList = (decoded['categories'] as List<dynamic>? ?? [])
          .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
          .toList();
      final recList = (decoded['recurringRules'] as List<dynamic>? ?? [])
          .map((e) => RecurringRule.fromJson(e as Map<String, dynamic>))
          .toList();

      setState(() {
        _items = txList..sort((a, b) => b.date.compareTo(a.date));
        if (catList.isNotEmpty) _categories = catList;
        _recurringRules = recList;
        _currency = decoded['currency'] as String? ?? _currency;
        _monthlyBudget =
            (decoded['monthlyBudget'] as num?)?.toDouble() ?? _monthlyBudget;
      });
      await _saveData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تمت استعادة النسخة الاحتياطية بنجاح ✅')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل الاستيراد: $e')),
      );
    }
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

  void _openSettingsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isDark = widget.themeMode == ThemeMode.dark;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'الإعدادات والأدوات',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  secondary: const Icon(Icons.dark_mode_rounded),
                  title: const Text('الوضع الليلي'),
                  subtitle: const Text('تفعيل المظهر الداكن للتطبيق'),
                  value: isDark,
                  onChanged: (val) async {
                    await widget
                        .onThemeChanged(val ? ThemeMode.dark : ThemeMode.light);
                    setModalState(() {});
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.fingerprint_rounded),
                  title: const Text('قفل التطبيق بالبصمة / الرمز'),
                  subtitle: const Text('طلب التحقق عند فتح التطبيق'),
                  value: widget.appLockEnabled,
                  onChanged: (val) async {
                    await widget.onAppLockChanged(val);
                    setModalState(() {});
                  },
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.account_balance_rounded),
                  title: const Text('الحد الأقصى للميزانية الشهرية'),
                  subtitle: Text(_monthlyBudget > 0
                      ? _formatMoney(_monthlyBudget)
                      : 'غير محدد'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openBudgetDialog();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.repeat_rounded),
                  title: const Text('المعاملات المتكررة تلقائياً'),
                  subtitle: Text('${_recurringRules.length} قاعدة نشطة'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openRecurringSheet();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.category_rounded),
                  title: const Text('تخصيص الفئات (إضافة / حذف)'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openManageCategoriesSheet();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.currency_exchange_rounded),
                  title: const Text('تغيير العملة'),
                  subtitle: Text(_currency),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickCurrency();
                  },
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.upload_file_rounded),
                  title: const Text('تصدير نسخة احتياطية (JSON)'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _exportBackupJson();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.table_view_rounded),
                  title: const Text('تصدير تقرير Excel (CSV)'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _exportCsvExcel();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.restore_rounded),
                  title: const Text('استعادة نسخة احتياطية (JSON)'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _importBackupJson();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final monthLabel = intl.DateFormat('MMMM yyyy', 'ar').format(_selectedMonth);

    final filtered = _monthItems.where((e) {
      if (_selectedTab == 1 && e.isIncome) return false;
      if (_selectedTab == 2 && !e.isIncome) return false;
      if (_filterCategory != null && e.category != _filterCategory) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        if (!e.title.toLowerCase().contains(q) &&
            !e.category.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    final budgetRatio =
        _monthlyBudget > 0 ? (_totalExpense / _monthlyBudget) : 0.0;
    final budgetExceeded = _monthlyBudget > 0 && _totalExpense > _monthlyBudget;
    final budgetNearLimit =
        _monthlyBudget > 0 && !budgetExceeded && budgetRatio >= 0.8;

    return Scaffold(
      appBar: AppBar(
        title: const Text('مصاريفي',
            style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: false,
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Badge(
              isLabelVisible: _hasUpdateAvailable,
              backgroundColor: Colors.red,
              child: FilledButton.tonalIcon(
                onPressed: _openUpdateDialog,
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.system_update_rounded, size: 18),
                label: const Text(
                  'تحديث',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'بحث',
            icon: Icon(_showSearchBar ? Icons.search_off : Icons.search_rounded),
            onPressed: () {
              setState(() {
                _showSearchBar = !_showSearchBar;
                if (!_showSearchBar) {
                  _searchCtrl.clear();
                  _searchQuery = '';
                }
              });
            },
          ),
          IconButton(
            tooltip: 'التقارير ومقارنة الأشهر',
            icon: const Icon(Icons.pie_chart_rounded),
            onPressed: _showReportsDialog,
          ),
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.settings_rounded),
            onPressed: _openSettingsSheet,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_hasUpdateAvailable)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
                    child: Material(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: _openUpdateDialog,
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          child: Row(
                            children: [
                              Icon(Icons.new_releases_rounded,
                                  color: cs.primary, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'يوجد تحديث جديد للتطبيق! اضغط للتثبيت',
                                  style: TextStyle(
                                    color: cs.onPrimaryContainer,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Icon(Icons.arrow_forward_ios_rounded,
                                  size: 14, color: cs.onPrimaryContainer),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_showSearchBar)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v.trim()),
                      decoration: InputDecoration(
                        hintText: 'ابحث بالاسم أو الفئة...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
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
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Center(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 16),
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
                          const SizedBox(height: 4),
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
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: cs.outlineVariant.withOpacity(0.45),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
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
                        if (_monthlyBudget > 0) ...[
                          const SizedBox(height: 10),
                          InkWell(
                            onTap: _openBudgetDialog,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      budgetExceeded
                                          ? '⚠️ تجاوزت الميزانية الشهرية!'
                                          : budgetNearLimit
                                              ? '⚡ اقتربت من حد الميزانية'
                                              : 'الميزانية الشهرية',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: budgetExceeded
                                            ? Colors.red.shade700
                                            : budgetNearLimit
                                                ? Colors.orange.shade800
                                                : cs.onSurfaceVariant,
                                      ),
                                    ),
                                    Text(
                                      '${_formatMoney(_totalExpense)} / ${_formatMoney(_monthlyBudget)}',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: budgetRatio.clamp(0.0, 1.0),
                                    minHeight: 7,
                                    color: budgetExceeded
                                        ? Colors.red.shade600
                                        : budgetNearLimit
                                            ? Colors.orange.shade600
                                            : cs.primary,
                                    backgroundColor:
                                        cs.outlineVariant.withOpacity(0.35),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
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
                      if (_filterCategory != null) ...[
                        const SizedBox(width: 8),
                        InputChip(
                          label: Text(_filterCategory!),
                          onDeleted: () =>
                              setState(() => _filterCategory = null),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.account_balance_wallet_outlined,
                                  size: 52, color: cs.outline),
                              const SizedBox(height: 8),
                              Text(
                                'مفيش معاملات مطابقة هنا',
                                style:
                                    TextStyle(color: cs.outline, fontSize: 15),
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

class _AppUpdateDialog extends StatefulWidget {
  final String currentVersion;
  final String initialRepo;
  final Future<UpdateReleaseInfo?> Function(String repo) fetchRelease;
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
  late final TextEditingController _repoCtrl;
  bool _checking = true;
  bool _downloading = false;
  double? _downloadProgress;
  String? _errorMessage;
  UpdateReleaseInfo? _releaseInfo;
  bool _isUpdateNewer = false;
  bool _showRepoSettings = false;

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
      _errorMessage = null;
      _releaseInfo = null;
    });

    try {
      final info = await widget.fetchRelease(_repoCtrl.text);
      if (!mounted) return;
      final newer = info != null &&
          widget.isNewerVersion(info.version, widget.currentVersion);
      widget.onUpdateStatusChanged(newer);
      setState(() {
        _releaseInfo = info;
        _isUpdateNewer = newer;
        _checking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _checking = false;
      });
    }
  }

  Future<void> _downloadAndInstall() async {
    final info = _releaseInfo;
    if (info == null || info.apkDownloadUrl.isEmpty) {
      setState(() {
        _errorMessage = 'ملف APK غير مرفق في هذا الإصدار على GitHub';
      });
      return;
    }

    setState(() {
      _downloading = true;
      _downloadProgress = 0.0;
      _errorMessage = null;
    });

    http.Client? client;
    try {
      client = http.Client();
      final request = http.Request('GET', Uri.parse(info.apkDownloadUrl));
      final response = await client.send(request);

      if (response.statusCode != 200) {
        throw Exception('فشل تحميل التحديث (كود ${response.statusCode})');
      }

      final totalBytes = response.contentLength ?? 0;
      final dir = await getTemporaryDirectory();
      final filePath = '${dir.path}/masarifi_update_${info.version}.apk';
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
      final sink = file.openWrite();

      int receivedBytes = 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0 && mounted) {
          setState(() {
            _downloadProgress = (receivedBytes / totalBytes).clamp(0.0, 1.0);
          });
        }
      }
      await sink.flush();
      await sink.close();

      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadProgress = 1.0;
      });

      final result = await OpenFilex.open(
        filePath,
        type: 'application/vnd.android.package-archive',
      );
      if (result.type != ResultType.done && mounted) {
        setState(() {
          _errorMessage =
              'تم تحميل التحديث لكن تعذّر فتح المثبّت تلقائياً: ${result.message}';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      client?.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Row(
        children: [
          Icon(Icons.system_update_rounded, color: cs.primary),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'تحديث التطبيق',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            tooltip: 'إعدادات المستودع',
            icon: Icon(
              _showRepoSettings ? Icons.expand_less : Icons.settings_outlined,
              size: 20,
            ),
            onPressed: _downloading
                ? null
                : () => setState(() => _showRepoSettings = !_showRepoSettings),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withOpacity(0.6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('الإصدار الحالي:', style: TextStyle(fontSize: 13)),
                  Text(
                    'v${widget.currentVersion}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (_showRepoSettings) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _repoCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'مستودع GitHub (user/repo)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  await widget.onRepoChanged(_repoCtrl.text.trim());
                  await _checkUpdate();
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('حفظ وفحص التحديثات'),
              ),
            ],
            const SizedBox(height: 16),
            if (_checking)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('جاري البحث عن تحديثات جديدة...'),
                  ],
                ),
              )
            else if (_downloading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  children: [
                    LinearProgressIndicator(value: _downloadProgress),
                    const SizedBox(height: 10),
                    Text(
                      _downloadProgress != null
                          ? 'جاري تحميل التحديث... ${((_downloadProgress!) * 100).toStringAsFixed(0)}%'
                          : 'جاري تحميل التحديث...',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              )
            else if (_errorMessage != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _errorMessage!,
                  style: TextStyle(color: Colors.red.shade700, fontSize: 13),
                ),
              )
            else if (_releaseInfo != null && _isUpdateNewer)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.green.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_rounded,
                            color: Colors.green.shade700),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'يتوفر إصدار جديد: v${_releaseInfo!.version}',
                            style: TextStyle(
                              color: Colors.green.shade800,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_releaseInfo!.notes.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'ما الجديد في هذا الإصدار:',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _releaseInfo!.notes,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ],
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Icon(Icons.verified_rounded, color: cs.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'أنت تستخدم أحدث إصدار من التطبيق بالفعل.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        if (!_checking && !_downloading && _errorMessage != null)
          FilledButton.icon(
            onPressed: _checkUpdate,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('إعادة المحاولة'),
          ),
        if (!_checking && !_downloading && _isUpdateNewer)
          FilledButton.icon(
            onPressed: _downloadAndInstall,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('تحديث وتثبيت الآن'),
          ),
      ],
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
  final List<CategoryModel> categories;

  const _TransactionSheet({
    this.existing,
    required this.currency,
    required this.categories,
  });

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
    final cats =
        widget.categories.where((c) => c.isIncome == _isIncome).toList();
    _category =
        e?.category ?? (cats.isNotEmpty ? cats.first.name : 'أخرى');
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
    final categories =
        widget.categories.where((c) => c.isIncome == _isIncome).toList();
    if (!categories.any((c) => c.name == _category) && categories.isNotEmpty) {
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
                  final list = widget.categories
                      .where((c) => c.isIncome == _isIncome)
                      .toList();
                  _category = list.isNotEmpty ? list.first.name : 'أخرى';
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
