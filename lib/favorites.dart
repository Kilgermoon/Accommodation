// lib/favorites.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'main.dart';
import 'my_requests.dart';
import 'wallet.dart';
import 'sign_in_up_page.dart';
import 'chat.dart'; // <-- Import ChatListPage

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key});

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  String _selectedCurrency = 'KES';
  final Map<String, double> _rates = {
    'USD': 1.0,
    'EUR': 0.92,
    'KWD': 0.31,
    'KES': 129.0,
  };
  bool _ratesLoading = true;

  late TextEditingController _searchController;
  String _searchQuery = "";

  int _selectedBottomNavIndex = 1;

  // Pending Requests Stream
  final DatabaseReference _requestsRef = FirebaseDatabase.instance.ref('property_requests');
  late Stream<int> _pendingRequestsStream;

  // Unread Messages Stream
  late Stream<int> _unreadMessagesStream;

  @override
  void initState() {
    super.initState();
    _fetchRates();
    _searchController = TextEditingController();
    _pendingRequestsStream = _createPendingRequestsStream();
    _unreadMessagesStream = _createUnreadMessagesStream();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  Future<void> _fetchRates() async {
    try {
      final resp = await http.get(Uri.parse('https://api.exchangerate-api.com/v4/latest/USD'));
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        if (mounted) {
          setState(() {
            _rates['EUR'] = data['rates']['EUR'];
            _rates['KWD'] = data['rates']['KWD'];
            _rates['KES'] = data['rates']['KES'];
            _ratesLoading = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _ratesLoading = false);
      }
    }
  }

  void _onBottomNavTapped(int index) {
    setState(() {
      _selectedBottomNavIndex = index;
    });

    final user = FirebaseAuth.instance.currentUser;

    switch (index) {
      case 0:
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomePage()),
        );
        break;
      case 1:
        break;
      case 2:
        if (user != null) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const MyRequestsPage()),
          );
        } else {
          _navigateToLoginThen(context, const MyRequestsPage());
        }
        break;
      case 3:
        if (user != null) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ChatListPage()),
          );
        } else {
          _navigateToLoginThen(context, const ChatListPage());
        }
        break;
      case 4:
        if (user != null) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const WalletPage()),
          );
        } else {
          _navigateToLoginThen(context, const WalletPage());
        }
        break;
    }
  }

  void _navigateToLoginThen(BuildContext context, Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SignInUpPage(
          onLoginSuccess: () {
            if (mounted) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => page),
              );
            }
          },
        ),
      ),
    );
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
          title: Text("Favorites", style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
          elevation: 1,
          automaticallyImplyLeading: false,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(FeatherIcons.logIn, size: 64, color: Colors.orange),
              const SizedBox(height: 16),
              Text("Please log in to view favorites", style: GoogleFonts.lato(fontSize: 16)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => _navigateToLoginThen(context, const FavoritesPage()),
                child: Text("Log In"),
              ),
            ],
          ),
        ),
      );
    }

    final db = FirebaseDatabase.instance.ref('users').child(user.uid).child('favorites');

    return Scaffold(
      appBar: AppBar(
        title: Text("Favorites", style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 1,
        automaticallyImplyLeading: false,
        actions: [
          if (!_ratesLoading)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: _buildCurrencySelector(),
            )
          else
            const SizedBox(width: 16),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            _buildSearchBar(),
            const SizedBox(height: 16),
            Expanded(child: _buildFavoritesStream(user, db)),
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

  Widget _buildSearchBar() {
    return TextField(
      controller: _searchController,
      onChanged: (val) => setState(() => _searchQuery = val.toLowerCase()),
      decoration: InputDecoration(
        hintText: "Search favorites...",
        prefixIcon: const Icon(FeatherIcons.search, color: Colors.orange),
        filled: true,
        fillColor: Colors.grey[100],
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12.0), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(vertical: 14.0),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                icon: Icon(Icons.clear, color: Colors.grey[600]),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = "");
                },
              )
            : null,
      ),
    );
  }

  Widget _buildCurrencySelector() {
    final currencies = [
      {'code': 'KES', 'symbol': 'KSh'},
      {'code': 'USD', 'symbol': '\$'},
      {'code': 'EUR', 'symbol': 'EUR'},
      {'code': 'KWD', 'symbol': 'KWD'},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Show prices in:", style: GoogleFonts.lato(fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        SizedBox(
          height: 50,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: currencies.length,
            itemBuilder: (context, index) {
              final c = currencies[index];
              final selected = _selectedCurrency == c['code'];
              return Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: ChoiceChip(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(c['symbol']!, style: GoogleFonts.lato(fontSize: 14)),
                      const SizedBox(width: 4),
                      Text(c['code']!, style: GoogleFonts.lato(fontSize: 14)),
                    ],
                  ),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedCurrency = c['code']!),
                  selectedColor: Colors.orange,
                  backgroundColor: Colors.grey[100],
                  labelStyle: GoogleFonts.lato(
                    color: selected ? Colors.white : Colors.black87,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFavoritesStream(User user, DatabaseReference db) {
    return StreamBuilder<DatabaseEvent>(
      stream: db.onValue,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text("Error: ${snapshot.error}", style: const TextStyle(color: Colors.red)));
        }
        if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
          return Center(
            child: Column(
              children: [
                Icon(FeatherIcons.heart, size: 64, color: Colors.grey[400]),
                const SizedBox(height: 16),
                Text("No favorites yet", style: TextStyle(color: Colors.grey[600], fontSize: 16)),
                const SizedBox(height: 8),
                Text("Tap the heart icon on a listing to save it", style: TextStyle(color: Colors.grey[500])),
              ],
            ),
          );
        }

        final raw = snapshot.data!.snapshot.value as Map<dynamic, dynamic>;
        final List<Map<String, dynamic>> allProperties = [];
        final List<String> allPropertyIds = [];

        raw.forEach((key, value) {
          allProperties.add(Map<String, dynamic>.from(value as Map));
          allPropertyIds.add(key as String);
        });

        final List<Map<String, dynamic>> filteredProperties = [];
        final List<String> filteredPropertyIds = [];

        if (_searchQuery.isEmpty) {
          filteredProperties.addAll(allProperties);
          filteredPropertyIds.addAll(allPropertyIds);
        } else {
          for (int i = 0; i < allProperties.length; i++) {
            final prop = allProperties[i];
            final titleLower = prop['title'].toString().toLowerCase();
            final locationLower = prop['location'].toString().toLowerCase();

            if (titleLower.contains(_searchQuery) || locationLower.contains(_searchQuery)) {
              filteredProperties.add(prop);
              filteredPropertyIds.add(allPropertyIds[i]);
            }
          }
        }

        if (filteredProperties.isEmpty) {
          return Center(
            child: Column(
              children: [
                Icon(FeatherIcons.search, size: 64, color: Colors.grey[400]),
                const SizedBox(height: 16),
                Text(
                  _searchQuery.isEmpty ? "No favorites yet" : "No results for '$_searchQuery'",
                  style: TextStyle(color: Colors.grey[600], fontSize: 16),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: filteredProperties.length,
          itemBuilder: (context, i) {
            return PropertyCard(
              property: filteredProperties[i],
              propertyId: filteredPropertyIds[i],
              displayCurrency: _selectedCurrency,
              rates: _rates,
              currentUser: user,
            );
          },
          separatorBuilder: (_, __) => const SizedBox(height: 20),
        );
      },
    );
  }
}