import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'chat.dart';

class MusicPage extends StatefulWidget {
  @override
  _MusicPageState createState() => _MusicPageState();
}

class _MusicPageState extends State<MusicPage> with TickerProviderStateMixin, WidgetsBindingObserver {
  // Firebase
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late final String _userId;
  late final DocumentReference _userDoc;

  // Sayaç
  int currentCount = 0;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _countSub;

  // Konum & Harita
  Position? _currentPosition;
  MapController _mapController = MapController();
  bool _isLocationLoading = true;
  String _locationError = '';

  // Animasyon (isteğe bağlı)
  late final AnimationController _animController;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final user = _auth.currentUser;
    if (user != null) {
      _userId = user.uid;
      _userDoc = _firestore.collection('users').doc(_userId);

      // Aktif aktivite ve lokasyon
      _userDoc.set({
        'aktif_aktivite': 'müzik dinliyorum',
        'timestamp': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _getCurrentLocation();
      _listenToChatRequests();

      // Sayaç dinleyici
      _countSub = _firestore
          .collection('users')
          .where('aktif_aktivite', isEqualTo: 'müzik dinliyorum')
          .snapshots()
          .listen((snap) {
        setState(() => currentCount = snap.docs.length);
      });
    }

    // Küçük bir ölçek animasyonu
    _animController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 800),
    );
    _scaleAnimation = Tween<double>(begin: 0.9, end: 1.0)
        .animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));
    _animController.forward();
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
    _animController.dispose();
    super.dispose();
  }

  // Lokasyon alma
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

      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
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

  // Sohbet isteklerini dinle
  void _listenToChatRequests() {
    _firestore
        .collection('chat_requests')
        .where('to', isEqualTo: _userId)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .listen((snap) {
      for (var doc in snap.docs) {
        final data = doc.data();
        _showChatDialog(doc.id, data['from']);
      }
    });
  }

  void _showChatDialog(String reqId, String fromUser) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.chat, color: Color(0xFFFF8C00)),
            SizedBox(width: 8),
            Text('Sohbet İsteği'),
          ],
        ),
        content: Text('Bu kullanıcıyla müzik hakkında sohbet etmek ister misin?'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _respondChat(reqId, 'rejected');
            },
            child: Text('Reddet', style: TextStyle(color: Colors.red)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _respondChat(reqId, 'accepted');
              _openChat(fromUser);
            },
            child: Text('Kabul Et', style: TextStyle(color: Colors.green)),
          ),
        ],
      ),
    );
  }

  Future<void> _respondChat(String reqId, String status) async {
    await _firestore.collection('chat_requests').doc(reqId).update({
      'status': status,
      'response_timestamp': FieldValue.serverTimestamp(),
    });
  }

  void _openChat(String otherUser) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ChatPage(currentUserId: _userId, otherUserId: otherUser),
      ),
    );
  }

  // Harita marker'ları
  List<Marker> _buildMarkers(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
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
            child: Icon(Icons.music_note, color: Colors.white, size: 20),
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
            Text('Müzik Arkadaşı'),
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Zaten istek gönderdiniz!'),
          backgroundColor: Colors.orange));
      return;
    }

    final ref = await _firestore.collection('chat_requests').add({
      'from': _userId,
      'to': toUser,
      'status': 'pending',
      'timestamp': FieldValue.serverTimestamp(),
    });

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Sohbet isteği gönderildi!'),
        backgroundColor: Colors.green));

    ref.snapshots().listen((doc) {
      final data = doc.data()!;
      if (data['status'] == 'accepted') {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('İstek kabul edildi!'),
            backgroundColor: Colors.green));
        Future.delayed(Duration(seconds: 1), () => _openChat(toUser));
      } else if (data['status'] == 'rejected') {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('İstek reddedildi.'), backgroundColor: Colors.red));
      }
    });
  }

  // --- Build ---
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
        title: Text('Müzik Dinliyorsun',
            style: TextStyle(
                color: Color(0xFFFF8C00),
                fontSize: 20,
                fontWeight: FontWeight.w600)),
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
                        decoration: BoxDecoration(
                            color: Colors.red, shape: BoxShape.circle),
                        constraints:
                        BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text('$pending',
                            style: TextStyle(
                                color: Colors.white, fontSize: 10),
                            textAlign: TextAlign.center),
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
                  padding: EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.grey.withOpacity(0.1),
                          blurRadius: 10,
                          spreadRadius: 2)
                    ],
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.music_note,
                          size: 50, color: Color(0xFFFF8C00)),
                      SizedBox(height: 10),
                      Text('Şu anda dünyada',
                          style: TextStyle(
                              fontSize: 16, color: Colors.grey[600])),
                      SizedBox(height: 8),
                      Text(
                        currentCount
                            .toString()
                            .replaceAllMapped(
                            RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"),
                                (m) => '${m[1]},'),
                        style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFFF8C00)),
                      ),
                      SizedBox(height: 4),
                      Text('kişi müzik dinliyor',
                          style: TextStyle(
                              fontSize: 16, color: Colors.grey[600])),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 30),
              // Harita Kartı
              Container(
                margin: EdgeInsets.symmetric(vertical: 20),
                height: 200,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.grey.withOpacity(0.1),
                        blurRadius: 10,
                        spreadRadius: 2)
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: _isLocationLoading
                      ? Center(child: CircularProgressIndicator())
                      : _locationError.isNotEmpty
                      ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.location_off,
                            size: 50, color: Colors.grey),
                        SizedBox(height: 8),
                        Text(_locationError),
                        SizedBox(height: 8),
                        ElevatedButton(
                            onPressed: _getCurrentLocation,
                            child: Text('Tekrar Dene')),
                      ],
                    ),
                  )
                      : StreamBuilder<
                      QuerySnapshot<Map<String, dynamic>>>(
                    stream: _firestore
                        .collection('users')
                        .where('aktif_aktivite',
                        isEqualTo: 'müzik dinliyorum')
                        .snapshots(),
                    builder: (ctx, snap) {
                      if (!snap.hasData)
                        return Center(
                            child: CircularProgressIndicator());
                      return FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: _currentPosition != null
                              ? LatLng(_currentPosition!.latitude,
                              _currentPosition!.longitude)
                              : LatLng(41.0082, 28.9784),
                          initialZoom: 11.0,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName:
                            'com.example.app',
                          ),
                          MarkerLayer(
                            markers:
                            _buildMarkers(snap.data!.docs),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              // Popüler Türler
              _buildGenreCard(
                icon: Icons.queue_music,
                title: 'Pop Müzik',
                description: 'En çok dinlenen müzik türü',
                count: '3,247,891',
                percentage: 36,
              ),
              _buildGenreCard(
                icon: Icons.music_video,
                title: 'Rock',
                description: 'Klasik ve modern rock parçaları',
                count: '1,892,156',
                percentage: 21,
              ),
              _buildGenreCard(
                icon: Icons.headphones,
                title: 'Hip-Hop',
                description: 'Rap ve hip-hop müzikleri',
                count: '1,456,789',
                percentage: 16,
              ),
              _buildGenreCard(
                icon: Icons.piano,
                title: 'Klasik',
                description: 'Klasik ve enstrümantal müzikler',
                count: '987,654',
                percentage: 11,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGenreCard({
    required IconData icon,
    required String title,
    required String description,
    required String count,
    required int percentage,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: 15),
      padding: EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 5, spreadRadius: 1),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Color(0xFFFF8C00).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: Color(0xFFFF8C00), size: 24),
              ),
              SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(title,
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black87)),
                        Text('%$percentage',
                            style: TextStyle(
                                fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFFFF8C00))),
                      ],
                    ),
                    SizedBox(height: 5),
                    Text(description,
                        style: TextStyle(fontSize: 14, color: Colors.grey[600])),
                    SizedBox(height: 5),
                    Text('$count dinleyici',
                        style: TextStyle(fontSize: 12, color: Colors.grey[500])),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 10),
          LinearProgressIndicator(
            value: percentage / 100,
            backgroundColor: Colors.grey[200],
            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFF8C00)),
          ),
        ],
      ),
    );
  }
}