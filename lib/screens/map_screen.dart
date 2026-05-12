import 'dart:ui' as ui; 
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../data/places_service.dart';
import '../models/place.dart';
import '../data/report_service.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late GoogleMapController _mapController;
  Set<Marker> _markers = {};
  List<Place> _currentCategoryPlaces = [];
  String _activeCategory = "";
  Position? _myPosition;

  final List<Map<String, dynamic>> _categories = [
    {'name': 'Eczane', 'icon': Icons.local_pharmacy, 'color': Colors.redAccent},
    {'name': 'Restoran', 'icon': Icons.restaurant, 'color': Colors.orange},
    {'name': 'Market', 'icon': Icons.shopping_basket, 'color': Colors.amber},
    {'name': 'Hastane', 'icon': Icons.local_hospital, 'color': Colors.blue},
    {'name': 'Taksi', 'icon': Icons.local_taxi, 'color': Colors.orangeAccent},
  ];

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  // 🦉 EMOJİYİ İŞARETÇİYE DÖNÜŞTÜREN SİHİRLİ FONKSİYON (Küçültüldü)
  Future<BitmapDescriptor> _getMarkerIconFromEmoji(String emoji) async {
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);
    const double size = 80.0; // 🦉 Boyut küçültüldü

    TextPainter painter = TextPainter(textDirection: TextDirection.ltr);
    painter.text = TextSpan(
      text: emoji,
      style: const TextStyle(fontSize: 60), // 🦉 Emoji boyutu ayarlandı
    );
    
    painter.layout();
    painter.paint(canvas, const Offset(0, 0));

    final img = await pictureRecorder.endRecording().toImage(size.toInt(), size.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    
    return BitmapDescriptor.fromBytes(data!.buffer.asUint8List());
  }

  Future<void> _initLocation() async {
    try {
      var pos = await _getCurrentLocation();
      setState(() {
        _myPosition = pos;
        _refreshMarkers();
      });
    } catch (e) {
      debugPrint("Konum hatası: $e");
    }
  }

  Future<Position> _getCurrentLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return Future.error('Konum servisi kapalı.');
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return Future.error('İzin reddedildi.');
    }
    return await Geolocator.getCurrentPosition();
  }

  void _refreshMarkers() {
    Set<Marker> newMarkers = {};

    if (_myPosition != null) {
      newMarkers.add(
        Marker(
          markerId: const MarkerId('my_location'),
          position: LatLng(_myPosition!.latitude, _myPosition!.longitude),
          infoWindow: const InfoWindow(title: 'Buradasın 🦉'),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          zIndex: 999,
        ),
      );
    }

    for (var place in _currentCategoryPlaces) {
      newMarkers.add(
        Marker(
          markerId: MarkerId(place.id),
          position: LatLng(place.latitude, place.longitude),
          infoWindow: InfoWindow(title: place.name, snippet: place.isOpenNow ? "Açık" : "Kapalı"),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        ),
      );
    }

    _listenAndAddMapReports(newMarkers);
  }

  void _listenAndAddMapReports(Set<Marker> markersToUpdate) {
    ReportService.getMapReports().listen((snapshot) async {
      // 🦉 Zaman kontrolü UTC üzerinden (Persistence hatasını çözer)
      DateTime now = DateTime.now().toUtc(); 
      Set<Marker> liveMarkers = Set.from(markersToUpdate);

      for (var doc in snapshot.docs) {
        var data = doc.data() as Map<String, dynamic>;
        DateTime expireTime = DateTime.parse(data['expiresAt']).toUtc();
        int votes = data['votes'] ?? 0;

        if (expireTime.isAfter(now)) {
          bool isPolice = data['type'] == 'Polis';
          String emojiString = isPolice ? "👮" : "📸";
          BitmapDescriptor emojiIcon = await _getMarkerIconFromEmoji(emojiString);
          
          liveMarkers.add(
            Marker(
              markerId: MarkerId(doc.id),
              position: LatLng(data['latitude'], data['longitude']),
              icon: emojiIcon,
              // 🦉 TIKLAMA ÖZELLİĞİ: Direkt iğneye basınca dialog açılır
              onTap: () => _showUpvoteDialog(doc.id), 
              infoWindow: InfoWindow(
                title: isPolice ? "👮 Polis Çevirmesi" : "📸 Radar Var",
                snippet: "Doğrulama: $votes | Kaldırılma: ${expireTime.toLocal().hour}:${expireTime.toLocal().minute}",
              ),
            ),
          );
        }
      }
      if (mounted) setState(() { _markers = liveMarkers; });
    });
  }

  void _showUpvoteDialog(String reportId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text("İhbarı Doğrula 🦉", style: TextStyle(color: Colors.white)),
        content: const Text("Bu bilginin doğruluğunu onaylıyor musun?", style: TextStyle(color: Colors.grey)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Hayır")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            onPressed: () async {
              await ReportService.upvoteMapReport(reportId);
              if (!context.mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Teşekkürler, ihbar doğrulandı!")));
            },
            child: const Text("Evet, Doğru"),
          ),
        ],
      ),
    );
  }

  Future<void> _fetchCategoryMarkers(String category) async {
    setState(() { _activeCategory = category; });
    try {
      final places = await PlacesService.fetchNearbyPlaces(category);
      setState(() {
        _currentCategoryPlaces = places;
        _refreshMarkers();
      });
    } catch (e) {
      debugPrint("Hata: $e");
    }
  }

  void _showReportDialog(LatLng pos) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text("Haritaya Ekle 📢", style: TextStyle(color: Colors.white)),
        content: const Text("Bu noktada ne var?", style: TextStyle(color: Colors.grey)),
        actions: [
          TextButton(
            onPressed: () async {
              await ReportService.addMapReport(pos.latitude, pos.longitude, "Polis");
              if (!context.mounted) return;
              Navigator.pop(context);
            },
            child: const Text("👮 Polis", style: TextStyle(color: Colors.blueAccent)),
          ),
          TextButton(
            onPressed: () async {
              await ReportService.addMapReport(pos.latitude, pos.longitude, "Radar");
              if (!context.mounted) return;
              Navigator.pop(context);
            },
            child: const Text("📸 Radar", style: TextStyle(color: Colors.yellowAccent)),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("İptal")),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: const CameraPosition(target: LatLng(40.8248, 29.3735), zoom: 14.0),
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          markers: _markers,
          onLongPress: (LatLng pos) => _showReportDialog(pos),
          onMapCreated: (GoogleMapController controller) {
            _mapController = controller;
            if (_myPosition != null) {
              _mapController.animateCamera(CameraUpdate.newLatLngZoom(
                LatLng(_myPosition!.latitude, _myPosition!.longitude), 15.0));
            }
          },
        ),
        Positioned(
          top: 50, left: 10, right: 10,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _categories.map((cat) {
                bool isSelected = _activeCategory == cat['name'];
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: FilterChip(
                    label: Text(cat['name']),
                    selected: isSelected,
                    onSelected: (val) => _fetchCategoryMarkers(cat['name']),
                    backgroundColor: const Color(0xFF1E1E1E),
                    selectedColor: cat['color'],
                    checkmarkColor: Colors.black,
                    labelStyle: TextStyle(color: isSelected ? Colors.black : Colors.white, fontWeight: FontWeight.bold),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        Positioned(
          bottom: 16, right: 16,
          child: FloatingActionButton(
            backgroundColor: const Color(0xFF1E1E1E),
            child: const Icon(Icons.my_location, color: Colors.orangeAccent),
            onPressed: () {
              if (_myPosition != null) {
                _mapController.animateCamera(CameraUpdate.newLatLng(LatLng(_myPosition!.latitude, _myPosition!.longitude)));
              }
            },
          ),
        ),
      ],
    );
  }
}