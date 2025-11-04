// lib/my_listings.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

class MyListingsPage extends StatefulWidget {
  const MyListingsPage({super.key});

  @override
  State<MyListingsPage> createState() => _MyListingsPageState();
}

class _MyListingsPageState extends State<MyListingsPage> {
  List<Map<String, dynamic>> _listings = [];
  bool _isLoading = true;

  // --- CURRENCY ---
  String _selectedCurrency = 'KES';
  final Map<String, double> _rates = {
    'USD': 1.0,
    'EUR': 0.92,
    'KWD': 0.31,
    'KES': 129.0,
  };
  bool _ratesLoading = true;
  // ----------------

  // --- State for Search ---
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";

  // Current user
  final User? _currentUser = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    if (_currentUser != null) {
      _loadMyListings();
    } else {
      setState(() => _isLoading = false);
    }
    _fetchRates();

    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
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
      if (mounted) setState(() => _ratesLoading = false);
    }
  }

  Future<void> _loadMyListings() async {
    if (_currentUser == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final query = FirebaseDatabase.instance
          .ref('house_listing')
          .orderByChild('ownerId')
          .equalTo(_currentUser!.uid);

      final snapshot = await query.get();
      final List<Map<String, dynamic>> loaded = [];

      if (snapshot.exists) {
        final data = snapshot.value as Map<dynamic, dynamic>;
        data.forEach((key, value) {
          final map = Map<String, dynamic>.from(value as Map);
          map['id'] = key;
          loaded.add(map);
        });
      }

      if (mounted) {
        setState(() {
          _listings = loaded;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to load listings: $e")),
        );
      }
    }
  }

  double _convertPrice(double originalPrice, String originalCurrency) {
    if (originalCurrency == _selectedCurrency) return originalPrice;
    final originalRate = _rates[originalCurrency] ?? 1.0;
    final targetRate = _rates[_selectedCurrency] ?? 1.0;
    if (originalRate == 0) return 0.0;
    final priceInUSD = originalPrice / originalRate;
    return priceInUSD * targetRate;
  }

  String _symbol() {
    return _selectedCurrency == 'KES'
        ? 'KSh'
        : _selectedCurrency == 'USD'
            ? '\$'
            : _selectedCurrency == 'EUR'
                ? 'EUR'
                : 'KWD';
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> filteredListings =
        _listings.where((listing) {
      if (_searchQuery.isEmpty) return true;
      final title = listing['title']?.toString().toLowerCase() ?? '';
      final location = listing['location']?.toString().toLowerCase() ?? '';
      final description = listing['description']?.toString().toLowerCase() ?? '';
      final type = listing['propertyType']?.toString().toLowerCase() ?? '';

      return title.contains(_searchQuery) ||
          location.contains(_searchQuery) ||
          description.contains(_searchQuery) ||
          type.contains(_searchQuery);
    }).toList();

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text("My Listings",
            style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 1,
        actions: [
          if (!_ratesLoading)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: _buildCurrencyDropdown(),
            ),
        ],
      ),
      body: _currentUser == null
          ? _buildLoggedOutView()
          : Column(
              children: [
                _buildSearchBar(),
                Expanded(
                  child: _isLoading
                      ? const Center(
                          child:
                              CircularProgressIndicator(color: Colors.orange))
                      : filteredListings.isEmpty
                          ? _buildEmptyState(isSearch: _searchQuery.isNotEmpty)
                          : RefreshIndicator(
                              onRefresh: _loadMyListings,
                              child: ListView.builder(
                                padding: const EdgeInsets.all(16),
                                itemCount: filteredListings.length,
                                itemBuilder: (context, i) {
                                  final listing = filteredListings[i];
                                  return _buildListingCard(listing, true);
                                },
                              ),
                            ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Colors.orange,
        onPressed: () => Navigator.pushNamed(context, '/list_property'),
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildLoggedOutView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(FeatherIcons.lock, size: 64, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text("Login Required",
              style:
                  GoogleFonts.lato(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text("Please log in to view your listings",
              style: GoogleFonts.lato(color: Colors.grey[600])),
        ],
      ),
    );
  }

  Widget _buildCurrencyDropdown() {
    return DropdownButton<String>(
      value: _selectedCurrency,
      underline: const SizedBox(),
      icon: const Icon(Icons.keyboard_arrow_down, size: 20),
      items: ['KES', 'USD', 'EUR', 'KWD'].map((c) {
        return DropdownMenuItem(
            value: c,
            child: Text(c, style: GoogleFonts.lato(fontSize: 14)));
      }).toList(),
      onChanged: (val) => setState(() => _selectedCurrency = val!),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      color: Colors.white,
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: "Search your listings...",
          hintStyle: GoogleFonts.lato(color: Colors.grey[600]),
          prefixIcon: Icon(FeatherIcons.search, color: Colors.grey[600]),
          filled: true,
          fillColor: Colors.grey[100],
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12.0),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 14.0),
        ),
      ),
    );
  }

  Widget _buildEmptyState({bool isSearch = false}) {
    if (isSearch) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(FeatherIcons.search, size: 80, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text("No results found",
                style: GoogleFonts.lato(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[700])),
            const SizedBox(height: 8),
            Text("Try adjusting your search terms.",
                style: GoogleFonts.lato(color: Colors.grey[600])),
          ],
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(FeatherIcons.home, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text("No listings found",
              style: GoogleFonts.lato(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[700])),
          const SizedBox(height: 8),
          Text("Tap the '+' button to add your first listing.",
              style: GoogleFonts.lato(color: Colors.grey[600])),
        ],
      ),
    );
  }

  Widget _buildListingCard(Map<String, dynamic> listing, bool isOwner) {
    final String title = listing['title'] ?? 'Untitled';
    final String location = listing['location'] ?? 'Unknown';
    final String description = listing['description'] ?? '';
    final String propertyType = listing['propertyType'] ?? '—';
    final double originalPrice =
        double.tryParse(listing['originalPrice'] ?? '0') ?? 0.0;
    final String originalCurrency = listing['originalCurrency'] ?? 'KES';
    final String coverUrl = listing['coverImageUrl'] ?? '';
    final String ownerName = listing['ownerName'] ?? 'Unknown';
    final String ownerAvatarUrl = listing['ownerAvatarUrl'] ?? '';
    final String beds = listing['beds']?.toString() ?? '0';
    final String toilets = listing['toilets']?.toString() ?? '0';

    final Map<String, dynamic> resources = (listing['resources'] is Map)
        ? Map<String, dynamic>.from(listing['resources'] as Map)
        : <String, dynamic>{};

    final convertedPrice = _convertPrice(originalPrice, originalCurrency);
    final symbol = _symbol();

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 12,
              spreadRadius: 1)
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: Image.network(
              coverUrl,
              height: 200,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                height: 200,
                color: Colors.grey[300],
                child:
                    const Icon(Icons.broken_image, size: 60, color: Colors.grey),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.poppins(
                            fontSize: 19, fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isOwner)
                      Row(
                        children: [
                          IconButton(
                            icon: const Icon(FeatherIcons.edit,
                                color: Colors.orange),
                            onPressed: () => _showEditDialog(listing),
                          ),
                          IconButton(
                            icon: const Icon(FeatherIcons.trash2,
                                color: Colors.red),
                            onPressed: () => _confirmDelete(listing['id']),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(FeatherIcons.home, size: 14, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      propertyType,
                      style: GoogleFonts.lato(
                          fontSize: 13,
                          color: Colors.grey[700],
                          fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(FeatherIcons.mapPin,
                        size: 15, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(location,
                          style: GoogleFonts.lato(
                              fontSize: 14, color: Colors.grey[700]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (description.isNotEmpty)
                  Text(description,
                      style:
                          GoogleFonts.lato(fontSize: 14, color: Colors.grey[800]),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                const SizedBox(height: 12),
                _buildResourcesRow(beds, toilets, resources),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: symbol == 'KSh'
                                    ? "$symbol${convertedPrice.toStringAsFixed(0)}"
                                    : "$symbol ${convertedPrice.toStringAsFixed(0)}",
                                style: GoogleFonts.lato(
                                    color: Colors.orange,
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold),
                              ),
                              TextSpan(
                                  text: " / month",
                                  style: GoogleFonts.lato(
                                      color: Colors.grey[600], fontSize: 14)),
                            ],
                          ),
                        ),
                        Text(
                            "Original: ${originalCurrency == 'KES' ? 'KSh' : originalCurrency} ${originalPrice.toStringAsFixed(0)}",
                            style: GoogleFonts.lato(
                                fontSize: 12, color: Colors.grey[500])),
                      ],
                    ),
                  ],
                ),
                const Divider(height: 32, thickness: 0.8),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: Colors.orange,
                      backgroundImage:
                          ownerAvatarUrl.isNotEmpty
                              ? NetworkImage(ownerAvatarUrl)
                              : null,
                      child: ownerAvatarUrl.isEmpty
                          ? const Icon(Icons.person,
                              size: 18, color: Colors.white)
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("Posted by",
                            style: GoogleFonts.lato(
                                fontSize: 12, color: Colors.grey[600])),
                        Text(ownerName,
                            style: GoogleFonts.lato(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.black87)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResourcesRow(
      String beds, String toilets, Map<String, dynamic> resources) {
    final List<Widget> icons = [];

    final Map<String, IconData> opts = {
      "wifi": FeatherIcons.wifi,
      "water": FeatherIcons.droplet,
      "token_electricity": Icons.bolt_outlined,
      "direct_electricity": Icons.power_outlined,
      "balcony": Icons.balcony_outlined,
    };

    resources.forEach((key, value) {
      if (value == true && opts.containsKey(key)) {
        icons.add(Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(opts[key], size: 17, color: Colors.orange),
        ));
      }
    });

    if (beds != '0') {
      icons.insert(
          0,
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.bed, size: 17, color: Colors.orange),
              const SizedBox(width: 4),
              Text(beds,
                  style:
                      GoogleFonts.lato(fontSize: 13, color: Colors.grey[700])),
            ]),
          ));
    }

    if (toilets != '0') {
      icons.insert(
          1,
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.bathtub_outlined,
                  size: 17, color: Colors.orange),
              const SizedBox(width: 4),
              Text(toilets,
                  style:
                      GoogleFonts.lato(fontSize: 13, color: Colors.grey[700])),
            ]),
          ));
    }

    return Wrap(children: icons);
  }

  void _showEditDialog(Map<String, dynamic> listing) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => EditListingDialog(
        listing: listing,
        onSave: (updated) async {
          await _updateListing(updated);
          Navigator.of(ctx).pop();
          _loadMyListings();
        },
        onCancel: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  Future<void> _updateListing(Map<String, dynamic> updated) async {
    try {
      final id = updated['id'];
      final dbRef = FirebaseDatabase.instance.ref('house_listing').child(id);

      List<String> newImageUrls = [];
      if (updated['newImageFiles'] != null &&
          (updated['newImageFiles'] as List).isNotEmpty) {
        final storage = FirebaseStorage.instance.ref();
        for (var file in updated['newImageFiles'] as List<File>) {
          final fileName =
              '${_currentUser!.uid}_${DateTime.now().millisecondsSinceEpoch}_${file.path.split('/').last}';
          final ref = storage.child('properties/$fileName');
          final snap = await ref.putFile(file);
          final url = await snap.ref.getDownloadURL();
          newImageUrls.add(url);
        }
      }

      final oldUrls = List<String>.from(updated['imageUrls'] ?? []);
      final finalUrls = [...oldUrls, ...newImageUrls];
      final coverUrl =
          finalUrls.isNotEmpty ? finalUrls[updated['coverImageIndex']] : '';

      await dbRef.update({
        'title': updated['title'],
        'location': updated['location'],
        'description': updated['description'],
        'originalPrice': updated['originalPrice'].toString(),
        'originalCurrency': updated['originalCurrency'],
        'beds': updated['beds'],
        'toilets': updated['toilets'],
        'resources': updated['resources'],
        'coverImageUrl': coverUrl,
        'imageUrls': finalUrls,
      });

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Listing updated!")));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Update failed: $e"), backgroundColor: Colors.red));
    }
  }

  void _confirmDelete(String id) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Listing?"),
        content: const Text("This action cannot be undone."),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel")),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await _deleteListing(id);
            },
            child: const Text("Delete", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteListing(String id) async {
    try {
      await FirebaseDatabase.instance.ref('house_listing').child(id).remove();
      setState(() {
        _listings.removeWhere((l) => l['id'] == id);
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Listing deleted")));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Delete failed: $e"), backgroundColor: Colors.red));
    }
  }
}

class EditListingDialog extends StatefulWidget {
  final Map<String, dynamic> listing;
  final Function(Map<String, dynamic>) onSave;
  final VoidCallback onCancel;

  const EditListingDialog(
      {super.key,
      required this.listing,
      required this.onSave,
      required this.onCancel});

  @override
  State<EditListingDialog> createState() => _EditListingDialogState();
}

class _EditListingDialogState extends State<EditListingDialog> {
  late TextEditingController _titleCtrl,
      _locationCtrl,
      _priceCtrl,
      _bedsCtrl,
      _toiletsCtrl,
      _descCtrl;
  late String _selectedCurrency;
  late Map<String, bool> _resources;
  late List<File> _imageFiles;
  late List<String> _existingImageUrls;
  late int _coverIndex;

  final _picker = ImagePicker();
  bool _uploading = false;
  final User? _currentUser = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.listing['title']);
    _locationCtrl = TextEditingController(text: widget.listing['location']);
    _descCtrl =
        TextEditingController(text: widget.listing['description'] ?? '');
    _priceCtrl =
        TextEditingController(text: widget.listing['originalPrice']);
    _bedsCtrl =
        TextEditingController(text: widget.listing['beds']?.toString() ?? '');
    _toiletsCtrl = TextEditingController(
        text: widget.listing['toilets']?.toString() ?? '');
    _selectedCurrency = widget.listing['originalCurrency'] ?? 'KES';
    _resources = Map<String, bool>.from(widget.listing['resources'] ?? {});
    _existingImageUrls =
        List<String>.from(widget.listing['imageUrls'] ?? []);
    _imageFiles = [];
    _coverIndex = 0;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text("Edit Listing",
          style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildTextField(_titleCtrl, "Title", FeatherIcons.edit3),
              const SizedBox(height: 12),
              _buildTextField(_locationCtrl, "Location", FeatherIcons.mapPin),
              const SizedBox(height: 12),
              _buildTextField(_descCtrl, "Description", FeatherIcons.fileText,
                  maxLines: 3),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                      child: _buildTextField(_bedsCtrl, "Beds", Icons.bed,
                          keyboardType: TextInputType.number)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _buildTextField(
                          _toiletsCtrl, "Toilets", Icons.bathtub_outlined,
                          keyboardType: TextInputType.number)),
                ],
              ),
              const SizedBox(height: 12),
              _buildCurrencyDropdown(),
              const SizedBox(height: 12),
              _buildTextField(
                  _priceCtrl, "Price in $_selectedCurrency", FeatherIcons.dollarSign,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true)),
              const SizedBox(height: 16),
              _buildResourcesSelector(),
              const SizedBox(height: 16),
              _buildImageEditor(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: widget.onCancel, child: const Text("Cancel")),
        ElevatedButton(
          onPressed: _uploading ? null : _save,
          style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
          child: _uploading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2))
              : const Text("Save"),
        ),
      ],
    );
  }

  Widget _buildTextField(
      TextEditingController ctrl, String hint, IconData icon,
      {int maxLines = 1,
      TextInputType keyboardType = TextInputType.text}) {
    return TextFormField(
      controller: ctrl,
      maxLines: maxLines,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: Colors.grey[600]),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey[50],
      ),
    );
  }

  Widget _buildCurrencyDropdown() {
    return DropdownButtonFormField<String>(
      value: _selectedCurrency,
      decoration: InputDecoration(
        labelText: "Currency",
        prefixIcon: const Icon(FeatherIcons.dollarSign),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey[50],
      ),
      items: ['KES', 'USD', 'EUR', 'KWD']
          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
          .toList(),
      onChanged: (v) => setState(() => _selectedCurrency = v!),
    );
  }

  Widget _buildResourcesSelector() {
    final Map<String, Map<String, dynamic>> opts = {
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Resources", style: GoogleFonts.lato(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        ...opts.entries.map((e) => CheckboxListTile(
              title: Text(e.value['label'] as String),
              secondary: Icon(e.value['icon'] as IconData, color: Colors.orange),
              value: _resources[e.key] ?? false,
              dense: true,
              onChanged: (v) => setState(() => _resources[e.key] = v ?? false),
            )),
      ],
    );
  }

  Widget _buildImageEditor() {
    final List<Map<String, dynamic>> allImages = [
      ..._existingImageUrls
          .map((url) => {'type': 'url', 'data': url} as Map<String, dynamic>),
      ..._imageFiles.map(
          (file) => {'type': 'file', 'data': file} as Map<String, dynamic>),
    ];
    final totalCount = allImages.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text("Images ($totalCount/12)",
                style: GoogleFonts.lato(fontWeight: FontWeight.w600)),
            if (totalCount < 12)
              TextButton.icon(
                onPressed: _pickImages,
                icon: const Icon(Icons.add_a_photo, size: 18),
                label: const Text("Add"),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8),
          itemCount: allImages.length,
          itemBuilder: (ctx, i) {
            final item = allImages[i];
            final isCover = i == _coverIndex;

            return GestureDetector(
              onTap: () => setState(() => _coverIndex = i),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: item['type'] == 'url'
                        ? Image.network(item['data'] as String,
                            fit: BoxFit.cover)
                        : Image.file(item['data'] as File, fit: BoxFit.cover),
                  ),
                  if (isCover)
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.orange, width: 3),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Align(
                        alignment: Alignment.bottomRight,
                        child: Padding(
                          padding: EdgeInsets.all(4),
                          child: Text("Cover",
                              style: TextStyle(
                                  color: Colors.orange,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 10)),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () => setState(() {
                        if (item['type'] == 'url') {
                          _existingImageUrls.remove(item['data'] as String);
                        } else {
                          _imageFiles.remove(item['data'] as File);
                        }
                        if (_coverIndex >= allImages.length - 1)
                          _coverIndex = 0;
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                            shape: BoxShape.circle, color: Colors.black54),
                        child: const Icon(Icons.close,
                            color: Colors.white, size: 16),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Future<void> _pickImages() async {
    final picked = await _picker.pickMultiImage(imageQuality: 80);
    if (picked.isNotEmpty) {
      for (var file in picked) {
        final original = File(file.path);
        final compressed = await FlutterImageCompress.compressWithFile(
            original.path,
            quality: 75,
            minWidth: 800,
            minHeight: 800);
        if (compressed != null) {
          final temp = File('${original.path}.compressed.jpg')
            ..writeAsBytesSync(compressed);
          _imageFiles.add(temp);
        }
        if (_imageFiles.length + _existingImageUrls.length >= 12) break;
      }
      setState(() {});
    }
  }

  Future<void> _save() async {
    if (_titleCtrl.text.isEmpty ||
        _locationCtrl.text.isEmpty ||
        _priceCtrl.text.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Fill required fields")));
      return;
    }
    
    if (_currentUser == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("You must be logged in.")));
      return;
    }

    setState(() => _uploading = true);

    final updated = {
      'id': widget.listing['id'],
      'title': _titleCtrl.text,
      'location': _locationCtrl.text,
      'description': _descCtrl.text,
      'originalPrice': double.tryParse(_priceCtrl.text) ?? 0.0,
      'originalCurrency': _selectedCurrency,
      'beds': _bedsCtrl.text,
      'toilets': _toiletsCtrl.text,
      'resources': _resources,
      'imageUrls': _existingImageUrls,
      'newImageFiles': _imageFiles,
      'coverImageIndex': _coverIndex,
    };

    await widget.onSave(updated);
    setState(() => _uploading = false);
  }
}