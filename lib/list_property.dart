// lib/list_property.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
// Navigation imports
import 'profile.dart';
import 'sign_in_up_page.dart';

class ListPropertyPage extends StatefulWidget {
  const ListPropertyPage({super.key});

  @override
  State<ListPropertyPage> createState() => _ListPropertyPageState();
}

class _ListPropertyPageState extends State<ListPropertyPage> {
  // --- Form Controllers ---
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _locationCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  final TextEditingController _priceCtrl = TextEditingController();
  final TextEditingController _bedsCtrl = TextEditingController(text: '0');
  final TextEditingController _toiletsCtrl = TextEditingController(text: '0');
  final TextEditingController _landSizeCtrl = TextEditingController();

  // --- State Variables ---
  String _selectedCurrency = 'KES';
  String? _propertyType;

  final List<String> _propertyTypes = [
    'House for Rent',
    'House for Sale',
    'Land for Sale',
    'Airbnb'
  ];

  Map<String, bool> _resources = {
    'wifi': false,
    'water': false,
    'token_electricity': false,
    'direct_electricity': false,
    'balcony': false,
  };
  List<File> _imageFiles = [];
  int _coverImageIndex = 0;
  bool _isUploading = false;

  // --- User and Auth ---
  final User? _currentUser = FirebaseAuth.instance.currentUser;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _bedsCtrl.dispose();
    _toiletsCtrl.dispose();
    _landSizeCtrl.dispose();
    super.dispose();
  }

  // -----------------------------------------------------------------
  // IMAGE HANDLERS & FIREBASE UPLOAD
  // -----------------------------------------------------------------

  Future<void> _pickImages() async {
    final maxPicks = 12 - _imageFiles.length;
    if (maxPicks <= 0) {
      _showSnackbar("Maximum of 12 images reached.");
      return;
    }

    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(imageQuality: 80);

    if (picked.isNotEmpty) {
      setState(() => _isUploading = true);
      int count = 0;
      for (var file in picked) {
        if (count >= maxPicks) break;
        final original = File(file.path);

        final compressed = await FlutterImageCompress.compressWithFile(
            original.path,
            quality: 75,
            minWidth: 800,
            minHeight: 800);

        if (compressed != null) {
          final temp = File(p.join(
              (await getTemporaryDirectory()).path,
              'compressed_${DateTime.now().millisecondsSinceEpoch}.jpg'))
            ..writeAsBytesSync(compressed);
          _imageFiles.add(temp);
          count++;
        } else {
          _showSnackbar("Failed to compress an image.");
        }
      }
      setState(() => _isUploading = false);
    }
  }

  void _removeImage(int index) {
    setState(() {
      if (index >= 0 && index < _imageFiles.length) {
        _imageFiles.removeAt(index);
        if (_coverImageIndex >= _imageFiles.length) {
          _coverImageIndex = _imageFiles.isEmpty ? 0 : 0;
        }
      }
    });
  }

  Future<List<String>> _uploadImages() async {
    if (_currentUser == null) return [];

    final storage = FirebaseStorage.instance.ref();
    final List<String> imageUrls = [];

    for (var file in _imageFiles) {
      final fileName =
          '${_currentUser!.uid}_${DateTime.now().millisecondsSinceEpoch}_${p.basename(file.path)}';
      final ref = storage.child('properties/$fileName');
      final snap = await ref.putFile(file);
      final url = await snap.ref.getDownloadURL();
      imageUrls.add(url);
    }
    return imageUrls;
  }

  Future<void> _saveListing() async {
    if (!_formKey.currentState!.validate()) return;
    if (_imageFiles.isEmpty) {
      _showSnackbar("Please upload at least one image.");
      return;
    }
    if (_currentUser == null) {
      _showSnackbar("You must be logged in to list a property.");
      return;
    }

    setState(() => _isUploading = true);

    try {
      final imageUrls = await _uploadImages();

      final userRef = FirebaseDatabase.instance.ref('users').child(_currentUser!.uid);
      final userSnapshot = await userRef.get();
      final userData = userSnapshot.value as Map<dynamic, dynamic>?;

      final String username = _currentUser!.displayName ??
          (userData?['name'] ?? _currentUser!.email?.split('@').first ?? 'Anonymous User');

      final coverImageUrl = imageUrls.isNotEmpty && _coverImageIndex < imageUrls.length
          ? imageUrls[_coverImageIndex]
          : (imageUrls.isNotEmpty ? imageUrls[0] : '');

      final newListing = {
        'ownerId': _currentUser!.uid,
        'ownerName': username,
        'ownerAvatarUrl': userData?['profileImageUrl'] ?? _currentUser!.photoURL ?? '',
        'title': _titleCtrl.text.trim(),
        'location': _locationCtrl.text.trim(),
        'description': _descCtrl.text.trim(),
        'originalPrice': _priceCtrl.text.trim(),
        'originalCurrency': _selectedCurrency,
        'propertyType': _propertyType,
        'beds': _propertyType == 'Land for Sale' ? 0 : int.tryParse(_bedsCtrl.text) ?? 0,
        'toilets': _propertyType == 'Land for Sale' ? 0 : int.tryParse(_toiletsCtrl.text) ?? 0,
        'landSize': _propertyType == 'Land for Sale' ? _landSizeCtrl.text.trim() : '',
        // FIXED: Always save as Map<String, bool> — even if empty
        'resources': _propertyType == 'Land for Sale'
            ? <String, bool>{}
            : _resources,
        'coverImageUrl': coverImageUrl,
        'imageUrls': imageUrls,
        'timestamp': ServerValue.timestamp,
      };

      await FirebaseDatabase.instance.ref('house_listing').push().set(newListing);

      _showSnackbar("Property listed successfully!");
      _resetForm();
      Navigator.of(context).pop();
    } catch (e) {
      print("Firebase Listing Error: $e");
      _showSnackbar("Listing failed. Check your network or permissions.");
    } finally {
      setState(() => _isUploading = false);
    }
  }

  // -----------------------------------------------------------------
  // UTILITY
  // -----------------------------------------------------------------

  void _resetForm() {
    _titleCtrl.clear();
    _locationCtrl.clear();
    _descCtrl.clear();
    _priceCtrl.clear();
    _bedsCtrl.text = '0';
    _toiletsCtrl.text = '0';
    _landSizeCtrl.clear();
    setState(() {
      _selectedCurrency = 'KES';
      _propertyType = null;
      _resources = Map.fromEntries(_resources.keys.map((k) => MapEntry(k, false)));
      _imageFiles = [];
      _coverImageIndex = 0;
      _isUploading = false;
    });
  }

  void _showSnackbar(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
      );
    }
  }

  Widget _buildSpacer() => const SizedBox(height: 12);

  Widget _buildSectionCard({required String title, required List<Widget> children}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: GoogleFonts.lato(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.black87)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey[200]!),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    );
  }

  // -----------------------------------------------------------------
  // Profile Avatar in AppBar
  // -----------------------------------------------------------------
  Widget _buildProfileAvatar(BuildContext context) {
    final user = _currentUser;
    final onTap = () {
      if (user != null) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfilePage()));
      } else {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SignInUpPage()));
      }
    };

    final String username = user?.displayName ??
        (user?.email?.split('@').first ?? 'Guest');

    return Padding(
      padding: const EdgeInsets.only(right: 16.0),
      child: GestureDetector(
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Colors.orange.shade100,
              backgroundImage: user?.photoURL != null ? NetworkImage(user!.photoURL!) : null,
              child: user?.photoURL == null
                  ? Icon(FeatherIcons.user, color: Colors.orange.shade700, size: 20)
                  : null,
            ),
            const SizedBox(width: 8),
            Text(
              username,
              style: GoogleFonts.lato(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_currentUser == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text("List Property", style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
          elevation: 1,
        ),
        body: _buildLoggedOutView(),
      );
    }

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text("List New Property", style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 1,
        actions: [_buildProfileAvatar(context)],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Group 1: Basic Information
              _buildSectionCard(
                title: "Basic Information",
                children: [
                  _buildTextField(_titleCtrl, "Property Title", FeatherIcons.home),
                  _buildSpacer(),
                  _buildTextField(_locationCtrl, "Location", FeatherIcons.mapPin),
                  _buildSpacer(),
                  _buildPropertyTypeDropdown(),
                  _buildSpacer(),
                  _buildPriceField(),
                  _buildSpacer(),
                  _buildCurrencyDropdown(),
                ],
              ),
              _buildSpacer(),

              // Group 2: Property Details
              if (_propertyType == 'Land for Sale')
                _buildSectionCard(
                  title: "Land Details",
                  children: [
                    _buildTextField(_landSizeCtrl, "Land Size (e.g., 50x100 ft)", FeatherIcons.maximize2),
                  ],
                )
              else
                _buildSectionCard(
                  title: "Property Details",
                  children: [
                    _buildBedsToiletsRow(),
                    _buildSpacer(),
                    _buildTextField(_descCtrl, "Description (optional)", FeatherIcons.fileText, maxLines: 4),
                  ],
                ),
              _buildSpacer(),

              // Group 3: Amenities (disabled for land)
              if (_propertyType != 'Land for Sale')
                _buildSectionCard(
                  title: "Amenities & Resources",
                  children: [_buildResourcesSelector()],
                ),
              _buildSpacer(),

              // Group 4: Images
              _buildSectionCard(
                title: "Property Images",
                children: [_buildImageUploader()],
              ),
              _buildSpacer(),

              // Post Button
              _buildPostButton(),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoggedOutView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(FeatherIcons.lock, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text("Login Required", style: GoogleFonts.lato(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text("Please sign in to list a property", style: GoogleFonts.lato(color: Colors.grey[600])),
        ],
      ),
    );
  }

  Widget _buildTextField(TextEditingController ctrl, String hint, IconData icon,
      {int maxLines = 1, TextInputType keyboardType = TextInputType.text}) {
    final bool isDisabled = _propertyType == 'Land for Sale' && (hint.contains("Beds") || hint.contains("Toilets"));
    return Opacity(
      opacity: isDisabled ? 0.5 : 1.0,
      child: IgnorePointer(
        ignoring: isDisabled,
        child: TextFormField(
          controller: ctrl,
          maxLines: maxLines,
          keyboardType: keyboardType,
          enabled: !isDisabled,
          validator: (value) {
            if (hint.contains("Title") || hint.contains("Location") || hint.contains("Price")) {
              if (value == null || value.trim().isEmpty) return '$hint is required.';
            }
            if (hint.contains("Land Size") && _propertyType == 'Land for Sale') {
              if (value == null || value.trim().isEmpty) return 'Land size is required.';
            }
            return null;
          },
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, color: Colors.grey[600]),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.orange, width: 2)),
            filled: true,
            fillColor: Colors.grey[100],
            contentPadding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 12.0),
          ),
        ),
      ),
    );
  }

  Widget _buildPropertyTypeDropdown() {
    return DropdownButtonFormField<String>(
      value: _propertyType,
      decoration: InputDecoration(
        labelText: "Property Type",
        prefixIcon: const Icon(FeatherIcons.filter),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.orange, width: 2)),
        filled: true,
        fillColor: Colors.grey[100],
        contentPadding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 12.0),
      ),
      items: _propertyTypes
          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
          .toList(),
      onChanged: (v) {
        setState(() {
          _propertyType = v;
          if (v == 'Land for Sale') {
            _bedsCtrl.text = '0';
            _toiletsCtrl.text = '0';
            _resources.updateAll((key, value) => false);
          }
        });
      },
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Property type is required.';
        }
        return null;
      },
    );
  }

  Widget _buildCurrencyDropdown() {
    return DropdownButtonFormField<String>(
      value: _selectedCurrency,
      decoration: InputDecoration(
        labelText: "Price Currency",
        prefixIcon: const Icon(FeatherIcons.dollarSign),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.orange, width: 2)),
        filled: true,
        fillColor: Colors.grey[100],
        contentPadding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 12.0),
      ),
      items: ['KES', 'USD', 'EUR', 'KWD']
          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
          .toList(),
      onChanged: (v) => setState(() => _selectedCurrency = v!),
    );
  }

  Widget _buildPriceField() {
    final isForSale = _propertyType == 'House for Sale' || _propertyType == 'Land for Sale';
    final isAirbnb = _propertyType == 'Airbnb';
    String hintText;
    String suffixText;

    if (isAirbnb) {
      hintText = "Price per Night (e.g., 5000)";
      suffixText = " / night";
    } else if (isForSale) {
      hintText = "Sale Price (e.g., 5000000)";
      suffixText = " (One-time)";
    } else {
      hintText = "Rental Price per Month (e.g., 25000)";
      suffixText = " / month";
    }

    return TextFormField(
      controller: _priceCtrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (value) {
        if (value == null || value.trim().isEmpty) return 'Price is required.';
        if (double.tryParse(value) == null) return 'Enter a valid number.';
        return null;
      },
      decoration: InputDecoration(
        hintText: hintText,
        prefixIcon: const Icon(FeatherIcons.tag),
        suffixText: _selectedCurrency + suffixText,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.orange, width: 2)),
        filled: true,
        fillColor: Colors.grey[100],
        contentPadding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 12.0),
      ),
    );
  }

  Widget _buildBedsToiletsRow() {
    return Row(
      children: [
        Expanded(
            child: _buildTextField(_bedsCtrl, "Beds", Icons.bed, keyboardType: TextInputType.number)),
        const SizedBox(width: 12),
        Expanded(
            child: _buildTextField(_toiletsCtrl, "Toilets", Icons.bathtub_outlined, keyboardType: TextInputType.number)),
      ],
    );
  }

  Widget _buildResourcesSelector() {
    final Map<String, Map<String, dynamic>> opts = {
      'wifi': {'label': 'WiFi', 'icon': FeatherIcons.wifi},
      'water': {'label': 'Water Supply', 'icon': FeatherIcons.droplet},
      'token_electricity': {'label': 'Token Electricity', 'icon': Icons.bolt_outlined},
      'direct_electricity': {'label': 'Direct Electricity', 'icon': Icons.power_outlined},
      'balcony': {'label': 'Balcony/Patio', 'icon': Icons.balcony_outlined},
    };

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: opts.entries.map((e) {
          final isSelected = _resources[e.key] ?? false;
          return GestureDetector(
            onTap: () => setState(() => _resources[e.key] = !isSelected),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? Colors.orange.withOpacity(0.1) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? Colors.orange : Colors.grey[300]!,
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(e.value['icon'] as IconData, size: 18, color: isSelected ? Colors.orange.shade700 : Colors.black87),
                  const SizedBox(width: 8),
                  Text(
                    e.value['label'] as String,
                    style: GoogleFonts.lato(
                      color: isSelected ? Colors.orange.shade700 : Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isSelected)
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: Colors.orange,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: const Icon(Icons.check, color: Colors.white, size: 12),
                    ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildImageUploader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_imageFiles.length < 12)
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.withOpacity(0.5)),
            ),
            child: TextButton.icon(
              onPressed: _isUploading ? null : _pickImages,
              icon: _isUploading
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.orange, strokeWidth: 2))
                  : const Icon(FeatherIcons.image, color: Colors.orange),
              label: Text(
                  _isUploading ? "Processing..." : "Select Images (Max 12)",
                  style: GoogleFonts.lato(color: Colors.orange, fontWeight: FontWeight.bold)),
            ),
          ),
        const SizedBox(height: 16),
        if (_imageFiles.isNotEmpty)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8),
            itemCount: _imageFiles.length,
            itemBuilder: (ctx, i) {
              final file = _imageFiles[i];
              final isCover = i == _coverImageIndex;

              return GestureDetector(
                onTap: () => setState(() => _coverImageIndex = i),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(file, fit: BoxFit.cover),
                    ),
                    if (isCover)
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.green, width: 3),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Align(
                          alignment: Alignment.bottomRight,
                          child: Padding(
                            padding: EdgeInsets.all(4),
                            child: Text("Cover",
                                style: TextStyle(
                                    color: Colors.white,
                                    backgroundColor: Colors.green,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 10)),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                        onTap: () => _removeImage(i),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black54),
                          child: const Icon(Icons.close, color: Colors.white, size: 16),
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

  Widget _buildPostButton() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.orange.withOpacity(0.3),
            spreadRadius: 1,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton.icon(
        onPressed: _isUploading ? null : _saveListing,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.orange,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
        ),
        icon: _isUploading
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
            : const Icon(FeatherIcons.send, color: Colors.white),
        label: Text(
          _isUploading ? "Posting Property..." : "Post Listing Now",
          style: GoogleFonts.lato(fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}