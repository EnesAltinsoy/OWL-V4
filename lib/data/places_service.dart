import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import '../models/place.dart';

class PlacesService {
  static const String googleApiKey = "AIzaSyD3P98B7U8QlZx0xo9R5M6arOlrekWfsxQ";
  static const String collectApiKey = "apikey 1wLm9cMFXKdcT7ijwMPUpn:7s9nDN7peErEjmIzcb9HMo";

  // --- ANA ÇAĞIRICI ---
  static Future<List<Place>> fetchNearbyPlaces(String category) async {
    String lowerCat = category.toLowerCase();
    if (lowerCat.contains("eczane")) {
      return await _fetchDutyPharmacies();
    }
    return await _fetchGooglePlaces(category);
  }

  // --- ARAMA EKRANI İÇİN GEREKLİ OLAN METOD (Hatanın Çözümü Burada) ---
  static Future<List<Place>> searchPlaces(String query) async {
    try {
      Position pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      // Google Text Search API kullanarak kullanıcının yazdığı kelimeyi arıyoruz
      String url = 'https://maps.googleapis.com/maps/api/place/textsearch/json?query=${Uri.encodeComponent(query)}&location=${pos.latitude},${pos.longitude}&radius=5000&key=$googleApiKey&language=tr';

      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List results = data['results'] ?? [];
        // Place.fromJson zaten 'id'yi içerdiği için sorunsuz çalışır
        return results.map((json) => Place.fromJson(json, "Arama Sonucu")).toList();
      }
      return [];
    } catch (e) {
      print("Arama Hatası: $e");
      return [];
    }
  }

  // --- ECZANELER (ID Hatası Düzeltildi) ---
  static Future<List<Place>> _fetchDutyPharmacies() async {
    try {
      Position pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      Map<String, String> locData = await _getCityAndDistrict(pos.latitude, pos.longitude);
      
      String dist = Uri.encodeComponent(locData['ilce']!.toLowerCase());
      String city = Uri.encodeComponent(locData['il']!.toLowerCase());

      String url = "https://api.collectapi.com/health/dutyPharmacy?il=$city";
      if (dist.isNotEmpty) url += "&ilce=$dist";
      
      final response = await http.get(Uri.parse(url), headers: {
        "authorization": collectApiKey,
        "content-type": "application/json"
      });

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List results = data['result'] ?? [];
        return results.map((json) {
          List<String> loc = json['loc'].toString().split(',');
          // 🦉 BURASI ÖNEMLİ: Yeni modelimiz id istediği için ismi id olarak atıyoruz
          return Place(
            id: json['name'] ?? DateTime.now().toString(), 
            name: json['name'] ?? 'Nöbetçi Eczane',
            category: 'Nöbetçi Eczane',
            latitude: double.parse(loc[0]),
            longitude: double.parse(loc[1]),
            isOpenNow: true, 
            address: "${json['address']}\n📍 Konum: ${locData['ilce']} / ${locData['il']}",
          );
        }).toList();
      }
      return [];
    } catch (e) {
      print("Eczane API Hatası: $e");
      return [];
    }
  }

  // --- GOOGLE MEKANLARI ---
  static Future<List<Place>> _fetchGooglePlaces(String category) async {
    try {
      Position pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      String type = '';
      String lowerCat = category.toLowerCase();
      String keyword = '';

      if (lowerCat.contains("restoran")) { type = "restaurant"; }
      else if (lowerCat.contains("tekel")) { type = "liquor_store"; keyword = "tekel"; }
      else if (lowerCat.contains("market")) { type = "convenience_store"; keyword = "market"; }
      else if (lowerCat.contains("taksi")) { type = "taxi_stand"; keyword = "taksi"; }
      else if (lowerCat.contains("hastane")) { type = "hospital"; }
      else { keyword = category.replaceAll('\n', ' '); }

      String targetUrl = 'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=${pos.latitude},${pos.longitude}&radius=5000&key=$googleApiKey&language=tr';
      if (type.isNotEmpty) targetUrl += '&type=$type';
      if (keyword.isNotEmpty) targetUrl += '&keyword=${Uri.encodeQueryComponent(keyword)}';

      final response = await http.get(Uri.parse(targetUrl));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List results = data['results'] ?? [];
        return results.map((json) => Place.fromJson(json, category)).toList();
      }
      return [];
    } catch (e) {
      print("❌ Google API Kod Hatası: $e");
      return [];
    }
  }

  static Future<Map<String, String>> _getCityAndDistrict(double lat, double lng) async {
    String il = "Kocaeli"; String ilce = "İzmit";
    try {
      final String url = "https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=$lat&longitude=$lng&localityLanguage=tr";
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['principalSubdivision'] != null) il = data['principalSubdivision'].replaceAll(" Province", "").replaceAll(" ili", "");
        if (data['locality'] != null) ilce = data['locality'].replaceAll(" District", "").replaceAll(" ilçesi", "");
      }
    } catch (e) { print("Konum Hatası: $e"); }
    return {"il": il, "ilce": ilce};
  }
}