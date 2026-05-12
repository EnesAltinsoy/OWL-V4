class Place {
  final String id; // 🦉 BENZERSİZ KİMLİK EKLENDİ
  final String name;
  final String category;
  final double latitude;
  final double longitude;
  final bool isOpenNow;
  final String address;
  final String? liveStatus; 

  Place({
    required this.id, // 🦉 BURAYA DA EKLENDİ
    required this.name,
    required this.category,
    required this.latitude,
    required this.longitude,
    required this.isOpenNow,
    required this.address,
    this.liveStatus, 
  });

  factory Place.fromJson(Map<String, dynamic> json, String category) {
    final geometry = json['geometry'] != null ? json['geometry']['location'] : null;
    
    return Place(
      // 🦉 Google API'den gelen 'place_id' değerini alıyoruz
      id: json['place_id'] ?? json['name'] ?? '', 
      name: json['name'] ?? 'Bilinmeyen Mekan',
      category: category,
      latitude: geometry != null ? geometry['lat'].toDouble() : 0.0,
      longitude: geometry != null ? geometry['lng'].toDouble() : 0.0,
      isOpenNow: json['opening_hours'] != null 
          ? (json['opening_hours']['open_now'] ?? false) 
          : false,
      address: json['vicinity'] ?? json['formatted_address'] ?? 'Adres bulunamadı',
      liveStatus: json['liveStatus'], 
    );
  }
}