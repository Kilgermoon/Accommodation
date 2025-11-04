// lib/post_details.dart
import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'request.dart';
import 'chat.dart';

class PostDetailsPage extends StatefulWidget {
  final Map<String, dynamic> property;

  const PostDetailsPage({super.key, required this.property});

  @override
  State<PostDetailsPage> createState() => _PostDetailsPageState();
}

class _PostDetailsPageState extends State<PostDetailsPage> {
  late String _currentHeroImageUrl;
  late List<String> _galleryImages;

  final User? _currentUser = FirebaseAuth.instance.currentUser;
  late DatabaseReference _favoritesRef;
  late String _propertyId;

  String _selectedCurrency = 'KES';
  final Map<String, double> _rates = {
    'USD': 1.0,
    'EUR': 0.92,
    'KWD': 0.31,
    'KES': 129.0,
  };
  bool _ratesLoading = true;
  bool _isRequestingTour = false;

  @override
  void initState() {
    super.initState();

    _currentHeroImageUrl = widget.property['coverImageUrl'] ?? '';
    final List<dynamic> imageUrls = List.from(widget.property['imageUrls'] ?? []);
    _galleryImages = imageUrls.cast<String>().toList();

    if (_currentHeroImageUrl.isNotEmpty && !_galleryImages.contains(_currentHeroImageUrl)) {
      _galleryImages.insert(0, _currentHeroImageUrl);
    } else if (_galleryImages.isEmpty && _currentHeroImageUrl.isNotEmpty) {
      _galleryImages.add(_currentHeroImageUrl);
    }

    _propertyId = widget.property['id'] ?? '';
    if (_currentUser != null && _propertyId.isNotEmpty) {
      _favoritesRef = FirebaseDatabase.instance
          .ref('users')
          .child(_currentUser!.uid)
          .child('favorites')
          .child(_propertyId);
    }

    _fetchRates();
  }

  Future<void> _fetchRates() async {
    try {
      final resp = await http.get(Uri.parse('https://api.exchangerate-api.com/v4/latest/USD'));
      if (resp.statusCode == 200 && mounted) {
        final data = json.decode(resp.body);
        setState(() {
          _rates['EUR'] = data['rates']['EUR'];
          _rates['KWD'] = data['rates']['KWD'];
          _rates['KES'] = data['rates']['KES'];
          _ratesLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _ratesLoading = false);
    }
  }

  void _onGalleryImageTap(String url) => setState(() => _currentHeroImageUrl = url);

  double _convertPrice() {
    final originalPrice = double.tryParse(widget.property['originalPrice'] ?? '0') ?? 0.0;
    final originalCurrency = widget.property['originalCurrency'] ?? 'USD';
    final rate = _rates[originalCurrency] ?? 1.0;
    final priceInUSD = rate > 0 ? originalPrice / rate : 0.0;
    return priceInUSD * (_rates[_selectedCurrency] ?? 1.0);
  }

  String _symbol() => _selectedCurrency == 'USD'
      ? '\$'
      : _selectedCurrency == 'EUR'
          ? 'EUR'
          : _selectedCurrency == 'KWD'
              ? 'KWD'
              : 'KSh';

  void _requestTour() {
    if (_currentUser == null) {
      _showSnackbar('Please log in to request a tour.');
      return;
    }

    if (_isRequestingTour) return;

    setState(() => _isRequestingTour = true);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => RequestTourPage(
          property: widget.property,
          currentUserId: _currentUser!.uid,
        ),
      ),
    ).then((_) {
      if (mounted) {
        setState(() => _isRequestingTour = false);
      }
    });
  }

  // --------------------------------------------------------------
  // NEW: Open chat with prefilled message + deep link
  // --------------------------------------------------------------
  void _openChatWithOwner() async {
    if (_currentUser == null) {
      _showSnackbar('Please log in to chat.');
      return;
    }

    final ownerId = widget.property['ownerId']?.toString();
    final ownerName = widget.property['ownerName']?.toString() ?? 'Owner';
    final ownerPhoto = widget.property['ownerAvatarUrl']?.toString();

    if (ownerId == null || ownerId.isEmpty) {
      _showSnackbar('Owner information not available.');
      return;
    }

    if (ownerId == _currentUser!.uid) {
      _showSnackbar('You cannot chat with yourself.');
      return;
    }

    // Build deep link and prefilled message
    final propertyId = widget.property['id']?.toString() ?? '';
    final deepLink = 'app://property/$propertyId';
    final title = widget.property['title']?.toString() ?? 'this property';
    final prefilledText = 'Hi! I\'m interested in **$title**.\n\n'
        '[$title]($deepLink)';

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatDetailPage(
          otherUid: ownerId,
          otherName: ownerName,
          otherPhoto: ownerPhoto,
          autoSendText: prefilledText,
          propertyTitle: title,
          propertyId: propertyId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.property['title'] ?? 'Untitled';
    final propertyType = widget.property['propertyType'] ?? '—';
    final description = widget.property['description'] ?? 'No description.';
    final location = widget.property['location'] ?? 'Unknown location';
    final ownerName = widget.property['ownerName'] ?? 'Owner';
    final ownerAvatarUrl = widget.property['ownerAvatarUrl'] ?? '';
    final beds = widget.property['beds']?.toString() ?? '0';
    final toilets = widget.property['toilets']?.toString() ?? '0';
    final rating = "4.87";
    final mapImageUrl = "https://via.placeholder.com/600x400.png?text=Map+Placeholder";

    final converted = _convertPrice().toStringAsFixed(0);
    final symbol = _symbol();

    final bool hasAvatar = ownerAvatarUrl.isNotEmpty && Uri.tryParse(ownerAvatarUrl)?.hasScheme == true;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          if (!_ratesLoading)
            _buildCurrencySelector()
          else
            Container(
              padding: const EdgeInsets.all(16),
              child: const LinearProgressIndicator(color: Colors.orange),
            ),
          Expanded(
            child: Stack(
              children: [
                _buildHeroImage(_currentHeroImageUrl),
                _buildContentCard(
                  context,
                  title,
                  propertyType,
                  location,
                  beds,
                  toilets,
                  rating,
                  description,
                  ownerName,
                  ownerAvatarUrl,
                  hasAvatar,
                  _galleryImages,
                  mapImageUrl,
                  converted,
                  symbol,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() => AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 1,
        title: Text('Property Details', style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
        actions: [Padding(padding: const EdgeInsets.only(right: 16), child: _buildBookmarkButton())],
      );

  Widget _buildCurrencySelector() {
    final currencies = [
      {'code': 'KES', 'symbol': 'KSh'},
      {'code': 'USD', 'symbol': '\$'},
      {'code': 'EUR', 'symbol': 'EUR'},
      {'code': 'KWD', 'symbol': 'KWD'},
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.grey[50],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Price in:', style: GoogleFonts.lato(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: currencies.length,
              itemBuilder: (_, i) {
                final c = currencies[i];
                final selected = _selectedCurrency == c['code'];
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(c['symbol']!, style: GoogleFonts.lato(fontSize: 13)),
                      const SizedBox(width: 4),
                      Text(c['code']!, style: GoogleFonts.lato(fontSize: 13)),
                    ]),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedCurrency = c['code']!),
                    selectedColor: Colors.orange,
                    backgroundColor: Colors.grey[100],
                    labelStyle: GoogleFonts.lato(
                      color: selected ? Colors.white : Colors.black87,
                      fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                    ),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroImage(String url) {
    final valid = url.isNotEmpty && Uri.tryParse(url)?.hasScheme == true;
    return Hero(
      tag: 'cover_${widget.property['id']}',
      child: Container(
        height: 350,
        decoration: BoxDecoration(
          color: Colors.grey[200],
          image: valid ? DecorationImage(image: NetworkImage(url), fit: BoxFit.cover) : null,
        ),
        child: !valid ? const Center(child: Icon(FeatherIcons.image, color: Colors.grey, size: 80)) : null,
      ),
    );
  }

  Widget _buildContentCard(
    BuildContext ctx,
    String title,
    String propertyType,
    String location,
    String beds,
    String toilets,
    String rating,
    String description,
    String ownerName,
    String ownerAvatarUrl,
    bool hasAvatar,
    List<String> galleryImages,
    String mapImageUrl,
    String converted,
    String symbol,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 300),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(topLeft: Radius.circular(30), topRight: Radius.circular(30)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: Colors.orange.withOpacity(0.1),
                  backgroundImage: hasAvatar ? NetworkImage(ownerAvatarUrl) : null,
                  child: !hasAvatar ? const Icon(FeatherIcons.user, size: 32, color: Colors.orange) : null,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.poppins(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.black87),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'by $ownerName',
                        style: GoogleFonts.lato(fontSize: 15, color: Colors.grey[700], fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(children: [
              const Icon(FeatherIcons.home, size: 16, color: Colors.grey),
              const SizedBox(width: 6),
              Text(propertyType, style: GoogleFonts.poppins(fontSize: 15, color: Colors.grey[700], fontWeight: FontWeight.w500)),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              const Icon(FeatherIcons.mapPin, size: 16, color: Colors.grey),
              const SizedBox(width: 8),
              Expanded(child: Text(location, style: GoogleFonts.poppins(fontSize: 16, color: Colors.grey))),
            ]),
            const SizedBox(height: 16),

            _buildRequestTourButton(),
            const SizedBox(height: 24),

            _buildStatsBar(beds, toilets, rating),
            const SizedBox(height: 16),

            _buildResourcesRow(beds, toilets),
            const SizedBox(height: 16),

            Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: symbol == 'KSh' ? '$symbol$converted' : '$symbol $converted',
                    style: GoogleFonts.lato(color: Colors.orange, fontSize: 16, fontWeight: FontWeight.bold)),
                const TextSpan(text: ' / month', style: TextStyle(color: Colors.grey, fontSize: 13)),
              ]),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
            const SizedBox(height: 24),

            _buildDescriptionWithActions(description),
            const SizedBox(height: 24),

            _buildGallery(galleryImages),
            const SizedBox(height: 24),

            _buildMap(mapImageUrl),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildDescriptionWithActions(String d) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Description', style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w600)),
              Row(
                children: [
                  _buildInlineContactButton(FeatherIcons.phone, () => _showSnackbar('Call coming soon!')),
                  const SizedBox(width: 12),
                  _buildInlineContactButton(FeatherIcons.messageSquare, _openChatWithOwner),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(d, style: GoogleFonts.poppins(fontSize: 15, color: Colors.grey[700], height: 1.6)),
        ],
      );

  Widget _buildInlineContactButton(IconData icon, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.grey[100],
            borderRadius: BorderRadius.circular(12),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 6, offset: const Offset(0, 2))],
          ),
          child: Icon(icon, size: 22, color: const Color(0xFF007AFF)),
        ),
      );

  Widget _buildStatsBar(String beds, String toilets, String rating) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _buildStatItem(Icons.bed, '$beds Beds'),
          _buildStatSeparator(),
          _buildStatItem(Icons.bathtub_outlined, '$toilets Toilets'),
          _buildStatSeparator(),
          _buildStatItem(Icons.star_rate_rounded, rating, color: const Color(0xFFFFC107)),
        ]),
      );

  Widget _buildStatItem(IconData icon, String label, {Color? color}) => Row(children: [
        Icon(icon, size: 20, color: color ?? Colors.grey[700]),
        const SizedBox(width: 8),
        Text(label, style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w500)),
      ]);

  Widget _buildStatSeparator() => Container(height: 30, width: 1, color: Colors.grey[300]);

  Widget _buildResourcesRow(String beds, String toilets) {
    final resources = (widget.property['resources'] as Map<Object?, Object?>?)?.cast<String, dynamic>() ?? {};
    final List<Widget> icons = [];

    final opts = {
      'wifi': {'icon': FeatherIcons.wifi},
      'water': {'icon': FeatherIcons.droplet},
      'token_electricity': {'icon': Icons.bolt_outlined},
      'direct_electricity': {'icon': Icons.power_outlined},
      'balcony': {'icon': Icons.balcony_outlined},
    };

    resources.forEach((k, v) {
      if (v == true && opts.containsKey(k)) {
        icons.add(Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(opts[k]!['icon'], size: 16, color: Colors.orange),
        ));
      }
    });

    if (beds != '0' && beds.isNotEmpty) {
      icons.insert(
        0,
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.bed, size: 16, color: Colors.orange),
            const SizedBox(width: 4),
            Text(beds, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
        ),
      );
    }
    if (toilets != '0' && toilets.isNotEmpty) {
      icons.insert(
        1,
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.bathtub_outlined, size: 16, color: Colors.orange),
            const SizedBox(width: 4),
            Text(toilets, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
        ),
      );
    }
    return icons.isEmpty ? const SizedBox.shrink() : Row(children: icons);
  }

  Widget _buildGallery(List<String> imgs) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Gallery', style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          SizedBox(
            height: 80,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: imgs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final url = imgs[i];
                final sel = url == _currentHeroImageUrl;
                return _buildGalleryImage(imageUrl: url, isSelected: sel, onTap: () => _onGalleryImageTap(url));
              },
            ),
          ),
        ],
      );

  Widget _buildGalleryImage({required String imageUrl, required bool isSelected, required VoidCallback onTap}) {
    final valid = imageUrl.isNotEmpty && Uri.tryParse(imageUrl)?.hasScheme == true;
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: Colors.grey[200],
            border: isSelected ? Border.all(color: const Color(0xFF007AFF), width: 3) : null,
            image: valid ? DecorationImage(image: NetworkImage(imageUrl), fit: BoxFit.cover) : null,
          ),
          child: !valid ? const Icon(FeatherIcons.image, color: Colors.grey, size: 30) : null,
        ),
      ),
    );
  }

  Widget _buildMap(String url) => ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          height: 200,
          decoration: BoxDecoration(image: DecorationImage(image: NetworkImage(url), fit: BoxFit.cover)),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: Colors.black.withOpacity(0.5), borderRadius: BorderRadius.circular(8)),
              child: Text('Map Placeholder', style: GoogleFonts.poppins(color: Colors.white)),
            ),
          ),
        ),
      );

  Widget _buildRequestTourButton() => SizedBox(
        width: double.infinity,
        height: 55,
        child: ElevatedButton.icon(
          onPressed: _isRequestingTour ? null : _requestTour,
          icon: _isRequestingTour
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Icon(FeatherIcons.send, size: 20),
          label: Text(
            _isRequestingTour ? 'Preparing Request...' : 'Request Tour',
            style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.orange,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            elevation: 5,
          ),
        ),
      );

  Widget _buildBookmarkButton() {
    final canToggle = _currentUser != null && _propertyId.isNotEmpty;
    return StreamBuilder<DatabaseEvent>(
      stream: canToggle ? _favoritesRef.onValue : const Stream.empty(),
      builder: (_, snap) {
        final isFav = canToggle && snap.hasData && snap.data!.snapshot.value != null;
        return _buildCircularIconButton(
          icon: isFav ? Icons.bookmark : FeatherIcons.bookmark,
          onPressed: () async {
            if (!canToggle) {
              _showSnackbar('Please log in to save favorites.');
              return;
            }
            if (isFav) {
              await _favoritesRef.remove();
              _showSnackbar('Removed from favorites.');
            } else {
              await _favoritesRef.set(widget.property);
              _showSnackbar('Added to favorites!');
            }
          },
        );
      },
    );
  }

  Widget _buildCircularIconButton({required IconData icon, required VoidCallback onPressed}) => Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.9),
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 5, spreadRadius: 1)],
        ),
        child: IconButton(icon: Icon(icon, color: Colors.black), onPressed: onPressed),
      );

  void _showSnackbar(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 1)));
    }
  }
}