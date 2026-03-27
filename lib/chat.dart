import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class ChatPage extends StatefulWidget {
  final String currentUserId;
  final String otherUserId;

  const ChatPage({
    Key? key,
    required this.currentUserId,
    required this.otherUserId,
  }) : super(key: key);

  @override
  _ChatPageState createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver, TickerProviderStateMixin {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late String _chatRoomId;
  String _otherUserName = '';
  String _currentUserName = '';
  bool _isOtherUserOnline = false;
  DateTime? _otherUserLastSeen;
  bool _isTyping = false;

  late AnimationController _typingAnimationController;
  late Animation<double> _typingAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Animasyon kontrolörü
    _typingAnimationController = AnimationController(
      duration: Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _typingAnimation = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _typingAnimationController, curve: Curves.easeInOut),
    );

    // Chat room ID'sini oluştur (alfabetik sırayla)
    List<String> userIds = [widget.currentUserId, widget.otherUserId];
    userIds.sort();
    _chatRoomId = '${userIds[0]}_${userIds[1]}';

    _loadUserInfo();
    _setUserOnlineStatus(true);
    _listenToOtherUserStatus();

    // İlk açılışta en alta kaydır
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _setUserOnlineStatus(false);
    _messageController.dispose();
    _scrollController.dispose();
    _typingAnimationController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _setUserOnlineStatus(true);
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _setUserOnlineStatus(false);
    }
  }

  // Kullanıcının online durumunu güncelle
  Future<void> _setUserOnlineStatus(bool isOnline) async {
    try {
      await _firestore.collection('users').doc(widget.currentUserId).update({
        'isOnline': isOnline,
        'lastSeen': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Online durum güncellenirken hata: $e');
    }
  }

  // Diğer kullanıcı durumunu dinle
  void _listenToOtherUserStatus() {
    _firestore.collection('users').doc(widget.otherUserId).snapshots().listen((doc) {
      if (doc.exists) {
        var data = doc.data();
        setState(() {
          _isOtherUserOnline = data?['isOnline'] ?? false;
          _isTyping = data?['isTyping'] ?? false;
          if (data?['lastSeen'] != null) {
            _otherUserLastSeen = (data!['lastSeen'] as Timestamp).toDate();
          }
        });
      }
    });
  }

  // Son görülme metni
  String _getLastSeenText() {
    if (_isTyping) return 'yazıyor...';
    if (_isOtherUserOnline) return 'Çevrimiçi';
    if (_otherUserLastSeen != null) {
      final diff = DateTime.now().difference(_otherUserLastSeen!);
      if (diff.inMinutes < 1) return 'Az önce çevrimiçiydi';
      if (diff.inMinutes < 60) return '${diff.inMinutes} dakika önce çevrimiçiydi';
      if (diff.inHours < 24) return '${diff.inHours} saat önce çevrimiçiydi';
      return DateFormat('dd.MM.yyyy HH:mm').format(_otherUserLastSeen!);
    }
    return 'Çevrimdışı';
  }

  // Kullanıcı adlarını yükle
  Future<void> _loadUserInfo() async {
    try {
      final otherDoc = await _firestore.collection('users').doc(widget.otherUserId).get();
      final meDoc = await _firestore.collection('users').doc(widget.currentUserId).get();
      if (otherDoc.exists && meDoc.exists) {
        setState(() {
          _otherUserName = otherDoc.data()?['username'] ?? 'Kullanıcı';
          _currentUserName = meDoc.data()?['username'] ?? 'Ben';
        });
      }
    } catch (e) {
      debugPrint('Kullanıcı bilgileri yüklenirken hata: $e');
    }
  }

  // Kullanıcıyı şikayet et
  Future<void> _reportUser() async {
    String reportReason = '';
    await showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.report_problem, color: Colors.red, size: 28),
              SizedBox(width: 12),
              Text('Kullanıcıyı Şikayet Et', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$_otherUserName kullanıcısını neden şikayet ediyorsunuz?'),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: Colors.grey[50],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: TextField(
                  onChanged: (val) => reportReason = val,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Şikayet sebebini yazın...',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.all(16),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('İptal', style: TextStyle(color: Colors.grey[600])),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              onPressed: () async {
                if (reportReason.trim().isEmpty) return;
                Navigator.pop(context);
                await _submitReport(reportReason.trim());
              },
              child: const Text('Şikayet Et', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
          ],
        );
      },
    );
  }

  // Şikayeti Firestore'a gönder
  Future<void> _submitReport(String reason) async {
    try {
      await _firestore.collection('user_reports').add({
        'reportedUserId': widget.otherUserId,
        'reportedUsername': _otherUserName,
        'reporterUserId': widget.currentUserId,
        'reporterUsername': _currentUserName,
        'reason': reason,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'pending',
      });

      final statsRef = _firestore.collection('user_report_stats').doc(widget.otherUserId);
      await _firestore.runTransaction((tx) async {
        final snap = await tx.get(statsRef);
        if (snap.exists) {
          final count = (snap.data()?['reportCount'] ?? 0) as int;
          tx.update(statsRef, {
            'reportCount': count + 1,
            'lastReportDate': FieldValue.serverTimestamp(),
            'username': _otherUserName,
          });
        } else {
          tx.set(statsRef, {
            'userId': widget.otherUserId,
            'username': _otherUserName,
            'reportCount': 1,
            'firstReportDate': FieldValue.serverTimestamp(),
            'lastReportDate': FieldValue.serverTimestamp(),
          });
        }
      });

      _showTopSnackBar('Şikayetiniz başarıyla gönderildi', Colors.green);
    } catch (e) {
      _showTopSnackBar('Şikayet gönderilirken hata oluştu', Colors.red);
      debugPrint('Şikayet gönderme hatası: $e');
    }
  }

  // Üstte snackbar
  void _showTopSnackBar(String msg, Color bg) {
    final overlay = Overlay.of(context);
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        top: MediaQuery.of(context).padding.top + 10,
        left: 20,
        right: 20,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: bg.withOpacity(0.3),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Icon(bg == Colors.green ? Icons.check_circle : Icons.error, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(child: Text(msg, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500))),
              ],
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    Future.delayed(const Duration(seconds: 3), () => entry.remove());
  }

  // Mesaj gönderme
  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    try {
      await _firestore
          .collection('chat_rooms')
          .doc(_chatRoomId)
          .collection('messages')
          .add({
        'senderId': widget.currentUserId,
        'senderName': _currentUserName,
        'receiverId': widget.otherUserId,
        'receiverName': _otherUserName,
        'message': text,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      await _firestore.collection('chat_rooms').doc(_chatRoomId).set({
        'participants': [widget.currentUserId, widget.otherUserId],
        'participantNames': [_currentUserName, _otherUserName],
        'lastMessage': text,
        'lastMessageTime': FieldValue.serverTimestamp(),
        'lastMessageSender': widget.currentUserId,
      }, SetOptions(merge: true));

      _messageController.clear();
      _scrollToBottom();
    } catch (e) {
      _showTopSnackBar('Mesaj gönderilemedi: $e', Colors.red);
    }
  }

  // Scroll to bottom
  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      Future.delayed(const Duration(milliseconds: 100), () {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      });
    }
  }

  // Tarih ayırıcı
  Widget _buildDateSeparator(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final msgDate = DateTime(date.year, date.month, date.day);

    String label;
    if (msgDate == today) {
      label = 'Bugün';
    } else if (msgDate == yesterday) {
      label = 'Dün';
    } else {
      label = DateFormat('dd MMMM yyyy', 'tr_TR').format(date);
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            label,
            style: TextStyle(
              color: Color(0xFFFF8C00),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  // Mesaj balonu
  Widget _buildMessageBubble(Map<String, dynamic> data, bool isMe) {
    final ts = data['timestamp'] as Timestamp?;
    final time = ts != null ? DateFormat('HH:mm').format(ts.toDate()) : '...';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 16),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFFF8C00), Color(0xFFFFB347)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFFFF8C00).withOpacity(0.3),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  _otherUserName.isNotEmpty ? _otherUserName[0].toUpperCase() : 'U',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                gradient: isMe
                    ? LinearGradient(
                  colors: [Color(0xFFFF8C00), Color(0xFFFFB347)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
                    : null,
                color: isMe ? null : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(24),
                  topRight: const Radius.circular(24),
                  bottomLeft: Radius.circular(isMe ? 24 : 6),
                  bottomRight: Radius.circular(isMe ? 6 : 24),
                ),
                boxShadow: [
                  BoxShadow(
                    color: isMe
                        ? Color(0xFFFF8C00).withOpacity(0.3)
                        : Colors.black.withOpacity(0.1),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Text(
                    data['message'] ?? '',
                    style: TextStyle(
                      color: isMe ? Colors.white : Colors.black87,
                      fontSize: 16,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    time,
                    style: TextStyle(
                      fontSize: 12,
                      color: isMe ? Colors.white.withOpacity(0.8) : Colors.grey[500],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isMe) ...[
            const SizedBox(width: 8),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFFF8C00), Color(0xFFFFB347)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFFFF8C00).withOpacity(0.3),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  _currentUserName.isNotEmpty ? _currentUserName[0].toUpperCase() : 'B',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Yazıyor göstergesi
  Widget _buildTypingIndicator() {
    if (!_isTyping) return SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFFFF8C00), Color(0xFFFFB347)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                _otherUserName.isNotEmpty ? _otherUserName[0].toUpperCase() : 'U',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: AnimatedBuilder(
              animation: _typingAnimation,
              builder: (context, child) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int i = 0; i < 3; i++)
                      Container(
                        margin: EdgeInsets.symmetric(horizontal: 2),
                        child: Opacity(
                          opacity: (i == 0) ? _typingAnimation.value :
                          (i == 1) ? (_typingAnimation.value > 0.5 ? 1.0 : 0.3) :
                          (_typingAnimation.value > 0.8 ? 1.0 : 0.3),
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: Colors.grey[400],
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        shadowColor: Colors.black.withOpacity(0.1),
        leading: IconButton(
          icon: Container(
            padding: EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Color(0xFFFF8C00).withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.arrow_back_ios, color: Color(0xFFFF8C00), size: 20),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Stack(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFFFF8C00), Color(0xFFFFB347)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0xFFFF8C00).withOpacity(0.3),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      _otherUserName.isNotEmpty ? _otherUserName[0].toUpperCase() : 'U',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                if (_isOtherUserOnline)
                  Positioned(
                    bottom: 2,
                    right: 2,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: Colors.green,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _otherUserName,
                    style: const TextStyle(
                      color: Colors.black87,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    _getLastSeenText(),
                    style: TextStyle(
                      fontSize: 13,
                      color: _isOtherUserOnline ? Colors.green : Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: EdgeInsets.only(right: 16),
            child: PopupMenuButton<String>(
              icon: Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.more_vert, color: Colors.grey[700]),
              ),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              onSelected: (v) {
                if (v == 'report') _reportUser();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'report',
                  child: Row(
                    children: [
                      Icon(Icons.report_problem, color: Colors.red, size: 20),
                      SizedBox(width: 12),
                      Text('Şikayet Et', style: TextStyle(fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _firestore
                  .collection('chat_rooms')
                  .doc(_chatRoomId)
                  .collection('messages')
                  .orderBy('timestamp')
                  .snapshots(),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFF8C00)),
                    ),
                  );
                }

                final docs = snap.data!.docs;
                final widgets = <Widget>[];
                DateTime? lastDate;

                for (var doc in docs) {
                  final data = doc.data() as Map<String, dynamic>;
                  final ts = data['timestamp'] as Timestamp?;
                  if (ts != null) {
                    final msgDate = ts.toDate();
                    final onlyDate = DateTime(msgDate.year, msgDate.month, msgDate.day);
                    if (lastDate == null || onlyDate != lastDate) {
                      widgets.add(_buildDateSeparator(msgDate));
                      lastDate = onlyDate;
                    }
                  }
                  final isMe = data['senderId'] == widget.currentUserId;
                  widgets.add(_buildMessageBubble(data, isMe));
                }

                widgets.add(_buildTypingIndicator());
                widgets.add(const SizedBox(height: 100));

                return ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  children: widgets,
                );
              },
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 20,
                  offset: Offset(0, -5),
                ),
              ],
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Color(0xFFF8F9FA),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: Colors.grey[200]!),
                        ),
                        child: TextField(
                          controller: _messageController,
                          textCapitalization: TextCapitalization.sentences,
                          style: TextStyle(fontSize: 16),
                          decoration: InputDecoration(
                            hintText: 'Mesaj yaz...',
                            hintStyle: TextStyle(color: Colors.grey[500]),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          ),
                          onSubmitted: (_) => _sendMessage(),
                          maxLines: null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFFFF8C00), Color(0xFFFFB347)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Color(0xFFFF8C00).withOpacity(0.4),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.send_rounded, color: Colors.white, size: 24),
                        onPressed: _sendMessage,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}