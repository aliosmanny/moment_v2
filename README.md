# Moment

`Moment`, kullanıcıların günlük aktivitelerini kaydetmelerini, bu aktivitelerin istatistiklerini görüntülemelerini ve diğer kullanıcılarla sohbet etmelerini sağlayan bir Flutter mobil uygulamasıdır. Uygulama, modern bir arayüz ve kullanıcı dostu bir deneyim sunmayı hedefler.

## ✨ Temel Özellikler

- **Kullanıcı Kimlik Doğrulama**: E-posta ve şifre ile güvenli kayıt ve giriş işlemleri.
- **Aktivite Kaydı**: Ana ekranda sunulan "Yemek Yapıyorum", "Spor Yapıyorum", "Kitap Okuyorum" gibi çeşitli aktivitelerden birini seçerek anlık durumu kaydetme.
- **Profil ve İstatistikler**:
  - Kullanıcı adını güncelleme.
  - Hangi aktivitenin kaç kez yapıldığını gösteren kişisel istatistikler.
- **Gerçek Zamanlı Sohbet**:
  - Kullanıcılar arası anlık mesajlaşma.
  - Sohbet geçmişini görüntüleme.
  - Karşı tarafın çevrimiçi/çevrimdışı durumunu ve "yazıyor..." bilgisini görme.
  - Kullanıcı şikayet etme sistemi.
- **Modern Arayüz**: Akıcı animasyonlar, gradyan renk geçişleri ve özel tasarlanmış bileşenler ile zengin bir kullanıcı deneyimi.

## 🛠️ Teknik Yapı ve Kullandığı Teknolojiler

- **Platform**: [Flutter](https://flutter.dev/)
- **Backend**: [Firebase](https://firebase.google.com/)
  - **Authentication**: Kullanıcı girişi ve kaydı için.
  - **Cloud Firestore**: Kullanıcı verileri, aktivite kayıtları ve sohbet mesajları için NoSQL veritabanı.
- **Temel Paketler**:
  - `firebase_core`, `firebase_auth`, `cloud_firestore`: Firebase entegrasyonu.
  - `shared_preferences`: Basit verileri cihazda saklamak için.
  - `intl`: Tarih ve saat formatlama işlemleri için.
  - `flutter_lints`: Kod kalitesini artırmak için.

## 🗂️ Proje Yapısı

Projenin ana mantığı `lib` klasörü altında yer almaktadır.

```
lib/
├── main.dart               # Uygulamanın başlangıç noktası, route (rota) tanımları
├── splash_screen.dart      # Açılış ekranı
├── login_screen.dart       # Giriş ekranı
├── register_screen.dart    # Kayıt ekranı
├── main_screen.dart        # Ana ekran, aktivite listesi ve profil yönetimi
├── chat.dart               # İki kullanıcı arasındaki sohbet ekranı
├── chat_history.dart       # Geçmiş sohbetlerin listelendiği ekran
├── firebase_options.dart   # Firebase konfigürasyon dosyası
│
└─── ... (Aktivite sayfaları: cooking.dart, sports.dart vb.)
```

- **`main.dart`**: Uygulamanın ana başlangıç dosyasıdır. Firebase'i başlatır, tema ayarlarını yapar ve uygulama içi sayfalar (routes) için yönlendirmeleri tanımlar.
- **`*_screen.dart`**: Kullanıcının gördüğü ana sayfaları (giriş, kayıt, ana ekran) temsil eder. `main_screen.dart` içerisindeki `FirebaseManager` sınıfı, Firestore işlemlerini soyutlayarak kod tekrarını önler.
- **`chat.dart` / `chat_history.dart`**: Uygulamanın anlık mesajlaşma özelliğini yöneten dosyalardır.
- **Aktivite Dosyaları** (`cooking.dart`, `pets.dart` vb.): Her bir aktiviteye tıklandığında açılan özel sayfalardır.

## 🚀 Başlangıç

Bu projeyi yerel makinenizde çalıştırmak için aşağıdaki adımları izleyebilirsiniz.

1.  **Projeyi Klonlayın**:
    ```sh
    git clone <repository-url>
    cd moment
    ```

2.  **Flutter Paketlerini Yükleyin**:
    ```sh
    flutter pub get
    ```

3.  **Firebase Entegrasyonu**:
    - Firebase projenizi oluşturun.
    - Android ve iOS uygulamalarını projenize ekleyin.
    - `google-services.json` (Android için) ve `GoogleService-Info.plist` (iOS için) dosyalarınızı projedeki ilgili konumlara ekleyin.
    - Projenin `lib/firebase_options.dart` dosyasını kendi Firebase projenizin konfigürasyonu ile güncelleyin. Genellikle bu işlem `flutterfire configure` komutu ile otomatik olarak yapılır.

4.  **Uygulamayı Çalıştırın**:
    ```sh
    flutter run
    ```
