import 'app_theme.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';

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
  final prefs = await SharedPreferences.getInstance();
  final savedTheme = prefs.getString('app_theme_mode') ?? 'dark';
  final savedAccent = prefs.getString('app_accent_color') ?? 'Purple';
  finTrackAccentColor.value =
      finTrackAccentOptions[savedAccent] ?? finTrackAccentOptions['Purple']!;

  finTrackThemeMode.value = ThemeMode.values.firstWhere(
    (mode) => mode.name == savedTheme,
    orElse: () => ThemeMode.dark,
  );
  await NotificationService.initialize();
  await NotificationService.requestPermission();
  runApp(const FinTrackApp());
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
              home: const HomeScreen(),
            );
          },
        );
      },
    );
  }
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

Widget billStatusPill(Bill bill) {
  final color = billStatusColor(bill);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.30)),
    ),
    child: Text(
      getBillStatus(bill),
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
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
  if (logoAsset != null) {
    final filled = _filledLogos.any(logoAsset.contains);
    glyph = Padding(
      padding: EdgeInsets.all(filled ? size * 0.04 : size * 0.17),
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
  return GlassCircle(size: size, glow: color, child: glyph);
}

List<Transaction> sortedByDate(List<Transaction> list) {
  final order = {for (var i = 0; i < list.length; i++) list[i]: i};
  return [...list]..sort((a, b) {
    final c = b.date.compareTo(a.date);
    return c != 0 ? c : order[a]!.compareTo(order[b]!);
  });
}

Widget tabHeader(String eyebrow, String title, {Widget? trailing}) {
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
                style: const TextStyle(fontSize: 14, color: Colors.white54),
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

Widget soonBadge() {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      color: FTColors.indigo.withValues(alpha: 0.18),
      border: Border.all(color: FTColors.indigo.withValues(alpha: 0.45)),
    ),
    child: const Text(
      'Soon',
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: Color(0xFFC4B5FD),
      ),
    ),
  );
}

Widget roadmapCard(IconData icon, String title, String text, Color color) {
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
                    soonBadge(),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: const TextStyle(fontSize: 12.5, color: Colors.white54),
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
  if (t.isIncome) return iconTile(Icons.arrow_downward, FTColors.income);
  return iconTile(categoryIcon(t.category), categoryTint(t.category));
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
            const SizedBox(width: 24),
            Expanded(
              child: Text(
                category,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '₹${amount.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Stack(
            children: [
              Container(height: 6, color: Colors.white.withValues(alpha: 0.08)),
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

Widget comingSoonTab(
  IconData icon,
  String title,
  String text,
  List<String> items,
) {
  return ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 170),
    children: [
      GlassCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            iconTile(icon, FTColors.violet),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60),
            ),
            const SizedBox(height: 18),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    const Icon(Icons.circle, size: 6, color: Colors.white38),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            const Text(
              'Coming soon',
              style: TextStyle(
                color: FTColors.violet,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ],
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
  final String name;
  final double amount;
  final DateTime dueDate;
  final String vendor;
  final bool isPaid;

  Bill({
    required this.name,
    required this.amount,
    required this.dueDate,
    required this.vendor,
    this.isPaid = false,
  });

  Bill copyWith({
    String? name,
    double? amount,
    DateTime? dueDate,
    String? vendor,
    bool? isPaid,
  }) {
    return Bill(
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
  final String customerName;
  final double amount;
  final DateTime issueDate;
  final DateTime dueDate;
  final String note;
  final bool isPaid;

  Invoice({
    required this.id,
    required this.customerName,
    required this.amount,
    required this.issueDate,
    required this.dueDate,
    required this.note,
    required this.isPaid,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'customerName': customerName,
    'amount': amount,
    'issueDate': issueDate.toIso8601String(),
    'dueDate': dueDate.toIso8601String(),
    'note': note,
    'isPaid': isPaid,
  };

  factory Invoice.fromJson(Map<String, dynamic> json) {
    return Invoice(
      id: json['id'] as String,
      customerName: json['customerName'] as String,
      amount: (json['amount'] as num).toDouble(),
      issueDate: DateTime.parse(json['issueDate'] as String),
      dueDate: DateTime.parse(json['dueDate'] as String),
      note: json['note'] as String? ?? '',
      isPaid: json['isPaid'] as bool? ?? false,
    );
  }
}

Widget _invoiceActionIcon(IconData icon, {bool destructive = false}) {
  final color = destructive ? FTColors.expense : FTColors.indigo;
  return Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: 0.22)),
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
    final picked = await showDatePicker(
      context: context,
      initialDate: due ? dueDate : issueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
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
    const accent = Color(0xFF9560FF);
    const surface = Color(0xFF191525);
    const border = Color(0x338F63FF);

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
        fillColor: surface.withValues(alpha: 0.82),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 19,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: accent, width: 1.5),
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
                    color: accent.withValues(alpha: 0.16),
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
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${date.day.toString().padLeft(2, '0')}/'
                        '${date.month.toString().padLeft(2, '0')}/${date.year}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.edit_calendar_outlined, color: accent),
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
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: 0.19),
                  surface.withValues(alpha: 0.72),
                ],
              ),
              border: Border.all(color: border),
            ),
            child: const Row(
              children: [
                Icon(Icons.receipt_long_rounded, color: accent, size: 30),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Invoice details',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Keep customer and payment details together.',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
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
          const Text(
            'INVOICE DATES',
            style: TextStyle(
              color: Colors.white60,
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
                    color: (isPaid ? const Color(0xFF36D6A0) : accent)
                        .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    isPaid
                        ? Icons.check_circle_outline_rounded
                        : Icons.pending_outlined,
                    color: isPaid ? const Color(0xFF36D6A0) : accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Payment status',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isPaid ? 'This invoice is paid' : 'Payment is pending',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: isPaid,
                  activeThumbColor: Colors.white,
                  activeTrackColor: const Color(0xFF36D6A0),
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
                gradient: const LinearGradient(
                  colors: [Color(0xFFAA73FF), Color(0xFF7950E8)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.25),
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
  final bool isIncome;
  final double amount;
  final String category;
  final String note;
  final DateTime date;
  final String? receiptPath; // original path
  final String? receiptData; // base64 image data for persistence

  Transaction({
    required this.isIncome,
    required this.amount,
    required this.category,
    required this.note,
    required this.date,
    this.receiptPath,
    this.receiptData,
  });
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<String> customExpenseCategories = [];
  List<Invoice> invoices = [];

  List<String> get allExpenseCategories => [
    'Food',
    'Transport',
    'Lifestyle',
    'Bills',
    ...customExpenseCategories,
  ];

  Future<void> loadInvoices() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getStringList('invoices') ?? [];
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
      'invoices',
      invoices.map((invoice) => jsonEncode(invoice.toJson())).toList(),
    );
  }

  Future<void> loadCustomCategories() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      customExpenseCategories =
          prefs.getStringList('custom_expense_categories') ?? [];
    });
  }

  Future<void> saveCustomCategories() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'custom_expense_categories',
      customExpenseCategories,
    );
  }

  final List<Transaction> transactions = [];
  final List<Bill> bills = [];

  String searchQuery = '';
  String transactionFilter = 'All';
  bool hideBalance = false;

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

  double get monthlyIncome {
    final now = DateTime.now();
    return transactions
        .where(
          (t) =>
              t.isIncome &&
              t.date.year == now.year &&
              t.date.month == now.month,
        )
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double get monthlyExpenses {
    final now = DateTime.now();
    return transactions
        .where(
          (t) =>
              !t.isIncome &&
              t.date.year == now.year &&
              t.date.month == now.month,
        )
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double get balance {
    double total = 0;

    for (final transaction in transactions) {
      if (transaction.isIncome) {
        total += transaction.amount;
      } else {
        total -= transaction.amount;
      }
    }

    return total;
  }

  @override
  void initState() {
    loadCustomCategories();
    loadInvoices();
    super.initState();
    loadTransactions();
    loadBills();
  }

  Future<void> loadTransactions() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTransactions = prefs.getStringList('transactions') ?? [];

    final loadedTransactions = savedTransactions.map((item) {
      final data = jsonDecode(item) as Map<String, dynamic>;

      return Transaction(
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
      });
    }
  }

  Future<void> loadBills() async {
    final prefs = await SharedPreferences.getInstance();
    final savedBills = prefs.getStringList('bills') ?? [];

    final loadedBills = savedBills.map((item) {
      final data = jsonDecode(item) as Map<String, dynamic>;

      return Bill(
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
        'name': bill.name,
        'amount': bill.amount,
        'dueDate': bill.dueDate.toIso8601String(),
        'vendor': bill.vendor,
        'isPaid': bill.isPaid,
      });
    }).toList();

    await prefs.setStringList('bills', savedBills);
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

    final savedTransactions = transactions.map((transaction) {
      return jsonEncode({
        'isIncome': transaction.isIncome,
        'amount': transaction.amount,
        'category': transaction.category,
        'note': transaction.note,
        'date': transaction.date.toIso8601String(),
        'receiptPath': transaction.receiptPath,
        'receiptData': transaction.receiptData,
      });
    }).toList();

    await prefs.setStringList('transactions', savedTransactions);
  }

  Future<void> addTransaction() async {
    final transaction = await Navigator.push<Transaction>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            AddTransactionScreen(expenseCategories: allExpenseCategories),
      ),
    );

    if (transaction != null) {
      setState(() {
        transactions.insert(0, transaction);
      });

      await saveTransactions();
    }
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
      padding: const EdgeInsets.all(16),
      decoration: glassRowDecoration(16),
      child: Row(
        children: [
          transactionTile(transaction),
          const SizedBox(width: 24),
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
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
                if (transaction.receiptData != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (context) {
                            return AlertDialog(
                              title: const Text('Receipt'),
                              content: FutureBuilder(
                                future: Future.value(
                                  base64Decode(transaction.receiptData!),
                                ),
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState ==
                                      ConnectionState.waiting) {
                                    return const SizedBox(
                                      height: 200,
                                      child: Center(
                                        child: CircularProgressIndicator(),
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
                        foregroundColor: FTColors.violet,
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
          Text(
            '${transaction.isIncome ? '+' : '-'}₹${transaction.amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: transaction.isIncome ? FTColors.income : FTColors.expense,
            ),
          ),
        ],
      ),
    );
  }

  double _monthTotal(bool income, DateTime month) {
    var total = 0.0;
    for (final t in transactions) {
      if (t.isIncome == income &&
          t.date.year == month.year &&
          t.date.month == month.month) {
        total += t.amount;
      }
    }
    return total;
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
    var deltaColor = Colors.white54;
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
            style: const TextStyle(fontSize: 13, color: Colors.white54),
          ),
          const SizedBox(height: 2),
          Text(
            hideBalance ? '₹ ••••' : '₹${amount.toStringAsFixed(2)}',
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
      : '${sign && v < 0 ? '-' : ''}₹${v.abs().toStringAsFixed(2)}';

  Widget _remainingBlock(double remaining, double income, bool over) {
    final tint = over ? FTColors.expense : FTColors.indigo;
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
            Text(
              over ? 'Overspent' : 'Remaining',
              style: const TextStyle(fontSize: 14, color: Colors.white70),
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
                  color: Colors.white54,
                ),
              ),
            ),
          ],
        ),
        Text(
          _money(remaining, sign: true),
          style: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.bold,
            height: 1.1,
            color: over ? FTColors.expense : Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'of ${_money(income)} income',
          style: const TextStyle(fontSize: 13, color: Colors.white60),
        ),
      ],
    );
  }

  Widget _liquidHero() {
    final income = monthlyIncome;
    final remaining = income - monthlyExpenses;
    final over = remaining < 0;
    final level = income > 0 ? (remaining / income).clamp(0.0, 1.0) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiquidCard(
          level: level,
          color: FTColors.indigo,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _remainingBlock(remaining, income, over)),
                Container(
                  width: 84,
                  height: 84,
                  decoration: glassRowDecoration(28),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        income > 0 ? '${(level * 100).round()}%' : '—',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Text(
                        'Left',
                        style: TextStyle(fontSize: 12, color: Colors.white60),
                      ),
                    ],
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
            style: const TextStyle(fontSize: 12, color: Colors.white54),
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
          Container(height: 5, color: Colors.white.withValues(alpha: 0.08)),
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
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2);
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
                    style: const TextStyle(fontSize: 12, color: Colors.white54),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                category,
                style: const TextStyle(fontSize: 13, color: Colors.white60),
              ),
              const SizedBox(height: 2),
              Text(
                hideBalance ? '₹ ••••' : '₹$money',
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
                decoration: glassRowDecoration(18),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Reports',
                      style: TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.chevron_right, size: 16, color: Colors.white54),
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
                decoration: glassRowDecoration(18),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Reports',
                      style: TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.chevron_right, size: 16, color: Colors.white54),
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
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.white60,
            ),
          ),
          const Spacer(),
          Text(
            '${net < 0 ? '-' : '+'}₹${net.abs().toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 13, color: Colors.white54),
          ),
        ],
      ),
    );
  }

  List<Widget> _groupedRows(List<Transaction> list) {
    DateTime dayOf(Transaction t) =>
        DateTime(t.date.year, t.date.month, t.date.day);
    final out = <Widget>[];
    DateTime? current;
    for (final t in list) {
      final d = dayOf(t);
      if (current == null || d != current) {
        current = d;
        final net = list
            .where((x) => dayOf(x) == d)
            .fold<double>(
              0,
              (sum, x) => sum + (x.isIncome ? x.amount : -x.amount),
            );
        out.add(_dayHeader(d, net));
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
      decoration: glass ? glassRowDecoration(26) : null,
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
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: glassRowDecoration(22),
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
                        ? FTColors.indigo.withValues(alpha: 0.40)
                        : Colors.transparent,
                    border: Border.all(
                      color: Colors.white.withValues(
                        alpha: transactionFilter == o ? 0.18 : 0,
                      ),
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
                            : Colors.white70,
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

  List<Widget> _transactionSection({required bool full}) {
    final unsortedTransactions = full
        ? filteredTransactions.where((transaction) {
            return transaction.date.year == _selectedTransactionMonth.year &&
                transaction.date.month == _selectedTransactionMonth.month;
          }).toList()
        : filteredTransactions;
    final displayTransactions = sortedByDate(unsortedTransactions);

    return [
      if (!full) ...[
        Text(
          "Recent Transactions",
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),

        const SizedBox(height: 15),
      ],
      if (full) ...[
        TextField(
          onChanged: (value) {
            setState(() {
              searchQuery = value;
            });
          },
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Search transactions...',
            hintStyle: const TextStyle(color: Colors.white54),
            prefixIcon: const Icon(Icons.search, color: Colors.white54),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.06),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),

        const SizedBox(height: 12),

        _typeSegmented(),

        const SizedBox(height: 15),

        _monthSwitcher(),

        const SizedBox(height: 15),
      ],
      if (displayTransactions.isEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: glassRowDecoration(18),
          child: Center(
            child: Text(
              full
                  ? 'No transactions in ${_transactionMonthLabel()}'
                  : 'No transactions yet',
              style: const TextStyle(color: Colors.white54),
            ),
          ),
        )
      else if (!full)
        ...displayTransactions.take(5).map(_transactionRow)
      else
        ..._groupedRows(displayTransactions),
      if (!full && filteredTransactions.length > 5)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => _selectTab(1),
            child: const Text('See all transactions'),
          ),
        ),
    ];
  }

  Widget _animatedBody() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, anim) {
        final incoming = child.key == ValueKey(tabIndex);
        final dx = (incoming ? 1 : -1) * _tabDir * 0.06;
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
      child: KeyedSubtree(
        key: ValueKey(tabIndex),
        child: tabIndex != 0
            ? _tabBody()
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 170),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'This Month',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.white54,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Cashflow',
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.bold,
                                  height: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: glassRowDecoration(20),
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
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 14,
                                color: Colors.white54,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _liquidHero(),
                    const SizedBox(height: 24),
                    _overviewSection(),
                    const SizedBox(height: 24),
                    _spendingSection(),
                    const SizedBox(height: 24),

                    GlassCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      'Bills to watch',
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const Spacer(),
                                    Icon(
                                      Icons.notifications_none,
                                      size: 20,
                                      color: Colors.white.withValues(
                                        alpha: 0.7,
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: 5),
                                if (bills.isEmpty)
                                  Text(
                                    'No upcoming bills',
                                    style: TextStyle(color: Colors.white60),
                                  )
                                else
                                  ...(bills
                                          .where((bill) => !bill.isPaid)
                                          .toList()
                                        ..sort(
                                          (a, b) =>
                                              a.dueDate.compareTo(b.dueDate),
                                        ))
                                      .take(3)
                                      .map(
                                        (bill) => ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          onTap: () async {
                                            final updatedBill =
                                                await Navigator.push<Bill>(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (context) =>
                                                        BillDetailsScreen(
                                                          bill: bill,
                                                        ),
                                                  ),
                                                );

                                            if (!mounted ||
                                                updatedBill == null) {
                                              return;
                                            }

                                            final index = bills.indexOf(bill);
                                            if (index == -1) return;

                                            setState(() {
                                              bills[index] = updatedBill;
                                            });

                                            await saveBills();
                                          },
                                          leading: vendorTile(bill, size: 40),
                                          title: Text(
                                            bill.name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          subtitle: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${bill.vendor.isEmpty ? '' : '${bill.vendor} • '}${billDueLabel(bill)}',
                                              ),
                                              const SizedBox(height: 4),
                                              billStatusPill(bill),
                                            ],
                                          ),
                                          trailing: Text(
                                            '₹${bill.amount.toStringAsFixed(0)}',
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _selectTab(2),
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('View All Bills'),
                      ),
                    ),

                    const SizedBox(height: 28),

                    ..._transactionSection(full: false),
                  ],
                ),
              ),
      ),
    );
  }

  void _selectTab(int i) {
    _tabDir = i >= tabIndex ? 1 : -1;
    setState(() {
      tabIndex = i;
      searchQuery = '';
      transactionFilter = 'All';
    });
  }

  Widget _reportsTab() {
    final categories = allExpenseCategories;

    final selectedMonthTransactions = transactions.where((t) {
      return t.date.year == _selectedTransactionMonth.year &&
          t.date.month == _selectedTransactionMonth.month;
    }).toList();

    final income = selectedMonthTransactions
        .where((t) => t.isIncome)
        .fold<double>(0, (sum, t) => sum + t.amount);

    final expenses = selectedMonthTransactions
        .where((t) => !t.isIncome)
        .fold<double>(0, (sum, t) => sum + t.amount);

    final net = income - expenses;

    final categoryAmounts = <String, double>{
      for (final category in categories)
        category: selectedMonthTransactions
            .where((t) => !t.isIncome && t.category == category)
            .fold<double>(0, (sum, t) => sum + t.amount),
    };

    final categoryTotal = categoryAmounts.values.fold<double>(
      0,
      (sum, amount) => sum + amount,
    );

    final maxBarValue = [income, expenses, 1.0].reduce((a, b) => a > b ? a : b);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 190),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(20),
          borderRadius: BorderRadius.circular(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Selected Month',
                style: TextStyle(fontSize: 13, color: Colors.white54),
              ),
              const SizedBox(height: 6),
              const Text(
                'Financial Summary',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              _monthSwitcher(glass: false),
              const SizedBox(height: 10),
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
                categoryTotal == 0
                    ? 'No expenses recorded this month'
                    : 'Where your money is going',
                style: const TextStyle(fontSize: 12, color: Colors.white54),
              ),
              const SizedBox(height: 18),
              if (categoryTotal == 0)
                const SizedBox(
                  height: 180,
                  child: Center(
                    child: Text(
                      'Add some expenses to see your chart.',
                      style: TextStyle(color: Colors.white54),
                    ),
                  ),
                )
              else
                SizedBox(
                  height: 210,
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: PieChart(
                          PieChartData(
                            centerSpaceRadius: 44,
                            sectionsSpace: 3,
                            sections: [
                              for (final category in categories)
                                if (categoryAmounts[category]! > 0)
                                  PieChartSectionData(
                                    value: categoryAmounts[category]!,
                                    title: '',
                                    radius: 38,
                                    color: categoryTint(category),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 4,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final category in categories)
                              if (categoryAmounts[category]! > 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 5,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 9,
                                        height: 9,
                                        decoration: BoxDecoration(
                                          color: categoryTint(category),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          category,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                      Text(
                                        '₹${categoryAmounts[category]!.toStringAsFixed(0)}',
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
                style: TextStyle(fontSize: 12, color: Colors.white54),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 210,
                child: BarChart(
                  BarChartData(
                    maxY: maxBarValue * 1.25,
                    minY: 0,
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: maxBarValue / 4,
                      getDrawingHorizontalLine: (value) {
                        return FlLine(
                          color: Colors.white.withValues(alpha: 0.08),
                          strokeWidth: 1,
                        );
                      },
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 42,
                          interval: maxBarValue / 4,
                          getTitlesWidget: (value, meta) {
                            return Text(
                              '₹${value.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 9,
                                color: Colors.white38,
                              ),
                            );
                          },
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (value, meta) {
                            final label = value.toInt() == 0
                                ? 'Income'
                                : value.toInt() == 1
                                ? 'Expenses'
                                : '';
                            return Text(
                              label,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white60,
                              ),
                            );
                          },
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
              for (final category in categories)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: categoryRow(
                    category,
                    categoryAmounts[category]!,
                    categoryTotal,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _reportStat(String label, double amount, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.22)),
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
                Text(
                  '₹${amount.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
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
            icon: const Icon(Icons.delete_outline, color: Colors.white54),
            onPressed: () async {
              setState(() {
                customExpenseCategories.remove(category);
              });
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
            final controller = TextEditingController();

            final name = await showDialog<String>(
              context: context,
              builder: (dialogContext) {
                return AlertDialog(
                  title: const Text('Add Category'),
                  content: TextField(
                    controller: controller,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Shopping',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () {
                        final value = controller.text.trim();
                        if (value.isNotEmpty) {
                          Navigator.pop(dialogContext, value);
                        }
                      },
                      child: const Text('Add'),
                    ),
                  ],
                );
              },
            );

            controller.dispose();

            if (name == null || name.trim().isEmpty) return;

            final categoryName = name.trim();

            if (allExpenseCategories.contains(categoryName)) return;

            setState(() {
              customExpenseCategories.add(categoryName);
            });

            await saveCustomCategories();
          },
          icon: const Icon(Icons.add),
          label: const Text('Add Category'),
        ),
      ),
    );
  }

  Widget _accentColorSection() {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: finTrackThemeMode,
      builder: (context, selectedMode, child) {
        return ValueListenableBuilder<Color>(
          valueListenable: finTrackAccentColor,
          builder: (context, selectedColor, child) {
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
                  const SizedBox(height: 5),
                  Text(
                    'Choose how FinTrack looks and feels.',
                    style: TextStyle(
                      fontSize: 12,
                      color: textColor.withValues(alpha: 0.60),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'THEME MODE',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.3,
                      fontWeight: FontWeight.w700,
                      color: Colors.white54,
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
                                    ? selectedColor.withValues(alpha: 0.20)
                                    : Colors.white.withValues(alpha: 0.035),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selected
                                      ? selectedColor
                                      : Colors.white.withValues(alpha: 0.10),
                                  width: selected ? 1.5 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    icon,
                                    size: 23,
                                    color: selected
                                        ? selectedColor
                                        : textColor.withValues(alpha: 0.65),
                                  ),
                                  const SizedBox(height: 7),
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
                  const SizedBox(height: 24),
                  const Text(
                    'ACCENT COLOUR',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.3,
                      fontWeight: FontWeight.w700,
                      color: Colors.white54,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Give your FinTrack a personal touch.',
                    style: TextStyle(
                      fontSize: 12,
                      color: textColor.withValues(alpha: 0.60),
                    ),
                  ),
                  const SizedBox(height: 16),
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
                                              alpha: 0.40,
                                            ),
                                            blurRadius: 14,
                                            spreadRadius: 1,
                                          ),
                                        ]
                                      : [],
                                ),
                                child: selected
                                    ? const Icon(
                                        Icons.check_rounded,
                                        color: Colors.white,
                                        size: 25,
                                      )
                                    : null,
                              ),
                              const SizedBox(height: 7),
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
          Icons.notifications_active_outlined,
          'Reminders',
          'Reliable bill reminders and notification settings.',
          FTColors.warn,
        ),
        roadmapCard(
          Icons.person_outline,
          'Account and login',
          'A real account, added together with cloud sync.',
          FTColors.info,
        ),
        roadmapCard(
          Icons.cloud_sync_outlined,
          'Backup and cloud sync',
          'Keep your data safe and the same on every device.',
          const Color(0xFF2DD4BF),
        ),
        roadmapCard(
          Icons.document_scanner_outlined,
          'Scan receipts and invoices',
          'OCR reads amounts and dates for you.',
          const Color(0xFFFB923C),
        ),
        roadmapCard(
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
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 170),
      children: [
        tabHeader('Make it yours', 'Settings'),
        sectionTitle('Categories'),
        const SizedBox(height: 4),
        const Text(
          'Add your own expense categories.',
          style: TextStyle(fontSize: 13, color: Colors.white54),
        ),
        const SizedBox(height: 12),
        GlassCard(
          blur: false,
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              for (final category in customExpenseCategories)
                _categoryRow(category),
              _addCategoryButton(),
            ],
          ),
        ),
        const SizedBox(height: 28),
        sectionTitle('Appearance'),
        const SizedBox(height: 12),
        _accentColorSection(),
        const SizedBox(height: 28),
        sectionTitle('Coming soon'),
        const SizedBox(height: 4),
        const Text(
          'What we are building next.',
          style: TextStyle(fontSize: 13, color: Colors.white54),
        ),
        const SizedBox(height: 12),
        _roadmapSection(),
      ],
    );
  }

  Widget _tabBody() {
    switch (tabIndex) {
      case 1:
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 170),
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
          onInvoiceAdded: addInvoice,
          onInvoicesChanged: saveInvoices,
          embedded: true,
        );
      case 3:
        return _reportsTab();
      default:
        return _settingsTab();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuroraScaffold(
      extendBody: true,
      bottomNavigationBar: GlassNavBar(index: tabIndex, onChanged: _selectTab),
      appBar: AppBar(
        title: Text(
          const [
            'FinTrack',
            'Transactions',
            'Bills',
            'Reports',
            'FinTrack',
          ][tabIndex],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
      ),
      body: _animatedBody(),
      floatingActionButton: tabIndex > 2
          ? null
          : GlowFab(
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  builder: (context) {
                    return SafeArea(
                      child: Wrap(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.receipt_long),
                            title: const Text('Add Transaction'),
                            onTap: () {
                              Navigator.pop(context);
                              addTransaction();
                            },
                          ),
                          ListTile(
                            leading: const Icon(Icons.event_note),
                            title: const Text('Add Bill'),
                            onTap: () async {
                              Navigator.pop(context);

                              final bill = await Navigator.push<Bill>(
                                this.context,
                                MaterialPageRoute(
                                  builder: (context) => const AddBillScreen(),
                                ),
                              );

                              if (!mounted) return;

                              if (bill != null) {
                                setState(() {
                                  bills.insert(0, bill);
                                });

                                await saveBills();

                                if (!mounted) return;

                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    behavior: SnackBarBehavior.floating,
                                    backgroundColor: const Color(0xFF1B1836),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: BorderSide(
                                        color: Colors.white.withValues(
                                          alpha: 0.12,
                                        ),
                                      ),
                                    ),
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
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
              child: const Icon(Icons.add),
            ),
    );
  }
}

class BillsScreen extends StatefulWidget {
  final List<Bill> bills;
  final List<Invoice> invoices;
  final Future<void> Function() onBillsChanged;
  final Future<void> Function() onInvoiceAdded;
  final Future<void> Function() onInvoicesChanged;
  final bool embedded;

  const BillsScreen({
    super.key,
    required this.bills,
    required this.invoices,
    required this.onBillsChanged,
    required this.onInvoiceAdded,
    required this.onInvoicesChanged,
    this.embedded = false,
  });

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  String _filter = 'All';
  String _section = 'Bills';

  Widget _summaryStat(String label, String value, String sub, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.white54),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(sub, style: const TextStyle(fontSize: 12, color: Colors.white54)),
      ],
    );
  }

  Widget _filterChip(String f) {
    final selected = _filter == f;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(f),
        showCheckmark: false,
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
        ),
        shape: const StadiumBorder(),
        selectedColor: FTColors.indigo.withValues(alpha: 0.35),
        backgroundColor: Colors.white.withValues(alpha: 0.05),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        selected: selected,
        onSelected: (_) => setState(() => _filter = f),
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

    if (updated == null || !mounted) return;
    final index = widget.invoices.indexWhere((item) => item.id == invoice.id);
    if (index == -1) return;

    setState(() => widget.invoices[index] = updated);
    await widget.onInvoicesChanged();
  }

  Future<void> _toggleInvoicePaid(Invoice invoice) async {
    final index = widget.invoices.indexWhere((item) => item.id == invoice.id);
    if (index == -1) return;

    setState(() {
      widget.invoices[index] = Invoice(
        id: invoice.id,
        customerName: invoice.customerName,
        amount: invoice.amount,
        issueDate: invoice.issueDate,
        dueDate: invoice.dueDate,
        note: invoice.note,
        isPaid: !invoice.isPaid,
      );
    });

    await widget.onInvoicesChanged();
  }

  Future<void> _deleteInvoice(Invoice invoice) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete invoice?'),
        content: Text(
          'Delete the invoice for ${invoice.customerName}? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() {
      widget.invoices.removeWhere((item) => item.id == invoice.id);
    });
    await widget.onInvoicesChanged();
  }

  void _viewInvoice(Invoice invoice) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(invoice.customerName),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Amount: ₹${invoice.amount.toStringAsFixed(2)}'),
              const SizedBox(height: 8),
              Text(
                'Issue date: ${invoice.issueDate.day}/${invoice.issueDate.month}/${invoice.issueDate.year}',
              ),
              Text(
                'Due date: ${invoice.dueDate.day}/${invoice.dueDate.month}/${invoice.dueDate.year}',
              ),
              const SizedBox(height: 8),
              Text('Status: ${invoice.isPaid ? "Paid" : "Unpaid"}'),
              if (invoice.note.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Note: ${invoice.note}'),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _editInvoice(invoice);
            },
            child: const Text('Edit'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unpaid = widget.bills.where((b) => !b.isPaid).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final paid = widget.bills.where((b) => b.isPaid).toList()
      ..sort((a, b) => b.dueDate.compareTo(a.dueDate));
    List<Bill> byStatus(String st) =>
        unpaid.where((b) => getBillStatus(b) == st).toList();
    final overdue = byStatus('Overdue');
    final toPay = unpaid.fold<double>(0, (sum, b) => sum + b.amount);
    final overdueTotal = overdue.fold<double>(0, (sum, b) => sum + b.amount);

    final cards = <Widget>[];
    if (_filter == 'All') {
      cards.addAll(unpaid.map((b) => _billCard(context, b)));
      if (unpaid.isNotEmpty && paid.isNotEmpty) {
        cards.add(
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 14, 0, 10),
            child: Text(
              'Paid',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white54,
              ),
            ),
          ),
        );
      }
      cards.addAll(paid.map((b) => _billCard(context, b)));
    } else {
      final shown = _filter == 'Paid' ? paid : byStatus(_filter);
      cards.addAll(shown.map((b) => _billCard(context, b)));
    }
    if (cards.isEmpty) {
      cards.add(
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: glassRowDecoration(18),
          child: Center(
            child: Text(
              _filter == 'All' ? 'No bills yet' : 'No bills in "$_filter"',
              style: const TextStyle(color: Colors.white54),
            ),
          ),
        ),
      );
    }
    final page = ListView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, widget.embedded ? 170 : 20),
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.055),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            boxShadow: [
              BoxShadow(
                color: FTColors.indigo.withValues(alpha: 0.10),
                blurRadius: 24,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Row(
            children: [
              for (final section in ['Bills', 'Invoices'])
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _section = section),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      padding: const EdgeInsets.symmetric(
                        vertical: 18,
                        horizontal: 8,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(19),
                        color: _section == section
                            ? null
                            : Colors.white.withValues(alpha: 0.025),
                        gradient: _section == section
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  FTColors.indigo,
                                  FTColors.indigo.withValues(alpha: 0.72),
                                  FTColors.violet.withValues(alpha: 0.60),
                                ],
                              )
                            : null,
                        border: Border.all(
                          color: Colors.white.withValues(
                            alpha: _section == section ? 0.24 : 0.06,
                          ),
                        ),
                        boxShadow: _section == section
                            ? [
                                BoxShadow(
                                  color: FTColors.indigo.withValues(
                                    alpha: 0.32,
                                  ),
                                  blurRadius: 20,
                                  spreadRadius: 1,
                                  offset: const Offset(0, 5),
                                ),
                                BoxShadow(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  blurRadius: 5,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : [],
                      ),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              section == 'Bills'
                                  ? Icons.receipt_long_rounded
                                  : Icons.description_rounded,
                              size: 22,
                              color: _section == section
                                  ? Colors.white
                                  : Colors.white60,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              section,
                              style: TextStyle(
                                fontSize: 16,
                                letterSpacing: 0.2,
                                fontWeight: FontWeight.w700,
                                color: _section == section
                                    ? Colors.white
                                    : Colors.white60,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (_section == 'Bills') ...[
          GlassCard(
            padding: const EdgeInsets.all(18),
            borderRadius: BorderRadius.circular(24),
            child: Row(
              children: [
                Expanded(
                  child: _summaryStat(
                    'To pay',
                    '₹${toPay.toStringAsFixed(0)}',
                    '${unpaid.length} unpaid',
                    Colors.white,
                  ),
                ),
                Container(
                  width: 1,
                  height: 52,
                  color: Colors.white.withValues(alpha: 0.10),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: _summaryStat(
                    'Overdue',
                    '₹${overdueTotal.toStringAsFixed(0)}',
                    overdue.isEmpty ? 'All clear' : '${overdue.length} overdue',
                    overdue.isEmpty ? FTColors.income : FTColors.expense,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 20),
              itemCount: 5,
              separatorBuilder: (_, index) => const SizedBox(width: 0),
              itemBuilder: (context, index) {
                const filters = [
                  'All',
                  'Overdue',
                  'Due Today',
                  'Upcoming',
                  'Paid',
                ];
                return _filterChip(filters[index]);
              },
            ),
          ),
          const SizedBox(height: 16),
          ...cards,
        ],
        if (_section == 'Invoices') ...[
          const SizedBox(height: 20),
          Builder(
            builder: (context) {
              final total = widget.invoices.fold<double>(
                0,
                (sum, invoice) => sum + invoice.amount,
              );
              final paid = widget.invoices
                  .where((invoice) => invoice.isPaid)
                  .fold<double>(0, (sum, invoice) => sum + invoice.amount);
              final unpaid = total - paid;

              Widget stat(String label, double amount, Color color) {
                return Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '₹${amount.toStringAsFixed(2)}',
                          style: TextStyle(
                            color: color,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return GlassCard(
                padding: const EdgeInsets.all(16),
                borderRadius: BorderRadius.circular(22),
                child: Row(
                  children: [
                    stat('TOTAL', total, Colors.white),
                    const SizedBox(width: 8),
                    stat('PAID', paid, FTColors.income),
                    const SizedBox(width: 8),
                    stat('UNPAID', unpaid, FTColors.expense),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  "Invoices",
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              FilledButton.icon(
                onPressed: () async {
                  await widget.onInvoiceAdded();
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text("Create"),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (widget.invoices.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: glassRowDecoration(20),
              child: const Column(
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 34,
                    color: Colors.white38,
                  ),
                  SizedBox(height: 10),
                  Text(
                    "No invoices yet",
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    "Create your first invoice to track payments here.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            ...widget.invoices.map((invoice) {
              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              final due = DateTime(
                invoice.dueDate.year,
                invoice.dueDate.month,
                invoice.dueDate.day,
              );
              final isOverdue = !invoice.isPaid && due.isBefore(today);
              final isDueToday = !invoice.isPaid && due == today;
              final status = invoice.isPaid
                  ? 'Paid'
                  : isOverdue
                  ? 'Overdue'
                  : isDueToday
                  ? 'Due Today'
                  : 'Pending';
              final statusColor = invoice.isPaid
                  ? FTColors.income
                  : isOverdue || isDueToday
                  ? FTColors.expense
                  : FTColors.indigo;

              return Container(
                margin: const EdgeInsets.only(bottom: 14),
                decoration: glassRowDecoration(22),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 16, 8, 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              FTColors.indigo.withValues(alpha: 0.28),
                              FTColors.violet.withValues(alpha: 0.12),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: FTColors.indigo.withValues(alpha: 0.22),
                          ),
                        ),
                        child: const Icon(
                          Icons.description_rounded,
                          color: FTColors.indigo,
                          size: 23,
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
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(
                                  Icons.calendar_month_rounded,
                                  size: 14,
                                  color: Colors.white54,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    'Due ${invoice.dueDate.day}/${invoice.dueDate.month}/${invoice.dueDate.year}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.white60,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 9),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.13),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: statusColor.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Text(
                                status,
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '₹${invoice.amount.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 7),
                          PopupMenuButton<String>(
                            tooltip: 'Invoice actions',
                            icon: const Icon(
                              Icons.more_vert_rounded,
                              color: Colors.white70,
                            ),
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
                            itemBuilder: (context) => [
                              PopupMenuItem(
                                value: 'view',
                                child: ListTile(
                                  dense: true,
                                  leading: _invoiceActionIcon(
                                    Icons.visibility_outlined,
                                  ),
                                  title: Text('View'),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'edit',
                                child: ListTile(
                                  dense: true,
                                  leading: _invoiceActionIcon(
                                    Icons.edit_outlined,
                                  ),
                                  title: Text('Edit'),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'toggle',
                                child: ListTile(
                                  dense: true,
                                  leading: _invoiceActionIcon(
                                    invoice.isPaid
                                        ? Icons.undo_rounded
                                        : Icons.check_circle_outline,
                                  ),
                                  title: Text(
                                    invoice.isPaid
                                        ? 'Mark Unpaid'
                                        : 'Mark Paid',
                                  ),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: ListTile(
                                  dense: true,
                                  leading: _invoiceActionIcon(
                                    Icons.delete_outline,
                                    destructive: true,
                                  ),
                                  title: Text('Delete'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ],
    );
    if (widget.embedded) return page;
    return AuroraScaffold(
      appBar: AppBar(title: const Text('Bills')),
      body: page,
    );
  }

  Widget _billRow(Bill bill, Widget menu) {
    return Padding(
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
                  style: const TextStyle(fontSize: 12, color: Colors.white54),
                ),
                const SizedBox(height: 8),
                billStatusPill(bill),
              ],
            ),
          ),
          Text(
            '₹${bill.amount.toStringAsFixed(0)}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          menu,
        ],
      ),
    );
  }

  Widget _billCard(BuildContext context, Bill bill) {
    return Opacity(
      opacity: bill.isPaid ? 0.75 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: glassRowDecoration(20),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () async {
              final updatedBill = await Navigator.push<Bill>(
                context,
                MaterialPageRoute(
                  builder: (context) => BillDetailsScreen(bill: bill),
                ),
              );

              if (!mounted || updatedBill == null) return;

              final index = widget.bills.indexOf(bill);
              if (index == -1) return;

              setState(() {
                widget.bills[index] = updatedBill;
              });

              await widget.onBillsChanged();
            },
            child: _billRow(
              bill,
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white54),
                color: const Color(0xFF1B1836),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Delete',
                      style: TextStyle(color: FTColors.expense),
                    ),
                  ),
                ],
                onSelected: (value) async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Delete Bill?'),
                      content: Text(
                        'Are you sure you want to delete "${bill.name}"?',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );

                  if (!mounted || confirmed != true) return;

                  final index = widget.bills.indexOf(bill);
                  if (index == -1) return;

                  setState(() {
                    widget.bills.removeAt(index);
                  });

                  await widget.onBillsChanged();
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BillDetailsScreen extends StatelessWidget {
  final Bill bill;

  const BillDetailsScreen({super.key, required this.bill});

  @override
  Widget build(BuildContext context) {
    return AuroraScaffold(
      appBar: AppBar(title: const Text('Bill Details')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              bill.name,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),
            _detailRow('Amount', '₹${bill.amount.toStringAsFixed(2)}'),
            _detailRow(
              'Vendor',
              bill.vendor.isEmpty ? 'Not specified' : bill.vendor,
            ),
            _detailRow(
              'Due Date',
              '${bill.dueDate.day}/${bill.dueDate.month}/${bill.dueDate.year}',
            ),
            _detailRow('Status', bill.isPaid ? 'Paid' : 'Unpaid'),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final updatedBill = await Navigator.push<Bill>(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AddBillScreen(existingBill: bill),
                    ),
                  );

                  if (updatedBill != null && context.mounted) {
                    Navigator.pop(context, updatedBill);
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
                  onPressed: () {
                    Navigator.pop(context, bill.copyWith(isPaid: true));
                  },
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Mark as Paid'),
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.green),
                    SizedBox(width: 10),
                    Text(
                      'This bill is already paid',
                      style: TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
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

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Colors.white60, fontSize: 15),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );

    if (picked != null && mounted) {
      setState(() {
        _dueDate = picked;
      });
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

    final bill = Bill(
      name: name,
      amount: amount,
      dueDate: _dueDate,
      vendor: vendor,
      isPaid: _isPaid,
    );

    Navigator.pop(context, bill);
  }

  @override
  Widget build(BuildContext context) {
    return AuroraScaffold(
      appBar: AppBar(title: const Text('Add Bill')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: 'Bill Name',
              hintText: 'e.g. Electricity',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Amount',
              prefixText: '₹ ',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _vendorController,
            decoration: const InputDecoration(
              labelText: 'Vendor',
              hintText: 'e.g. CESC',
              border: OutlineInputBorder(),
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
            onChanged: (value) {
              setState(() {
                _isPaid = value;
              });
            },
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

  const AddTransactionScreen({super.key, required this.expenseCategories});

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  bool isIncome = false;
  String category = 'Food';

  final amountController = TextEditingController();
  final noteController = TextEditingController();

  String? _receiptPath;
  String? _receiptData;

  DateTime _transactionDate = DateTime.now();

  Future<void> _selectTransactionDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _transactionDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );

    if (picked != null && mounted) {
      setState(() {
        _transactionDate = picked;
      });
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
      setState(() {
        _receiptPath = picked.path;
        _receiptData = base64Encode(bytes);
      });
    }
  }

  final incomeCategories = ['Salary', 'Other Income'];

  void saveTransaction() {
    final amount = double.tryParse(amountController.text.trim());

    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid amount')),
      );
      return;
    }

    final transaction = Transaction(
      isIncome: isIncome,
      amount: amount,
      category: category,
      note: noteController.text.trim(),
      date: _transactionDate,
      receiptPath: _receiptPath,
      receiptData: _receiptData,
    );

    Navigator.pop(context, transaction);
  }

  @override
  Widget build(BuildContext context) {
    final categories = isIncome ? incomeCategories : widget.expenseCategories;

    return AuroraScaffold(
      appBar: AppBar(title: const Text('Add Transaction')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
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
                    onSelected: (_) {
                      setState(() {
                        isIncome = false;
                        category = 'Food';
                      });
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Income'),
                    selected: isIncome,
                    onSelected: (_) {
                      setState(() {
                        isIncome = true;
                        category = 'Salary';
                      });
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 25),

            Text(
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
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 25),

            Text(
              'Category',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            DropdownButtonFormField<String>(
              initialValue: category,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              items: categories
                  .map(
                    (item) => DropdownMenuItem(value: item, child: Text(item)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    category = value;
                  });
                }
              },
            ),

            const SizedBox(height: 25),

            Text(
              'Note',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            TextField(
              controller: noteController,
              decoration: const InputDecoration(
                hintText: 'Optional note',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 25),

            Text(
              'Date',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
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

            const SizedBox(height: 25),

            Text(
              'Receipt',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            Row(
              children: [
                ElevatedButton.icon(
                  onPressed: _pickReceipt,
                  icon: const Icon(Icons.receipt_long),
                  label: const Text('Attach Receipt'),
                ),
                if (_receiptPath != null) ...[
                  const SizedBox(width: 10),
                  const Icon(Icons.check_circle, color: Colors.green, size: 20),
                  const SizedBox(width: 4),
                  Text('Attached', style: TextStyle(color: Colors.green)),
                ],
              ],
            ),

            const SizedBox(height: 25),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: saveTransaction,
                child: const Text(
                  'Save Transaction',
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    amountController.dispose();
    noteController.dispose();
    super.dispose();
  }
}
