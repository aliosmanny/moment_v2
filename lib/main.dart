import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/date_symbol_data_local.dart';

// Ekranlar
import 'cooking.dart';
import 'splash_screen.dart';
import 'login_screen.dart';
import 'register_screen.dart';
import 'main_screen.dart';
import 'wc.dart';
import 'pets.dart';
import 'music.dart';
import 'book.dart';
import 'sports.dart';
import 'coffee.dart';
import 'shopping.dart';
import 'chat_history.dart'; // Sohbet geçmişi
import 'chat.dart';         // Chat sayfası

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  // Türkçe tarih/saat formatlaması için locale verilerini yükle
  await initializeDateFormatting('tr_TR', null);
  runApp(const MomentApp());
}

class MomentApp extends StatelessWidget {
  const MomentApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Moment',
      theme: ThemeData(
        primarySwatch: Colors.deepOrange,
      ),
      debugShowCheckedModeBanner: false,
      initialRoute: '/',
      routes: {
        '/': (context) => SplashScreen(),
        '/login': (context) =>  LoginScreen(),
        '/register': (context) =>  RegisterScreen(),
        '/main': (context) =>  MainScreen(),
        '/wc': (context) =>  WCPage(),
        '/pets': (context) =>  PetsPage(),
        '/music': (context) =>  MusicPage(),
        '/book': (context) =>  BookPage(),
        '/cooking': (context) =>  CookingPage(),
        '/sports': (context) =>  SportsPage(),
        '/coffee': (context) =>  CoffeePage(),
        '/shopping': (context) =>  ShoppingPage(),
        // Chat
        '/chat_history': (context) {
          // currentUserId parametresini geçmek için ModalRoute argümanı kullanılabilir
          final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;
          final currentUserId = args?['currentUserId'] as String? ?? FirebaseAuth.instance.currentUser!.uid;
          return ChatHistoryPage(currentUserId: currentUserId);
        },
        '/chat': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
          return ChatPage(
            currentUserId: args['currentUserId'],
            otherUserId: args['otherUserId'],
          );
        },
      },
    );
  }
}
