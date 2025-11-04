// lib/wallet.dart
import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'main.dart';
import 'favorites.dart';
import 'my_requests.dart';
import 'profile.dart';
import 'sign_in_up_page.dart';
import 'chat.dart'; // Import ChatListPage

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  int _selectedBottomNavIndex = 4;

  static const double _balanceInKES = 350000.00;

  final Map<String, double> _rates = {
    'USD': 1.0,
    'EUR': 0.92,
    'KES': 129.0,
  };
  bool _ratesLoaded = false;

  String _displayCurrency = 'KES';

  final DatabaseReference _requestsRef = FirebaseDatabase.instance.ref('property_requests');
  late Stream<int> _pendingRequestsStream;

  // NEW: Unread messages stream
  late Stream<int> _unreadMessagesStream;

  final List<Map<String, dynamic>> rawTransactions = [
    {'title': 'Initial Deposit', 'amount': '+205000.00', 'icon': FeatherIcons.package, 'color': Colors.green, 'date': '2 weeks ago'},
    {'title': 'Property Sale Deposit', 'amount': '+200000.00', 'icon': FeatherIcons.briefcase, 'color': Colors.green, 'date': '2 days ago'},
    {'title': 'Rent Payment', 'amount': '-35000.00', 'icon': FeatherIcons.home, 'color': Colors.red, 'date': '3 days ago'},
    {'title': 'Utility Bills', 'amount': '-15000.00', 'icon': FeatherIcons.zap, 'color': Colors.red, 'date': '5 days ago'},
    {'title': 'Top-up M-Pesa', 'amount': '-5000.00', 'icon': FeatherIcons.upload, 'color': Colors.red, 'date': '1 week ago'},
  ];

  @override
  void initState() {
    super.initState();
    _fetchRates();
    _pendingRequestsStream = _createPendingRequestsStream();
    _unreadMessagesStream = _createUnreadMessagesStream();
  }

  double _convertAmount(double amountInKES, String targetCurrency) {
    if (!_ratesLoaded || (_rates['KES'] ?? 0) == 0) return amountInKES;
    final double amountInUSD = amountInKES / (_rates['KES'] ?? 129.0);
    return amountInUSD * (_rates[targetCurrency] ?? 1.0);
  }

  String _formatCurrency(double amount, String currency) {
    String symbol;
    switch (currency) {
      case 'USD': symbol = '\$'; break;
      case 'EUR': symbol = 'EUR'; break;
      case 'KES': default: symbol = 'KSh '; break;
    }
    return symbol + amount.toStringAsFixed(2);
  }

  String _formatTransaction(String amountString, String currency) {
    final double amountInKES = double.tryParse(amountString) ?? 0.0;
    final double converted = _convertAmount(amountInKES.abs(), currency);
    final String sign = amountString.startsWith('+') ? '+' : (amountString.startsWith('-') ? '-' : '');
    return sign + _formatCurrency(converted, currency);
  }

  Future<void> _fetchRates() async {
    try {
      final resp = await http.get(Uri.parse('https://api.exchangerate-api.com/v4/latest/USD'));
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        if (mounted) {
          setState(() {
            _rates['EUR'] = data['rates']['EUR'];
            _rates['KES'] = data['rates']['KES'];
            _ratesLoaded = true;
          });
        }
      }
    } catch (_) {
      if (mounted) setState(() => _ratesLoaded = true);
    }
  }

  Stream<int> _createPendingRequestsStream() {
    return _requestsRef.onValue.map((event) {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || event.snapshot.value == null) return 0;

      int count = 0;
      final Map<dynamic, dynamic> allRequestsMap = event.snapshot.value as Map<dynamic, dynamic>;

      allRequestsMap.forEach((propertyId, propertyRequests) {
        (propertyRequests as Map<dynamic, dynamic>).forEach((requestId, requestData) {
          final request = Map<String, dynamic>.from(requestData);
          if (request['ownerId'] == user.uid && request['status'] == 'Pending') {
            count++;
          }
        });
      });
      return count;
    });
  }

  // NEW: Unread messages stream
  Stream<int> _createUnreadMessagesStream() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Stream.value(0);
    return FirebaseDatabase.instance
        .ref('conversations')
        .child(user.uid)
        .onValue
        .map((event) {
      if (event.snapshot.value == null) return 0;
      int count = 0;
      final Map<dynamic, dynamic> convs = event.snapshot.value as Map<dynamic, dynamic>;
      convs.forEach((_, convData) {
        final conv = Map<String, dynamic>.from(convData as Map);
        count += (conv['unreadCount'] as num?)?.toInt() ?? 0;
      });
      return count;
    });
  }

  void _onBottomNavTapped(int index) {
    if (index == _selectedBottomNavIndex) return;

    final user = FirebaseAuth.instance.currentUser;
    final targetPage = _getTargetPage(index, user);

    if (targetPage != null) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => targetPage));
    }
  }

  Widget? _getTargetPage(int index, User? user) {
    if (index == 0) return const HomePage();

    if (user == null) {
      return SignInUpPage(
        onLoginSuccess: () {
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => _getTargetPage(index, FirebaseAuth.instance.currentUser)!),
            );
          }
        },
      );
    }

    switch (index) {
      case 1: return const FavoritesPage();
      case 2: return const MyRequestsPage();
      case 3: return const ChatListPage();
      case 4: return const WalletPage();
      default: return null;
    }
  }

  Widget _buildRequestsIconWithBadge() {
    return StreamBuilder<int>(
      stream: _pendingRequestsStream,
      initialData: 0,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        if (count == 0) {
          return const Icon(FeatherIcons.bell);
        }
        return Badge(
          label: Text(count.toString()),
          backgroundColor: Colors.red,
          textColor: Colors.white,
          isLabelVisible: count > 0,
          child: const Icon(FeatherIcons.bell),
        );
      },
    );
  }

  Widget _buildChatIconWithBadge() {
    return StreamBuilder<int>(
      stream: _unreadMessagesStream,
      initialData: 0,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        if (count == 0) {
          return const Icon(FeatherIcons.messageSquare);
        }
        return Badge(
          label: Text(count.toString()),
          backgroundColor: Colors.red,
          textColor: Colors.white,
          largeSize: 18,
          isLabelVisible: count > 0,
          child: const Icon(FeatherIcons.messageSquare),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text("Wallet", style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
          elevation: 1,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(FeatherIcons.logIn, size: 64, color: Colors.orange),
              const SizedBox(height: 16),
              Text("Please log in to view wallet", style: GoogleFonts.lato(fontSize: 16)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => SignInUpPage(
                    onLoginSuccess: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const WalletPage()),
                    ),
                  )),
                ),
                child: Text("Log In"),
              ),
            ],
          ),
        ),
      );
    }

    final convertedBalance = _convertAmount(_balanceInKES, _displayCurrency);

    return Scaffold(
      appBar: AppBar(
        title: Text("Wallet", style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 1,
        automaticallyImplyLeading: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildBalanceCard(context, convertedBalance),
            const SizedBox(height: 30),
            _buildActionButtons(context),
            const SizedBox(height: 30),
            _buildTransactionHistory(),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedBottomNavIndex,
        onTap: _onBottomNavTapped,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.orange,
        unselectedItemColor: Colors.grey[600],
        backgroundColor: Colors.white,
        elevation: 8.0,
        showUnselectedLabels: true,
        showSelectedLabels: true,
        selectedFontSize: 12.0,
        unselectedFontSize: 12.0,
        iconSize: 26.0,
        items: [
          const BottomNavigationBarItem(icon: Icon(FeatherIcons.home), label: 'Home'),
          const BottomNavigationBarItem(icon: Icon(FeatherIcons.bookmark), label: 'Favorites'),
          BottomNavigationBarItem(icon: _buildRequestsIconWithBadge(), label: 'Requests'),
          BottomNavigationBarItem(icon: _buildChatIconWithBadge(), label: 'Chat'),
          const BottomNavigationBarItem(icon: Icon(FeatherIcons.creditCard), label: 'Wallet'),
        ],
      ),
    );
  }

  Widget _buildBalanceCard(BuildContext context, double convertedAmount) {
    return Container(
      padding: const EdgeInsets.all(25.0),
      decoration: BoxDecoration(
        color: Colors.orange,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: Colors.orange.withOpacity(0.4), blurRadius: 15, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Current Balance', style: GoogleFonts.lato(color: Colors.white, fontSize: 16)),
          const SizedBox(height: 10),
          Text(
            _formatCurrency(convertedAmount, _displayCurrency),
            style: GoogleFonts.lato(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold),
          ),
          if (!_ratesLoaded)
            Text('Loading exchange rates...', style: GoogleFonts.lato(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 15),
          _buildCurrencySelectionButtons(),
        ],
      ),
    );
  }

  Widget _buildCurrencySelectionButtons() {
    final currencies = ['KES', 'USD', 'EUR'];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: currencies.map((c) {
        final selected = _displayCurrency == c;
        return ChoiceChip(
          label: Text(c, style: GoogleFonts.lato(color: selected ? Colors.white : Colors.black87)),
          selected: selected,
          onSelected: (_) => setState(() => _displayCurrency = c),
          selectedColor: Colors.white.withOpacity(0.3),
          backgroundColor: Colors.white.withOpacity(0.1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        );
      }).toList(),
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _buildActionButton(context, FeatherIcons.creditCard, 'Add Funds', () {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add Funds Tapped')));
        }),
        _buildActionButton(context, FeatherIcons.send, 'Withdraw', () {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Withdraw Tapped')));
        }),
        _buildActionButton(context, FeatherIcons.refreshCw, 'History', () {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('View History Tapped')));
        }),
      ],
    );
  }

  Widget _buildActionButton(BuildContext context, IconData icon, String label, VoidCallback onTap) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(15)),
            child: Icon(icon, color: Colors.orange, size: 28),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: GoogleFonts.lato(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87)),
      ],
    );
  }

  Widget _buildTransactionHistory() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Recent Activity', style: GoogleFonts.lato(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
        const SizedBox(height: 15),
        ...rawTransactions.map((tx) {
          final amountStr = tx['amount'] as String;
          final converted = _formatTransaction(amountStr, _displayCurrency);
          final isNegative = amountStr.startsWith('-');
          return ListTile(
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (tx['color'] as Color).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(tx['icon'] as IconData, color: tx['color'] as Color, size: 20),
            ),
            title: Text(tx['title'] as String, style: GoogleFonts.lato(fontWeight: FontWeight.w600)),
            subtitle: Text(tx['date'] as String, style: GoogleFonts.lato(color: Colors.grey)),
            trailing: Text(
              converted,
              style: GoogleFonts.lato(fontWeight: FontWeight.bold, color: isNegative ? Colors.red : Colors.green),
            ),
          );
        }).toList(),
      ],
    );
  }
}