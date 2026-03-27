import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:moment/cooking.dart';


// Import all activity pages
import 'wc.dart';
import 'pets.dart';
import 'music.dart';
import 'book.dart';
import 'sports.dart';
import 'coffee.dart';
import 'shopping.dart';
import 'chat_history.dart';


class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ne Yapıyorsun?',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: const Color(0xFFFFF7ED),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.orange,
          primary: Colors.orange,
          secondary: const Color(0xFFFF8A65),
          surface: Colors.white,
        ),
        useMaterial3: true,
        fontFamily: 'SF Pro Display',
        appBarTheme: const AppBarTheme(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: Colors.transparent,
          foregroundColor: Color(0xFF1E293B),
          titleTextStyle: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: Color(0xFF1E293B),
          ),
        ),
      ),
      home: const MainScreen(),
      // Define routes for all activity pages
      routes: {
        '/wc': (context) =>  WCPage(),
        '/pets': (context) => PetsPage(),
        '/music': (context) => MusicPage(),
        '/book': (context) => BookPage(),
        '/cooking': (context) =>  CookingPage(),
        '/sports': (context) =>  SportsPage(),
        '/coffee': (context) => CoffeePage(),
        '/shopping': (context) =>  ShoppingPage(),

      },
    );
  }
}


class FirebaseManager {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Mevcut kullanıcıyı al
  static User? getCurrentUser() {
    return _auth.currentUser;
  }

  // Kullanıcı adını Firebase'den al
  static Future<String> getUsername() async {
    try {
      final user = getCurrentUser();
      if (user != null) {
        final userDoc = await _firestore.collection('users').doc(user.uid).get();
        if (userDoc.exists) {
          return userDoc.data()?['username'] ?? '';
        }
      }
      return '';
    } catch (e) {
      print('Kullanıcı adı alınırken hata: $e');
      return '';
    }
  }

  // Kullanıcı bilgilerini al
  static Future<Map<String, String>> getUserInfo() async {
    try {
      final user = getCurrentUser();
      if (user != null) {
        final userDoc = await _firestore.collection('users').doc(user.uid).get();
        if (userDoc.exists) {
          final data = userDoc.data()!;
          return {
            'username': data['username'] ?? '',
            'email': data['email'] ?? '',
          };
        }
      }
      return {'username': '', 'email': ''};
    } catch (e) {
      print('Kullanıcı bilgileri alınırken hata: $e');
      return {'username': '', 'email': ''};
    }
  }

  // Aktivite sayısını artır ve Firebase'e kaydet
  static Future<void> incrementActivity(String activity) async {
    try {
      final user = getCurrentUser();
      if (user != null) {
        final activityRef = _firestore
            .collection('users')
            .doc(user.uid)
            .collection('activities')
            .doc(activity.toLowerCase());

        await _firestore.runTransaction((transaction) async {
          final activityDoc = await transaction.get(activityRef);

          if (activityDoc.exists) {
            final currentCount = activityDoc.data()?['count'] ?? 0;
            transaction.update(activityRef, {
              'count': currentCount + 1,
              'lastUpdated': FieldValue.serverTimestamp(),
            });
          } else {
            transaction.set(activityRef, {
              'activityName': activity,
              'count': 1,
              'createdAt': FieldValue.serverTimestamp(),
              'lastUpdated': FieldValue.serverTimestamp(),
            });
          }
        });

        // Ayrıca genel aktivite geçmişine de ekle
        await _firestore
            .collection('users')
            .doc(user.uid)
            .collection('activity_history')
            .add({
          'activity': activity,
          'timestamp': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      print('Aktivite kaydedilirken hata: $e');
    }
  }

  // Aktivite sayılarını Firebase'den al
  static Future<Map<String, int>> getActivityCounts() async {
    try {
      final user = getCurrentUser();
      if (user != null) {
        final querySnapshot = await _firestore
            .collection('users')
            .doc(user.uid)
            .collection('activities')
            .get();

        final Map<String, int> activityMap = {};
        for (final doc in querySnapshot.docs) {
          final data = doc.data();
          activityMap[data['activityName']] = data['count'] ?? 0;
        }
        return activityMap;
      }
      return {};
    } catch (e) {
      print('Aktivite sayıları alınırken hata: $e');
      return {};
    }
  }

  // Kullanıcı adını güncelle
  static Future<void> updateUsername(String newUsername) async {
    try {
      final user = getCurrentUser();
      if (user != null) {
        await _firestore.collection('users').doc(user.uid).update({
          'username': newUsername,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      print('Kullanıcı adı güncellenirken hata: $e');
    }
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();


}

class _MainScreenState extends State<MainScreen> with TickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  String _username = '';

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    ));
    _controller.forward();
    _loadUsername();
  }

  Future<void> _loadUsername() async {
    final username = await FirebaseManager.getUsername();
    setState(() {
      _username = username;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }


  void _navigateToChatHistory() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      Navigator.of(context).push(_createRouteToChatHistory(user.uid));
    }
  }

  Route _createRouteToChatHistory(String userId) {
    return PageRouteBuilder(
      pageBuilder: (context, animation, secondaryAnimation) =>
          ChatHistoryPage(currentUserId: userId),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        const begin = Offset(-1.0, 0.0);
        const end = Offset.zero;
        const curve = Curves.easeInOut;
        final tween =
        Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
        final offsetAnimation = animation.drive(tween);
        return SlideTransition(position: offsetAnimation, child: child);
      },
    );
  }


  String _getRouteForActivity(String label) {
    switch (label.toLowerCase()) {
      case 'tuvaletimi yapıyorum':
        return '/wc';
      case 'köpeğimi gezdiriyorum':
        return '/pets';
      case 'şarkı dinliyorum':
        return '/music';
      case 'kitap okuyorum':
        return '/book';
      case 'yemek yapıyorum':
        return '/cooking';
      case 'spor yapıyorum':
        return '/sports';
      case 'kahve içiyorum':
        return '/coffee';
      case 'alışveriş yapıyorum':
        return '/shopping';
      default:
        return '/';
    }
  }

  void _navigateToActivity(BuildContext context, String label, IconData icon) async {
    // Increment activity count
    await FirebaseManager.incrementActivity(label.toLowerCase());

    // Show snackbar
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                "Şu an $label",
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 2),
      ),
    );

    // Navigate to specific activity page
    final route = _getRouteForActivity(label);
    if (route != '/') {
      Navigator.pushNamed(context, route);
    }

    // Refresh the UI to update counts
    setState(() {});
  }

  Widget buildModernCard(BuildContext context, String imagePath, String label, IconData icon, Color accentColor, int index) {
    return AnimatedBuilder(
      animation: _fadeAnimation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, 50 * (1 - _fadeAnimation.value)),
          child: Opacity(
            opacity: _fadeAnimation.value,
            child: child,
          ),
        );
      },
      child: TweenAnimationBuilder<double>(
        duration: Duration(milliseconds: 200 + (index * 50)),
        tween: Tween(begin: 0.0, end: 1.0),
        builder: (context, value, child) {
          return Transform.scale(
            scale: 0.8 + (0.2 * value),
            child: child,
          );
        },
        child: GestureDetector(
          onTap: () => _navigateToActivity(context, label, icon),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white,
                  Colors.white.withOpacity(0.9),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.orange.withOpacity(0.15),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => _navigateToActivity(context, label, icon),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Colors.orange, Colors.orange.withOpacity(0.7)],
                              ),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.orange.withOpacity(0.3),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Icon(
                              icon,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                          FutureBuilder<Map<String, int>>(
                            future: FirebaseManager.getActivityCounts(),
                            builder: (context, snapshot) {
                              final count = snapshot.data?[label.toLowerCase()] ?? 0;
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.orange.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '$count',
                                  style: const TextStyle(
                                    color: Colors.orange,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.orange.withOpacity(0.1),
                                  Colors.orange.withOpacity(0.05),
                                ],
                              ),
                            ),
                            child: Center(
                              child: Icon(
                                icon,
                                size: 32,
                                color: Colors.orange.withOpacity(0.4),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                          height: 1.1,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Dokunarak başlat',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showProfileBottomSheet() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const ProfileBottomSheet(),
    );
    // Profile'dan döndükten sonra username'i yenile
    _loadUsername();
  }

  @override
  Widget build(BuildContext context) {
    final activities = [
      {'label': 'Tuvaletimi Yapıyorum', 'icon': Icons.wc},
      {'label': 'Köpeğimi Gezdiriyorum', 'icon': Icons.pets},
      {'label': 'Şarkı Dinliyorum', 'icon': Icons.music_note},
      {'label': 'Kitap Okuyorum', 'icon': Icons.menu_book},
      {'label': 'Yemek Yapıyorum', 'icon': Icons.restaurant},
      {'label': 'Spor Yapıyorum', 'icon': Icons.fitness_center},
      {'label': 'Kahve İçiyorum', 'icon': Icons.coffee},
      {'label': 'Alışveriş Yapıyorum', 'icon': Icons.shopping_bag},
    ];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.chat_bubble_outline, color: Colors.orange),
          onPressed: _navigateToChatHistory,
          tooltip: 'Sohbet Geçmişi',
        ),

        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_username.isNotEmpty ? 'Merhaba, $_username!' : 'Ne Yapıyorsun?'),
            Text(
              'Aktiviteni seç ve paylaş',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
        toolbarHeight: 80,
        actions: [
          GestureDetector(
            onTap: _showProfileBottomSheet,
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.person,
                color: Colors.orange,
              ),
            ),
          ),
        ],
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.75,
                ),
                delegate: SliverChildBuilderDelegate(
                      (context, index) {
                    final activity = activities[index];
                    return buildModernCard(
                      context,
                      'lib/assets/placeholder.jpg',
                      activity['label'] as String,
                      activity['icon'] as IconData,
                      Colors.orange,
                      index,
                    );
                  },
                  childCount: activities.length,
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Colors.orange, Color(0xFFFF8A65)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.orange.withOpacity(0.3),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.lightbulb_outline,
                        color: Colors.white,
                        size: 32,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Günlük Aktivitelerini Takip Et',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Yaptığın aktiviteleri kaydet ve günlük rutinlerini oluştur',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.9),
                          fontSize: 14,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileBottomSheet extends StatefulWidget {
  const ProfileBottomSheet({super.key});

  @override
  State<ProfileBottomSheet> createState() => _ProfileBottomSheetState();
}

class _ProfileBottomSheetState extends State<ProfileBottomSheet> {
  final TextEditingController _usernameController = TextEditingController();
  bool _isEditing = false;
  bool _isLoading = true;
  String _username = '';
  String _email = '';
  Map<String, int> _activityCounts = {};

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    setState(() {
      _isLoading = true;
    });

    final userInfo = await FirebaseManager.getUserInfo();
    final counts = await FirebaseManager.getActivityCounts();

    setState(() {
      _username = userInfo['username'] ?? '';
      _email = userInfo['email'] ?? '';
      _activityCounts = counts;
      _usernameController.text = _username;
      _isLoading = false;
    });
  }

  Future<void> _saveUserData() async {
    if (_usernameController.text.trim().isNotEmpty) {
      await FirebaseManager.updateUsername(_usernameController.text.trim());
      setState(() {
        _username = _usernameController.text.trim();
        _isEditing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.5,
        expand: false,
        builder: (context, scrollController) {
          if (_isLoading) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.orange),
            );
          }

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Profil',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        if (_isEditing) {
                          _saveUserData();
                        } else {
                          setState(() {
                            _isEditing = true;
                          });
                        }
                      },
                      icon: Icon(
                        _isEditing ? Icons.check : Icons.edit,
                        color: Colors.orange,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.orange.withOpacity(0.1), Colors.orange.withOpacity(0.05)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 40,
                        backgroundColor: Colors.orange,
                        child: Text(
                          _username.isNotEmpty ? _username[0].toUpperCase() : 'U',
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_isEditing) ...[
                        TextField(
                          controller: _usernameController,
                          decoration: InputDecoration(
                            labelText: 'Kullanıcı Adı',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Colors.orange),
                            ),
                          ),
                        ),
                      ] else ...[
                        Text(
                          _username.isNotEmpty ? _username : 'Kullanıcı adı belirtilmemiş',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E293B),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _email,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[600],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Aktivite İstatistikleri',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    children: [
                      ..._activityCounts.entries.map((entry) {
                        final IconData icon = _getIconForActivity(entry.key);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.orange.withOpacity(0.1),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.orange.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  icon,
                                  color: Colors.orange,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  _formatActivityName(entry.key),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.orange,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '${entry.value}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      if (_activityCounts.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Icon(
                                Icons.analytics_outlined,
                                size: 48,
                                color: Colors.grey[400],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Henüz aktivite geçmişin yok',
                                style: TextStyle(
                                  fontSize: 16,
                                  color: Colors.grey[600],
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Aktivitelerine başla ve ilerlemeni takip et!',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey[500],
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  IconData _getIconForActivity(String activity) {
    switch (activity.toLowerCase()) {
      case 'tuvaletimi yapıyorum':
        return Icons.wc;
      case 'köpeğimi gezdiriyorum':
        return Icons.pets;
      case 'şarkı dinliyorum':
        return Icons.music_note;
      case 'kitap okuyorum':
        return Icons.menu_book;
      case 'yemek yapıyorum':
        return Icons.restaurant;
      case 'spor yapıyorum':
        return Icons.fitness_center;
      case 'kahve içiyorum':
        return Icons.coffee;
      case 'alışveriş yapıyorum':
        return Icons.shopping_bag;
      default:
        return Icons.circle;
    }
  }

  String _formatActivityName(String activity) {
    return activity.split(' ').map((word) =>
    word.isNotEmpty ? word[0].toUpperCase() + word.substring(1) : word
    ).join(' ');
  }

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }
}