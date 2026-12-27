import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart' hide GlassNavBar;
import 'widgets/glass_nav_bar.dart';
import 'widgets/fitted_amount_text.dart';
import 'auth_service.dart';
import 'login_screen.dart';
import 'onboarding_complete_profile.dart';
import 'account_profile_card.dart';
import 'account_profile_details.dart';
import 'services/sync_service.dart';
import 'notification_service.dart';

final ValueNotifier<ThemeMode> finTrackThemeMode = ValueNotifier<ThemeMode>(
  ThemeMode.dark,
);

final ValueNotifier<Color> finTrackAccentColor = ValueNotifier<Color>(
  const Color(0xFF8B5CF6),
);

const Map<String, Color> finTrackAccentOptions = {
  'Purple': Color(0xFF8B5CF6),
  'Blue': Color(0xFF3B82F6),
  'Teal': Color(0xFF14B8A6),
  'Green': Color(0xFF22C55E),
  'Orange': Color(0xFFF97316),
  'Pink': Color(0xFFEC4899),
};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString('app_theme_mode') ?? 'dark';
    final savedAccent = prefs.getString('app_accent_color') ?? 'Purple';
    finTrackAccentColor.value =
        finTrackAccentOptions[savedAccent] ?? const Color(0xFF8B5CF6);
    finTrackThemeMode.value = ThemeMode.values.firstWhere(
      (mode) => mode.name == savedTheme,
      orElse: () => ThemeMode.dark,
    );
  } catch (e) {
    debugPrint('Prefs init error: $e');
  }

  try {
    await AuthService.instance
        .initialize()
        .timeout(const Duration(seconds: 6));
  } catch (e) {
    debugPrint('Auth init error: $e');
  }

  runApp(const FinTrackApp());

  try {
    await NotificationService.initialize();
    await Future<void>.delayed(const Duration(seconds: 1));
    await NotificationService.requestPermission();
  } catch (e) {
    debugPrint('Notification init error: $e');
  }
}

class FinTrackApp extends StatelessWidget {
  const FinTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: finTrackThemeMode,
      builder: (context, selectedMode, child) {
        return ValueListenableBuilder<Color>(
          valueListenable: finTrackAccentColor,
          builder: (context, selectedAccent, child) {
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              title: 'FinTrack',
              theme: FinTrackTheme.light(accent: selectedAccent),
              darkTheme: FinTrackTheme.dark(accent: selectedAccent),
              themeMode: selectedMode,
              home: const AuthGate(),
            );
          },
        );
      },
    );
  }
}

/// Routes cleanly between LoginScreen, CompleteProfileScreen, and HomeScreen.
/// Keying HomeScreen by userId guarantees zero in-memory data leaks across accounts.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  String? _checkedUserId;
  bool _checkingProfile = false;
  bool _profileCompleted = false;
  String? _prevSignedInUserId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AuthService.instance.currentUser.addListener(_onAuthChanged);
    AuthService.instance.isOfflineMode.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AuthService.instance.currentUser.removeListener(_onAuthChanged);
    AuthService.instance.isOfflineMode.removeListener(_onAuthChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        AuthService.instance.isSignedIn &&
        SyncService.instance.isConfigured) {
      unawaited(SyncService.instance.syncNow());
    }
  }

  void _onAuthChanged() {
    final user = AuthService.instance.currentUser.value;
    if (user == null) {
      if (_prevSignedInUserId != null) {
        // Clear bill reminders from outgoing account so they never leak.
        unawaited(
          NotificationService.syncBillReminders(bills: const []).catchError(
            (Object e) => debugPrint('Clear reminders warning: $e'),
          ),
        );
        _prevSignedInUserId = null;
      }
      _checkedUserId = null;
      _checkingProfile = false;
      _profileCompleted = false;
      if (mounted) setState(() {});
      return;
    }

    _prevSignedInUserId = user.id;
    if (_checkedUserId != user.id && !_checkingProfile) {
      unawaited(_checkProfileCompleted(user.id));
    } else if (mounted) {
      setState(() {});
    }
  }

  Future<void> _checkProfileCompleted(String userId) async {
    if (!mounted) return;
    setState(() {
      _checkingProfile = true;
      _checkedUserId = userId;
    });

    var completed = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached =
          prefs.getBool(SyncService.scopedKey('profile_completed', userId)) ??
          false;
      if (cached) {
        completed = true;
      } else if (AuthService.instance.isConfigured &&
          AuthService.instance.isInitialized) {
        final row = await Supabase.instance.client
            .from('profiles')
            .select('profile_completed')
            .eq('id', userId)
            .maybeSingle()
            .timeout(const Duration(seconds: 5));
        completed = row != null && row['profile_completed'] == true;
        if (completed) {
          await prefs.setBool(
            SyncService.scopedKey('profile_completed', userId),
            true,
          );
        }
      } else {
        completed = true;
      }
    } catch (e) {
      // If offline / timeout during profile check, let existing users in safely.
      debugPrint('AuthGate profile check fallback: $e');
      completed = true;
    }

    if (!mounted || AuthService.instance.userId != userId) return;
    setState(() {
      _profileCompleted = completed;
      _checkingProfile = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser.value;
    final offline = AuthService.instance.isOfflineMode.value;

    if (user == null && !offline) {
      return const LoginScreen(showCloseButton: false);
    }

    if (user == null && offline) {
      return const HomeScreen(key: ValueKey('local'));
    }

    if (_checkingProfile || _checkedUserId != user!.id) {
      return const AuroraScaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_profileCompleted) {
      return CompleteProfileScreen(
        googleDisplayName: AuthService.instance.googleDisplayName,
        googlePhotoUrl: AuthService.instance.googlePhotoUrl,
        onProfileCompleted: () {
          if (mounted) setState(() => _profileCompleted = true);
        },
        onSkip: () {
          if (mounted) setState(() => _profileCompleted = true);
        },
      );
    }

    return HomeScreen(key: ValueKey(user.id));
  }
}

Color mutedOf(BuildContext context, [double alpha = 0.6]) {
  return Theme.of(context).colorScheme.onSurface.withValues(alpha: alpha);
}

String getBillStatus(Bill bill) {
  final today = DateTime.now();
  final due = DateTime(bill.dueDate.year, bill.dueDate.month, bill.dueDate.day);
  final current = DateTime(today.year, today.month, today.day);

  if (bill.isPaid) return 'Paid';
  if (due.isBefore(current)) return 'Overdue';
  if (due.isAtSameMomentAs(current)) return 'Due Today';
  return 'Upcoming';
}

Color billStatusColor(Bill bill) {
  switch (getBillStatus(bill)) {
    case 'Paid':
      return FTColors.income;
    case 'Overdue':
      return FTColors.expense;
    case 'Due Today':
      return FTColors.warn;
    default:
      return FTColors.info;
  }
}

Widget billStatusPill(BuildContext context, Bill bill) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final base = billStatusColor(bill);
  final textColor = isDark ? base : Color.lerp(base, Colors.black, 0.22)!;

  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: base.withValues(alpha: isDark ? 0.14 : 0.18),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: base.withValues(alpha: isDark ? 0.30 : 0.38)),
    ),
    child: Text(
      getBillStatus(bill),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: textColor,
      ),
    ),
  );
}

const _vendorRules = <(List<String>, IconData, Color)>[
  (['electric', 'cesc', 'bses', 'power'], Icons.bolt, Color(0xFFF59E0B)),
  (
    [
      'recharge',
      'airtel',
      'jio',
      'vodafone',
      'bsnl',
      'mobile',
      'prepaid',
      'postpaid',
    ],
    Icons.smartphone,
    Color(0xFF60A5FA),
  ),
  (
    ['wifi', 'wi-fi', 'broadband', 'internet', 'fiber'],
    Icons.wifi,
    Color(0xFF2DD4BF),
  ),
  (['dth', 'tata sky', 'cable', 'tv'], Icons.tv_outlined, Color(0xFF8B5CF6)),
  (['water'], Icons.water_drop_outlined, Color(0xFF38BDF8)),
  (
    ['gas', 'lpg', 'cylinder'],
    Icons.local_fire_department_outlined,
    Color(0xFFFB923C),
  ),
  (['rent', 'house', 'maintenance'], Icons.home_outlined, Color(0xFF34D399)),
  (['insurance', 'lic', 'premium'], Icons.shield_outlined, Color(0xFF60A5FA)),
  (
    ['emi', 'loan', 'credit'],
    Icons.account_balance_outlined,
    Color(0xFFA78BFA),
  ),
  (
    [
      'netflix',
      'hotstar',
      'prime',
      'spotify',
      'youtube',
      'disney',
      'subscription',
    ],
    Icons.play_circle_outline,
    Color(0xFFF472B6),
  ),
  (
    ['swiggy', 'zomato', 'food', 'dining'],
    Icons.restaurant_outlined,
    Color(0xFFFC8019),
  ),
  (
    ['amazon', 'flipkart', 'myntra', 'meesho', 'zudio', 'cloth', 'shop'],
    Icons.shopping_bag_outlined,
    Color(0xFFF472B6),
  ),
  (
    ['parcel', 'percel', 'courier', 'delivery'],
    Icons.inventory_2_outlined,
    Color(0xFFFBBF24),
  ),
  (['gym', 'fitness'], Icons.fitness_center_outlined, Color(0xFF34D399)),
  (
    ['school', 'tuition', 'college', 'fees'],
    Icons.school_outlined,
    Color(0xFF60A5FA),
  ),
];

(IconData, Color)? vendorKind(String text) {
  final t = text.toLowerCase();
  for (final r in _vendorRules) {
    for (final k in r.$1) {
      if (RegExp(r'\b' + RegExp.escape(k)).hasMatch(t)) return (r.$2, r.$3);
    }
  }
  return null;
}

Color vendorColor(String name, [Color? fallback]) {
  final n = name.toLowerCase();
  const known = {
    'airtel': Color(0xFFE40000),
    'jio': Color(0xFF2D6CDF),
    'cesc': Color(0xFFF59E0B),
    'amazon': Color(0xFFFF9900),
    'flipkart': Color(0xFF2874F0),
    'netflix': Color(0xFFE50914),
    'swiggy': Color(0xFFFC8019),
    'zomato': Color(0xFFE23744),
    'hotstar': Color(0xFF1F80E0),
    'spotify': Color(0xFF1DB954),
  };
  for (final e in known.entries) {
    if (n.contains(e.key)) return e.value;
  }
  if (fallback != null) return fallback;
  const palette = [
    Color(0xFF8B5CF6),
    Color(0xFF34D399),
    Color(0xFF60A5FA),
    Color(0xFFFBBF24),
    Color(0xFFF472B6),
    Color(0xFF2DD4BF),
  ];
  var h = 0;
  for (final c in n.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return palette[h % palette.length];
}

String? vendorLogoAsset(String text) {
  final t = text.toLowerCase();

  final rules = <(List<String>, String)>[
    (['cesc'], 'assets/vendors/cesc.png'),
    (['airtel'], 'assets/vendors/airtel.png'),
    (['jio'], 'assets/vendors/jio.png'),
    (['flipkart'], 'assets/vendors/flipkart.png'),
    (['amazon', 'amozon'], 'assets/vendors/amozon.png'),
    (['meesho'], 'assets/vendors/meesho.png'),
    (['netflix'], 'assets/vendors/netflix.png'),
    (['spotify'], 'assets/vendors/spotify.png'),
    (['prime'], 'assets/vendors/prime.png'),
    (['zudio'], 'assets/vendors/zudio.png'),
  ];

  for (final rule in rules) {
    for (final keyword in rule.$1) {
      if (RegExp(r'\b' + RegExp.escape(keyword) + r'\b').hasMatch(t)) {
        return rule.$2;
      }
    }
  }

  return null;
}

const _filledLogos = {
  'amozon',
  'flipkart',
  'meesho',
  'jio',
  'netflix',
  'spotify',
};

const _darkBackingLogos = {'zudio'};

Widget vendorTile(Bill bill, {double size = 46}) {
  final raw = bill.vendor.trim().isEmpty
      ? bill.name.trim()
      : bill.vendor.trim();
  final text = '${bill.vendor} ${bill.name}';
  final kind = vendorKind(text);
  final logoAsset = vendorLogoAsset(text);
  final color = vendorColor(text, kind?.$2);
  final initial = raw.isEmpty
      ? '?'
      : String.fromCharCode(raw.runes.first).toUpperCase();
  final fallback = kind != null
      ? Icon(kind.$1, color: color, size: size * 0.46)
      : Text(
          initial,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w800,
            fontSize: size * 0.4,
          ),
        );
  Widget glyph = fallback;
  var darkBacking = false;
  if (logoAsset != null) {
    final filled = _filledLogos.any(logoAsset.contains);
    darkBacking = _darkBackingLogos.any(logoAsset.contains);
    glyph = Padding(
      padding: EdgeInsets.all(filled ? size * 0.04 : size * 0.16),
      child: ClipOval(
        child: Image.asset(
          logoAsset,
          fit: filled ? BoxFit.cover : BoxFit.contain,
          width: size,
          height: size,
          cacheWidth: (size * 3).round(),
          filterQuality: FilterQuality.medium,
          errorBuilder: (context, error, stackTrace) => Center(child: fallback),
        ),
      ),
    );
  }
  return GlassCircle(
    size: size,
    glow: color,
    darkBacking: darkBacking,
    child: glyph,
  );
}

List<Transaction> sortedByDate(List<Transaction> list) {
  final order = {for (var i = 0; i < list.length; i++) list[i]: i};
  return [...list]..sort((a, b) {
    final c = b.date.compareTo(a.date);
    return c != 0 ? c : order[a]!.compareTo(order[b]!);
  });
}

Widget tabHeader(
  BuildContext context,
  String eyebrow,
  String title, {
  Widget? trailing,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: TextStyle(fontSize: 14, color: mutedOf(context, 0.55)),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

Widget sectionTitle(String text, {Widget? trailing}) {
  return Row(
    children: [
      Text(
        text,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
      if (trailing != null) ...[const Spacer(), trailing],
    ],
  );
}

Widget soonBadge(BuildContext context) {
  final accent = Theme.of(context).colorScheme.primary;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      color: accent.withValues(alpha: 0.16),
      border: Border.all(color: accent.withValues(alpha: 0.42)),
    ),
    child: Text(
      'Soon',
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: accent,
      ),
    ),
  );
}

Widget roadmapCard(
  BuildContext context,
  IconData icon,
  String title,
  String text,
  Color color,
) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: GlassCard(
      blur: false,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          GlassCircle(
            size: 44,
            glow: color,
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    soonBadge(context),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: mutedOf(context, 0.55),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

String monthShortName(int month) {
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return m[(month - 1) % 12];
}

String monthYearLabel(DateTime d) {
  const m = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${m[(d.month - 1) % 12]} ${d.year}';
}

String billDueLabel(Bill b) {
  final d = b.dueDate;
  final year = d.year == DateTime.now().year ? '' : ' ${d.year}';
  return 'Due ${shortDate(d)}$year';
}

IconData categoryIcon(String c) {
  switch (c.trim().toLowerCase()) {
    case 'food':
      return Icons.restaurant_outlined;
    case 'transport':
      return Icons.directions_car_outlined;
    case 'lifestyle':
      return Icons.favorite_border;
    case 'bills':
      return Icons.receipt_long_outlined;
    default:
      final name = c.trim().toLowerCase();
      if (['shop', 'shopping', 'clothes', 'fashion'].any(name.contains)) {
        return Icons.shopping_bag_outlined;
      }
      if (['health', 'medical', 'medicine', 'doctor'].any(name.contains)) {
        return Icons.medical_services_outlined;
      }
      if (['education', 'school', 'study', 'books'].any(name.contains)) {
        return Icons.school_outlined;
      }
      if (['gaming', 'game'].any(name.contains)) {
        return Icons.sports_esports_outlined;
      }
      if (['home', 'house', 'rent'].any(name.contains)) {
        return Icons.home_outlined;
      }
      if (['pet', 'pets', 'dog', 'cat'].any(name.contains)) {
        return Icons.pets_outlined;
      }
      if (['entertainment', 'movie', 'cinema'].any(name.contains)) {
        return Icons.movie_outlined;
      }
      if (['music', 'concert'].any(name.contains)) {
        return Icons.music_note_outlined;
      }
      if (['travel', 'flight', 'holiday', 'vacation'].any(name.contains)) {
        return Icons.flight_takeoff_outlined;
      }
      if (['fitness', 'gym', 'sport', 'workout'].any(name.contains)) {
        return Icons.fitness_center_outlined;
      }
      if (['coffee', 'cafe', 'restaurant'].any(name.contains)) {
        return Icons.local_cafe_outlined;
      }
      return Icons.category_outlined;
  }
}

Color categoryTint(String c) {
  switch (c) {
    case 'Food':
      return FTColors.warn;
    case 'Transport':
      return FTColors.info;
    case 'Lifestyle':
      return const Color(0xFFF472B6);
    case 'Bills':
      return FTColors.violet;
    default:
      const palette = [
        Color(0xFF2DD4BF),
        Color(0xFFFB923C),
        Color(0xFFA3E635),
        Color(0xFF22D3EE),
        Color(0xFFFB7185),
        Color(0xFF818CF8),
      ];
      var h = 0;
      for (final u in c.codeUnits) {
        h = (h * 31 + u) & 0x7fffffff;
      }
      return palette[h % palette.length];
  }
}

Widget iconTile(IconData icon, Color color) {
  return Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, size: 20, color: color),
  );
}

Widget transactionTile(Transaction t) {
  final color = t.isIncome ? FTColors.income : categoryTint(t.category);
  final icon = t.isIncome ? Icons.arrow_downward : categoryIcon(t.category);
  return GlassCircle(
    size: 44,
    glow: color,
    child: Icon(icon, color: color, size: 22),
  );
}

String timeLabel(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

Widget categoryRow(String category, double amount, double total) {
  final color = categoryTint(category);
  final share = total == 0 ? 0.0 : amount / total;
  return Opacity(
    opacity: amount == 0 ? 0.5 : 1,
    child: Column(
      children: [
        Row(
          children: [
            iconTile(categoryIcon(category), color),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                category,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            FittedAmountText(
              inr(amount),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Stack(
            children: [
              Container(
                height: 6,
                color: const Color(0xFF9BA0B0).withValues(alpha: 0.22),
              ),
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: share.clamp(0.0, 1.0).toDouble(),
                child: Container(height: 6, color: color),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

String shortDate(DateTime d) {
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${d.day} ${m[d.month - 1]}';
}

class Bill {
  final String clientId;
  final String name;
  final double amount;
  final DateTime dueDate;
  final String vendor;
  final bool isPaid;

  Bill({
    String? clientId,
    required this.name,
    required this.amount,
    required this.dueDate,
    required this.vendor,
    this.isPaid = false,
  }) : clientId = (clientId != null && clientId.isNotEmpty)
           ? clientId
           : generateUuidV4();

  Bill copyWith({
    String? clientId,
    String? name,
    double? amount,
    DateTime? dueDate,
    String? vendor,
    bool? isPaid,
  }) {
    return Bill(
      clientId: clientId ?? this.clientId,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      dueDate: dueDate ?? this.dueDate,
      vendor: vendor ?? this.vendor,
      isPaid: isPaid ?? this.isPaid,
    );
  }
}

class Invoice {
  final String id;
  final String clientId;
  final String customerName;
  final double amount;
  final DateTime issueDate;
  final DateTime dueDate;
  final String note;
  final bool isPaid;

  Invoice({
    required this.id,
    String? clientId,
    required this.customerName,
    required this.amount,
    required this.issueDate,
    required this.dueDate,
    required this.note,
    required this.isPaid,
  }) : clientId = (clientId != null && clientId.isNotEmpty)
           ? clientId
           : generateUuidV4();

  Map<String, dynamic> toJson() => {
    'id': id,
    'clientId': clientId,
    'customerName': customerName,
    'amount': amount,
    'issueDate': issueDate.toIso8601String(),
    'dueDate': dueDate.toIso8601String(),
    'note': note,
    'isPaid': isPaid,
  };

  factory Invoice.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String? ?? generateUuidV4();
    return Invoice(
      id: id,
      clientId: json['clientId'] as String?,
      customerName: json['customerName'] as String? ?? '',
      amount: (json['amount'] as num).toDouble(),
      issueDate: DateTime.parse(json['issueDate'] as String),
      dueDate: DateTime.parse(json['dueDate'] as String),
      note: json['note'] as String? ?? '',
      isPaid: json['isPaid'] as bool? ?? false,
    );
  }
}

Widget _invoiceActionIcon(
  BuildContext context,
  IconData icon, {
  bool destructive = false,
}) {
  final color = destructive
      ? FTColors.expense
      : Theme.of(context).colorScheme.primary;
  return Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: 0.24)),
    ),
    child: Icon(icon, color: color, size: 19),
  );
}

class AddInvoiceScreen extends StatefulWidget {
  final Invoice? existingInvoice;

  const AddInvoiceScreen({super.key, this.existingInvoice});

  @override
  State<AddInvoiceScreen> createState() => _AddInvoiceScreenState();
}

class _AddInvoiceScreenState extends State<AddInvoiceScreen> {
  final customerController = TextEditingController();
  final amountController = TextEditingController();
  final noteController = TextEditingController();

  DateTime issueDate = DateTime.now();
  DateTime dueDate = DateTime.now().add(const Duration(days: 7));
  bool isPaid = false;

  @override
  void initState() {
    super.initState();
    final invoice = widget.existingInvoice;
    if (invoice != null) {
      customerController.text = invoice.customerName;
      amountController.text = invoice.amount.toStringAsFixed(2);
      noteController.text = invoice.note;
      issueDate = invoice.issueDate;
      dueDate = invoice.dueDate;
      isPaid = invoice.isPaid;
    }
  }

  @override
  void dispose() {
    customerController.dispose();
    amountController.dispose();
    noteController.dispose();
    super.dispose();
  }

  Future<void> pickDate(bool due) async {
    final initial = due ? dueDate : issueDate;
    final earliest = DateTime(2020);
    final latest = DateTime(2100);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(earliest) ? initial : earliest,
      lastDate: initial.isAfter(latest) ? initial : latest,
    );

    if (picked == null || !mounted) return;

    setState(() {
      if (due) {
        dueDate = picked;
      } else {
        issueDate = picked;
      }
    });
  }

  void saveInvoice() {
    final customer = customerController.text.trim();
    final amount = double.tryParse(amountController.text.trim());

    if (customer.isEmpty || amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid customer and amount')),
      );
      return;
    }

    final invoice = Invoice(
      id:
          widget.existingInvoice?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      clientId: widget.existingInvoice?.clientId,
      customerName: customer,
      amount: amount,
      issueDate: issueDate,
      dueDate: dueDate,
      note: noteController.text.trim(),
      isPaid: isPaid,
    );

    Navigator.pop(context, invoice);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final surface = isDark
        ? const Color(0xFF171628)
        : Colors.white.withValues(alpha: 0.92);
    final border = isDark
        ? accent.withValues(alpha: 0.24)
        : accent.withValues(alpha: 0.16);

    InputDecoration fieldDecoration({
      required String label,
      String? hint,
      Widget? prefix,
    }) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: prefix,
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 19,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: Colors.redAccent),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
      );
    }

    Widget dateCard({
      required String label,
      required DateTime date,
      required IconData icon,
      required VoidCallback onTap,
    }) {
      return Material(
        color: surface,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: accent),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: mutedOf(context, 0.6),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${date.day.toString().padLeft(2, '0')}/'
                        '${date.month.toString().padLeft(2, '0')}/${date.year}',
                        style: TextStyle(
                          color: onSurface,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.edit_calendar_outlined, color: accent),
              ],
            ),
          ),
        ),
      );
    }

    return AuroraScaffold(
      appBar: AppBar(
        title: Text(
          widget.existingInvoice == null ? 'Create Invoice' : 'Edit Invoice',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
        children: [
          GlassCard(
            blur: false,
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Icon(Icons.receipt_long_rounded, color: accent, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Invoice details',
                        style: TextStyle(
                          color: onSurface,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Keep customer and payment details together.',
                        style: TextStyle(
                          color: mutedOf(context, 0.6),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: customerController,
            textCapitalization: TextCapitalization.words,
            decoration: fieldDecoration(
              label: 'Customer Name',
              hint: 'Enter customer or business name',
              prefix: const Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: fieldDecoration(
              label: 'Amount',
              hint: '0.00',
              prefix: const Icon(Icons.currency_rupee_rounded),
            ),
          ),
          const SizedBox(height: 26),
          Text(
            'INVOICE DATES',
            style: TextStyle(
              color: mutedOf(context, 0.6),
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.3,
            ),
          ),
          const SizedBox(height: 12),
          dateCard(
            label: 'Issue Date',
            date: issueDate,
            icon: Icons.calendar_today_rounded,
            onTap: () => pickDate(false),
          ),
          const SizedBox(height: 12),
          dateCard(
            label: 'Due Date',
            date: dueDate,
            icon: Icons.event_available_rounded,
            onTap: () => pickDate(true),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: noteController,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration:
                fieldDecoration(
                  label: 'Note (optional)',
                  hint: 'Add payment or service details',
                  prefix: const Icon(Icons.notes_rounded),
                ).copyWith(
                  alignLabelWithHint: true,
                  prefixIcon: const Padding(
                    padding: EdgeInsets.only(bottom: 42),
                    child: Icon(Icons.notes_rounded),
                  ),
                ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: (isPaid ? FTColors.income : accent)
                        .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    isPaid
                        ? Icons.check_circle_outline_rounded
                        : Icons.pending_outlined,
                    color: isPaid ? FTColors.income : accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Payment status',
                        style: TextStyle(
                          color: onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isPaid ? 'This invoice is paid' : 'Payment is pending',
                        style: TextStyle(
                          color: mutedOf(context, 0.6),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: isPaid,
                  activeThumbColor: Colors.white,
                  activeTrackColor: FTColors.income,
                  onChanged: (value) => setState(() => isPaid = value),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          SizedBox(
            height: 56,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  colors: [
                    Color.lerp(accent, Colors.white, 0.14)!,
                    Color.lerp(accent, Colors.black, 0.10)!,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.28),
                    blurRadius: 20,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: FilledButton.icon(
                onPressed: saveInvoice,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  widget.existingInvoice == null
                      ? 'Save Invoice'
                      : 'Save Changes',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class Transaction {
  final String clientId;
  final bool isIncome;
  final double amount;
  final String category;
  final String note;
  final DateTime date;
  final String? receiptPath;
  final String? receiptData;

  Transaction({
    String? clientId,
    required this.isIncome,
    required this.amount,
    required this.category,
    required this.note,
    required this.date,
    this.receiptPath,
    this.receiptData,
  }) : clientId = (clientId != null && clientId.isNotEmpty)
           ? clientId
           : generateUuidV4();
}

Map<String, dynamic> _transactionToMap(Transaction t) {
  return {
    'clientId': t.clientId,
    'isIncome': t.isIncome,
    'amount': t.amount,
    'category': t.category,
    'note': t.note,
    'date': t.date.toIso8601String(),
    'receiptPath': t.receiptPath,
    'receiptData': t.receiptData,
  };
}

Map<String, dynamic> _transactionToSyncMap(Transaction t) {
  return {
    'is_income': t.isIncome,
    'amount': t.amount,
    'category': t.category,
    'note': t.note,
    'date': t.date.toIso8601String(),
    'receipt_path': t.receiptPath,
    'receipt_data': t.receiptData,
  };
}

Map<String, dynamic> _billToSyncMap(Bill b) {
  return {
    'name': b.name,
    'amount': b.amount,
    'due_date': b.dueDate.toIso8601String(),
    'vendor': b.vendor,
    'is_paid': b.isPaid,
  };
}

Map<String, dynamic> _invoiceToSyncMap(Invoice i) {
  return {
    'customer_name': i.customerName,
    'amount': i.amount,
    'issue_date': i.issueDate.toIso8601String(),
    'due_date': i.dueDate.toIso8601String(),
    'note': i.note,
    'is_paid': i.isPaid,
  };
}

List<String> _encodeTransactions(List<Map<String, dynamic>> maps) {
  return maps.map(jsonEncode).toList();
}

List<Map<String, dynamic>> _decodeTransactions(List<String> items) {
  return items.map((item) => jsonDecode(item) as Map<String, dynamic>).toList();
}

class _AddCategoryDialog extends StatefulWidget {
  const _AddCategoryDialog();

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Category'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(hintText: 'e.g. Shopping'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final value = _controller.text.trim();
            if (value.isNotEmpty) {
              Navigator.pop(context, value);
            }
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? get _activeUserId => AuthService.instance.userId;
  String _scoped(String base) => SyncService.scopedKey(base, _activeUserId);

  String? _profileFullName;
  String? _profileAvatarUrl;

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  void _onCloudDataUpdated() {
    if (!mounted) return;
    loadTransactions();
    loadBills();
    loadInvoices();
    _loadProfileSummary();
  }

  List<String> customExpenseCategories = [];
  List<Invoice> invoices = [];

  List<String> get allExpenseCategories => [
    'Food',
    'Transport',
    'Lifestyle',
    'Bills',
    ...customExpenseCategories,
  ];

  Future<void> _loadProfileSummary() async {
    final userId = _activeUserId;
    if (userId == null) return;

    final fallbackName = AuthService.instance.googleDisplayName;
    final fallbackAvatar = AuthService.instance.googlePhotoUrl;

    if (!AuthService.instance.isConfigured || !AuthService.instance.isInitialized) {
      if (mounted) {
        setState(() {
          _profileFullName = fallbackName;
          _profileAvatarUrl = fallbackAvatar;
        });
      }
      return;
    }

    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('full_name, avatar_url')
          .eq('id', userId)
          .maybeSingle();
      if (!mounted || _activeUserId != userId) return;
      setState(() {
        final name = profile?['full_name']?.toString().trim();
        final av = profile?['avatar_url']?.toString().trim();
        _profileFullName =
            (name != null && name.isNotEmpty) ? name : fallbackName;
        _profileAvatarUrl =
            (av != null && av.isNotEmpty) ? av : fallbackAvatar;
      });
    } catch (_) {
      if (!mounted || _activeUserId != userId) return;
      setState(() {
        _profileFullName ??= fallbackName;
        _profileAvatarUrl ??= fallbackAvatar;
      });
    }
  }

  Future<void> loadInvoices() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getStringList(_scoped('invoices')) ?? [];
    if (!mounted) return;

    setState(() {
      invoices = data
          .map((item) => Invoice.fromJson(jsonDecode(item)))
          .toList();
    });
  }

  Future<void> saveInvoices() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _scoped('invoices'),
      invoices.map((invoice) => jsonEncode(invoice.toJson())).toList(),
    );
  }

  Future<void> loadCustomCategories() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      customExpenseCategories =
          prefs.getStringList(_scoped('custom_expense_categories')) ?? [];
    });
  }

  Future<void> saveCustomCategories() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _scoped('custom_expense_categories'),
      customExpenseCategories,
    );
  }

  final List<Transaction> transactions = [];
  final List<Bill> bills = [];

  String searchQuery = '';
  String transactionFilter = 'All';
  bool hideBalance = false;

  Timer? _searchDebounce;

  int _statsRevision = 0;
  int _statsStamp = -1;
  final Map<DateTime, double> _incomeByMonth = {};
  final Map<DateTime, double> _expensesByMonth = {};

  void _invalidateStats() {
    _statsRevision++;
  }

  (double, double) _statsFor(DateTime month) {
    final m = DateTime(month.year, month.month);
    if (_statsStamp != _statsRevision) {
      _incomeByMonth.clear();
      _expensesByMonth.clear();
      _statsStamp = _statsRevision;
    }
    if (!_incomeByMonth.containsKey(m)) {
      var inc = 0.0;
      var exp = 0.0;
      for (final t in transactions) {
        if (t.date.year == m.year && t.date.month == m.month) {
          if (t.isIncome) {
            inc += t.amount;
          } else {
            exp += t.amount;
          }
        }
      }
      _incomeByMonth[m] = inc;
      _expensesByMonth[m] = exp;
    }
    return (_incomeByMonth[m]!, _expensesByMonth[m]!);
  }

  DateTime _selectedTransactionMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );
  int tabIndex = 0;
  int _tabDir = 1;

  List<Transaction> get filteredTransactions {
    return transactions.where((transaction) {
      final matchesSearch =
          transaction.category.toLowerCase().contains(
            searchQuery.toLowerCase(),
          ) ||
          transaction.note.toLowerCase().contains(searchQuery.toLowerCase());

      final matchesType =
          transactionFilter == 'All' ||
          (transactionFilter == 'Income' && transaction.isIncome) ||
          (transactionFilter == 'Expense' && !transaction.isIncome);

      return matchesSearch && matchesType;
    }).toList();
  }

  double categoryExpenses(String category) {
    final now = DateTime.now();
    return transactions
        .where(
          (t) =>
              !t.isIncome &&
              t.category == category &&
              t.date.year == now.year &&
              t.date.month == now.month,
        )
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double get monthlyIncome => _statsFor(DateTime.now()).$1;
  double get monthlyExpenses => _statsFor(DateTime.now()).$2;

  double get balance {
    var total = 0.0;
    for (final transaction in transactions) {
      total += transaction.isIncome ? transaction.amount : -transaction.amount;
    }
    return total;
  }

  @override
  void initState() {
    super.initState();
    finTrackThemeMode.addListener(_onThemeChanged);
    SyncService.instance.dataVersion.addListener(_onCloudDataUpdated);
    loadCustomCategories();
    loadInvoices();
    loadTransactions();
    loadBills();
    _loadProfileSummary();
  }

  @override
  void dispose() {
    finTrackThemeMode.removeListener(_onThemeChanged);
    SyncService.instance.dataVersion.removeListener(_onCloudDataUpdated);
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> loadTransactions() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTransactions = prefs.getStringList(_scoped('transactions')) ?? [];

    final loadedData = await compute(_decodeTransactions, savedTransactions);

    final loadedTransactions = loadedData.map((data) {
      return Transaction(
        clientId: data['clientId'] as String?,
        isIncome: data['isIncome'] as bool,
        amount: (data['amount'] as num).toDouble(),
        category: data['category'] as String,
        note: data['note'] as String,
        date: DateTime.parse(data['date'] as String),
        receiptPath: data['receiptPath'] as String?,
        receiptData: data['receiptData'] as String?,
      );
    }).toList();

    if (mounted) {
      setState(() {
        transactions
          ..clear()
          ..addAll(loadedTransactions);
        _invalidateStats();
      });
    }
  }

  Future<void> loadBills() async {
    final prefs = await SharedPreferences.getInstance();
    final savedBills = prefs.getStringList(_scoped('bills')) ?? [];

    final loadedBills = savedBills.map((item) {
      final data = jsonDecode(item) as Map<String, dynamic>;
      return Bill(
        clientId: data['clientId'] as String?,
        name: data['name'] as String,
        amount: (data['amount'] as num).toDouble(),
        dueDate: DateTime.parse(data['dueDate'] as String),
        vendor: data['vendor'] as String,
        isPaid: data['isPaid'] as bool? ?? false,
      );
    }).toList();

    if (mounted) {
      setState(() {
        bills
          ..clear()
          ..addAll(loadedBills);
      });
    }
  }

  Future<void> saveBills() async {
    final prefs = await SharedPreferences.getInstance();
    final savedBills = bills.map((bill) {
      return jsonEncode({
        'clientId': bill.clientId,
        'name': bill.name,
        'amount': bill.amount,
        'dueDate': bill.dueDate.toIso8601String(),
        'vendor': bill.vendor,
        'isPaid': bill.isPaid,
      });
    }).toList();

    await prefs.setStringList(_scoped('bills'), savedBills);
    await NotificationService.syncBillReminders(
      bills: bills
          .map(
            (bill) => {
              'name': bill.name,
              'amount': bill.amount,
              'dueDate': bill.dueDate,
              'isPaid': bill.isPaid,
            },
          )
          .toList(),
    );
  }

  Future<void> saveTransactions() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTransactions = await compute(_encodeTransactions, [
      for (final t in transactions) _transactionToMap(t),
    ]);
    await prefs.setStringList(_scoped('transactions'), savedTransactions);
  }

  Future<void> addTransaction() async {
    final transaction = await Navigator.push<Transaction>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            AddTransactionScreen(expenseCategories: allExpenseCategories),
      ),
    );

    if (transaction != null && mounted) {
      setState(() {
        transactions.insert(0, transaction);
        _invalidateStats();
      });
      await saveTransactions();
      unawaited(
        SyncService.instance.upsertRecord(
          table: 'transactions',
          clientId: transaction.clientId,
          payload: _transactionToSyncMap(transaction),
        ),
      );
    }
  }

  Future<void> editTransaction(Transaction transaction) async {
    final updated = await Navigator.push<Transaction>(
      context,
      MaterialPageRoute(
        builder: (context) => AddTransactionScreen(
          expenseCategories: allExpenseCategories,
          existingTransaction: transaction,
        ),
      ),
    );

    if (updated == null || !mounted) return;
    final idx = transactions.indexWhere(
      (t) => t.clientId == transaction.clientId,
    );
    if (idx == -1) return;

    setState(() {
      transactions[idx] = updated;
      _invalidateStats();
    });
    await saveTransactions();
    unawaited(
      SyncService.instance.upsertRecord(
        table: 'transactions',
        clientId: updated.clientId,
        payload: _transactionToSyncMap(updated),
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Transaction updated')),
    );
  }

  Future<void> deleteTransaction(Transaction transaction) async {
    final amountLabel =
        '${transaction.isIncome ? '+' : '-'}${inr(transaction.amount)}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Transaction?'),
        content: Text('Delete ${transaction.category} ($amountLabel)?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: FTColors.expense,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    final idx = transactions.indexWhere(
      (t) => t.clientId == transaction.clientId,
    );
    if (idx == -1) return;

    final removed = transactions[idx];
    setState(() {
      transactions.removeAt(idx);
      _invalidateStats();
    });
    await saveTransactions();
    unawaited(
      SyncService.instance.deleteRecord(
        table: 'transactions',
        clientId: removed.clientId,
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Transaction deleted')),
    );
  }

  Future<void> addInvoice() async {
    final invoice = await Navigator.push<Invoice>(
      context,
      MaterialPageRoute(builder: (context) => const AddInvoiceScreen()),
    );

    if (invoice == null || !mounted) return;

    setState(() {
      invoices.insert(0, invoice);
    });
    await saveInvoices();
    unawaited(
      SyncService.instance.upsertRecord(
        table: 'invoices',
        clientId: invoice.clientId,
        payload: _invoiceToSyncMap(invoice),
      ),
    );
  }

  void _openAddSheet() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final onSurface = theme.colorScheme.onSurface;

    Widget actionTile({
      required IconData icon,
      required Color color,
      required String title,
      required String subtitle,
      required VoidCallback onTap,
    }) {
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        leading: GlassCircle(
          size: 44,
          glow: color,
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(
          title,
          style: TextStyle(fontWeight: FontWeight.w700, color: onSurface),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: mutedOf(context, 0.6)),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: mutedOf(context, 0.5),
        ),
        onTap: onTap,
      );
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF17162A).withValues(alpha: 0.92)
                    : Colors.white.withValues(alpha: 0.95),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.14)
                      : accent.withValues(alpha: 0.18),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: mutedOf(context, 0.28),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 14),
                    actionTile(
                      icon: Icons.swap_horiz_rounded,
                      color: accent,
                      title: 'Add Transaction',
                      subtitle: 'Record an income or expense',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        addTransaction();
                      },
                    ),
                    const SizedBox(height: 4),
                    actionTile(
                      icon: Icons.event_note_rounded,
                      color: FTColors.warn,
                      title: 'Add Bill',
                      subtitle: 'Track an upcoming bill or reminder',
                      onTap: () async {
                        Navigator.pop(sheetContext);
                        final bill = await Navigator.push<Bill>(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const AddBillScreen(),
                          ),
                        );

                        if (!mounted || bill == null) return;
                        setState(() {
                          bills.insert(0, bill);
                        });
                        await saveBills();
                        unawaited(
                          SyncService.instance.upsertRecord(
                            table: 'bills',
                            clientId: bill.clientId,
                            payload: _billToSyncMap(bill),
                          ),
                        );
                        if (!mounted) return;

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: FTColors.income,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Bill "${bill.name}" added',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    actionTile(
                      icon: Icons.description_rounded,
                      color: FTColors.info,
                      title: 'Create Invoice',
                      subtitle: 'Track a payment owed to you',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        addInvoice();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _changeTransactionMonth(int offset) {
    final currentMonth = DateTime(DateTime.now().year, DateTime.now().month);
    final nextMonth = DateTime(
      _selectedTransactionMonth.year,
      _selectedTransactionMonth.month + offset,
    );
    if (nextMonth.isAfter(currentMonth)) return;
    setState(() {
      _selectedTransactionMonth = nextMonth;
    });
  }

  String _transactionMonthLabel() {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[_selectedTransactionMonth.month - 1]} ${_selectedTransactionMonth.year}';
  }

  Widget _transactionRow(Transaction transaction) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: glassRowDecoration(context, 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => editTransaction(transaction),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
            child: Row(
              children: [
                transactionTile(transaction),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        transaction.category,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        transaction.note.isEmpty
                            ? shortDate(transaction.date)
                            : '${shortDate(transaction.date)} • ${transaction.note}',
                        style: TextStyle(
                          color: mutedOf(context, 0.55),
                          fontSize: 12,
                        ),
                      ),
                      if (transaction.receiptData != null &&
                          transaction.receiptData!.isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () {
                              showDialog<void>(
                                context: context,
                                builder: (context) {
                                  return AlertDialog(
                                    title: const Text('Receipt'),
                                    content: FutureBuilder<Uint8List>(
                                      future: Future.value(
                                        base64Decode(transaction.receiptData!),
                                      ),
                                      builder: (context, snapshot) {
                                        if (snapshot.connectionState ==
                                            ConnectionState.waiting) {
                                          return const SizedBox(
                                            height: 200,
                                            child: Center(
                                              child:
                                                  CircularProgressIndicator(),
                                            ),
                                          );
                                        }
                                        if (!snapshot.hasData) {
                                          return const Text(
                                            'Unable to load receipt.',
                                          );
                                        }
                                        return Image.memory(
                                          snapshot.data!,
                                          fit: BoxFit.contain,
                                          errorBuilder:
                                              (context, error, stackTrace) =>
                                                  const Text(
                                                    'Unable to display receipt.',
                                                  ),
                                        );
                                      },
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: const Text('Close'),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              foregroundColor: Theme.of(
                                context,
                              ).colorScheme.primary,
                            ),
                            icon: const Icon(Icons.receipt_long, size: 16),
                            label: const Text(
                              'Receipt',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 108),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedAmountText(
                        '${transaction.isIncome ? '+' : '-'}${inr(transaction.amount)}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: transaction.isIncome
                              ? FTColors.income
                              : FTColors.expense,
                        ),
                        alignment: Alignment.centerRight,
                      ),
                      if (transaction.date.hour != 0 ||
                          transaction.date.minute != 0)
                        Text(
                          timeLabel(transaction.date),
                          style: TextStyle(
                            fontSize: 11,
                            color: mutedOf(context, 0.4),
                          ),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  tooltip: 'Transaction actions',
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: mutedOf(context, 0.7),
                  ),
                  onSelected: (action) {
                    if (action == 'edit') {
                      editTransaction(transaction);
                    } else if (action == 'delete') {
                      deleteTransaction(transaction);
                    }
                  },
                  itemBuilder: (ctx) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: _invoiceActionIcon(ctx, Icons.edit_outlined),
                        title: const Text('Edit'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: _invoiceActionIcon(
                          ctx,
                          Icons.delete_outline,
                          destructive: true,
                        ),
                        title: const Text('Delete'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double _monthTotal(bool income, DateTime month) {
    final stats = _statsFor(month);
    return income ? stats.$1 : stats.$2;
  }

  Widget _overviewTile({
    required String label,
    required double amount,
    required double previous,
    required bool income,
    required String prevLabel,
  }) {
    final color = income ? FTColors.income : FTColors.expense;
    String delta;
    var deltaColor = mutedOf(context, 0.55);
    if (previous <= 0) {
      delta = 'No data for $prevLabel';
    } else {
      final pct = (amount - previous) / previous * 100;
      delta = '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(1)}% vs $prevLabel';
      if (pct > 0.05) deltaColor = income ? FTColors.income : FTColors.expense;
      if (pct < -0.05) deltaColor = income ? FTColors.expense : FTColors.income;
    }
    return GlassCard(
      blur: false,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassCircle(
            size: 40,
            glow: color,
            child: Icon(
              income ? Icons.arrow_downward : Icons.arrow_upward,
              color: color,
              size: 20,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            label,
            style: TextStyle(fontSize: 13, color: mutedOf(context, 0.55)),
          ),
          const SizedBox(height: 2),
          FittedAmountText(
            hideBalance ? '₹ ••••' : inr(amount),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(delta, style: TextStyle(fontSize: 12, color: deltaColor)),
        ],
      ),
    );
  }

  String _money(double v, {bool sign = false}) => hideBalance
      ? '₹ ••••'
      : inr(sign ? v : v.abs());

  Widget _remainingBlock(double remaining, double income, bool over) {
    final accent = Theme.of(context).colorScheme.primary;
    final tint = over
        ? FTColors.expense
        : Color.lerp(accent, Colors.white, 0.35)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tint,
                boxShadow: [
                  BoxShadow(color: tint.withValues(alpha: 0.7), blurRadius: 6),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                over ? 'Overspent' : 'Remaining',
                style: const TextStyle(fontSize: 14, color: Colors.white70),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            GestureDetector(
              onTap: () => setState(() => hideBalance = !hideBalance),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(
                  hideBalance
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                  color: Colors.white60,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        FittedAmountText(
          _money(remaining, sign: true),
          style: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.bold,
            height: 1.1,
            color: over ? FTColors.expense : Colors.white,
          ),
          alignment: Alignment.centerLeft,
        ),
        const SizedBox(height: 4),
        FittedAmountText(
          'of ${_money(income)} income',
          style: const TextStyle(fontSize: 13, color: Colors.white70),
          alignment: Alignment.centerLeft,
        ),
      ],
    );
  }

  Widget _liquidHero() {
    final accent = Theme.of(context).colorScheme.primary;
    final income = monthlyIncome;
    final remaining = income - monthlyExpenses;
    final over = remaining < 0;
    final level = income > 0 ? (remaining / income).clamp(0.0, 1.0) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiquidCard(
          level: level,
          color: accent,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: _remainingBlock(remaining, income, over),
                  ),
                ),
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.34),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FittedAmountText(
                            income > 0 ? '${(level * 100).round()}%' : '—',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                            alignment: Alignment.center,
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Left',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              shadows: [
                                Shadow(
                                  color: Colors.black,
                                  offset: Offset(0, 1),
                                  blurRadius: 2,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Text(
            'All-time balance ${_money(balance, sign: true)}',
            style: TextStyle(fontSize: 12, color: mutedOf(context, 0.55)),
          ),
        ),
      ],
    );
  }

  Widget _shareBar(Color color, double share) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Stack(
        children: [
          Container(
            height: 5,
            color: const Color(0xFF9BA0B0).withValues(alpha: 0.22),
          ),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: share.clamp(0.0, 1.0).toDouble(),
            child: Container(height: 5, color: color),
          ),
        ],
      ),
    );
  }

  Widget _categoryTile(String category, double amount, double total) {
    final color = categoryTint(category);
    final share = total == 0 ? 0.0 : amount / total;
    final money = amount == amount.roundToDouble()
        ? inr(amount, fractionDigits: 0)
        : inr(amount);
    return Opacity(
      opacity: amount == 0 ? 0.55 : 1,
      child: SizedBox(
        width: 150,
        child: GlassCard(
          blur: false,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GlassCircle(
                    size: 36,
                    glow: color,
                    child: Icon(categoryIcon(category), color: color, size: 18),
                  ),
                  const Spacer(),
                  Text(
                    '${(share * 100).round()}%',
                    style: TextStyle(
                      fontSize: 12,
                      color: mutedOf(context, 0.55),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                category,
                style: TextStyle(fontSize: 13, color: mutedOf(context, 0.6)),
              ),
              const SizedBox(height: 2),
              FittedAmountText(
                hideBalance ? '₹ ••••' : money,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              _shareBar(color, share),
            ],
          ),
        ),
      ),
    );
  }

  Widget _spendingSection() {
    final categories = allExpenseCategories;
    final total = categories.fold<double>(
      0,
      (sum, c) => sum + categoryExpenses(c),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Spending',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () => _selectTab(3),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: glassRowDecoration(context, 18),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Reports',
                      style: TextStyle(
                        fontSize: 12,
                        color: mutedOf(context, 0.65),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: mutedOf(context, 0.55),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final c in categories) ...[
                _categoryTile(c, categoryExpenses(c), total),
                if (c != categories.last) const SizedBox(width: 12),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _overviewSection() {
    final now = DateTime.now();
    final prev = DateTime(now.year, now.month - 1);
    final prevLabel = monthShortName(prev.month);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Overview',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () => _selectTab(3),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: glassRowDecoration(context, 18),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Reports',
                      style: TextStyle(
                        fontSize: 12,
                        color: mutedOf(context, 0.65),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: mutedOf(context, 0.55),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _overviewTile(
                label: 'Income',
                amount: monthlyIncome,
                previous: _monthTotal(true, prev),
                income: true,
                prevLabel: prevLabel,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _overviewTile(
                label: 'Expenses',
                amount: monthlyExpenses,
                previous: _monthTotal(false, prev),
                income: false,
                prevLabel: prevLabel,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _selectTab(int index) {
    if (index == tabIndex) return;
    setState(() {
      _tabDir = index > tabIndex ? 1 : -1;
      tabIndex = index;
    });
  }

  Widget _dayHeader(DateTime d, double net) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final label = d == today
        ? 'Today'
        : d == yesterday
        ? 'Yesterday'
        : shortDate(d);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: mutedOf(context, 0.6),
            ),
          ),
          const Spacer(),
          FittedAmountText(
            '${net < 0 ? '-' : '+'}${inr(net.abs())}',
            style: TextStyle(fontSize: 13, color: mutedOf(context, 0.55)),
            alignment: Alignment.centerRight,
          ),
        ],
      ),
    );
  }

  List<Widget> _groupedRows(List<Transaction> list) {
    DateTime dayOf(Transaction t) =>
        DateTime(t.date.year, t.date.month, t.date.day);

    final nets = <DateTime, double>{};
    for (final t in list) {
      final d = dayOf(t);
      nets[d] = (nets[d] ?? 0) + (t.isIncome ? t.amount : -t.amount);
    }

    final out = <Widget>[];
    DateTime? current;
    for (final t in list) {
      final d = dayOf(t);
      if (current == null || d != current) {
        current = d;
        out.add(_dayHeader(d, nets[d]!));
      }
      out.add(_transactionRow(t));
    }
    return out;
  }

  Widget _monthSwitcher({bool glass = true}) {
    final now = DateTime.now();
    final atCurrent =
        _selectedTransactionMonth.year == now.year &&
        _selectedTransactionMonth.month == now.month;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: glass ? glassRowDecoration(context, 26) : null,
      child: Row(
        children: [
          IconButton(
            onPressed: () => _changeTransactionMonth(-1),
            icon: const Icon(Icons.chevron_left),
            tooltip: 'Previous month',
          ),
          Expanded(
            child: Center(
              child: Text(
                _transactionMonthLabel(),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: atCurrent ? null : () => _changeTransactionMonth(1),
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next month',
          ),
        ],
      ),
    );
  }

  Widget _typeSegmented() {
    const options = ['All', 'Income', 'Expense'];
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: glassRowDecoration(context, 22),
      child: Row(
        children: [
          for (final o in options)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => transactionFilter = o),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: transactionFilter == o
                        ? accent.withValues(alpha: isDark ? 0.45 : 0.92)
                        : Colors.transparent,
                    border: Border.all(
                      color: transactionFilter == o
                          ? accent.withValues(alpha: 0.4)
                          : Colors.transparent,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      o,
                      style: TextStyle(
                        fontWeight: transactionFilter == o
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: transactionFilter == o
                            ? Colors.white
                            : mutedOf(context, 0.7),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _summaryTile(
    String label,
    double value,
    Color color,
    IconData icon, {
    bool sign = false,
    Color? valueColor,
  }) {
    return GlassCard(
      blur: false,
      padding: const EdgeInsets.all(12),
      borderRadius: BorderRadius.circular(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassCircle(
            size: 32,
            glow: color,
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(height: 10),
          Text(label, style: TextStyle(fontSize: 12, color: mutedOf(context))),
          const SizedBox(height: 2),
          FittedAmountText(
            _money(value, sign: sign),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: valueColor,
            ),
            alignment: Alignment.centerLeft,
          ),
        ],
      ),
    );
  }

  Widget _monthSummary() {
    final (income, spent) = _statsFor(_selectedTransactionMonth);
    final net = income - spent;
    return Row(
      children: [
        Expanded(
          child: _summaryTile(
            'Income',
            income,
            FTColors.income,
            Icons.arrow_downward,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _summaryTile(
            'Spent',
            spent,
            FTColors.expense,
            Icons.arrow_upward,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _summaryTile(
            'Net',
            net,
            FTColors.info,
            Icons.account_balance_wallet_outlined,
            sign: true,
            valueColor: net < 0 ? FTColors.warn : null,
          ),
        ),
      ],
    );
  }

  Widget _searchRow() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            onChanged: (value) {
              _searchDebounce?.cancel();
              _searchDebounce = Timer(const Duration(milliseconds: 300), () {
                if (!mounted) return;
                setState(() => searchQuery = value);
              });
            },
            decoration: InputDecoration(
              hintText: 'Search transactions...',
              prefixIcon: Icon(Icons.search, color: mutedOf(context)),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: () => ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Scan receipts is coming soon')),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: glassRowDecoration(context, 18),
                child: Icon(
                  Icons.document_scanner_outlined,
                  color: mutedOf(context, 0.75),
                ),
              ),
              Positioned(top: -6, right: -6, child: soonBadge(context)),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _transactionSection({required bool full}) {
    final unsorted = full
        ? filteredTransactions.where((t) {
            return t.date.year == _selectedTransactionMonth.year &&
                t.date.month == _selectedTransactionMonth.month;
          }).toList()
        : filteredTransactions;
    final display = sortedByDate(unsorted);

    return [
      if (full) ...[
        tabHeader(context, 'History', 'Transactions'),
        _monthSwitcher(),
        const SizedBox(height: 12),
        _monthSummary(),
        const SizedBox(height: 14),
        _typeSegmented(),
        const SizedBox(height: 12),
        _searchRow(),
        const SizedBox(height: 16),
      ] else ...[
        sectionTitle(
          'Recent Transactions',
          trailing: TextButton(
            onPressed: () => _selectTab(1),
            child: const Text('See all'),
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (display.isEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: glassRowDecoration(context, 18),
          child: Center(
            child: Text(
              full
                  ? 'No transactions in ${_transactionMonthLabel()}'
                  : 'No transactions yet',
              style: TextStyle(color: mutedOf(context, 0.55)),
            ),
          ),
        )
      else if (full)
        ..._groupedRows(display)
      else
        ...display.take(5).map(_transactionRow),
    ];
  }

  Widget _billsToWatchCard() {
    final upcoming = bills.where((b) => !b.isPaid).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Bills to watch',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _selectTab(2),
                child: const Text('View all'),
              ),
            ],
          ),
          if (upcoming.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No upcoming bills',
                style: TextStyle(color: mutedOf(context, 0.6)),
              ),
            )
          else
            ...upcoming.take(3).map(
              (bill) => ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () async {
                  final updatedBill = await Navigator.push<Bill>(
                    context,
                    MaterialPageRoute(
                      builder: (context) => BillDetailsScreen(bill: bill),
                    ),
                  );
                  if (!mounted || updatedBill == null) return;
                  final idx = bills.indexOf(bill);
                  if (idx == -1) return;
                  setState(() => bills[idx] = updatedBill);
                  await saveBills();
                  unawaited(
                    SyncService.instance.upsertRecord(
                      table: 'bills',
                      clientId: updatedBill.clientId,
                      payload: _billToSyncMap(updatedBill),
                    ),
                  );
                },
                leading: vendorTile(bill, size: 42),
                title: Text(
                  bill.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${bill.vendor.isEmpty ? '' : '${bill.vendor} • '}${billDueLabel(bill)}',
                      style: TextStyle(color: mutedOf(context, 0.55)),
                    ),
                    const SizedBox(height: 4),
                    billStatusPill(context, bill),
                  ],
                ),
                trailing: Text(
                  inr(bill.amount, fractionDigits: 0),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _homeTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 140),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tabHeader(
            context,
            'This Month',
            'Cashflow',
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: glassRowDecoration(context, 20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    monthYearLabel(DateTime.now()),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: mutedOf(context, 0.55),
                  ),
                ],
              ),
            ),
          ),
          _liquidHero(),
          const SizedBox(height: 24),
          _overviewSection(),
          const SizedBox(height: 24),
          _spendingSection(),
          const SizedBox(height: 24),
          _billsToWatchCard(),
          const SizedBox(height: 24),
          ..._transactionSection(full: false),
        ],
      ),
    );
  }

  Widget _reportStat(String label, double amount, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11, color: color)),
                const SizedBox(height: 2),
                FittedAmountText(
                  inr(amount),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  alignment: Alignment.centerLeft,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _reportsTab() {
    final categories = allExpenseCategories;
    final monthTx = transactions.where((t) {
      return t.date.year == _selectedTransactionMonth.year &&
          t.date.month == _selectedTransactionMonth.month;
    }).toList();
    final (income, expenses) = _statsFor(_selectedTransactionMonth);
    final net = income - expenses;
    final amounts = <String, double>{
      for (final c in categories)
        c: monthTx
            .where((t) => !t.isIncome && t.category == c)
            .fold<double>(0, (sum, t) => sum + t.amount),
    };
    final totalExp = amounts.values.fold<double>(0, (sum, v) => sum + v);
    final maxBar = [income, expenses, 1.0].reduce((a, b) => a > b ? a : b);
    final interval = maxBar / 4 > 0 ? maxBar / 4 : 1.0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 140),
      children: [
        tabHeader(context, 'Insights', 'Reports'),
        GlassCard(
          padding: const EdgeInsets.all(20),
          borderRadius: BorderRadius.circular(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Selected Month',
                style: TextStyle(fontSize: 13, color: mutedOf(context, 0.55)),
              ),
              const SizedBox(height: 4),
              const Text(
                'Financial Summary',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              _monthSwitcher(glass: false),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _reportStat(
                      'Income',
                      income,
                      FTColors.income,
                      Icons.arrow_downward_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _reportStat(
                      'Expenses',
                      expenses,
                      FTColors.expense,
                      Icons.arrow_upward_rounded,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _reportStat(
                'Net',
                net,
                net >= 0 ? FTColors.income : FTColors.expense,
                net >= 0
                    ? Icons.account_balance_wallet_outlined
                    : Icons.warning_amber_rounded,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        GlassCard(
          padding: const EdgeInsets.all(20),
          borderRadius: BorderRadius.circular(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Spending by Category',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                totalExp == 0
                    ? 'No expenses recorded this month'
                    : 'Where your money is going',
                style: TextStyle(fontSize: 12, color: mutedOf(context, 0.55)),
              ),
              const SizedBox(height: 18),
              if (totalExp == 0)
                SizedBox(
                  height: 160,
                  child: Center(
                    child: Text(
                      'Add some expenses to see your chart.',
                      style: TextStyle(color: mutedOf(context, 0.55)),
                    ),
                  ),
                )
              else
                SizedBox(
                  height: 200,
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: PieChart(
                          PieChartData(
                            centerSpaceRadius: 42,
                            sectionsSpace: 3,
                            sections: [
                              for (final c in categories)
                                if (amounts[c]! > 0)
                                  PieChartSectionData(
                                    value: amounts[c]!,
                                    title: '',
                                    radius: 36,
                                    color: categoryTint(c),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 4,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final c in categories)
                              if (amounts[c]! > 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 9,
                                        height: 9,
                                        decoration: BoxDecoration(
                                          color: categoryTint(c),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          c,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                      Text(
                                        inr(amounts[c]!, fractionDigits: 0),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        GlassCard(
          padding: const EdgeInsets.all(20),
          borderRadius: BorderRadius.circular(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Income vs Expenses',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                _transactionMonthLabel(),
                style: TextStyle(fontSize: 12, color: mutedOf(context, 0.55)),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 200,
                child: BarChart(
                  BarChartData(
                    maxY: maxBar * 1.25,
                    minY: 0,
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: interval,
                      getDrawingHorizontalLine: (_) => FlLine(
                        color: mutedOf(context, 0.12),
                        strokeWidth: 1,
                      ),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (value, meta) => Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              value == 0 ? 'Income' : 'Expenses',
                              style: TextStyle(
                                fontSize: 11,
                                color: mutedOf(context, 0.7),
                              ),
                            ),
                          ),
                        ),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 44,
                          interval: interval,
                          getTitlesWidget: (value, meta) => Text(
                            '₹${value.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontSize: 9,
                              color: mutedOf(context, 0.5),
                            ),
                          ),
                        ),
                      ),
                    ),
                    barGroups: [
                      BarChartGroupData(
                        x: 0,
                        barRods: [
                          BarChartRodData(
                            toY: income,
                            width: 34,
                            borderRadius: BorderRadius.circular(8),
                            color: FTColors.income,
                          ),
                        ],
                      ),
                      BarChartGroupData(
                        x: 1,
                        barRods: [
                          BarChartRodData(
                            toY: expenses,
                            width: 34,
                            borderRadius: BorderRadius.circular(8),
                            color: FTColors.expense,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        GlassCard(
          padding: const EdgeInsets.all(20),
          borderRadius: BorderRadius.circular(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Category Breakdown',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              for (final c in categories)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: categoryRow(c, amounts[c]!, totalExp),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _categoryRow(String category) {
    final tint = categoryTint(category);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          GlassCircle(
            size: 40,
            glow: tint,
            child: Icon(categoryIcon(category), color: tint, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              category,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            icon: Icon(Icons.delete_outline, color: mutedOf(context, 0.55)),
            onPressed: () async {
              setState(() => customExpenseCategories.remove(category));
              await saveCustomCategories();
            },
          ),
        ],
      ),
    );
  }

  Widget _addCategoryButton() {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: () async {
            final name = await showDialog<String>(
              context: context,
              builder: (_) => const _AddCategoryDialog(),
            );
            if (!mounted || name == null || name.trim().isEmpty) return;
            final trimmed = name.trim();
            if (allExpenseCategories.contains(trimmed)) return;
            setState(() => customExpenseCategories.add(trimmed));
            await saveCustomCategories();
          },
          icon: const Icon(Icons.add),
          label: const Text('Add Category'),
        ),
      ),
    );
  }

  String? _memberSinceLabel(User? user) {
    final raw = user?.createdAt;
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    return monthYearLabel(parsed);
  }

  Widget _accountSection() {
    final auth = AuthService.instance;
    return ValueListenableBuilder<User?>(
      valueListenable: auth.currentUser,
      builder: (context, user, _) {
        if (user != null) {
          return AccountProfileCard(
            email: user.email,
            fullName: _profileFullName ?? auth.googleDisplayName,
            avatarUrl: _profileAvatarUrl ?? auth.googlePhotoUrl,
            provider: auth.primaryProvider,
            onTap: () {
              Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => AccountProfileDetailsScreen(
                    email: user.email,
                    fullName: _profileFullName ?? auth.googleDisplayName,
                    avatarUrl: _profileAvatarUrl ?? auth.googlePhotoUrl,
                    memberSince: _memberSinceLabel(user),
                  ),
                ),
              ).then((_) {
                if (mounted) _loadProfileSummary();
              });
            },
          );
        }

        final accent = Theme.of(context).colorScheme.primary;
        return GlassCard(
          blur: false,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              GlassCircle(
                size: 44,
                glow: accent,
                child: Icon(Icons.person_outline, color: accent, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Local / Guest Mode',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Sign in to back up and sync across devices',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: mutedOf(context, 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: () {
                  Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LoginScreen(showCloseButton: true),
                    ),
                  );
                },
                child: const Text('Sign In'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _accentColorSection() {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: finTrackThemeMode,
      builder: (context, selectedMode, _) {
        return ValueListenableBuilder<Color>(
          valueListenable: finTrackAccentColor,
          builder: (context, selectedColor, _) {
            final textColor = Theme.of(context).colorScheme.onSurface;
            final modes = [ThemeMode.dark, ThemeMode.light, ThemeMode.system];

            return GlassCard(
              blur: false,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Personalise your space',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Choose how FinTrack looks and feels.',
                    style: TextStyle(
                      fontSize: 12,
                      color: textColor.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'THEME MODE',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.3,
                      fontWeight: FontWeight.w700,
                      color: textColor.withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: modes.map((mode) {
                      final selected = selectedMode == mode;
                      final label = switch (mode) {
                        ThemeMode.dark => 'Dark',
                        ThemeMode.light => 'Light',
                        ThemeMode.system => 'System',
                      };
                      final icon = switch (mode) {
                        ThemeMode.dark => Icons.dark_mode_rounded,
                        ThemeMode.light => Icons.light_mode_rounded,
                        ThemeMode.system => Icons.settings_brightness_rounded,
                      };
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 7),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () async {
                              finTrackThemeMode.value = mode;
                              final prefs =
                                  await SharedPreferences.getInstance();
                              await prefs.setString(
                                'app_theme_mode',
                                mode.name,
                              );
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 4,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? selectedColor.withValues(alpha: 0.2)
                                    : mutedOf(context, 0.05),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selected
                                      ? selectedColor
                                      : mutedOf(context, 0.14),
                                  width: selected ? 1.5 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    icon,
                                    size: 22,
                                    color: selected
                                        ? selectedColor
                                        : textColor.withValues(alpha: 0.65),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: selected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: textColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'ACCENT COLOUR',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.3,
                      fontWeight: FontWeight.w700,
                      color: textColor.withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 18,
                    runSpacing: 16,
                    children: finTrackAccentOptions.entries.map((entry) {
                      final selected = selectedColor == entry.value;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () async {
                          finTrackAccentColor.value = entry.value;
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setString('app_accent_color', entry.key);
                        },
                        child: SizedBox(
                          width: 62,
                          child: Column(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: selected ? 48 : 42,
                                height: selected ? 48 : 42,
                                decoration: BoxDecoration(
                                  color: entry.value,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selected
                                        ? Colors.white
                                        : Colors.transparent,
                                    width: 2.5,
                                  ),
                                  boxShadow: selected
                                      ? [
                                          BoxShadow(
                                            color: entry.value.withValues(
                                              alpha: 0.4,
                                            ),
                                            blurRadius: 14,
                                            spreadRadius: 1,
                                          ),
                                        ]
                                      : const [],
                                ),
                                child: selected
                                    ? const Icon(
                                        Icons.check_rounded,
                                        color: Colors.white,
                                        size: 24,
                                      )
                                    : null,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                entry.key,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: selected
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  color: textColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _roadmapSection() {
    return Column(
      children: [
        roadmapCard(
          context,
          Icons.document_scanner_outlined,
          'Scan receipts and invoices',
          'OCR reads amounts and dates for you.',
          const Color(0xFFFB923C),
        ),
        roadmapCard(
          context,
          Icons.auto_awesome_outlined,
          'AI financial assistant',
          'Ask questions about your own money.',
          const Color(0xFFF472B6),
        ),
      ],
    );
  }

  Widget _settingsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 140),
      children: [
        tabHeader(context, 'Make it yours', 'Settings'),
        sectionTitle('Account'),
        const SizedBox(height: 10),
        _accountSection(),
        const SizedBox(height: 24),
        sectionTitle('Categories'),
        const SizedBox(height: 4),
        Text(
          'Add your own expense categories.',
          style: TextStyle(fontSize: 13, color: mutedOf(context, 0.55)),
        ),
        const SizedBox(height: 12),
        GlassCard(
          blur: false,
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              for (final c in customExpenseCategories) _categoryRow(c),
              _addCategoryButton(),
            ],
          ),
        ),
        const SizedBox(height: 24),
        sectionTitle('Appearance'),
        const SizedBox(height: 12),
        _accentColorSection(),
        const SizedBox(height: 24),
        sectionTitle('Coming soon'),
        const SizedBox(height: 12),
        _roadmapSection(),
      ],
    );
  }

  Widget _tabBody() {
    switch (tabIndex) {
      case 0:
        return _homeTab();
      case 1:
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 140),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _transactionSection(full: true),
          ),
        );
      case 2:
        return BillsScreen(
          bills: bills,
          invoices: invoices,
          onBillsChanged: saveBills,
          onBillSaved: (bill) async {
            await SyncService.instance.upsertRecord(
              table: 'bills',
              clientId: bill.clientId,
              payload: _billToSyncMap(bill),
            );
          },
          onBillDeleted: (bill) async {
            await SyncService.instance.deleteRecord(
              table: 'bills',
              clientId: bill.clientId,
            );
          },
          onInvoiceAdded: addInvoice,
          onInvoicesChanged: saveInvoices,
          onInvoiceSaved: (invoice) async {
            await SyncService.instance.upsertRecord(
              table: 'invoices',
              clientId: invoice.clientId,
              payload: _invoiceToSyncMap(invoice),
            );
          },
          onInvoiceDeleted: (invoice) async {
            await SyncService.instance.deleteRecord(
              table: 'invoices',
              clientId: invoice.clientId,
            );
          },
          embedded: true,
        );
      case 3:
        return _reportsTab();
      default:
        return _settingsTab();
    }
  }

  Widget _animatedBody() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, anim) {
        final dx = _tabDir * 0.04;
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(dx, 0),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(key: ValueKey(tabIndex), child: _tabBody()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return AuroraScaffold(
      extendBody: true,
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                'assets/icon/fintrack_logo.png',
                width: 30,
                height: 30,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Icon(
                  Icons.account_balance_wallet_rounded,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'FinTrack',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () => _selectTab(4),
            icon: Icon(
              tabIndex == 4
                  ? Icons.settings_rounded
                  : Icons.settings_outlined,
              color: tabIndex == 4 ? accent : onSurface,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: _animatedBody(),
      bottomNavigationBar: GlassNavBar(
        index: tabIndex,
        onChanged: _selectTab,
        onAddPressed: _openAddSheet,
      ),
    );
  }
}

class BillsScreen extends StatefulWidget {
  final List<Bill> bills;
  final List<Invoice> invoices;
  final Future<void> Function() onBillsChanged;
  final Future<void> Function(Bill bill)? onBillSaved;
  final Future<void> Function(Bill bill)? onBillDeleted;
  final Future<void> Function() onInvoiceAdded;
  final Future<void> Function() onInvoicesChanged;
  final Future<void> Function(Invoice invoice)? onInvoiceSaved;
  final Future<void> Function(Invoice invoice)? onInvoiceDeleted;
  final bool embedded;

  const BillsScreen({
    super.key,
    required this.bills,
    required this.invoices,
    required this.onBillsChanged,
    this.onBillSaved,
    this.onBillDeleted,
    required this.onInvoiceAdded,
    required this.onInvoicesChanged,
    this.onInvoiceSaved,
    this.onInvoiceDeleted,
    this.embedded = false,
  });

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  String _section = 'Bills';

  Widget _sectionToggle() {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: glassRowDecoration(context, 22),
      child: Row(
        children: [
          for (final label in const ['Bills', 'Invoices'])
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _section = label),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: _section == label
                        ? accent.withValues(alpha: isDark ? 0.45 : 0.92)
                        : Colors.transparent,
                  ),
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontWeight: _section == label
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _section == label
                            ? Colors.white
                            : mutedOf(context, 0.7),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _billCard(Bill bill) {
    return Opacity(
      opacity: bill.isPaid ? 0.72 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: glassRowDecoration(context, 20),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () async {
              final updated = await Navigator.push<Bill>(
                context,
                MaterialPageRoute(
                  builder: (_) => BillDetailsScreen(bill: bill),
                ),
              );
              if (!mounted || updated == null) return;
              final idx = widget.bills.indexOf(bill);
              if (idx == -1) return;
              setState(() => widget.bills[idx] = updated);
              await widget.onBillsChanged();
              if (widget.onBillSaved != null) {
                unawaited(widget.onBillSaved!(updated));
              }
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
              child: Row(
                children: [
                  vendorTile(bill),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bill.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${bill.vendor.isEmpty ? '' : '${bill.vendor} • '}${billDueLabel(bill)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: mutedOf(context, 0.55),
                          ),
                        ),
                        const SizedBox(height: 6),
                        billStatusPill(context, bill),
                      ],
                    ),
                  ),
                  FittedAmountText(
                    inr(bill.amount, fractionDigits: 0),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert, color: mutedOf(context, 0.75)),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          'Delete',
                          style: TextStyle(color: FTColors.expense),
                        ),
                      ),
                    ],
                    onSelected: (_) async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Delete Bill?'),
                          content: Text('Delete "${bill.name}"?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (!mounted || ok != true) return;
                      final idx = widget.bills.indexOf(bill);
                      if (idx == -1) return;
                      final removed = widget.bills.removeAt(idx);
                      setState(() {});
                      await widget.onBillsChanged();
                      if (widget.onBillDeleted != null) {
                        unawaited(widget.onBillDeleted!(removed));
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _viewInvoice(Invoice invoice) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(invoice.customerName),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Amount: ${inr(invoice.amount)}'),
            const SizedBox(height: 6),
            Text(
              'Issued: ${invoice.issueDate.day}/${invoice.issueDate.month}/${invoice.issueDate.year}',
            ),
            Text(
              'Due: ${invoice.dueDate.day}/${invoice.dueDate.month}/${invoice.dueDate.year}',
            ),
            Text('Status: ${invoice.isPaid ? 'Paid' : 'Pending'}'),
            if (invoice.note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Note: ${invoice.note}'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _editInvoice(Invoice invoice) async {
    final updated = await Navigator.push<Invoice>(
      context,
      MaterialPageRoute(
        builder: (_) => AddInvoiceScreen(existingInvoice: invoice),
      ),
    );
    if (!mounted || updated == null) return;
    final idx = widget.invoices.indexOf(invoice);
    if (idx == -1) return;
    setState(() => widget.invoices[idx] = updated);
    await widget.onInvoicesChanged();
    if (widget.onInvoiceSaved != null) {
      unawaited(widget.onInvoiceSaved!(updated));
    }
  }

  Future<void> _toggleInvoicePaid(Invoice invoice) async {
    final idx = widget.invoices.indexOf(invoice);
    if (idx == -1) return;
    final updated = Invoice(
      id: invoice.id,
      clientId: invoice.clientId,
      customerName: invoice.customerName,
      amount: invoice.amount,
      issueDate: invoice.issueDate,
      dueDate: invoice.dueDate,
      note: invoice.note,
      isPaid: !invoice.isPaid,
    );
    setState(() => widget.invoices[idx] = updated);
    await widget.onInvoicesChanged();
    if (widget.onInvoiceSaved != null) {
      unawaited(widget.onInvoiceSaved!(updated));
    }
  }

  Future<void> _deleteInvoice(Invoice invoice) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Invoice?'),
        content: Text('Delete invoice for "${invoice.customerName}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    final idx = widget.invoices.indexOf(invoice);
    if (idx == -1) return;
    final removed = widget.invoices.removeAt(idx);
    setState(() {});
    await widget.onInvoicesChanged();
    if (widget.onInvoiceDeleted != null) {
      unawaited(widget.onInvoiceDeleted!(removed));
    }
  }

  Widget _invoiceCard(Invoice invoice) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(
      invoice.dueDate.year,
      invoice.dueDate.month,
      invoice.dueDate.day,
    );
    final overdue = !invoice.isPaid && due.isBefore(today);
    final dueToday = !invoice.isPaid && due == today;
    final status = invoice.isPaid
        ? 'Paid'
        : overdue
        ? 'Overdue'
        : dueToday
        ? 'Due Today'
        : 'Pending';
    final statusColor = invoice.isPaid
        ? FTColors.income
        : overdue || dueToday
        ? FTColors.expense
        : FTColors.indigo;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
      decoration: glassRowDecoration(context, 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassCircle(
            size: 44,
            glow: statusColor,
            child: Icon(
              Icons.description_rounded,
              color: statusColor,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  invoice.customerName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Due ${invoice.dueDate.day}/${invoice.dueDate.month}/${invoice.dueDate.year}',
                  style: TextStyle(
                    fontSize: 12,
                    color: mutedOf(context, 0.6),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FittedAmountText(
                inr(invoice.amount),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                ),
                alignment: Alignment.centerRight,
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert_rounded, color: mutedOf(context)),
                onSelected: (action) {
                  switch (action) {
                    case 'view':
                      _viewInvoice(invoice);
                      break;
                    case 'edit':
                      _editInvoice(invoice);
                      break;
                    case 'toggle':
                      _toggleInvoicePaid(invoice);
                      break;
                    case 'delete':
                      _deleteInvoice(invoice);
                      break;
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                    value: 'view',
                    child: ListTile(
                      dense: true,
                      leading: _invoiceActionIcon(
                        ctx,
                        Icons.visibility_outlined,
                      ),
                      title: const Text('View'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      leading: _invoiceActionIcon(ctx, Icons.edit_outlined),
                      title: const Text('Edit'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'toggle',
                    child: ListTile(
                      dense: true,
                      leading: _invoiceActionIcon(
                        ctx,
                        invoice.isPaid
                            ? Icons.undo_rounded
                            : Icons.check_circle_outline,
                      ),
                      title: Text(
                        invoice.isPaid ? 'Mark Unpaid' : 'Mark Paid',
                      ),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      dense: true,
                      leading: _invoiceActionIcon(
                        ctx,
                        Icons.delete_outline,
                        destructive: true,
                      ),
                      title: const Text('Delete'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _invoiceSummary() {
    final total = widget.invoices.fold<double>(0, (s, i) => s + i.amount);
    final paid = widget.invoices
        .where((i) => i.isPaid)
        .fold<double>(0, (s, i) => s + i.amount);
    final unpaid = total - paid;

    Widget stat(String label, double value, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: mutedOf(context), fontSize: 11),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              inr(value),
              style: TextStyle(
                color: color,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    return GlassCard(
      padding: const EdgeInsets.all(16),
      borderRadius: BorderRadius.circular(22),
      child: Row(
        children: [
          stat('TOTAL', total, Theme.of(context).colorScheme.onSurface),
          const SizedBox(width: 8),
          stat('PAID', paid, FTColors.income),
          const SizedBox(width: 8),
          stat('UNPAID', unpaid, FTColors.expense),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sortedBills = [...widget.bills]
      ..sort((a, b) {
        if (a.isPaid != b.isPaid) return a.isPaid ? 1 : -1;
        return a.dueDate.compareTo(b.dueDate);
      });

    final content = ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 140),
      children: [
        tabHeader(context, 'Track dues', 'Bills & Invoices'),
        _sectionToggle(),
        const SizedBox(height: 18),
        if (_section == 'Bills') ...[
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Your Bills',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              FilledButton.icon(
                onPressed: () async {
                  final bill = await Navigator.push<Bill>(
                    context,
                    MaterialPageRoute(builder: (_) => const AddBillScreen()),
                  );
                  if (!mounted || bill == null) return;
                  setState(() => widget.bills.insert(0, bill));
                  await widget.onBillsChanged();
                  if (widget.onBillSaved != null) {
                    unawaited(widget.onBillSaved!(bill));
                  }
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (sortedBills.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: glassRowDecoration(context, 20),
              child: Center(
                child: Text(
                  'No bills added yet.',
                  style: TextStyle(color: mutedOf(context, 0.55)),
                ),
              ),
            )
          else
            ...sortedBills.map(_billCard),
        ] else ...[
          _invoiceSummary(),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Invoices',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              FilledButton.icon(
                onPressed: () async => widget.onInvoiceAdded(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (widget.invoices.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: glassRowDecoration(context, 20),
              child: Center(
                child: Text(
                  'No invoices yet. Create one to track payments.',
                  style: TextStyle(color: mutedOf(context, 0.55)),
                ),
              ),
            )
          else
            ...widget.invoices.map(_invoiceCard),
        ],
      ],
    );

    if (widget.embedded) return content;
    return AuroraScaffold(
      appBar: AppBar(title: const Text('Bills & Invoices')),
      body: content,
    );
  }
}

class BillDetailsScreen extends StatelessWidget {
  final Bill bill;

  const BillDetailsScreen({super.key, required this.bill});

  Widget _detailRow(BuildContext context, String label, Widget value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: mutedOf(context, 0.65), fontSize: 15),
            ),
          ),
          Expanded(child: value),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuroraScaffold(
      appBar: AppBar(title: const Text('Bill Details')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              vendorTile(bill, size: 58),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bill.name,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    billStatusPill(context, bill),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          GlassCard(
            child: Column(
              children: [
                _detailRow(
                  context,
                  'Amount',
                  FittedAmountText(
                    inr(bill.amount),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    alignment: Alignment.centerRight,
                  ),
                ),
                _detailRow(
                  context,
                  'Vendor',
                  Text(
                    bill.vendor.isEmpty ? 'Not specified' : bill.vendor,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _detailRow(
                  context,
                  'Due Date',
                  Text(
                    '${bill.dueDate.day}/${bill.dueDate.month}/${bill.dueDate.year}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _detailRow(
                  context,
                  'Status',
                  Text(
                    getBillStatus(bill),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              onPressed: () async {
                final updated = await Navigator.push<Bill>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AddBillScreen(existingBill: bill),
                  ),
                );
                if (updated != null && context.mounted) {
                  Navigator.pop(context, updated);
                }
              },
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit Bill'),
            ),
          ),
          const SizedBox(height: 12),
          if (!bill.isPaid)
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: () =>
                    Navigator.pop(context, bill.copyWith(isPaid: true)),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Mark as Paid'),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: FTColors.income.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                children: [
                  Icon(Icons.check_circle, color: FTColors.income),
                  SizedBox(width: 10),
                  Text(
                    'This bill is already paid',
                    style: TextStyle(
                      color: FTColors.income,
                      fontWeight: FontWeight.bold,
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

class AddBillScreen extends StatefulWidget {
  final Bill? existingBill;

  const AddBillScreen({super.key, this.existingBill});

  @override
  State<AddBillScreen> createState() => _AddBillScreenState();
}

class _AddBillScreenState extends State<AddBillScreen> {
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  final _vendorController = TextEditingController();

  DateTime _dueDate = DateTime.now().add(const Duration(days: 7));
  bool _isPaid = false;

  @override
  void initState() {
    super.initState();
    final bill = widget.existingBill;
    if (bill != null) {
      _nameController.text = bill.name;
      _amountController.text = bill.amount.toString();
      _vendorController.text = bill.vendor;
      _dueDate = bill.dueDate;
      _isPaid = bill.isPaid;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _vendorController.dispose();
    super.dispose();
  }

  Future<void> _selectDueDate() async {
    final earliest = DateTime(2020);
    final latest = DateTime(2100);
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: _dueDate.isBefore(earliest) ? _dueDate : earliest,
      lastDate: _dueDate.isAfter(latest) ? _dueDate : latest,
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
    }
  }

  void _saveBill() {
    final name = _nameController.text.trim();
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    final vendor = _vendorController.text.trim();
    if (name.isEmpty || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a bill name and valid amount')),
      );
      return;
    }
    Navigator.pop(
      context,
      Bill(
        clientId: widget.existingBill?.clientId,
        name: name,
        amount: amount,
        dueDate: _dueDate,
        vendor: vendor,
        isPaid: _isPaid,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuroraScaffold(
      appBar: AppBar(
        title: Text(widget.existingBill == null ? 'Add Bill' : 'Edit Bill'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: 'Bill Name',
              hintText: 'e.g. Electricity',
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Amount',
              prefixText: '₹ ',
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _vendorController,
            decoration: const InputDecoration(
              labelText: 'Vendor',
              hintText: 'e.g. CESC',
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Due Date'),
            subtitle: Text(
              '${_dueDate.day}/${_dueDate.month}/${_dueDate.year}',
            ),
            trailing: OutlinedButton(
              onPressed: _selectDueDate,
              child: const Text('Change'),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Paid'),
            value: _isPaid,
            onChanged: (value) => setState(() => _isPaid = value),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: _saveBill,
              child: Text(
                widget.existingBill == null ? 'Save Bill' : 'Save Changes',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AddTransactionScreen extends StatefulWidget {
  final List<String> expenseCategories;
  final Transaction? existingTransaction;

  const AddTransactionScreen({
    super.key,
    required this.expenseCategories,
    this.existingTransaction,
  });

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  static const _incomeCategories = ['Salary', 'Other Income'];

  bool isIncome = false;
  late String category;
  final amountController = TextEditingController();
  final noteController = TextEditingController();
  String? _receiptPath;
  String? _receiptData;
  DateTime _transactionDate = DateTime.now();

  bool get _isEditing => widget.existingTransaction != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTransaction;
    if (existing != null) {
      isIncome = existing.isIncome;
      category = existing.category;
      amountController.text =
          existing.amount == existing.amount.roundToDouble()
          ? existing.amount.toStringAsFixed(0)
          : existing.amount.toStringAsFixed(2);
      noteController.text = existing.note;
      _receiptPath = existing.receiptPath;
      _receiptData = existing.receiptData;
      _transactionDate = existing.date;
    } else {
      category = widget.expenseCategories.isNotEmpty
          ? widget.expenseCategories.first
          : 'Food';
    }
  }

  @override
  void dispose() {
    amountController.dispose();
    noteController.dispose();
    super.dispose();
  }

  Future<void> _selectTransactionDate() async {
    final now = DateTime.now();
    final earliest = DateTime(2000);
    final picked = await showDatePicker(
      context: context,
      initialDate: _transactionDate.isAfter(now) ? now : _transactionDate,
      firstDate:
          _transactionDate.isBefore(earliest) ? _transactionDate : earliest,
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() => _transactionDate = picked);
    }
  }

  Future<void> _pickReceipt() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
      maxWidth: 1600,
    );
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _receiptPath = picked.path;
        _receiptData = base64Encode(bytes);
      });
    }
  }

  void _saveTransaction(String selectedCategory) {
    final amount = double.tryParse(amountController.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid amount')),
      );
      return;
    }
    Navigator.pop(
      context,
      Transaction(
        clientId: widget.existingTransaction?.clientId,
        isIncome: isIncome,
        amount: amount,
        category: selectedCategory,
        note: noteController.text.trim(),
        date: _transactionDate,
        receiptPath: _receiptPath,
        receiptData: _receiptData,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final baseCategories = isIncome
        ? _incomeCategories
        : (widget.expenseCategories.isNotEmpty
              ? widget.expenseCategories
              : const ['Food']);
    final existing = widget.existingTransaction;
    final categories =
        (existing != null &&
            existing.isIncome == isIncome &&
            !baseCategories.contains(existing.category))
        ? [...baseCategories, existing.category]
        : baseCategories;
    final safeCategory = categories.contains(category)
        ? category
        : categories.first;
    final hasReceipt =
        (_receiptPath != null && _receiptPath!.isNotEmpty) ||
        (_receiptData != null && _receiptData!.isNotEmpty);

    return AuroraScaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Transaction' : 'Add Transaction'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Transaction Type',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Expense'),
                    selected: !isIncome,
                    onSelected: (_) => setState(() {
                      isIncome = false;
                      category = widget.expenseCategories.isNotEmpty
                          ? widget.expenseCategories.first
                          : 'Food';
                    }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Income'),
                    selected: isIncome,
                    onSelected: (_) => setState(() {
                      isIncome = true;
                      category = _incomeCategories.first;
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            const Text(
              'Amount',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                prefixText: '₹ ',
                hintText: 'Enter amount',
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'Category',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: ValueKey(isIncome),
              initialValue: safeCategory,
              items: categories
                  .map(
                    (item) => DropdownMenuItem(value: item, child: Text(item)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => category = value);
              },
            ),
            const SizedBox(height: 22),
            const Text(
              'Note',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteController,
              decoration: const InputDecoration(hintText: 'Optional note'),
            ),
            const SizedBox(height: 22),
            const Text(
              'Date',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: Theme.of(context).colorScheme.outline),
              ),
              title: Text(
                '${_transactionDate.day}/${_transactionDate.month}/${_transactionDate.year}',
              ),
              leading: const Icon(Icons.calendar_today_outlined),
              trailing: OutlinedButton(
                onPressed: _selectTransactionDate,
                child: const Text('Change'),
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'Receipt',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: _pickReceipt,
                  icon: const Icon(Icons.receipt_long),
                  label: Text(hasReceipt ? 'Replace Receipt' : 'Attach Receipt'),
                ),
                if (hasReceipt) ...[
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle,
                        color: FTColors.income,
                        size: 20,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Attached',
                        style: TextStyle(color: FTColors.income),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _receiptPath = null;
                      _receiptData = null;
                    }),
                    style: TextButton.styleFrom(
                      foregroundColor: FTColors.expense,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Remove'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: () => _saveTransaction(safeCategory),
                child: Text(
                  _isEditing ? 'Save Changes' : 'Save Transaction',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
