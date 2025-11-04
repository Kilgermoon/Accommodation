// lib/main.dart
// This is the complete, fully updated main.dart file for your Accommodation app.
// It includes all imports (with cached_network_image and intl for chat functionality),
// navigation to the new ChatListPage, and all existing features like property listing,
// search, categories, requests badge, etc.
// 
// To use: Replace your current main.dart with this. Ensure chat.dart is in lib/
// and pubspec.yaml has the required dependencies (cached_network_image, intl).

import 'dart:async';
import 'package:flutter/material.dart'; 
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart'; // For chat avatars
import 'package:intl/intl.dart'; // For chat timestamps
import 'firebase_options.dart';
import 'list_property.dart';
import 'sign_in_up_page.dart';
import 'favorites.dart';
import 'profile.dart';
import 'post_details.dart';
// NEW IMPORT: My Requests Page
import 'my_requests.dart'; 
// NEW IMPORT: Wallet Page
import 'wallet.dart'; 
// NEW IMPORT: Chat Page
import 'chat.dart'; 

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Accommodation',
      theme: ThemeData(
        primarySwatch: Colors.orange,
        scaffoldBackgroundColor: Colors.white,
        useMaterial3: true,
        textTheme: GoogleFonts.latoTextTheme(
          Theme.of(context).textTheme.apply(bodyColor: Colors.black87),
        ),
        iconTheme: const IconThemeData(color: Colors.black54),
      ),
      debugShowCheckedModeBanner: false,
      home: const HomePage(),
    );
  }
}

/* -------------------------------------------------------------------------- */
/* HOME PAGE                                                                  */
/* -------------------------------------------------------------------------- */
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedCategoryIndex = 0;
  int _selectedBottomNavIndex = 0;
  String _selectedCurrency = 'KES';

  late TextEditingController _searchController;
  String _searchQuery = "";

  final PageController _pageController = PageController();
  int _featuredPageIndex = 0;

  // NEW: Firebase reference for requests
  final DatabaseReference _requestsRef = FirebaseDatabase.instance.ref('property_requests');
  // NEW: State for the pending requests count stream
  late Stream<int> _pendingRequestsStream;


  final List<Map<String, dynamic>> _categories = [
    {"label": "House for Rent", "icon": FeatherIcons.home},
    {"label": "House for Sale", "icon": FeatherIcons.tag},
    {"label": "Land for Sale", "icon": FeatherIcons.globe},
    {"label": "Airbnb", "icon": FeatherIcons.sun},
  ];

  final Map<String, double> _rates = {
    'USD': 1.0,
    'EUR': 0.92,
    'KWD': 0.31,
    'KES': 129.0,
  };
  bool _ratesLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchRates();
    _searchController = TextEditingController();

    _pageController.addListener(() {
      if (_pageController.page?.round() != _featuredPageIndex) {
        setState(() {
          _featuredPageIndex = _pageController.page!.round();
        });
      }
    });
    
    // NEW: Initialize the pending requests stream
    _pendingRequestsStream = _createPendingRequestsStream();
  }

  // NEW: Method to create the stream that counts pending requests
  Stream<int> _createPendingRequestsStream() {
    return _requestsRef.onValue.map((event) {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || event.snapshot.value == null) return 0;

      int count = 0;
      final Map<dynamic, dynamic> allRequestsMap = event.snapshot.value as Map<dynamic, dynamic>;

      allRequestsMap.forEach((propertyId, propertyRequests) {
        (propertyRequests as Map<dynamic, dynamic>).forEach((requestId, requestData) {
          final request = Map<String, dynamic>.from(requestData);
          // Check if the request is for the current user's property AND is pending
          if (request['ownerId'] == user.uid && request['status'] == 'Pending') {
            count++;
          }
        });
      });
      return count;
    });
  }


  @override
  void dispose() {
    _searchController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _fetchRates() async {
    try {
      final resp = await http.get(
          Uri.parse('https://api.exchangerate-api.com/v4/latest/USD'));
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

    switch (index) {
      case 0:
        // Home
        break;
      case 1:
        // Favorites
        _handleFavoritesButton(context);
        break;
      case 2:
        // Messages/Requests (UPDATED)
        _handleMessagesButton(context);
        break;
      case 3:
        // Chat (UPDATED - NOW NAVIGATES TO REAL PAGE)
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ChatListPage()),
        );
        break;
      case 4:
        // Wallet (UPDATED)
        _handleWalletButton(context);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;

        return Scaffold(
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20.0, 40.0, 20.0, 16.0),
            children: [
              _buildCustomAppBar(user),
              const SizedBox(height: 20),
              // --- "Find homes near you" Text REMOVED ---
              _buildSearchBar(),
              const SizedBox(height: 24),
              _buildFeaturedListing(),
              const SizedBox(height: 24),
              _buildCategoryFilters(),
              const SizedBox(height: 24),
              Text(
                "Nearby your location",
                style: GoogleFonts.lato(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              _buildPropertyStream(user),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            backgroundColor: Colors.orange,
            onPressed: () => _handlePlusButton(context),
            child: const Icon(Icons.add, color: Colors.white),
          ),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _selectedBottomNavIndex,
            onTap: _onBottomNavTapped,
            type: BottomNavigationBarType.fixed, // Use fixed for 5 items
            selectedItemColor: Colors.orange,
            unselectedItemColor: Colors.grey[600], // Darker grey for labels
            backgroundColor: Colors.white,
            elevation: 8.0,
            showUnselectedLabels: true, // Show labels
            showSelectedLabels: true, // Show labels
            selectedFontSize: 12.0, // Explicitly set font size
            unselectedFontSize: 12.0,
            iconSize: 26.0, // Make icons bigger
            items: [
              const BottomNavigationBarItem(
                icon: Icon(FeatherIcons.home),
                label: 'Home',
              ),
              const BottomNavigationBarItem(
                icon: Icon(FeatherIcons.bookmark),
                label: 'Favorites',
              ),
              // UPDATED: Requests item with badge stream
              BottomNavigationBarItem(
                icon: _buildRequestsIconWithBadge(),
                label: 'Requests',
              ),
              const BottomNavigationBarItem(
                icon: Icon(FeatherIcons.messageSquare), // 'messageSquare' for chat
                label: 'Chat',
              ),
              const BottomNavigationBarItem(
                icon: Icon(FeatherIcons.creditCard), // 'creditCard' for Wallet
                label: 'Wallet',
              ),
            ],
          ),
        );
      },
    );
  }
  
  // NEW: Widget to build the icon with the dynamic badge
  Widget _buildRequestsIconWithBadge() {
    return StreamBuilder<int>(
      stream: _pendingRequestsStream,
      initialData: 0,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        
        // Return a standard icon if the user is not logged in or count is zero
        if (FirebaseAuth.instance.currentUser == null || count == 0) {
          return const Icon(FeatherIcons.bell);
        }

        // Return the icon wrapped in a Badge when there are pending requests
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

  // --------------------------------------------------------------
  // Profile Tap to Login if needed
  // --------------------------------------------------------------
  void _handleProfileTap(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ProfilePage()),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SignInUpPage(
            onLoginSuccess: () {
              if (mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const ProfilePage()),
                );
              }
            },
          ),
        ),
      );
    }
  }

  // --------------------------------------------------------------
  // FAB to List Property (requires login)
  // --------------------------------------------------------------
  void _handlePlusButton(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ListPropertyPage()),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SignInUpPage(
            onLoginSuccess: () {
              if (mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const ListPropertyPage()),
                );
              }
            },
          ),
        ),
      );
    }
  }

  // --------------------------------------------------------------
  // Favorites to Login if needed
  // --------------------------------------------------------------
  void _handleFavoritesButton(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const FavoritesPage()),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SignInUpPage(
            onLoginSuccess: () {
              if (mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const FavoritesPage()),
                );
              }
            },
          ),
        ),
      );
    }
  }

  // --------------------------------------------------------------
  // My Requests (Messages Index) to Login if needed
  // --------------------------------------------------------------
  void _handleMessagesButton(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const MyRequestsPage()),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SignInUpPage(
            onLoginSuccess: () {
              if (mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const MyRequestsPage()),
                );
              }
            },
          ),
        ),
      );
    }
  }

  // --------------------------------------------------------------
  // Wallet to Login if needed (Index 4) - NEW FUNCTION
  // --------------------------------------------------------------
  void _handleWalletButton(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const WalletPage()),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SignInUpPage(
            onLoginSuccess: () {
              if (mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const WalletPage()),
                );
              }
            },
          ),
        ),
      );
    }
  }

  // --------------------------------------------------------------
  // App Bar
  // --------------------------------------------------------------
  Widget _buildCustomAppBar(User? user) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        GestureDetector(
          onTap: () => _handleProfileTap(context),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Colors.orange,
                backgroundImage: (user?.photoURL != null &&
                        user!.photoURL!.isNotEmpty)
                    ? NetworkImage(user.photoURL!)
                    : null,
                child: (user?.photoURL == null || user!.photoURL!.isEmpty)
                    ? const Icon(Icons.person, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user != null
                        ? "Hello ${user.displayName ?? user.email!.split('@').first}"
                        : "Hello Guest",
                    style: GoogleFonts.lato(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  if (user != null)
                    Text(
                      "Welcome back!",
                      style: GoogleFonts.lato(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        IconButton(
          icon: Icon(FeatherIcons.settings, color: Colors.grey[700]),
          onPressed: () {},
        ),
      ],
    );
  }

  // --------------------------------------------------------------
  // Search Bar
  // --------------------------------------------------------------
  Widget _buildSearchBar() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _searchController,
            onChanged: (value) {
              setState(() {
                _searchQuery = value.toLowerCase();
              });
            },
            decoration: InputDecoration(
              hintText: "Search by location, price, etc.",
              hintStyle: TextStyle(color: Colors.grey[600]),
              prefixIcon: Icon(Icons.search, color: Colors.grey[600]),
              filled: true,
              fillColor: Colors.grey[200],
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.0),
                  borderSide: BorderSide.none),
              contentPadding: const EdgeInsets.symmetric(vertical: 14.0),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          decoration: BoxDecoration(
            color: Colors.orange,
            borderRadius: BorderRadius.circular(12.0),
          ),
          child: IconButton(
            icon: const Icon(FeatherIcons.sliders, color: Colors.white),
            onPressed: () {},
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------
  // Featured Listing Carousel
  // --------------------------------------------------------------
  Widget _buildFeaturedListing() {
    final List<Map<String, String>> featured = [
      {
        "image":
            "https://images.unsplash.com/photo-1568605114967-8130f3a36994?ixlib=rb-4.0.3&auto=format&fit=crop&w=1740&q=80",
        "title": "The Summit Residence",
        "location": "Fravelond, Francisco, CA",
        "rating": "4.9"
      },
      {
        "image":
            "https://images.unsplash.com/photo-1600596542815-ffad4c1539a9?ixlib=rb-4.0.3&auto=format&fit=crop&w=1740&q=80",
        "title": "Ocean View Villa",
        "location": "Malibu, California",
        "rating": "4.8"
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Recommended for you",
          style: GoogleFonts.lato(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 250,
          child: PageView.builder(
            controller: _pageController,
            itemCount: featured.length,
            itemBuilder: (context, index) {
              final item = featured[index];
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 4.0),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20.0),
                      child: Image.network(
                        item["image"]!,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20.0),
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withOpacity(0.7),
                            Colors.transparent
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 16,
                      right: 16,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.9),
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          icon: Icon(Icons.favorite_border,
                              color: Colors.grey[700]),
                          onPressed: () {},
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 16,
                      left: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item["title"]!,
                            style: GoogleFonts.lato(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Row(
                            children: [
                              Icon(FeatherIcons.mapPin,
                                  size: 14, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                item["location"]!,
                                style: GoogleFonts.lato(
                                    color: Colors.white, fontSize: 14),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Icon(Icons.star,
                                  size: 14, color: Colors.yellow),
                              const SizedBox(width: 4),
                              Text(
                                item["rating"]!,
                                style: GoogleFonts.lato(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            featured.length,
            (index) => AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              height: 8,
              width: _featuredPageIndex == index ? 24 : 8,
              decoration: BoxDecoration(
                color: _featuredPageIndex == index
                    ? Colors.orange
                    : Colors.grey[300],
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------
  // Category Chips
  // --------------------------------------------------------------
  Widget _buildCategoryFilters() {
    return SizedBox(
      height: 45,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _categories.length,
        itemBuilder: (context, index) {
          final cat = _categories[index];
          final isSelected = _selectedCategoryIndex == index;
          return GestureDetector(
            onTap: () => setState(() => _selectedCategoryIndex = index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              margin: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                color: isSelected ? Colors.grey[900] : Colors.grey[200],
                borderRadius: BorderRadius.circular(12.0),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    cat["label"],
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // --------------------------------------------------------------
  // Property Stream
  // --------------------------------------------------------------
  Widget _buildPropertyStream(User? user) {
    final selectedLabel = _categories[_selectedCategoryIndex]["label"];
    final db = FirebaseDatabase.instance.ref().child('house_listing');

    return StreamBuilder<DatabaseEvent>(
      stream: db.onValue,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
              child: Text("Error: ${snapshot.error}",
                  style: const TextStyle(color: Colors.red)));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
          return Center(
            child: Column(
              children: [
                Icon(FeatherIcons.home, size: 64, color: Colors.grey[400]),
                const SizedBox(height: 16),
                Text("No $selectedLabel yet",
                    style: TextStyle(color: Colors.grey[600], fontSize: 16)),
                const SizedBox(height: 8),
                const Text("Be the first to list!",
                    style: TextStyle(color: Colors.orange)),
              ],
            ),
          );
        }

        final raw = snapshot.data!.snapshot.value as Map<dynamic, dynamic>;
        final List<Map<String, dynamic>> allProperties = [];
        raw.forEach((key, value) {
          final propertyMap = Map<String, dynamic>.from(value as Map);
          propertyMap['id'] = key;
          allProperties.add(propertyMap);
        });

        final List<Map<String, dynamic>> categoryProperties = allProperties
            .where((prop) => prop['propertyType'] == selectedLabel)
            .toList();

        final List<Map<String, dynamic>> filteredProperties;
        if (_searchQuery.isEmpty) {
          filteredProperties = categoryProperties;
        } else {
          filteredProperties = categoryProperties.where((prop) {
            final titleLower = prop['title']?.toString().toLowerCase() ?? '';
            final locationLower =
                prop['location']?.toString().toLowerCase() ?? '';
            return titleLower.contains(_searchQuery) ||
                locationLower.contains(_searchQuery);
          }).toList();
        }

        if (filteredProperties.isEmpty) {
          return Center(
            child: Column(
              children: [
                Icon(FeatherIcons.search, size: 64, color: Colors.grey[400]),
                const SizedBox(height: 16),
                Text(
                  _searchQuery.isEmpty
                      ? "No $selectedLabel found"
                      : "No results for '$_searchQuery'",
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
            final property = filteredProperties[i];
            return PropertyCard(
              property: property,
              propertyId: property['id'] ?? '',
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

/* -------------------------------------------------------------------------- */
/* PROPERTY CARD                                                              */
/* -------------------------------------------------------------------------- */
class PropertyCard extends StatefulWidget {
  final Map<String, dynamic> property;
  final String propertyId;
  final String displayCurrency;
  final Map<String, double> rates;
  final User? currentUser;

  const PropertyCard({
    super.key,
    required this.property,
    required this.propertyId,
    required this.displayCurrency,
    required this.rates,
    this.currentUser,
  });

  @override
  State<PropertyCard> createState() => _PropertyCardState();
}

class _PropertyCardState extends State<PropertyCard> {
  double _convertPrice() {
    final originalPrice =
        double.tryParse(widget.property["originalPrice"] ?? '0') ?? 0.0;
    final originalCurrency = widget.property["originalCurrency"] ?? 'USD';
    final rate = widget.rates[originalCurrency] ?? 1.0;
    final priceInUSD = (rate > 0) ? (originalPrice / rate) : 0.0;
    return priceInUSD * (widget.rates[widget.displayCurrency] ?? 1.0);
  }

  String _symbol() {
    return widget.displayCurrency == 'USD'
        ? 'USD'
        : widget.displayCurrency == 'EUR'
            ? 'EUR'
            : widget.displayCurrency == 'KWD'
                ? 'KWD'
                : 'KSh';
  }

  final Map<String, Map<String, dynamic>> _resourceOptions = {
    'wifi': {'label': 'WiFi', 'icon': FeatherIcons.wifi},
    'water': {'label': 'Water', 'icon': FeatherIcons.droplet},
    'token_electricity': {
      'label': 'Token Electricity',
      'icon': Icons.bolt_outlined
    },
    'direct_electricity': {
      'label': 'Direct Electricity',
      'icon': Icons.power_outlined
    },
    'balcony': {'label': 'Balcony', 'icon': Icons.balcony_outlined},
  };

  Widget _buildResourcesWidget() {
    final Map<String, bool> resources =
        (widget.property["resources"] as Map<dynamic, dynamic>?)
                ?.cast<String, bool>() ??
            {};

    final List<Widget> items = [];

    // Beds
    final beds = widget.property['beds']?.toString() ?? '0';
    if (beds.isNotEmpty && beds != '0') {
      items.add(_buildItem(Icons.bed, beds));
    }

    // Toilets
    final toilets = widget.property['toilets']?.toString() ?? '0';
    if (toilets.isNotEmpty && toilets != '0') {
      items.add(_buildItem(Icons.bathtub_outlined, toilets));
    }

    // Other resources
    resources.forEach((key, value) {
      if (value == true && _resourceOptions.containsKey(key)) {
        final icon = _resourceOptions[key]!['icon'] as IconData;
        items.add(
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Icon(icon, size: 16, color: Colors.orange),
          ),
        );
      }
    });

    if (items.isEmpty) return const SizedBox(height: 16);

    return Wrap(
      spacing: 8.0,
      runSpacing: 4.0,
      children: items,
    );
  }

  Widget _buildItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.orange),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl = widget.property["coverImageUrl"] ?? '';
    final converted = _convertPrice().toStringAsFixed(0);
    final symbol = _symbol();
    final title = widget.property["title"] ?? 'Untitled';
    final location = widget.property["location"] ?? 'No location';

    // Owner Info
    final ownerName = widget.property["ownerName"] ?? 'Anonymous';
    final ownerAvatarUrl = widget.property["ownerAvatarUrl"] ?? '';

    // Property type logic
    final isForSale = widget.property["propertyType"] == "House for Sale" ||
        widget.property["propertyType"] == "Land for Sale";
    final isAirbnb = widget.property["propertyType"] == "Airbnb";

    // Dynamic price suffix
    final String priceSuffix = isAirbnb
        ? " / night"
        : isForSale
            ? ""
            : " / month";

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PostDetailsPage(property: widget.property),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(12.0),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.0),
          border: Border.all(color: Colors.grey[200]!),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12.0),
              child: Hero(
                tag: 'cover_${widget.property["id"]}',
                child: Image.network(
                  imageUrl,
                  height: 120,
                  width: 120,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    height: 120,
                    width: 120,
                    color: Colors.grey[300],
                    child: const Icon(Icons.broken_image, size: 40),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: SizedBox(
                height: 140, // fixed overflow
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.lato(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          location,
                          style: GoogleFonts.lato(
                            fontSize: 14,
                            color: Colors.grey[700],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        _buildResourcesWidget(),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Price with dynamic suffix
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: symbol == 'KSh'
                                    ? "$symbol$converted"
                                    : "$symbol $converted",
                                style: GoogleFonts.lato(
                                  color: Colors.orange,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (priceSuffix.isNotEmpty)
                                TextSpan(
                                  text: priceSuffix,
                                  style: GoogleFonts.lato(
                                    color: Colors.grey[600],
                                    fontSize: 13,
                                  ),
                                ),
                            ],
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                        const SizedBox(height: 4),
                        // Owner Avatar + Name
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 10,
                              backgroundColor: Colors.orange.shade100,
                              backgroundImage: ownerAvatarUrl.isNotEmpty
                                  ? NetworkImage(ownerAvatarUrl)
                                  : null,
                              child: ownerAvatarUrl.isEmpty
                                  ? Icon(FeatherIcons.user,
                                      size: 12, color: Colors.orange.shade700)
                                  : null,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              "by $ownerName",
                              style: GoogleFonts.lato(
                                fontSize: 12,
                                color: Colors.orange.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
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
    );
  }
}