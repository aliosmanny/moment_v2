import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'chat.dart';

class CookingPage extends StatefulWidget {
  @override
  _CookingPageState createState() => _CookingPageState();
}

class _CookingPageState extends State<CookingPage> with TickerProviderStateMixin, WidgetsBindingObserver {
  // Firebase & Firestore
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late final String _userId;
  late final DocumentReference _userDoc;

  // Animation
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;

  // Sayaç
  int currentCount = 0;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _countSub;

  // Konum & Harita
  Position? _currentPosition;
  MapController _mapController = MapController();
  bool _isLocationLoading = true;
  String _locationError = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Kullanıcı bilgisi
    final user = _auth.currentUser;
    if (user != null) {
      _userId = user.uid;
      _userDoc = _firestore.collection('users').doc(_userId);

      // Lokasyon ve sohbet dinleyicileri
      _getCurrentLocation();
      _listenToChatRequests();

      // Aktif aktivite kaydı
      _userDoc.set({
        'aktif_aktivite': 'yemek yapıyorum',
        'timestamp': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Sayaç dinleyici
      _countSub = _firestore
          .collection('users')
          .where('aktif_aktivite', isEqualTo: 'yemek yapıyorum')
          .snapshots()
          .listen((snap) {
        setState(() => currentCount = snap.docs.length);
      });
    }

    // Animasyon kontrolörü
    _animationController = AnimationController(
      duration: Duration(milliseconds: 1500),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.elasticOut),
    );
    _animationController.forward();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _clearUserActivity();
    }
  }

  Future<void> _clearUserActivity() async {
    try {
      await _userDoc.update({
        'aktif_aktivite': FieldValue.delete(),
        'konum': FieldValue.delete(),
      });
    } catch (e) {
      print('Error clearing user activity: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clearUserActivity();
    _countSub?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  // --- Location Methods ---
  Future<void> _getCurrentLocation() async {
    try {
      final perm = await Permission.location.request();
      if (!perm.isGranted) {
        setState(() {
          _locationError = 'Konum izni verilmedi';
          _isLocationLoading = false;
        });
        return;
      }

      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() {
          _locationError = 'Konum servisleri kapalı';
          _isLocationLoading = false;
        });
        return;
      }

      final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      setState(() {
        _currentPosition = pos;
        _isLocationLoading = false;
      });

      await _userDoc.set({
        'konum': {'latitude': pos.latitude, 'longitude': pos.longitude}
      }, SetOptions(merge: true));
    } catch (e) {
      setState(() {
        _locationError = 'Konum alınamadı: $e';
        _isLocationLoading = false;
      });
    }
  }

  // --- Chat Request Methods ---
  void _listenToChatRequests() {
    _firestore
        .collection('chat_requests')
        .where('to', isEqualTo: _userId)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .listen((snap) {
      for (var doc in snap.docs) {
        final data = doc.data();
        _showChatRequestDialog(doc.id, data['from']);
      }
    });
  }

  void _showChatRequestDialog(String reqId, String fromUser) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.chat, color: Color(0xFFFF8C00)),
            SizedBox(width: 8),
            Text('Sohbet İsteği')
          ],
        ),
        content: Text('Bu kişi yemek hakkında sohbet etmek istiyor!'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _respondToChatRequest(reqId, 'rejected');
            },
            child: Text('Reddet', style: TextStyle(color: Colors.red)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _respondToChatRequest(reqId, 'accepted');
              _navigateToChat(fromUser);
            },
            child: Text('Kabul Et', style: TextStyle(color: Colors.green)),
          ),
        ],
      ),
    );
  }

  Future<void> _respondToChatRequest(String reqId, String status) async {
    await _firestore.collection('chat_requests').doc(reqId).update({
      'status': status,
      'response_timestamp': FieldValue.serverTimestamp(),
    });
  }

  void _navigateToChat(String otherUser) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPage(currentUserId: _userId, otherUserId: otherUser),
      ),
    );
  }

  // --- Map Markers ---
  List<Marker> _buildMarkers(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    return docs.map((doc) {
      final data = doc.data();
      if (data['konum'] == null) return null;
      final loc = data['konum'] as Map<String, dynamic>;
      final lat = loc['latitude']?.toDouble() ?? 0;
      final lng = loc['longitude']?.toDouble() ?? 0;
      if (lat == 0 || lng == 0) return null;

      return Marker(
        point: LatLng(lat, lng),
        width: 40,
        height: 40,
        child: GestureDetector(
          onTap: () {
            if (doc.id != _userId) _showUserOptions(doc.id);
          },
          child: Container(
            decoration: BoxDecoration(
              color: doc.id == _userId ? Colors.red : Color(0xFFFF8C00),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Icon(Icons.restaurant, color: Colors.white, size: 20),
          ),
        ),
      );
    }).where((m) => m != null).cast<Marker>().toList();
  }

  void _showUserOptions(String targetUser) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.person, color: Color(0xFFFF8C00)),
            SizedBox(width: 8),
            Text('Mutfak Arkadaşı'),
          ],
        ),
        content: Text('Bu kişiyle sohbet etmek ister misin?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('İptal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Color(0xFFFF8C00)),
            onPressed: () {
              Navigator.pop(context);
              _sendChatRequest(targetUser);
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [Icon(Icons.send), SizedBox(width: 5), Text('İstek Gönder')],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _sendChatRequest(String toUser) async {
    final existing = await _firestore
        .collection('chat_requests')
        .where('from', isEqualTo: _userId)
        .where('to', isEqualTo: toUser)
        .where('status', isEqualTo: 'pending')
        .get();

    if (existing.docs.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Zaten istek gönderdiniz!'), backgroundColor: Colors.orange),
      );
      return;
    }

    final ref = await _firestore.collection('chat_requests').add({
      'from': _userId,
      'to': toUser,
      'status': 'pending',
      'timestamp': FieldValue.serverTimestamp(),
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Sohbet isteği gönderildi!'), backgroundColor: Colors.green),
    );

    ref.snapshots().listen((doc) {
      final data = doc.data()!;
      if (data['status'] == 'accepted') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('İstek kabul edildi!'), backgroundColor: Colors.green),
        );
        Future.delayed(Duration(seconds: 1), () => _navigateToChat(toUser));
      } else if (data['status'] == 'rejected') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('İstek reddedildi.'), backgroundColor: Colors.red),
        );
      }
    });
  }

  // --- Build Method ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFFFFF8F0),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: Color(0xFFFF8C00)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Yemek Yapıyorum',
          style: TextStyle(color: Color(0xFFFF8C00), fontSize: 20, fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        actions: [
          StreamBuilder<QuerySnapshot>(
            stream: _firestore
                .collection('chat_requests')
                .where('to', isEqualTo: _userId)
                .where('status', isEqualTo: 'pending')
                .snapshots(),
            builder: (ctx, snap) {
              int pending = snap.data?.docs.length ?? 0;
              return Stack(
                children: [
                  IconButton(
                    icon: Icon(Icons.notifications, color: Colors.black),
                    onPressed: () {
                      // Bekleyen istekleri göster
                    },
                  ),
                  if (pending > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: EdgeInsets.all(2),
                        decoration: BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                        constraints: BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text(
                          '$pending',
                          style: TextStyle(color: Colors.white, fontSize: 10),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          )
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Column(
            children: [
              // Sayaç Kartı
              ScaleTransition(
                scale: _scaleAnimation,
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(30),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(25),
                    boxShadow: [
                      BoxShadow(color: Color(0xFFFF8C00).withOpacity(0.1), blurRadius: 20, offset: Offset(0, 10)),
                    ],
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          color: Color(0xFFFF8C00).withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.restaurant, size: 60, color: Color(0xFFFF8C00)),
                      ),
                      SizedBox(height: 20),
                      Text(
                        'Şu anda yemek yapıyor',
                        style: TextStyle(fontSize: 18, color: Colors.grey[600], fontWeight: FontWeight.w500),
                      ),
                      SizedBox(height: 10),
                      Text(
                        '${currentCount.toString().replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => '${m[1]},')} kişi',
                        style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Color(0xFFFF8C00)),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 30),
              // Harita Kartı
              Container(
                margin: EdgeInsets.symmetric(vertical: 20),
                height: 220,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, spreadRadius: 2)],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: _isLocationLoading
                      ? Center(child: CircularProgressIndicator())
                      : _locationError.isNotEmpty
                      ? Center(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.location_off, size: 50, color: Colors.grey),
                      SizedBox(height: 8),
                      Text(_locationError),
                      SizedBox(height: 8),
                      ElevatedButton(onPressed: _getCurrentLocation, child: Text('Tekrar Dene')),
                    ]),
                  )
                      : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _firestore
                        .collection('users')
                        .where('aktif_aktivite', isEqualTo: 'yemek yapıyorum')
                        .snapshots(),
                    builder: (ctx, snap) {
                      if (!snap.hasData) return Center(child: CircularProgressIndicator());
                      return FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: _currentPosition != null
                              ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
                              : LatLng(41.0082, 28.9784),
                          initialZoom: 11.0,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.example.app',
                          ),
                          MarkerLayer(markers: _buildMarkers(snap.data!.docs)),
                        ],
                      );
                    },
                  ),
                ),
              ),
              // Popüler Yemekler
              _buildSectionContainer(
                title: 'Popüler Yemekler',
                child: Column(
                  children: [
                    _buildDishItem('🍝', 'Makarna', '847,392'),
                    _buildDishItem('🍲', 'Çorba', '623,104'),
                    _buildDishItem('🥘', 'Pilav', '521,876'),
                    _buildDishItem('🍳', 'Omlet', '398,223'),
                    _buildDishItem('🥗', 'Salata', '356,997'),
                  ],
                ),
              ),
              SizedBox(height: 20),
              // Yoğun Saatler
              _buildSectionContainer(
                title: 'Yoğun Saatler',
                child: Column(
                  children: [
                    _buildTimeBar('07:00 - 08:00', 0.4),
                    _buildTimeBar('12:00 - 13:00', 0.9),
                    _buildTimeBar('18:00 - 19:00', 0.7),
                    _buildTimeBar('19:00 - 20:00', 0.8),
                    _buildTimeBar('20:00 - 21:00', 0.3),
                  ],
                ),
              ),
              SizedBox(height: 20),
              // İlginç Bilgi
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFFF8C00).withOpacity(0.1),
                      Color(0xFFFFB347).withOpacity(0.1),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lightbulb_outline, color: Color(0xFFFF8C00)),
                        SizedBox(width: 8),
                        Text(
                          'İlginç Bilgi',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFFFF8C00)),
                        ),
                      ],
                    ),
                    SizedBox(height: 10),
                    Text(
                      'Dünya genelinde her saniye ortalama 33 kişi yemek yapmaya başlıyor! 🍳',
                      style: TextStyle(fontSize: 16, color: Colors.grey[700], height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- Helpers ---
  Widget _buildSectionContainer({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Color(0xFFFF8C00).withOpacity(0.05), blurRadius: 15, offset: Offset(0, 5))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFFFF8C00))), SizedBox(height: 15), child],
      ),
    );
  }

  Widget _buildDishItem(String emoji, String dish, String count) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(emoji, style: TextStyle(fontSize: 24)),
          SizedBox(width: 12),
          Expanded(child: Text(dish, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Colors.grey[700]))),
          Text('$count kişi', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFFFF8C00))),
        ],
      ),
    );
  }

  Widget _buildTimeBar(String time, double percentage) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(time, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Colors.grey[700])),
            Text('${(percentage * 100).toInt()}%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFFF8C00))),
          ]),
          SizedBox(height: 4),
          Container(
            height: 6,
            width: double.infinity,
            decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(3)),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: percentage,
              child: Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFFF8C00), Color(0xFFFFB347)]), borderRadius: BorderRadius.circular(3))),
            ),
          ),
        ],
      ),
    );
  }
}