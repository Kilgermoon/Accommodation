// lib/chat.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'post_details.dart';
import 'sign_in_up_page.dart';

/// ---------------------------------------------------------------
///  Chat List Page
/// ---------------------------------------------------------------
class ChatListPage extends StatefulWidget {
  const ChatListPage({super.key});
  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  final User? _currentUser = FirebaseAuth.instance.currentUser;
  late final DatabaseReference _conversationsRef;

  @override
  void initState() {
    super.initState();
    if (_currentUser == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const SignInUpPage()),
        );
      });
    } else {
      _conversationsRef = FirebaseDatabase.instance
          .ref('conversations')
          .child(_currentUser!.uid);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_currentUser == null) return const SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        title: Text('Chat', style: GoogleFonts.lato(fontWeight: FontWeight.w600)),
        centerTitle: true,
        elevation: 0,
      ),
      body: StreamBuilder<DatabaseEvent>(
        stream: _conversationsRef.onValue,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: Colors.orange));
          }
          if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
            return _emptyState();
          }

          final raw = snapshot.data!.snapshot.value as Map<dynamic, dynamic>;
          final List<_ConversationItem> items = [];

          raw.forEach((otherUid, convData) {
            final conv = Map<String, dynamic>.from(convData as Map);
            final lastMsg = conv['lastMessage'] as Map<dynamic, dynamic>?;
            final timestamp = (lastMsg != null && lastMsg['timestamp'] != null)
                ? DateTime.fromMillisecondsSinceEpoch(lastMsg['timestamp'] as int)
                : DateTime.now();

            final displayName = conv['otherName']?.toString() ?? 'User';

            items.add(_ConversationItem(
              otherUid: otherUid.toString(),
              otherName: displayName,
              otherPhoto: conv['otherPhoto']?.toString(),
              lastMessage: lastMsg?['text']?.toString() ?? '',
              timestamp: timestamp,
              unreadCount: (conv['unreadCount'] as num?)?.toInt() ?? 0,
            ));
          });

          items.sort((a, b) => b.timestamp.compareTo(a.timestamp));

          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 12),
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1, indent: 80),
            itemBuilder: (context, i) => _ChatTile(item: items[i]),
          );
        },
      ),
    );
  }

  Widget _emptyState() => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(FeatherIcons.messageCircle, size: 72, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text('No conversations yet',
                style: GoogleFonts.lato(fontSize: 18, color: Colors.grey[600])),
            const SizedBox(height: 8),
            Text('Start by contacting a property owner!',
                style: GoogleFonts.lato(color: Colors.orange)),
          ],
        ),
      );
}

class _ConversationItem {
  final String otherUid;
  final String otherName;
  final String? otherPhoto;
  final String lastMessage;
  final DateTime timestamp;
  final int unreadCount;

  _ConversationItem({
    required this.otherUid,
    required this.otherName,
    this.otherPhoto,
    required this.lastMessage,
    required this.timestamp,
    required this.unreadCount,
  });
}

class _ChatTile extends StatelessWidget {
  final _ConversationItem item;
  const _ChatTile({required this.item});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(
        radius: 28,
        backgroundColor: Colors.orange.shade100,
        backgroundImage: item.otherPhoto != null ? CachedNetworkImageProvider(item.otherPhoto!) : null,
        child: item.otherPhoto == null
            ? const Icon(FeatherIcons.user, color: Color(0xFFe65100))
            : null,
      ),
      title: Text(item.otherName,
          style: GoogleFonts.lato(fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis),
      subtitle: Text(item.lastMessage,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.lato(fontSize: 13, color: Colors.grey[600])),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(_timeAgo(item.timestamp),
              style: GoogleFonts.lato(fontSize: 11, color: Colors.grey)),
          if (item.unreadCount > 0) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
              child: Text('${item.unreadCount}',
                  style: const TextStyle(color: Colors.white, fontSize: 10)),
            ),
          ],
        ],
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatDetailPage(
            otherUid: item.otherUid,
            otherName: item.otherName,
            otherPhoto: item.otherPhoto,
          ),
        ),
      ),
    );
  }

  String _timeAgo(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('dd MMM').format(dt);
  }
}

/// ---------------------------------------------------------------
///  Chat Detail Page
/// ---------------------------------------------------------------
class ChatDetailPage extends StatefulWidget {
  final String otherUid;
  final String otherName;
  final String? otherPhoto;
  final String? autoSendText;
  final String? propertyTitle;
  final String? propertyId;

  const ChatDetailPage({
    super.key,
    required this.otherUid,
    required this.otherName,
    this.otherPhoto,
    this.autoSendText,
    this.propertyTitle,
    this.propertyId,
  });

  @override
  State<ChatDetailPage> createState() => _ChatDetailPageState();
}

class _ChatDetailPageState extends State<ChatDetailPage> {
  final User? _currentUser = FirebaseAuth.instance.currentUser;
  late final DatabaseReference _messagesRef;
  late final DatabaseReference _convRef;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  late final String? _autoSendText;
  late final String? _propertyTitle;
  late final String? _propertyId;

  @override
  void initState() {
    super.initState();
    _autoSendText = widget.autoSendText;
    _propertyTitle = widget.propertyTitle;
    _propertyId = widget.propertyId;

    final pair = _orderedPair(_currentUser!.uid, widget.otherUid);
    _messagesRef = FirebaseDatabase.instance.ref('messages').child(pair);
    _convRef = FirebaseDatabase.instance.ref('conversations');

    if (_autoSendText != null && _autoSendText!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _controller.text = _autoSendText!;
        _sendMessage();
        _controller.clear();
      });
    }
  }

  String _orderedPair(String a, String b) => a.compareTo(b) < 0 ? '$a-$b' : '$b-$a';

  void _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _currentUser == null) return;

    final msgId = _messagesRef.push().key!;
    final timestamp = ServerValue.timestamp;

    final msg = {
      'id': msgId,
      'senderId': _currentUser!.uid,
      'text': text,
      'timestamp': timestamp,
      'status': 'sent',
    };

    await _messagesRef.child(msgId).set(msg);
    _controller.clear();

    final meta = {
      'lastMessage': {'text': text, 'timestamp': timestamp},
      'otherName': _propertyTitle ?? widget.otherName,
      'otherPhoto': widget.otherPhoto,
    };

    final convA = _convRef.child(_currentUser!.uid).child(widget.otherUid);
    final convB = _convRef.child(widget.otherUid).child(_currentUser!.uid);

    await Future.wait([
      convA.update(meta..['unreadCount'] = 0),
      convB.update(meta..['unreadCount'] = ServerValue.increment(1)),
    ]);

    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Colors.white,
              backgroundImage: widget.otherPhoto != null
                  ? CachedNetworkImageProvider(widget.otherPhoto!)
                  : null,
              child: widget.otherPhoto == null
                  ? const Icon(FeatherIcons.user, size: 18, color: Color(0xFFe65100))
                  : null,
            ),
            const SizedBox(width: 12),
            Text(widget.otherName, style: GoogleFonts.lato(fontWeight: FontWeight.w600)),
          ],
        ),
        elevation: 0,
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<DatabaseEvent>(
              stream: _messagesRef.orderByChild('timestamp').onValue,
              builder: (context, snapshot) {
                if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
                  return const Center(child: Text('Say hi!', style: TextStyle(color: Colors.grey)));
                }

                final raw = snapshot.data!.snapshot.value as Map<dynamic, dynamic>;
                final List<_Message> msgs = [];

                raw.forEach((key, value) {
                  final map = Map<String, dynamic>.from(value as Map);
                  msgs.add(_Message(
                    id: map['id']?.toString() ?? key.toString(),
                    text: map['text']?.toString() ?? '',
                    senderId: map['senderId']?.toString() ?? '',
                    timestamp: map['timestamp'] != null
                        ? DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int)
                        : DateTime.now(),
                    status: map['status']?.toString() ?? 'sent',
                  ));
                });

                msgs.sort((a, b) => a.timestamp.compareTo(b.timestamp));

                final updates = <String, String>{};
                for (var msg in msgs) {
                  if (msg.senderId != _currentUser!.uid && msg.status == 'sent') {
                    updates['${msg.id}/status'] = 'delivered';
                  }
                }
                if (updates.isNotEmpty) _messagesRef.update(updates);

                return ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  itemCount: msgs.length,
                  itemBuilder: (context, i) {
                    final msg = msgs[i];
                    final isMe = msg.senderId == _currentUser?.uid;

                    if (!isMe && msg.status != 'read') {
                      Future.microtask(() {
                        _messagesRef.child(msg.id).update({'status': 'read'});
                      });
                    }

                    return _PropertyMessageBubble(message: msg, isMe: isMe);
                  },
                );
              },
            ),
          ),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(offset: const Offset(0, -2), blurRadius: 6, color: Colors.black.withOpacity(0.08)),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              decoration: InputDecoration(
                hintText: 'Type a message...',
                hintStyle: GoogleFonts.lato(color: Colors.grey[500]),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: Colors.grey[200],
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _sendMessage(),
            ),
          ),
          const SizedBox(width: 8),
          CircleAvatar(
            radius: 22,
            backgroundColor: Colors.orange,
            child: IconButton(
              icon: const Icon(Icons.send, color: Colors.white),
              onPressed: _sendMessage,
            ),
          ),
        ],
      ),
    );
  }
}

/// ---------------------------------------------------------------
///  FIXED: Property Message Bubble – READS FROM 'house_listing'
/// ---------------------------------------------------------------
class _PropertyMessageBubble extends StatelessWidget {
  final _Message message;
  final bool isMe;

  const _PropertyMessageBubble({required this.message, required this.isMe});

  Color get textColor => isMe ? Colors.white : Colors.black87;

  @override
  Widget build(BuildContext context) {
    final align = isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final radius = isMe
        ? const BorderRadius.only(
            topLeft: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          )
        : const BorderRadius.only(
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          );

    final bgColor = isMe ? Colors.orange : Colors.grey[200];

    // Extract deep link: [Title](app://property/abc123)
    final linkMatch = RegExp(r'\[([^\]]+)\]\((app://property/[^)]+)\)').firstMatch(message.text);
    final hasLink = linkMatch != null;

    if (!hasLink) {
      return _PlainMessageBubble(message: message, isMe: isMe);
    }

    final title = linkMatch.group(1)!;
    final url = linkMatch.group(2)!;
    final propertyId = Uri.parse(url).pathSegments.last;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: align,
        children: [
          GestureDetector(
            onTap: () => _openProperty(context, propertyId),
            child: Container(
              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: bgColor, borderRadius: radius),
              child: FutureBuilder<Map<String, dynamic>?>(
                future: _fetchProperty(propertyId),
                builder: (context, snap) {
                  if (!context.mounted) return const SizedBox.shrink();

                  final property = snap.data;
                  final coverUrl = property?['coverImageUrl']?.toString();
                  final price = property?['originalPrice']?.toString() ?? '—';
                  final currency = property?['originalCurrency'] ?? 'USD';
                  final location = property?['location']?.toString() ?? '';

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (coverUrl != null && coverUrl.isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: CachedNetworkImage(
                            imageUrl: coverUrl,
                            height: 120,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => Container(color: Colors.grey[300], height: 120),
                            errorWidget: (_, __, ___) => Container(color: Colors.grey[300], height: 120),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text(title,
                          style: GoogleFonts.lato(
                              color: textColor, fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text('$currency $price / month',
                          style: GoogleFonts.lato(color: textColor.withOpacity(0.9), fontSize: 14)),
                      if (location.isNotEmpty)
                        Text(location,
                            style: GoogleFonts.lato(color: textColor.withOpacity(0.7), fontSize: 12)),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.open_in_new, size: 14, color: textColor.withOpacity(0.7)),
                          const SizedBox(width: 4),
                          Text('Tap to view listing',
                              style: GoogleFonts.lato(
                                  color: textColor.withOpacity(0.7), fontSize: 12)),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(DateFormat.jm().format(message.timestamp),
                  style: GoogleFonts.lato(fontSize: 10, color: textColor.withOpacity(0.7))),
              const SizedBox(width: 4),
              _buildStatusIcon(),
            ],
          ),
        ],
      ),
    );
  }

  // FIXED: Now reads from 'house_listing' node
  Future<Map<String, dynamic>?> _fetchProperty(String id) async {
    try {
      final snap = await FirebaseDatabase.instance
          .ref('house_listing')  // ← CHANGED FROM 'properties'
          .child(id)
          .get();

      if (!snap.exists) return null;

      return Map<String, dynamic>.from(snap.value as Map);
    } catch (e) {
      debugPrint('Failed to load property $id: $e');
      return null;
    }
  }

  void _openProperty(BuildContext context, String id) async {
    final property = await _fetchProperty(id);
    if (property != null && context.mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PostDetailsPage(property: property)),
      );
    }
  }

  Widget _buildStatusIcon() {
    if (!isMe) return const SizedBox.shrink();
    switch (message.status) {
      case 'read':
        return const Icon(Icons.done_all, size: 16, color: Colors.white);
      case 'delivered':
        return const Icon(Icons.done_all, size: 16, color: Colors.white70);
      default:
        return const Icon(Icons.done, size: 16, color: Colors.white70);
    }
  }
}

/// Plain text fallback
class _PlainMessageBubble extends StatelessWidget {
  final _Message message;
  final bool isMe;
  const _PlainMessageBubble({required this.message, required this.isMe});

  Color get textColor => isMe ? Colors.white : Colors.black87;

  @override
  Widget build(BuildContext context) {
    final align = isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final radius = isMe
        ? const BorderRadius.only(
            topLeft: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          )
        : const BorderRadius.only(
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          );

    final bgColor = isMe ? Colors.orange : Colors.grey[200];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: align,
        children: [
          Container(
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: bgColor, borderRadius: radius),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message.text,
                    style: GoogleFonts.lato(color: textColor, fontSize: 15)),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(DateFormat.jm().format(message.timestamp),
                        style: GoogleFonts.lato(
                            fontSize: 10, color: textColor.withOpacity(0.7))),
                    const SizedBox(width: 4),
                    _buildStatusIcon(),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusIcon() {
    if (!isMe) return const SizedBox.shrink();
    switch (message.status) {
      case 'read':
        return const Icon(Icons.done_all, size: 16, color: Colors.white);
      case 'delivered':
        return const Icon(Icons.done_all, size: 16, color: Colors.white70);
      default:
        return const Icon(Icons.done, size: 16, color: Colors.white70);
    }
  }
}

class _Message {
  final String id;
  final String text;
  final String senderId;
  final DateTime timestamp;
  final String status;

  _Message({
    required this.id,
    required this.text,
    required this.senderId,
    required this.timestamp,
    required this.status,
  });
}