// lib/list_property.dart
import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:dotted_border/dotted_border.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'sign_in_up_page.dart'; // Keep this if needed for the login check

class ListPropertyPage extends StatefulWidget {
  const ListPropertyPage({super.key});

  @override
  State<ListPropertyPage> createState() => _ListPropertyPageState();
}

class _ListPropertyPageState extends State<ListPropertyPage> {
  final _formKey = GlobalKey<FormState>();
  late List<Map<String, dynamic>> _properties;
  final _picker = ImagePicker();
  bool _isUploading = false;
  bool _isLoadingRates = true;

  int _uploadedCount = 0;
  late int _totalProperties;

  final Color _accentColor = Colors.orange;

  Map<String, double> _rates = {'USD': 1.0, 'EUR': 0.92, 'KES': 129.0};

  final List<Map<String, dynamic>> _propertyTypes = [
    {'label': 'House for Rent', 'icon': FeatherIcons.home},
    {'label': 'House for Sale', 'icon': FeatherIcons.dollarSign},
    {'label': 'Land for Sale', 'icon': FeatherIcons.globe},
    {'label': 'Airbnb', 'icon': FeatherIcons.calendar},
  ];

  final List<Map<String, String>> _currencies = [
    {'code': 'USD', 'symbol': '\$'},
    {'code': 'EUR', 'symbol': 'EUR'},
    {'code': 'KES', 'symbol': 'KSh'},
    {'code': 'KWD', 'symbol': 'KWD'},
  ];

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

  @override
  void initState() {
    super.initState();
    _properties = [
      {
        'title': '',
        'description': '',
        'selectedCurrency': 'KES',
        'price': '',
        'location': '',
        'beds': '',
        'toilets': '',
        'propertyType': 'House for Rent',
        'imageFiles': <File>[],
        'coverImageIndex': 0,
        'resources': {
          'wifi': false,
          'water': false,
          'token_electricity': false,
          'direct_electricity': false,
          'balcony': false,
        },
      }
    ];
    _fetchExchangeRates();
  }

  // --------------------------------------------------------------
  // Exchange rates
  // --------------------------------------------------------------
  Future<void> _fetchExchangeRates() async {
    try {
      final response = await http.get(
        Uri.parse('https://api.exchangerate-api.com/v4/latest/USD'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
       if (mounted) { // Check if widget is still mounted before calling setState
         setState(() {
            _rates['EUR'] = data['rates']['EUR'];
            _rates['KES'] = data['rates']['KES'];
            _rates['KWD'] = data['rates']['KWD'];
            _isLoadingRates = false;
          });
       }
      } else {
         // Handle non-200 responses if needed
         if (mounted) setState(() => _isLoadingRates = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingRates = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Using offline rates (no internet)")),
        );
      }
    }
  }


  double _convertPrice(String from, double amount, String to) {
    if (from == to) return amount;
    final fromRate = _rates[from];
    if (fromRate == null || fromRate == 0) return 0.0;
    final toRate = _rates[to] ?? 1.0;
    final usd = from == 'USD' ? amount : amount / fromRate;
    return usd * toRate;
  }

  // --------------------------------------------------------------
  // MAIN BUILD: Wait for auth state
  // --------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = snapshot.data;

        if (user == null) {
          // Keep the login prompt if user gets signed out while on this page
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(FeatherIcons.lock, size: 64, color: _accentColor),
                  const SizedBox(height: 16),
                  Text("Login Required",
                      style: GoogleFonts.lato(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text("Sign in to list properties",
                      style: GoogleFonts.lato(color: Colors.grey[600])),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () {
                      // Navigate to sign-in page, expect a result
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SignInUpPage(
                            onLoginSuccess: () {
                              // No need to do anything here, StreamBuilder will rebuild
                            },
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                        backgroundColor: _accentColor),
                    child: Text("Sign In",
                        style: GoogleFonts.lato(color: Colors.white)),
                  ),
                ],
              ),
            ),
          );
        }

        // If user is logged in, show the form
        return _buildForm(context, user);
      },
    );
  }

  // --------------------------------------------------------------
  // Full form
  // --------------------------------------------------------------
  Widget _buildForm(BuildContext context, User user) {
    final String username =
        user.displayName ?? user.email?.split('@').first ?? "User";

    return Scaffold(
      backgroundColor: Colors.grey[100], // New background color
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                // Removed padding, will handle inside
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // --- New Modern Header ---
                    _buildModernHeader(username, user),

                    // --- Property Cards ---
                    ..._properties
                        .asMap()
                        .entries
                        .map((e) => _buildPropertyInput(e.key, e.value))
                        .toList(),

                    // --- "Add Another" Button ---
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 8),
                      child: Center(
                        child: OutlinedButton.icon(
                          onPressed: () => setState(() {
                            _properties.add({ // Add default structure for a new property
                              'title': '',
                              'description': '',
                              'selectedCurrency': 'KES', // Default currency
                              'price': '',
                              'location': '',
                              'beds': '',
                              'toilets': '',
                              'propertyType': 'House for Rent', // Default type
                              'imageFiles': <File>[],
                              'coverImageIndex': 0,
                              'resources': {
                                'wifi': false, 'water': false, 'token_electricity': false,
                                'direct_electricity': false, 'balcony': false,
                              },
                            });
                          }),
                          icon: const Icon(Icons.add),
                          label: const Text("Add Another Property"),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _accentColor,
                            side: BorderSide(color: _accentColor),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),

            // --- Bottom "List All" Button ---
            Container(
              padding: const EdgeInsets.all(16)
                  .copyWith(bottom: MediaQuery.of(context).padding.bottom + 16), // Adjust padding for safe area
              color: Colors.white, // Give it a solid background
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isUploading ? null : () => _submitAll(user),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accentColor,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        elevation: 5,
                      ),
                      child: _isUploading
                          ? Text(
                              "Uploading $_uploadedCount of $_totalProperties...",
                              style: GoogleFonts.lato(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white),
                            )
                          : Text(
                              "List All Properties",
                              style: GoogleFonts.lato(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white),
                            ),
                    ),
                  ),
                  if (_isUploading)
                    const Positioned(
                      right: 16,
                      child: SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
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

  // --------------------------------------------------------------
  // Modern Header with Updated Back Button Behavior
  // --------------------------------------------------------------
  Widget _buildModernHeader(String username, User user) {
    return Container(
      // Add padding top for status bar since AppBar is gone
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 10, 20, 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // --- Back Button ---
          IconButton(
            icon: const Icon(FeatherIcons.arrowLeft, color: Colors.black87),
            // --- UPDATED NAVIGATION ---
            onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(), // Removes default padding
            tooltip: "Back to Home", // Optional: Adds accessibility hint
          ),

          // --- Welcome Text ---
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Hello, $username",
                    style: GoogleFonts.lato(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                    overflow: TextOverflow.ellipsis, // Prevent overflow
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "List your property details",
                    style: GoogleFonts.lato(
                      fontSize: 16,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // --- Profile Avatar ---
          CircleAvatar(
            radius: 24,
            backgroundColor: Colors.orange[100], // Lighter background
            backgroundImage:
                (user.photoURL != null && user.photoURL!.isNotEmpty)
                    ? NetworkImage(user.photoURL!)
                    : null,
            child: (user.photoURL == null || user.photoURL!.isEmpty)
                ? Icon(Icons.person, size: 24, color: Colors.orange[700])
                : null,
          ),
        ],
      ),
    );
  }


  // --------------------------------------------------------------
  // Property input card
  // --------------------------------------------------------------
  Widget _buildPropertyInput(int index, Map<String, dynamic> prop) {
    // Use controllers specific to this card instance
    final titleCtrl = TextEditingController(text: prop['title']);
    final descriptionCtrl = TextEditingController(text: prop['description']);
    final priceCtrl = TextEditingController(text: prop['price']);
    final locationCtrl = TextEditingController(text: prop['location']);
    final bedsCtrl = TextEditingController(text: prop['beds']);
    final toiletsCtrl = TextEditingController(text: prop['toilets']);

    // Update the list map when text changes
    titleCtrl.addListener(() => _properties[index]['title'] = titleCtrl.text);
    descriptionCtrl.addListener(() => _properties[index]['description'] = descriptionCtrl.text);
    priceCtrl.addListener(() => _properties[index]['price'] = priceCtrl.text);
    locationCtrl.addListener(() => _properties[index]['location'] = locationCtrl.text);
    bedsCtrl.addListener(() => _properties[index]['beds'] = bedsCtrl.text);
    toiletsCtrl.addListener(() => _properties[index]['toilets'] = toiletsCtrl.text);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("Property ${index + 1}",
                  style: GoogleFonts.lato(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              if (_properties.length > 1)
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent), // Changed icon
                  onPressed: () {
                     // Dispose controllers before removing
                     titleCtrl.dispose();
                     descriptionCtrl.dispose();
                     priceCtrl.dispose();
                     locationCtrl.dispose();
                     bedsCtrl.dispose();
                     toiletsCtrl.dispose();
                     setState(() => _properties.removeAt(index));
                  },
                  tooltip: "Remove Property ${index + 1}",
                ),
            ],
          ),
          const Divider(height: 24, thickness: 1),
          _buildImagePicker(index, prop),
          const SizedBox(height: 20),
          _buildTextField(titleCtrl, "Property Title", FeatherIcons.edit3),
          const SizedBox(height: 16),
          _buildTextField(
            descriptionCtrl,
            "Description",
            FeatherIcons.fileText,
            maxLines: 3,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _buildTextField(
                  bedsCtrl,
                  "Beds (e.g., 6)",
                  Icons.bed_outlined, // Changed icon
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildTextField(
                  toiletsCtrl,
                  "Toilets (e.g., 4)",
                  Icons.bathtub_outlined,
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text("Property Type",
              style:
                  GoogleFonts.lato(fontWeight: FontWeight.w600, fontSize: 15)),
          const SizedBox(height: 8),
          Wrap( // For better wrapping on smaller screens
            spacing: 8,
            runSpacing: 8,
            children: _propertyTypes.map((type) {
              final isSelected = prop['propertyType'] == type['label'];
              return ChoiceChip(
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(type['icon'],
                        size: 18,
                        color: isSelected ? Colors.white : _accentColor),
                    const SizedBox(width: 6),
                    Text(type['label'],
                        style: GoogleFonts.lato(fontSize: 14)),
                  ],
                ),
                selected: isSelected,
                onSelected: (selected) {
                  if (selected) {
                    setState(() =>
                        _properties[index]['propertyType'] = type['label']);
                  }
                },
                selectedColor: _accentColor,
                backgroundColor: Colors.grey[100],
                labelStyle: GoogleFonts.lato(
                    color: isSelected ? Colors.white : Colors.black87,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                 ),

                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                 visualDensity: VisualDensity.compact, // Make chips slightly smaller
              );
            }).toList(),
          ),
          const SizedBox(height: 20),
          Text("Currency",
              style:
                  GoogleFonts.lato(fontWeight: FontWeight.w600, fontSize: 15)),
          const SizedBox(height: 8),
          Wrap( // For better wrapping
            spacing: 8,
            runSpacing: 8,
            children: _currencies.map((cur) {
              final isSelected = prop['selectedCurrency'] == cur['code'];
              return ChoiceChip(
                label: Text("${cur['symbol']} ${cur['code']}",
                    style: GoogleFonts.lato(fontSize: 14)),
                selected: isSelected,
                onSelected: (selected) {
                  if (selected) {
                    setState(() =>
                        _properties[index]['selectedCurrency'] = cur['code']!);
                  }
                },
                selectedColor: _accentColor,
                backgroundColor: Colors.grey[100],
                 labelStyle: GoogleFonts.lato(
                    color: isSelected ? Colors.white : Colors.black87,
                     fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                 visualDensity: VisualDensity.compact,
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          _buildTextField(
            priceCtrl,
            "Enter price in ${prop['selectedCurrency']}",
            FeatherIcons.dollarSign,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            // Pass the controller to validator if needed
          ),

          // Show conversion only if price is valid and rates are loaded
          if (!_isLoadingRates && priceCtrl.text.isNotEmpty && double.tryParse(priceCtrl.text) != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _buildConversionDisplay(index, prop),
            ),
          const SizedBox(height: 20),
          _buildTextField(locationCtrl, "Location", FeatherIcons.mapPin),
          const SizedBox(height: 20),
          _buildResourcesSelector(index, prop),
        ],
      ),
    );
  }


  // --------------------------------------------------------------
  // Image Source Dialog
  // --------------------------------------------------------------
  Future<void> _showImageSourceDialog(int propertyIndex) async {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: <Widget>[
              ListTile(
                leading: const Icon(FeatherIcons.image),
                title: const Text('Pick from Gallery'),
                onTap: () {
                  Navigator.of(context).pop();
                  _pickFromGallery(propertyIndex); // Call gallery function
                },
              ),
              ListTile(
                leading: const Icon(FeatherIcons.camera),
                title: const Text('Use Camera'),
                onTap: () {
                  Navigator.of(context).pop();
                  _pickFromCamera(propertyIndex); // Call camera function
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // --------------------------------------------------------------
  // Image Picker (Gallery)
  // --------------------------------------------------------------
  Future<void> _pickFromGallery(int propertyIndex) async {
    final List<File> currentImages = _properties[propertyIndex]['imageFiles'];
    final int remaining = 12 - currentImages.length;
    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("You have reached the maximum of 12 images.")),
      );
      return;
    }

    try {
      final List<XFile> pickedFiles = await _picker.pickMultiImage(
        imageQuality: 80, // Request lower quality initially
      );

      if (pickedFiles.isNotEmpty) {
        List<File> newFiles = [];
        // Show progress indicator
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Compressing images..."), duration: Duration(seconds: 10)),
        );

        for (var file in pickedFiles) {
           if (newFiles.length >= remaining) break; // Check remaining limit inside loop

           final originalFile = File(file.path);
           final compressedFile = await _compressImage(originalFile);

           if(compressedFile != null) {
              newFiles.add(compressedFile);
           }
        }

         // Hide progress indicator
         ScaffoldMessenger.of(context).hideCurrentSnackBar();

        if (newFiles.isNotEmpty) {
          setState(() {
            _properties[propertyIndex]['imageFiles'].addAll(newFiles);
             // Reset cover image index if it was pointing beyond the old list end
             if (_properties[propertyIndex]['coverImageIndex'] >= _properties[propertyIndex]['imageFiles'].length) {
                _properties[propertyIndex]['coverImageIndex'] = 0;
             }
          });
        }

        if (newFiles.length < pickedFiles.length) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content:
                    Text("Some images skipped (too large or limit reached)")),
          );
        }
      }
    } catch (e) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar(); // Hide progress on error
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error picking images: $e")),
        );
    }
  }


  // --------------------------------------------------------------
  // Image Picker (Camera)
  // --------------------------------------------------------------
  Future<void> _pickFromCamera(int propertyIndex) async {
    final List<File> currentImages = _properties[propertyIndex]['imageFiles'];
    if (currentImages.length >= 12) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("You have reached the maximum of 12 images.")),
      );
      return;
    }

   try {
     final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.camera, // Use camera
        imageQuality: 80, // Request lower quality
     );

     if (pickedFile != null) {
        final originalFile = File(pickedFile.path);
        // Show progress indicator
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Compressing image..."), duration: Duration(seconds: 10)),
        );

        final compressedFile = await _compressImage(originalFile);

        // Hide progress indicator
        ScaffoldMessenger.of(context).hideCurrentSnackBar();

        if(compressedFile != null){
           setState(() {
             _properties[propertyIndex]['imageFiles'].add(compressedFile);
             // Reset cover image index if needed
              if (_properties[propertyIndex]['coverImageIndex'] >= _properties[propertyIndex]['imageFiles'].length) {
                _properties[propertyIndex]['coverImageIndex'] = 0;
             }
           });
        }
     }
   } catch (e) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar(); // Hide progress on error
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error using camera: $e")),
      );
   }
  }


 // Helper function to compress image and check size
 Future<File?> _compressImage(File file) async {
    final targetPath = '${file.absolute.path}_compressed.jpg';
    final result = await FlutterImageCompress.compressAndGetFile(
      file.absolute.path,
      targetPath,
      quality: 75, // Adjust quality
      minWidth: 1024, // Set reasonable min width
      minHeight: 1024, // Set reasonable min height
      format: CompressFormat.jpeg,
    );

    if (result == null) {
       ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Failed to compress image.")),
       );
       return null;
    }

    final compressedFile = File(result.path);
    final sizeInBytes = await compressedFile.length();

    // Check size AFTER compression
    if (sizeInBytes > 2 * 1024 * 1024) { // 2MB limit
       ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Compressed image still too large (Max 2MB). Skipped.")),
       );
       // Clean up temporary compressed file if too large
       try { await compressedFile.delete(); } catch (_) {}
       return null;
    }
    return compressedFile;
 }


  // --------------------------------------------------------------
  // Submit
  // --------------------------------------------------------------
  Future<void> _submitAll(User user) async {
    if (!_formKey.currentState!.validate()) {
       ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Please fix the errors in the form."),
            backgroundColor: Colors.red),
      );
      return;
    }
     if (_properties.any((p) => p['imageFiles'] == null || (p['imageFiles'] as List).isEmpty)) {
        ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Each property must have at least 1 image."),
            backgroundColor: Colors.red),
      );
      return;
    }

    // Additional check for valid price format
     if (_properties.any((p) {
        final priceStr = p['price']?.toString().trim() ?? '';
        return priceStr.isEmpty || double.tryParse(priceStr) == null;
     })) {
        ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Please enter a valid price for each property."),
            backgroundColor: Colors.red),
      );
      return;
    }


    final String ownerName = user.displayName ?? user.email?.split('@').first ?? "Property Owner";
    final String ownerAvatarUrl = user.photoURL ?? "";

    _totalProperties = _properties.length;
    _uploadedCount = 0;
    setState(() => _isUploading = true);

    try {
      final storage = FirebaseStorage.instance.ref();
      final db = FirebaseDatabase.instance.ref().child('house_listing');
      List<String> successfullyUploadedIds = [];


      for (var prop in _properties) {
        final List<File> files = prop['imageFiles'];
        final List<Future<String>> uploadTasks = [];

        for (var file in files) {
          final fileName =
              '${user.uid}_${DateTime.now().millisecondsSinceEpoch}_${UniqueKey().toString()}.jpg'; // More unique filename
          final ref = storage.child('properties/$fileName');
          // Add metadata for content type
          final metadata = SettableMetadata(contentType: 'image/jpeg');
          final task = ref.putFile(file, metadata).then((s) => s.ref.getDownloadURL());
          uploadTasks.add(task);
        }

        final List<String> imageUrls = await Future.wait(uploadTasks);

        // Ensure cover index is valid
        final int coverIdx = (prop['coverImageIndex'] != null && prop['coverImageIndex'] < imageUrls.length)
                           ? prop['coverImageIndex']
                           : 0;

        final String coverUrl = imageUrls.isNotEmpty ? imageUrls[coverIdx] : '';

        final double price = double.tryParse(prop['price']) ?? 0.0;
        final String cur = prop['selectedCurrency'];

        // Get USD rate based on selected currency, handle missing rate
        final double fromRate = _rates[cur] ?? 0.0; // Use 0.0 if rate is missing
        final double priceUSD = (fromRate > 0) ? (price / fromRate) : 0.0; // Avoid division by zero


        final propertyId = db.push().key!; // Generate unique key BEFORE setting data
        if (propertyId == null) {
           throw Exception("Failed to generate property ID");
        }

        await db.child(propertyId).set({
          'title': prop['title'],
          'description': prop['description'],
          'location': prop['location'],
          'beds': prop['beds'],
          'toilets': prop['toilets'],
          'propertyType': prop['propertyType'],
          'ownerId': user.uid,
          'ownerName': ownerName,
          'ownerAvatarUrl': ownerAvatarUrl,
          'originalPrice': price.toStringAsFixed(2), // Store as string
          'originalCurrency': cur,
          'priceInUSD': priceUSD.toStringAsFixed(2), // Store as string for consistency
          'coverImageUrl': coverUrl,
          'imageUrls': imageUrls,
          'resources': prop['resources'],
          'timestamp': ServerValue.timestamp, // Use server timestamp
        });

        successfullyUploadedIds.add(propertyId); // Track successful uploads
        _uploadedCount++;
        if (mounted) setState(() {}); // Update progress text
      }

      // Clean up temporary compressed files after successful upload
       for (var prop in _properties) {
         for (var file in prop['imageFiles'] as List<File>) {
            if (file.path.contains('_compressed.jpg')) {
               try { await file.delete(); } catch (_) {}
            }
         }
       }


      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false, // Prevent dismissing by tapping outside
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.check_circle_outline, color: Colors.green, size: 32), // Changed icon
              SizedBox(width: 12),
              Text("Success!", style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text("$_uploadedCount properties listed successfully!"),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop(); // Close the dialog
                // Navigate back to the home page (root) after success
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
              child:
                  const Text("OK", style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    } on FirebaseException catch (e) {
       // Handle Firebase specific errors (storage, database)
        ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text("Firebase Error: ${e.message ?? 'Unknown Firebase error'}"),
            backgroundColor: Colors.red),
      );
    } catch (e) {
       // Handle general errors (network, compression, etc.)
       ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("An error occurred: $e"), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }


  // --------------------------------------------------------------
  // Image picker UI
  // --------------------------------------------------------------
  Widget _buildImagePicker(int propertyIndex, Map<String, dynamic> prop) {
    // Ensure imageFiles is initialized as a List<File>
    final List<File> images = List<File>.from(prop['imageFiles'] ?? []);
    prop['imageFiles'] = images; // Ensure the map holds the correct type

     // Ensure cover index is valid
     int coverIndex = prop['coverImageIndex'] ?? 0;
     if (coverIndex >= images.length) {
       coverIndex = 0;
       prop['coverImageIndex'] = 0; // Correct the index in the map
     }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Property Images (Max 12)",
            style:
                GoogleFonts.lato(fontWeight: FontWeight.w600, fontSize: 15)),
        const SizedBox(height: 4),
        Text("Tap an image to select it as the cover photo.",
            style: GoogleFonts.lato(fontSize: 13, color: Colors.grey[600])),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(), // Grid shouldn't scroll independently
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3, // Adjust number of columns if needed
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: images.length + (images.length < 12 ? 1 : 0), // Show add button only if limit not reached
          itemBuilder: (context, idx) {
            // --- Add Button ---
            if (idx == images.length) {
               // This container is the "Add More" button
               return DottedBorder(
                 borderType: BorderType.RRect,
                 radius: const Radius.circular(12),
                 color: _accentColor.withOpacity(0.7),
                 strokeWidth: 1.5, // Thinner border
                 dashPattern: const [6, 4],
                 child: InkWell(
                   onTap: () => _showImageSourceDialog(propertyIndex),
                   borderRadius: BorderRadius.circular(12), // Match border radius
                   child: Container(
                     decoration: BoxDecoration(
                       color: Colors.grey[50]?.withOpacity(0.5), // Slightly transparent background
                       borderRadius: BorderRadius.circular(12),
                     ),
                     child: Center(
                       child: Icon(
                         FeatherIcons.camera,
                         color: _accentColor,
                         size: 30, // Smaller icon
                       ),
                     ),
                   ),
                 ),
               );
            }

            // --- Image Tile ---
            final file = images[idx];
            final isCover = idx == coverIndex;

            return GestureDetector(
              onTap: () => setState(() => prop['coverImageIndex'] = idx),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Image with rounded corners
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                       file,
                       fit: BoxFit.cover,
                       // Add error builder for Image.file
                       errorBuilder: (context, error, stackTrace) {
                          return Container(
                             color: Colors.grey[200],
                             child: const Icon(Icons.broken_image, color: Colors.grey),
                          );
                       },
                    ),
                  ),
                  // Cover photo indicator border
                  if (isCover)
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _accentColor, width: 2.5), // Slightly thicker border
                      ),
                    ),
                  // "Cover" text badge
                  if (isCover)
                    Positioned(
                      bottom: 4,
                      right: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1), // Adjusted padding
                        decoration: BoxDecoration(
                          color: _accentColor.withOpacity(0.8), // Slightly transparent
                          borderRadius: BorderRadius.circular(6), // Rounded corners
                        ),
                        child: Text(
                          "Cover",
                          style: GoogleFonts.lato(
                              color: Colors.white,
                              fontSize: 9, // Smaller font
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  // Delete button (Top right corner)
                  Positioned(
                    top: 4, // Adjusted position
                    right: 4, // Adjusted position
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          images.removeAt(idx);
                          // Adjust cover index if necessary
                          if (coverIndex == idx) {
                             // If deleted cover, set first image as cover (or 0 if list becomes empty)
                            prop['coverImageIndex'] = images.isNotEmpty ? 0 : 0;
                          } else if (coverIndex > idx) {
                            // If deleted image before cover, decrement cover index
                            prop['coverImageIndex']--;
                          }
                           // If deleted image after cover, index remains correct
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(2), // Padding around icon
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withOpacity(0.6), // Darker transparent background
                        ),
                        child: const Icon(Icons.close,
                            color: Colors.white, size: 14), // Smaller icon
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


  // --------------------------------------------------------------
  // Remaining helper widgets
  // --------------------------------------------------------------
  Widget _buildResourcesSelector(int index, Map<String, dynamic> prop) {
    // Ensure resources map exists and is of the correct type
     final Map<String, bool> currentResources = Map<String, bool>.from(prop['resources'] ?? {});
     prop['resources'] = currentResources; // Update the map reference if it was null


    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Amenities / Resources", // More descriptive title
            style:
                GoogleFonts.lato(fontWeight: FontWeight.w600, fontSize: 15)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 0), // Adjust padding
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey[200]!),
          ),
          child: Column(
            // Use ListView for potentially long lists, though Column is fine here
            children: _resourceOptions.entries.map((e) {
              final key = e.key;
              final data = e.value;
              return CheckboxListTile(
                title: Text(data['label'], style: GoogleFonts.lato(fontSize: 14)), // Smaller font
                secondary: Icon(data['icon'], color: _accentColor, size: 20,), // Smaller icon
                value: currentResources[key] ?? false, // Handle null case safely
                onChanged: (v) {
                  setState(() {
                    currentResources[key] = v ?? false;
                  });
                },
                activeColor: _accentColor,
                controlAffinity: ListTileControlAffinity.leading, // Checkbox on the left
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0), // Adjust padding
                dense: true,
              );
            }).toList(),
          ),
        ),
      ],
    );
  }


  Widget _buildConversionDisplay(int index, Map<String, dynamic> prop) {
    final price = double.tryParse(prop['price']?.toString() ?? '0.0') ?? 0.0; // Safer parsing
    final from = prop['selectedCurrency'];

    // Don't show if price is zero or rates not loaded
    if (price <= 0 || _isLoadingRates) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange[50]?.withOpacity(0.7), // Slightly transparent
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _accentColor.withOpacity(0.2)), // Lighter border
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Equivalent Price:", // Clearer title
              style:
                  GoogleFonts.lato(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.grey[800])),
          const SizedBox(height: 6),
          // Show conversions for other available currencies
          ..._currencies.where((c) => c['code'] != from).map((cur) {
             final toCode = cur['code']!;
             final convertedValue = _convertPrice(from, price, toCode);
             // Format nicely, handle potential zero conversion
             final formattedConverted = convertedValue > 0 ? convertedValue.toStringAsFixed(2) : "N/A";

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3), // More spacing
              child: Text(
                "• ${cur['symbol']} $formattedConverted ($toCode)", // Show symbol and code
                style: GoogleFonts.lato(fontSize: 14, color: Colors.black87),
              ),
            );
          }),
        ],
      ),
    );
  }


  Widget _buildTextField(
    TextEditingController controller,
    String hint,
    IconData icon, {
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: GoogleFonts.lato(fontSize: 15), // Consistent font size
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.lato(color: Colors.grey[600]),
        prefixIcon: Icon(icon, color: Colors.grey[600], size: 20),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16), // Adjust padding
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
              color: Colors.grey[300]!), // Slightly darker border
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: _accentColor, width: 1.5), // Thinner focused border
        ),
         errorBorder: OutlineInputBorder( // Define border for error state
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.0),
        ),
        focusedErrorBorder: OutlineInputBorder( // Define focused border for error state
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
      ),
      validator: (v) {
        // Basic required field validation
        if ((keyboardType == TextInputType.text || keyboardType == TextInputType.multiline) && (v == null || v.trim().isEmpty)) {
           // Exclude price and number fields from simple empty check here
           if(hint != "Description" && !hint.startsWith("Enter price") && !hint.startsWith("Beds") && !hint.startsWith("Toilets")) {
              return "This field is required";
           }
        }
        // Number validation (beds, toilets)
        if(keyboardType == TextInputType.number && hint != "Description" && !hint.startsWith("Enter price")){
           if (v != null && v.isNotEmpty) {
             final num? number = int.tryParse(v);
             if (number == null || number < 0) {
               return "Enter a valid positive number";
             }
           } else if (hint == "Beds" || hint == "Toilets") {
             // Beds/Toilets can be optional, allow empty if needed, or enforce requirement
             // return "Required"; // Uncomment if beds/toilets are mandatory
           }
        }
        // Price validation
         if (keyboardType == const TextInputType.numberWithOptions(decimal: true) && hint.startsWith("Enter price")) {
             if (v == null || v.trim().isEmpty) {
               return "Price is required";
             }
             final num? number = double.tryParse(v);
             if (number == null || number < 0) {
                return "Enter a valid positive price";
             }
         }
        return null; // Return null if validation passes
      },
    );
  }

} // End of _ListPropertyPageState