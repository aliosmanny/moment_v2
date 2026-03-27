import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'chat.dart'; // ChatPage import edilmeli

class ChatHistoryPage extends StatefulWidget {
  final String currentUserId;

  const ChatHistoryPage({
    Key? key,
    required this.currentUserId,
  }) : super(key: key);

  @override
  _ChatHistoryPageState createState() => _ChatHistoryPageState();
}

class _ChatHistoryPageState extends State<ChatHistoryPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String _currentUserName = '';

  @override
  void initState() {
    super.initState();
    _loadCurrentUserInfo();
  }

  // Mevcut kullanıcı bilgilerini yükle
  Future<void> _loadCurrentUserInfo() async {
    try {
      final doc = await _firestore.collection('users').doc(widget.currentUserId).get();
      if (doc.exists) {
        setState(() {
          _currentUserName = doc.data()?['username'] ?? 'Ben';
        });
      }
    } catch (e) {
      debugPrint('Kullanıcı bilgileri yüklenirken hata: $e');
    }
  }

  // Sohbet odasına git ve mesajları okundu olarak işaretle
  void _navigateToChat(String otherUserId, String chatRoomId) async {
    // Sohbete gitmeden önce okunmamış mesajları okundu olarak işaretle
    try {
      final unreadMessages = await _firestore
          .collection('chat_rooms')
          .doc(chatRoomId)
          .collection('messages')
          .where('receiverId', isEqualTo: widget.currentUserId)
          .where('isRead', isEqualTo: false)
          .get();

      // Batch işlem ile tüm okunmamış mesajları güncelle
      final batch = _firestore.batch();
      for (final doc in unreadMessages.docs) {
        batch.update(doc.reference, {'isRead': true});
      }
      await batch.commit();
    } catch (e) {
      debugPrint('Mesajları okundu olarak işaretlerken hata: $e');
    }

    // Sohbet sayfasına git
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatPage(
          currentUserId: widget.currentUserId,
          otherUserId: otherUserId,
        ),
      ),
    );
  }

  // Son mesaj zamanını formatla
  String _formatLastMessageTime(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.inDays == 0) {
      // Bugün
      return DateFormat('HH:mm').format(dateTime);
    } else if (diff.inDays == 1) {
      // Dün
      return 'Dün';
    } else if (diff.inDays < 7) {
      // Bu hafta
      return DateFormat('EEEE', 'tr_TR').format(dateTime);
    } else {
      // Daha eski
      return DateFormat('dd.MM.yyyy').format(dateTime);
    }
  }

  // Gradient renkler oluştur
  List<Color> _getGradientColors(String name) {
    final colors = [
      [const Color(0xFFE67E22), const Color(0xFFD35400)], // Turuncu tonları
      [const Color(0xFFE74C3C), const Color(0xFFC0392B)], // Kırmızı tonları
      [const Color(0xFF3498DB), const Color(0xFF2980B9)], // Mavi tonları
      [const Color(0xFF2ECC71), const Color(0xFF27AE60)], // Yeşil tonları
      [const Color(0xFF9B59B6), const Color(0xFF8E44AD)], // Mor tonları
      [const Color(0xFFF39C12), const Color(0xFFE67E22)], // Sarı-turuncu
      [const Color(0xFF1ABC9C), const Color(0xFF16A085)], // Turkuaz
      [const Color(0xFFE91E63), const Color(0xFFC2185B)], // Pembe
    ];
    final index = name.hashCode % colors.length;
    return colors[index.abs()];
  }

  // Sohbet öğesini oluştur
  Widget _buildChatItem(Map<String, dynamic> chatData, String chatRoomId) {
    final participants = List<String>.from(chatData['participants'] ?? []);
    final participantNames = List<String>.from(chatData['participantNames'] ?? []);

    // Diğer kullanıcıyı bul
    String otherUserId = '';
    String otherUserName = '';
    for (int i = 0; i < participants.length; i++) {
      if (participants[i] != widget.currentUserId) {
        otherUserId = participants[i];
        if (i < participantNames.length) {
          otherUserName = participantNames[i];
        }
        break;
      }
    }

    final lastMessage = chatData['lastMessage'] ?? '';
    final lastMessageSender = chatData['lastMessageSender'] ?? '';
    final lastMessageTime = chatData['lastMessageTime'] as Timestamp?;

    // Son mesajı kim gönderdi?
    final isLastMessageMine = lastMessageSender == widget.currentUserId;
    final lastMessagePrefix = isLastMessageMine ? 'Sen: ' : '';

    final gradientColors = _getGradientColors(otherUserName);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: Color(0xFFF8F9FA), // Çok açık gri - göz yormayan
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: otherUserId.isNotEmpty ? () => _navigateToChat(otherUserId, chatRoomId) : null,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                // Avatar
                Stack(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: gradientColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: gradientColors[0].withOpacity(0.4),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          otherUserName.isNotEmpty ? otherUserName[0].toUpperCase() : 'U',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    // Online durumu
                    if (otherUserId.isNotEmpty)
                      StreamBuilder<DocumentSnapshot>(
                        stream: _firestore.collection('users').doc(otherUserId).snapshots(),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData) return const SizedBox();
                          final data = snapshot.data!.data() as Map<String, dynamic>?;
                          final isOnline = data?['isOnline'] ?? false;
                          if (!isOnline) return const SizedBox();
                          return Positioned(
                            bottom: 2,
                            right: 2,
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: const Color(0xFF27AE60), // Koyu yeşil
                                shape: BoxShape.circle,
                                border: Border.all(color: Color(0xFFF8F9FA), width: 3),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(width: 18),
                // İçerik
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Kullanıcı adı
                      Text(
                        otherUserName.isNotEmpty ? otherUserName : 'Bilinmeyen Kullanıcı',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                          color: Color(0xFF2C3E50), // Koyu lacivert-gri
                        ),
                      ),
                      const SizedBox(height: 6),
                      // Son mesaj
                      Text(
                        '$lastMessagePrefix$lastMessage',
                        style: TextStyle(
                          color: Color(0xFF5D6D7E), // Orta gri
                          fontSize: 15,
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                // Sağ taraf (zaman ve bildirim)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Zaman
                    if (lastMessageTime != null)
                      Text(
                        _formatLastMessageTime(lastMessageTime.toDate()),
                        style: TextStyle(
                          color: Color(0xFF7F8C8D), // Açık gri
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    const SizedBox(height: 10),
                    // Okunmamış mesaj sayısı
                    if (otherUserId.isNotEmpty)
                      StreamBuilder<QuerySnapshot>(
                        stream: _firestore
                            .collection('chat_rooms')
                            .doc(chatRoomId)
                            .collection('messages')
                            .where('receiverId', isEqualTo: widget.currentUserId)
                            .where('isRead', isEqualTo: false)
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                            return const SizedBox(width: 26, height: 26);
                          }
                          final unreadCount = snapshot.data!.docs.length;
                          return Container(
                            constraints: const BoxConstraints(
                              minWidth: 26,
                              minHeight: 26,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFE67E22), Color(0xFFD35400)], // Koyu turuncu gradient
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(15),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFE67E22).withOpacity(0.4),
                                  blurRadius: 6,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                unreadCount > 99 ? '99+' : unreadCount.toString(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFECF0F1), // Çok açık gri arka plan
      appBar: AppBar(
        backgroundColor: Color(0xFFF8F9FA), // Açık gri
        elevation: 0,
        shadowColor: Colors.black.withOpacity(0.1),
        title: const Text(
          'Sohbet Geçmişi',
          style: TextStyle(
            color: Color(0xFF2C3E50), // Koyu lacivert-gri
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: Container(
            padding: EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Color(0xFFE67E22).withOpacity(0.15), // Açık turuncu arka plan
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.arrow_back_ios_new, color: Color(0xFFD35400), size: 20), // Koyu turuncu
          ),
          onPressed: () => Navigator.pop(context),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: Color(0xFFBDC3C7), // Açık gri çizgi
          ),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore
            .collection('chat_rooms')
            .where('participants', arrayContains: widget.currentUserId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFE67E22)), // Turuncu loading
              ),
            );
          }

          if (snapshot.hasError) {
            debugPrint('Firestore hata: ${snapshot.error}');
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Color(0xFFE74C3C).withOpacity(0.15), // Açık kırmızı arka plan
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.error_outline,
                      size: 52,
                      color: Color(0xFFC0392B), // Koyu kırmızı
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Bir hata oluştu',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF2C3E50),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Lütfen tekrar deneyin',
                    style: TextStyle(
                      fontSize: 15,
                      color: Color(0xFF5D6D7E),
                    ),
                  ),
                  const SizedBox(height: 28),
                  ElevatedButton(
                    onPressed: () => setState(() {}),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE67E22), // Turuncu buton
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                      elevation: 4,
                    ),
                    child: const Text(
                      'Yenile',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            );
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: Color(0xFFBDC3C7).withOpacity(0.2), // Açık gri arka plan
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.chat_bubble_outline,
                      size: 68,
                      color: Color(0xFF7F8C8D), // Orta gri
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Henüz sohbet yok',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF2C3E50),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Yeni bir sohbet başlatarak\nkonuşmaya başlayabilirsiniz',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color: Color(0xFF5D6D7E),
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            );
          }

          final chatRooms = snapshot.data!.docs;
          return ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 20),
            itemCount: chatRooms.length,
            itemBuilder: (context, index) {
              final chatRoom = chatRooms[index];
              final chatData = chatRoom.data() as Map<String, dynamic>;
              final chatRoomId = chatRoom.id;
              return _buildChatItem(chatData, chatRoomId);
            },
          );
        },
      ),
    );
  }
}