import 'app_theme.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.initialize();
  await NotificationService.requestPermission();
  runApp(const FinTrackApp());
}

class FinTrackApp extends StatelessWidget {
  const FinTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FinTrack',
      theme: FinTrackTheme.light(),
      darkTheme: FinTrackTheme.dark(),
      themeMode: ThemeMode.dark,
      home: const HomeScreen(),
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
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    ),
  );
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
  final List<Transaction> transactions = [];
  final List<Bill> bills = [];

  String searchQuery = '';
  String transactionFilter = 'All';
  bool hideBalance = false;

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
    bills: bills.map((bill) => {
      'name': bill.name,
      'amount': bill.amount,
      'dueDate': bill.dueDate,
      'isPaid': bill.isPaid,
    }).toList(),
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
      MaterialPageRoute(builder: (context) => const AddTransactionScreen()),
    );

    if (transaction != null) {
      setState(() {
        transactions.insert(0, transaction);
      });

      await saveTransactions();
    }
  }

  Widget _statPill(String label, double amount, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11, color: color)),
                Text(
                  hideBalance ? '₹ ••••' : '₹${amount.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 15,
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

  @override
  Widget build(BuildContext context) {
    return AuroraScaffold(
      appBar: AppBar(
        title: const Text(
          'FinTrack',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlassCard(
              padding: const EdgeInsets.all(22),
              borderRadius: BorderRadius.circular(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Net Balance',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            setState(() => hideBalance = !hideBalance),
                        icon: Icon(
                          hideBalance
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hideBalance ? '₹ ••••' : '₹${balance.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _statPill(
                          'Income',
                          monthlyIncome,
                          FTColors.income,
                          Icons.arrow_downward,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _statPill(
                          'Spent',
                          monthlyExpenses,
                          FTColors.expense,
                          Icons.arrow_upward,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),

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
                              color: Colors.white.withValues(alpha: 0.7),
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
  ...(bills.where((bill) => !bill.isPaid).toList()
            ..sort((a, b) => a.dueDate.compareTo(b.dueDate)))
          .take(3)
      .map(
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

            final index = bills.indexOf(bill);
            if (index == -1) return;

            setState(() {
              bills[index] = updatedBill;
            });

            await saveBills();
          },
          title: Text(
            bill.name,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${bill.vendor.isEmpty ? '' : '${bill.vendor} • '}Due ${bill.dueDate.day}/${bill.dueDate.month}/${bill.dueDate.year}',
                ),
                const SizedBox(height: 4),
                billStatusPill(bill),
              ],
            ),
          trailing: Text(
            '₹${bill.amount.toStringAsFixed(0)}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => BillsScreen(
  bills: bills,
  onBillsChanged: saveBills,
),
                    ),
                  );
                },
                icon: const Icon(Icons.arrow_forward),
                label: const Text('View All Bills'),
              ),
            ),

            const SizedBox(height: 28),

            Text(
              'This Month',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 15),

            GlassCard(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                height: 180,
                child: Builder(
                builder: (context) {
                  final categories = [
                    'Food',
                    'Transport',
                    'Lifestyle',
                    'Bills',
                  ];

                  final total = categories.fold<double>(
                    0,
                    (sum, category) => sum + categoryExpenses(category),
                  );

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: categories.map((category) {
                      final amount = categoryExpenses(category);
                      final barHeight = total == 0
                          ? 0.0
                          : (amount / total) * 100;

                      return Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '₹${amount.toStringAsFixed(0)}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: 28,
                              height: barHeight,
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              category,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 10,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
                ),
              ),
            ),

            const SizedBox(height: 28),

            Text(
              "Spending by Category",
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 12),

            ...["Food", "Transport", "Lifestyle", "Bills"].map(
              (category) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  blur: false,
                  child: Row(
                    children: [
                      Icon(
                        category == 'Food'
                            ? Icons.restaurant_outlined
                            : category == 'Transport'
                                ? Icons.directions_car_outlined
                                : category == 'Lifestyle'
                                    ? Icons.favorite_border
                                    : Icons.receipt_long_outlined,
                        size: 22,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          category,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Text(
                        "₹${categoryExpenses(category).toStringAsFixed(2)}",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 18),

            Text(
              "Recent Transactions",
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 15),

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
                fillColor: const Color(0xFF1B1D22),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                for (final filter in ['All', 'Income', 'Expense'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(filter),
                      selected: transactionFilter == filter,
                      onSelected: (_) {
                        setState(() {
                          transactionFilter = filter;
                        });
                      },
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 15),

            if (filteredTransactions.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: glassRowDecoration(18),
                child: const Center(
                  child: Text(
                    'No transactions yet',
                    style: TextStyle(color: Colors.white54),
                  ),
                ),
              )
            else
              ...filteredTransactions
                  .take(5)
                  .map(
                    (transaction) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(16),
                      decoration: glassRowDecoration(16),
                      child: Row(
                        children: [
                          Icon(
                            transaction.isIncome
                                ? Icons.arrow_downward
                                : Icons.arrow_upward,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  transaction.category,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (transaction.note.isNotEmpty)
                                  Text(
                                    transaction.note,
                                    style: const TextStyle(
                                      color: Colors.white54,
                                    ),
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
                                                  base64Decode(
                                                    transaction.receiptData!,
                                                  ),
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
                                                  );
                                                },
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(context),
                                                  child: const Text('Close'),
                                                ),
                                              ],
                                            );
                                          },
                                        );
                                      },
                                      icon: const Icon(Icons.receipt_long),
                                      label: const Text('View Receipt'),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            '${transaction.isIncome ? '+' : '-'}₹${transaction.amount.toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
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
                                  content: Text(
                                    'Bill "${bill.name}" added successfully',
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
  final Future<void> Function() onBillsChanged;

  const BillsScreen({
    super.key,
    required this.bills,
    required this.onBillsChanged,
  });

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {

  @override
  Widget build(BuildContext context) {
    final unpaidBills = widget.bills.where((bill) => !bill.isPaid).toList();
    final paidBills = widget.bills.where((bill) => bill.isPaid).toList();

    return AuroraScaffold(
      appBar: AppBar(
        title: const Text('Bills'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Unpaid Bills',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (unpaidBills.isEmpty)
            const Text(
              'No unpaid bills',
              style: TextStyle(color: Colors.white60),
            )
          else
            ...unpaidBills.map(
              (bill) => _billCard(context, bill),
            ),
          const SizedBox(height: 28),
          const Text(
            'Paid Bills',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (paidBills.isEmpty)
            const Text(
              'No paid bills',
              style: TextStyle(color: Colors.white60),
            )
          else
            ...paidBills.map(
              (bill) => _billCard(context, bill),
            ),
        ],
      ),
    );
  }

  Widget _billCard(BuildContext context, Bill bill) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: glassRowDecoration(16),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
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
        title: Text(
          bill.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${bill.vendor} • Due ${bill.dueDate.day}/${bill.dueDate.month}/${bill.dueDate.year}',
                ),
                const SizedBox(height: 4),
                Text(
                  getBillStatus(bill),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    color: bill.isPaid
                        ? Colors.green
                        : getBillStatus(bill) == 'Overdue'
                            ? Colors.red
                            : getBillStatus(bill) == 'Due Today'
                                ? Colors.orange
                                : Colors.blue,
                  ),
                ),
              ],
            ),
            trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '₹${bill.amount.toStringAsFixed(0)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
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
          ],
        ),
      ),
    );
  }
}

class BillDetailsScreen extends StatelessWidget {
  final Bill bill;

  const BillDetailsScreen({
    super.key,
    required this.bill,
  });

  @override
  Widget build(BuildContext context) {
    return AuroraScaffold(
      appBar: AppBar(
        title: const Text('Bill Details'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              bill.name,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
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
            _detailRow(
              'Status',
              bill.isPaid ? 'Paid' : 'Unpaid',
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final updatedBill = await Navigator.push<Bill>(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AddBillScreen(
                        existingBill: bill,
                      ),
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
                    Navigator.pop(
                      context,
                      bill.copyWith(isPaid: true),
                    );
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
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 15,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AddBillScreen extends StatefulWidget {
  final Bill? existingBill;

  const AddBillScreen({
    super.key,
    this.existingBill,
  });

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
        const SnackBar(
          content: Text('Enter a bill name and valid amount'),
        ),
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
      appBar: AppBar(
        title: const Text('Add Bill'),
      ),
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
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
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
              child: Text(widget.existingBill == null ? 'Save Bill' : 'Save Changes'),
            ),
          ),
        ],
      ),
    );
  }
}

class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({super.key});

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

  final expenseCategories = ['Food', 'Transport', 'Lifestyle', 'Bills'];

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
      date: DateTime.now(),
      receiptPath: _receiptPath,
      receiptData: _receiptData,
    );

    Navigator.pop(context, transaction);
  }

  @override
  Widget build(BuildContext context) {
    final categories = isIncome ? incomeCategories : expenseCategories;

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

            const SizedBox(height: 35),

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
