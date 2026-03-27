import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'chat.dart';

class CoffeePage extends StatefulWidget {
  @override
  _CoffeePageState createState() => _CoffeePageState();
}

class _CoffeePageState extends State<CoffeePage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late final String _userId;
  late final DocumentReference _userDoc;

  Position? _currentPosition;
  MapController _mapController = MapController();
  bool _isLocationLoading = true;
  String _locationError = '';

  @override
  void initState() {
    super.initState();
    final user = _auth.currentUser;
    if (user != null) {
      _userId = user.uid;
      _userDoc = _firestore.collection('users').doc(_userId);
      _getCurrentLocation();
      _listenToChatRequests();
    }
  }

  // Chat isteklerini dinleme
  void _listenToChatRequests() {
    _firestore
        .collection('chat_requests')
        .where('to', isEqualTo: _userId)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .listen((snapshot) {
      for (var doc in snapshot.docs) {
        var data = doc.data() as Map<String, dynamic>;
        _showChatRequestDialog(doc.id, data['from']);
      }
    });
  }

  // Gelen chat isteği dialog'u
  void _showChatRequestDialog(String requestId, String fromUserId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.chat, color: Color(0xFFFF8C00)),
            SizedBox(width: 10),
            Text("Kahve Arkadaşı İsteği"),
          ],
        ),
        content: Text("Birisi seninle kahve hakkında sohbet etmek istiyor! Kabul ediyor musun?"),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _respondToChatRequest(requestId, 'rejected');
            },
            child: Text("Reddet", style: TextStyle(color: Colors.red)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _respondToChatRequest(requestId, 'accepted');
              _navigateToChat(fromUserId);
            },
            child: Text("Kabul Et", style: TextStyle(color: Colors.green)),
          ),
        ],
      ),
    );
  }

  // Chat isteğine cevap verme
  Future<void> _respondToChatRequest(String requestId, String status) async {
    try {
      await _firestore.collection('chat_requests').doc(requestId).update({
        'status': status,
        'response_timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Chat request response error: $e');
    }
  }

  // Chat sayfasına yönlendirme
  void _navigateToChat(String otherUserId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatPage(
          currentUserId: _userId,
          otherUserId: otherUserId,
        ),
      ),
    );
  }

  Future<void> _getCurrentLocation() async {
    try {
      PermissionStatus permission = await Permission.location.request();
      if (permission.isGranted) {
        bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) {
          setState(() {
            _locationError = 'Konum servisleri kapalı';
            _isLocationLoading = false;
          });
          return;
        }

        Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );

        setState(() {
          _currentPosition = position;
          _isLocationLoading = false;
        });

        await _userDoc.set({
          'aktif_aktivite': 'kahve içiyorum',
          'konum': {
            'latitude': position.latitude,
            'longitude': position.longitude,
          },
          'timestamp': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } else {
        setState(() {
          _locationError = 'Konum izni verilmedi';
          _isLocationLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _locationError = 'Konum alınamadı: $e';
        _isLocationLoading = false;
      });
    }
  }

  @override
  void dispose() {
    try {
      _userDoc.update({
        'aktif_aktivite': FieldValue.delete(),
        'konum': FieldValue.delete(),
      });
    } catch (e) {}
    super.dispose();
  }

  // Kahve arkadaşı isteği gönderme
  Future<void> _sendChatRequest(String targetUserId) async {
    try {
      var existingRequests = await _firestore
          .collection('chat_requests')
          .where('from', isEqualTo: _userId)
          .where('to', isEqualTo: targetUserId)
          .where('status', isEqualTo: 'pending')
          .get();

      if (existingRequests.docs.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Bu kullanıcıya zaten bir istek gönderilmiş!'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      var docRef = await _firestore.collection('chat_requests').add({
        'from': _userId,
        'to': targetUserId,
        'status': 'pending',
        'timestamp': FieldValue.serverTimestamp(),
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Kahve arkadaşı isteği gönderildi!'),
          backgroundColor: Colors.green,
        ),
      );

      _listenToSpecificChatRequest(docRef.id, targetUserId);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('İstek gönderilemedi: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Belirli bir chat isteğini dinleme
  void _listenToSpecificChatRequest(String requestId, String targetUserId) {
    _firestore.collection('chat_requests').doc(requestId).snapshots().listen((doc) {
      if (doc.exists) {
        var data = doc.data() as Map<String, dynamic>;
        if (data['status'] == 'accepted') {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Kahve arkadaşı isteğin kabul edildi!'),
              backgroundColor: Colors.green,
            ),
          );
          Future.delayed(Duration(seconds: 1), () {
            _navigateToChat(targetUserId);
          });
        } else if (data['status'] == 'rejected') {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Kahve arkadaşı isteğin reddedildi.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    });
  }

  // Marker oluşturma (kahve temalı)
  List<Marker> _buildMarkers(List<QueryDocumentSnapshot> docs) {
    List<Marker> markers = [];

    for (var doc in docs) {
      var data = doc.data() as Map<String, dynamic>;
      if (data['konum'] != null) {
        var konum = data['konum'] as Map<String, dynamic>;
        double lat = konum['latitude']?.toDouble() ?? 0.0;
        double lng = konum['longitude']?.toDouble() ?? 0.0;

        if (lat != 0.0 && lng != 0.0) {
          markers.add(
            Marker(
              point: LatLng(lat, lng),
              width: 40,
              height: 40,
              child: GestureDetector(
                onTap: () {
                  if (doc.id != _userId) {
                    _showUserOptions(doc.id);
                  }
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: doc.id == _userId ? Colors.red : Color(0xFFFF8C00),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: Icon(
                    Icons.local_cafe,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
          );
        }
      }
    }
    return markers;
  }

  // Kullanıcı seçenekleri dialog
  void _showUserOptions(String targetUserId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.person, color: Color(0xFFFF8C00)),
            SizedBox(width: 10),
            Text("Kahve Arkadaşı"),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Bu kullanıcıyla kahve hakkında sohbet etmek ister misin?"),
            SizedBox(height: 10),
            Container(
              padding: EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Color(0xFFFF8C00).withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.chat, color: Color(0xFFFF8C00), size: 16),
                  SizedBox(width: 5),
                  Text(
                    "Sohbet isteği gönderilecek",
                    style: TextStyle(
                      color: Color(0xFFFF8C00),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("İptal", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _sendChatRequest(targetUserId);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Color(0xFFFF8C00),
              foregroundColor: Colors.white,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.send, size: 18),
                SizedBox(width: 5),
                Text("İstek Gönder"),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Bekleyen istekleri göster
  void _showPendingRequests() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Bekleyen Kahve Arkadaşı İstekleri"),
        content: Container(
          width: double.maxFinite,
          height: 300,
          child: StreamBuilder<QuerySnapshot>(
            stream: _firestore
                .collection('chat_requests')
                .where('to', isEqualTo: _userId)
                .where('status', isEqualTo: 'pending')
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return Center(child: Text("Bekleyen istek yok"));
              }

              return ListView.builder(
                itemCount: snapshot.data!.docs.length,
                itemBuilder: (context, index) {
                  var doc = snapshot.data!.docs[index];
                  var data = doc.data() as Map<String, dynamic>;
                  return Card(
                    child: ListTile(
                      leading: Icon(Icons.person, color: Color(0xFFFF8C00)),
                      title: Text("Kahve Arkadaşı İsteği"),
                      subtitle: Text("Kullanıcı ID: ${data['from']}"),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(Icons.check, color: Colors.green),
                            onPressed: () {
                              _respondToChatRequest(doc.id, 'accepted');
                              _navigateToChat(data['from']);
                              Navigator.pop(context);
                            },
                          ),
                          IconButton(
                            icon: Icon(Icons.close, color: Colors.red),
                            onPressed: () {
                              _respondToChatRequest(doc.id, 'rejected');
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("Kapat"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFFFFF8F0),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Kahve İçiyorsun',
          style: TextStyle(
            color: Colors.black,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          StreamBuilder<QuerySnapshot>(
            stream: _firestore
                .collection('chat_requests')
                .where('to', isEqualTo: _userId)
                .where('status', isEqualTo: 'pending')
                .snapshots(),
            builder: (context, snapshot) {
              int pendingCount = snapshot.data?.docs.length ?? 0;
              return Stack(
                children: [
                  IconButton(
                    icon: Icon(Icons.notifications, color: Colors.black),
                    onPressed: () => _showPendingRequests(),
                  ),
                  if (pendingCount > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        constraints: BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Text(
                          '$pendingCount',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _firestore
                .collection('users')
                .where('aktif_aktivite', isEqualTo: 'kahve içiyorum')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40.0),
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              int currentCount = snapshot.data?.docs.length ?? 0;
              List<QueryDocumentSnapshot> docs = snapshot.data?.docs ?? [];

              return Column(
                children: [
                  Container(
                    margin: EdgeInsets.all(20),
                    padding: EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.grey.withOpacity(0.1),
                          spreadRadius: 2,
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.local_cafe,
                          size: 50,
                          color: Color(0xFFFF8C00),
                        ),
                        SizedBox(height: 15),
                        Text(
                          'Şu anda dünyada',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey[600],
                          ),
                        ),
                        SizedBox(height: 10),
                        Text(
                          currentCount.toString().replaceAllMapped(
                            RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"),
                                (Match m) => '${m[1]},',
                          ),
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFFF8C00),
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'kişi kahve içiyor',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    margin: EdgeInsets.symmetric(horizontal: 20),
                    height: 200,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.grey.withOpacity(0.1),
                          spreadRadius: 2,
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: _isLocationLoading
                          ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 10),
                            Text('Kahve içenler bulunuyor...'),
                          ],
                        ),
                      )
                          : _locationError.isNotEmpty
                          ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.location_off, size: 50, color: Colors.grey),
                            SizedBox(height: 10),
                            Text(_locationError, textAlign: TextAlign.center),
                            SizedBox(height: 10),
                            ElevatedButton(
                              onPressed: _getCurrentLocation,
                              child: Text('Tekrar Dene'),
                            ),
                          ],
                        ),
                      )
                          : FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: _currentPosition != null
                              ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
                              : LatLng(41.0082, 28.9784),
                          initialZoom: 10.0,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.example.app',
                          ),
                          MarkerLayer(
                            markers: _buildMarkers(docs),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),

          SizedBox(height: 20),
          Expanded(
            child: Container(
              margin: EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Popüler Kahve Türleri',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      Spacer(),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                              ),
                            ),
                            SizedBox(width: 4),
                            Text('Sen', style: TextStyle(fontSize: 12, color: Colors.red)),
                          ],
                        ),
                      ),
                      SizedBox(width: 8),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Color(0xFFFF8C00).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: Color(0xFFFF8C00),
                                shape: BoxShape.circle,
                              ),
                            ),
                            SizedBox(width: 4),
                            Text('Kahve İçenler', style: TextStyle(fontSize: 12, color: Color(0xFFFF8C00))),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 15),

                  _buildCoffeeCard(
                    title: 'Türk Kahvesi',
                    description: 'Geleneksel Türk kahvesi içiyor',
                    count: '2,347,892',
                    emoji: '☕',
                    timeOfDay: 'Sabah',
                  ),

                  _buildCoffeeCard(
                    title: 'Espresso',
                    description: 'Yoğun ve güçlü espresso içiyor',
                    count: '1,894,567',
                    emoji: '☕',
                    timeOfDay: 'Öğlen',
                  ),

                  _buildCoffeeCard(
                    title: 'Cappuccino',
                    description: 'Sütlü cappuccino keyfi yapıyor',
                    count: '1,234,678',
                    emoji: '☕',
                    timeOfDay: 'Sabah',
                  ),

                  _buildCoffeeCard(
                    title: 'Americano',
                    description: 'Uzun americano kahvesi içiyor',
                    count: '892,456',
                    emoji: '☕',
                    timeOfDay: 'Akşam',
                  ),

                  _buildCoffeeCard(
                    title: 'Latte',
                    description: 'Kremalı latte kahvesi tadıyor',
                    count: '567,234',
                    emoji: '☕',
                    timeOfDay: 'Öğleden Sonra',
                  ),

                  // Coffee Fact
                  Container(
                    margin: EdgeInsets.only(top: 15),
                    padding: EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: Color(0xFFFF8C00).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Color(0xFFFF8C00).withOpacity(0.3),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Text('💡', style: TextStyle(fontSize: 24)),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Dünyada her saniye 2,25 milyar fincan kahve tüketiliyor!',
                            style: TextStyle(
                              fontSize: 14,
                              color: Color(0xFFFF8C00),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoffeeCard({
    required String title,
    required String description,
    required String count,
    required String emoji,
    required String timeOfDay,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 5,
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Color(0xFFFF8C00).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              emoji,
              style: TextStyle(fontSize: 24),
            ),
          ),
          SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Color(0xFFFF8C00).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        timeOfDay,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFFF8C00),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 5),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  count + ' kişi',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFFF8C00),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}