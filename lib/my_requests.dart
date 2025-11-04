// lib/my_requests.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'main.dart';
import 'favorites.dart';
import 'wallet.dart';
import 'sign_in_up_page.dart';
import 'chat.dart'; // Import ChatListPage

class MyRequestsPage extends StatefulWidget {
  const MyRequestsPage({super.key});

  @override
  State<MyRequestsPage> createState() => _MyRequestsPageState();
}

class _MyRequestsPageState extends State<MyRequestsPage> {
  final User? _currentUser = FirebaseAuth.instance.currentUser;
  final DatabaseReference _requestsRef = FirebaseDatabase.instance.ref('property_requests');
  late Stream<int> _pendingRequestsStream;
  late Stream<int> _unreadMessagesStream; // NEW
  int _selectedBottomNavIndex = 2;

  @override
  void initState() {
    super.initState();
    _pendingRequestsStream = _createPendingRequestsStream();
    _unreadMessagesStream = _createUnreadMessagesStream();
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
        if (count == 0) return const Icon(FeatherIcons.bell);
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
        if (count == 0) return const Icon(FeatherIcons.messageSquare);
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
    if (_currentUser == null) {
      return Scaffold(
        appBar: _buildAppBar(),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(FeatherIcons.lock, size: 64, color: Colors.grey[400]),
              const SizedBox(height: 16),
              Text("Please log in to view your requests", style: GoogleFonts.lato(fontSize: 16)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => _navigateToLoginThen(context, const MyRequestsPage()),
                child: Text("Log In"),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: _buildAppBar(),
      body: StreamBuilder<DatabaseEvent>(
        stream: _requestsRef.onValue,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: Colors.orange));
          }
          if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
            return _buildEmptyState();
          }

          final Map<dynamic, dynamic> allRequestsMap = snapshot.data!.snapshot.value as Map<dynamic, dynamic>;
          final List<Map<String, dynamic>> requests = [];

          allRequestsMap.forEach((propertyId, propertyRequests) {
            (propertyRequests as Map<dynamic, dynamic>).forEach((requestId, requestData) {
              final request = Map<String, dynamic>.from(requestData);
              request['propertyId'] = propertyId;
              request['requestId'] = requestId;
              if (request['ownerId'] == _currentUser!.uid || request['requesterId'] == _currentUser!.uid) {
                requests.add(request);
              }
            });
          });

          if (requests.isEmpty) return _buildEmptyState();

          requests.sort((a, b) => (b['timestamp'] as int).compareTo(a['timestamp'] as int));

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: requests.length,
            separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.grey),
            itemBuilder: (context, i) => _buildRequestCard(requests[i]),
          );
        },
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

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: Text("My Requests", style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
      backgroundColor: Colors.white,
      foregroundColor: Colors.black87,
      elevation: 1,
      automaticallyImplyLeading: false,
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(FeatherIcons.fileText, size: 72, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text("No requests yet", style: GoogleFonts.lato(fontSize: 18, color: Colors.grey[600])),
          const SizedBox(height: 8),
          Text("Your tour requests will appear here", style: GoogleFonts.lato(color: Colors.orange)),
        ],
      ),
    );
  }

  Widget _buildRequestCard(Map<String, dynamic> request) {
    final isOwner = request['ownerId'] == _currentUser!.uid;
    final isRequester = request['requesterId'] == _currentUser!.uid;
    final status = request['status'] ?? 'Pending';
    final dateTime = DateTime.parse(request['preferredDateTime']);
    final formattedDate = DateFormat('EEE, MMM d, yyyy').format(dateTime);
    final formattedTime = DateFormat.jm().format(dateTime);

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: Colors.orange.shade100,
                  child: Icon(
                    isOwner ? FeatherIcons.home : FeatherIcons.user,
                    color: Colors.orange,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request['propertyTitle'] ?? 'Unknown Property',
                        style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        isOwner ? 'From: ${request['requesterName']}' : 'To: Property Owner',
                        style: GoogleFonts.lato(fontSize: 13, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _getStatusColor(status).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: _getStatusColor(status),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildDetailRow(FeatherIcons.calendar, 'Date:', formattedDate),
            _buildDetailRow(FeatherIcons.clock, 'Time:', formattedTime),
            if (request['message']?.toString().isNotEmpty == true)
              _buildDetailRow(FeatherIcons.messageSquare, 'Message:', request['message']),
            const SizedBox(height: 16),
            _buildActionButtons(request),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.orange),
          const SizedBox(width: 8),
          Text(title, style: GoogleFonts.lato(fontWeight: FontWeight.w600, color: Colors.grey[700])),
          const SizedBox(width: 4),
          Expanded(child: Text(value, style: GoogleFonts.lato(color: Colors.black87))),
        ],
      ),
    );
  }

  Widget _buildActionButtons(Map<String, dynamic> request) {
    const Color confirmedGreen = Color(0xFF4CAF50);
    final isOwner = request['ownerId'] == _currentUser!.uid;
    final isRequester = request['requesterId'] == _currentUser!.uid;
    final isCompleted = request['status'] == 'Completed';

    if (isCompleted) {
      return Align(
        alignment: Alignment.centerRight,
        child: Text('Request Completed',
            style: GoogleFonts.poppins(fontSize: 14, color: Colors.green.shade700, fontWeight: FontWeight.bold)),
      );
    }

    if (isOwner && request['status'] == 'Pending') {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          OutlinedButton(
            onPressed: () => _updateRequestStatus(request, 'Rejected'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              side: const BorderSide(color: Colors.red, width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Reject', style: GoogleFonts.poppins(fontSize: 14)),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: () => _updateRequestStatus(request, 'Confirmed'),
            style: ElevatedButton.styleFrom(
              backgroundColor: confirmedGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Confirm', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ],
      );
    }

    if (isOwner || isRequester) {
      return Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton(
          onPressed: () => _updateRequestStatus(request, 'Completed'),
          style: OutlinedButton.styleFrom(
            foregroundColor: confirmedGreen,
            side: BorderSide(color: confirmedGreen.withOpacity(0.7), width: 1),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text('Mark as Completed', style: GoogleFonts.poppins(fontSize: 14)),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Confirmed': return const Color(0xFF4CAF50);
      case 'Rejected': return Colors.red;
      case 'Completed': return Colors.green.shade700;
      case 'Pending': default: return Colors.orange;
    }
  }

  void _updateRequestStatus(Map<String, dynamic> request, String newStatus) async {
    final propertyId = request['propertyId'];
    final requestId = request['requestId'];

    if (propertyId == null || requestId == null) {
      _showSnackbar('Error: Missing request ID or property ID.');
      return;
    }

    try {
      await _requestsRef.child(propertyId).child(requestId).update({'status': newStatus});
      _showSnackbar('Request status updated to $newStatus.');
    } catch (e) {
      _showSnackbar('Failed to update status: $e');
    }
  }

  void _showSnackbar(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
      );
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
}