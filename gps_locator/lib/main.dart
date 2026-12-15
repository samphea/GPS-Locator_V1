import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GPS Locator Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const GpsMapPage(),
    );
  }
}

class GpsMapPage extends StatefulWidget {
  const GpsMapPage({super.key});

  @override
  State<GpsMapPage> createState() => _GpsMapPageState();
}

class _GpsMapPageState extends State<GpsMapPage> {
  static const String _storageKey = 'saved_gps_points';

  final MapController _mapController = MapController();
  final ImagePicker _imagePicker = ImagePicker();
  StreamSubscription<Position>? _positionStreamSub;

  Position? _currentPosition;
  String _statusMessage = 'ចុចប៊ូតុងខាងក្រោម ដើម្បីចាប់យកទីតាំង GPS';
  bool _isLoading = false;
  bool _isSatellite = false;
  bool _showPolyline = true;
  bool _isTracking = false;

  LatLng _currentLatLng = const LatLng(11.5564, 104.9282);
  List<Map<String, dynamic>> _savedPoints = [];
  final List<Map<String, dynamic>> _trackPoints = []; // ចំណុចសម្រាប់ Real-time Tracking

  @override
  void initState() {
    super.initState();
    _loadSavedPoints();
  }

  @override
  void dispose() {
    _positionStreamSub?.cancel();
    super.dispose();
  }

  // គណនាប្រវែងសរុបជាម៉ែត្រពីបញ្ជីចំណុច
  double _calculateDistanceMeters(List<Map<String, dynamic>> points) {
    if (points.length < 2) return 0.0;
    double totalMeters = 0.0;

    for (int i = 0; i < points.length - 1; i++) {
      final p1 = points[i];
      final p2 = points[i + 1];
      totalMeters += Geolocator.distanceBetween(
        (p1['lat'] as num).toDouble(),
        (p1['lng'] as num).toDouble(),
        (p2['lat'] as num).toDouble(),
        (p2['lng'] as num).toDouble(),
      );
    }
    return totalMeters;
  }

  Map<String, double> _latLngToUtm48N(double lat, double lng) {
    const double a = 6378137.0;
    const double f = 1 / 298.257223563;
    const double k0 = 0.9996;
    const double lonOrigin = 105.0;

    final double e2 = f * (2 - f);
    final double ep2 = e2 / (1 - e2);

    final double phi = lat * math.pi / 180.0;
    final double lam = lng * math.pi / 180.0;
    final double lam0 = lonOrigin * math.pi / 180.0;

    final double sinPhi = math.sin(phi);
    final double cosPhi = math.cos(phi);
    final double tanPhi = math.tan(phi);

    final double n = a / math.sqrt(1 - e2 * sinPhi * sinPhi);
    final double t = tanPhi * tanPhi;
    final double c = ep2 * cosPhi * cosPhi;
    final double aTerm = cosPhi * (lam - lam0);

    final double m = a *
        ((1 - e2 / 4 - 3 * e2 * e2 / 64 - 5 * e2 * e2 * e2 / 256) * phi -
            (3 * e2 / 8 + 3 * e2 * e2 / 32 + 45 * e2 * e2 * e2 / 1024) *
                math.sin(2 * phi) +
            (15 * e2 * e2 / 256 + 45 * e2 * e2 * e2 / 1024) *
                math.sin(4 * phi) -
            (35 * e2 * e2 * e2 / 3072) * math.sin(6 * phi));

    final double easting = k0 *
            n *
            (aTerm +
                (1 - t + c) * math.pow(aTerm, 3) / 6 +
                (5 - 18 * t + t * t + 72 * c - 58 * ep2) *
                    math.pow(aTerm, 5) /
                    120) +
        500000.0;

    final double northing = k0 *
        (m +
            n *
                tanPhi *
                (aTerm * aTerm / 2 +
                    (5 - t + 9 * c + 4 * c * c) * math.pow(aTerm, 4) / 24 +
                    (61 - 58 * t + t * t + 600 * c - 330 * ep2) *
                        math.pow(aTerm, 6) /
                        720));

    return {'easting': easting, 'northing': northing};
  }

  Future<void> _loadSavedPoints() async {
    final prefs = await SharedPreferences.getInstance();
    final String? jsonString = prefs.getString(_storageKey);
    if (jsonString != null) {
      final List<dynamic> decoded = jsonDecode(jsonString);
      setState(() {
        _savedPoints = decoded
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      });
    }
  }

  Future<void> _persistPoints() async {
    final prefs = await SharedPreferences.getInstance();
    final String jsonString = jsonEncode(_savedPoints);
    await prefs.setString(_storageKey, jsonString);
  }

  // ពិនិត្យ និងស្នើសុំសិទ្ធិ GPS
  Future<bool> _ensureLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(() {
        _statusMessage = 'សូមបើក Location (GPS) នៅលើទូរស័ព្ទរបស់អ្នកជាមុនសិន។';
      });
      return false;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        setState(() {
          _statusMessage = 'ការស្នើសុំសិទ្ធិ GPS ត្រូវបានបដិសេធ។';
        });
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      setState(() {
        _statusMessage = 'សិទ្ធិ GPS ត្រូវបានបិទជាអចិន្ត្រៃយ៍។ សូមចូលទៅបើកក្នុង Settings។';
      });
      return false;
    }
    return true;
  }

  void _updatePositionUI(Position position, {bool moveMap = true}) {
    final newLatLng = LatLng(position.latitude, position.longitude);
    final utm = _latLngToUtm48N(position.latitude, position.longitude);

    setState(() {
      _currentPosition = position;
      _currentLatLng = newLatLng;
      _statusMessage =
          'WGS84: ${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)} (±${position.accuracy.toStringAsFixed(1)}m)\n'
          'UTM 48N: E ${utm['easting']!.toStringAsFixed(2)} m, N ${utm['northing']!.toStringAsFixed(2)} m';
    });

    if (moveMap) {
      _mapController.move(newLatLng, 17.0);
    }
  }

  Future<void> _getCurrentLocation() async {
    setState(() {
      _isLoading = true;
      _statusMessage = 'កំពុងស្វែងរកសញ្ញា GPS...';
    });

    try {
      if (!await _ensureLocationPermission()) {
        setState(() => _isLoading = false);
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      _updatePositionUI(position, moveMap: true);
    } catch (e) {
      setState(() {
        _statusMessage = 'មានបញ្ហា៖ $e';
      });
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // បើក ឬបិទមុខងារតាមដាន GPS បន្តផ្ទាល់ (Real-time Tracking)
  Future<void> _toggleTracking() async {
    if (_isTracking) {
      await _positionStreamSub?.cancel();
      _positionStreamSub = null;
      setState(() {
        _isTracking = false;
      });
      return;
    }

    if (!await _ensureLocationPermission()) return;

    setState(() {
      _isTracking = true;
      _statusMessage = 'កំពុងតាមដាន GPS ជាប់ជានិច្ច...';
    });

    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 3, // កត់ត្រាចំណុចថ្មីរៀងរាល់ពេលផ្លាស់ទីយ៉ាងតិច ៣ ម៉ែត្រ
    );

    _positionStreamSub = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).listen(
      (Position position) {
        _updatePositionUI(position, moveMap: true);
        setState(() {
          _trackPoints.add({
            'lat': position.latitude,
            'lng': position.longitude,
            'alt': position.altitude,
            'time': DateTime.now().toIso8601String(),
          });
        });
      },
      onError: (e) {
        setState(() {
          _statusMessage = 'បញ្ហា Tracking៖ $e';
          _isTracking = false;
        });
      },
    );
  }

  void _clearTrack() {
    setState(() {
      _trackPoints.clear();
    });
  }

  Future<String?> _savePhotoPermanently(XFile tempPhoto) async {
    final appDir = await getApplicationDocumentsDirectory();
    final fileName = 'gps_photo_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final savedFile = await File(tempPhoto.path).copy('${appDir.path}/$fileName');
    return savedFile.path;
  }

  void _showPhotoPreview(String photoPath, String title) {
    final file = File(photoPath);
    if (!file.existsSync()) return;

    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: Text(title, style: const TextStyle(fontSize: 16)),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            InteractiveViewer(
              child: Image.file(file, fit: BoxFit.contain),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showSavePointDialog() async {
    if (_currentPosition == null) return;

    final defaultName = 'Point_${_savedPoints.length + 1}';
    final nameController = TextEditingController(text: defaultName);
    final noteController = TextEditingController();
    final utm = _latLngToUtm48N(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );

    XFile? capturedPhoto;

    final bool? shouldSave = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('រក្សាទុកចំណុចទីតាំង'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Lat: ${_currentPosition!.latitude.toStringAsFixed(6)}, Lng: ${_currentPosition!.longitude.toStringAsFixed(6)}\n'
                      'UTM 48N: E ${utm['easting']!.toStringAsFixed(2)}, N ${utm['northing']!.toStringAsFixed(2)}',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'ឈ្មោះចំណុច (Point Name)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'កំណត់ចំណាំ (Note)',
                        hintText: 'ឧ. ទីតាំងវ៉ាន់, តំណបំពង់, ឬលក្ខណៈទីតាំង...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final photo = await _imagePicker.pickImage(
                          source: ImageSource.camera,
                          imageQuality: 75,
                        );
                        if (photo != null) {
                          setDialogState(() {
                            capturedPhoto = photo;
                          });
                        }
                      },
                      icon: const Icon(Icons.camera_alt),
                      label: Text(
                        capturedPhoto == null ? 'ថតរូបភាពទីតាំង' : 'ថតរូបភាពម្តងទៀត',
                      ),
                    ),
                    if (capturedPhoto != null) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(capturedPhoto!.path),
                          height: 140,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('បោះបង់'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('រក្សាទុក'),
                ),
              ],
            );
          },
        );
      },
    );

    if (shouldSave == true) {
      final pointName = nameController.text.trim().isEmpty
          ? defaultName
          : nameController.text.trim();
      final pointNote = noteController.text.trim();

      String? permanentPhotoPath;
      if (capturedPhoto != null) {
        permanentPhotoPath = await _savePhotoPermanently(capturedPhoto!);
      }

      setState(() {
        _savedPoints.insert(0, {
          'name': pointName,
          'note': pointNote,
          'lat': _currentPosition!.latitude,
          'lng': _currentPosition!.longitude,
          'utm_e': utm['easting'],
          'utm_n': utm['northing'],
          'alt': _currentPosition!.altitude,
          'acc': _currentPosition!.accuracy,
          'photo_path': permanentPhotoPath,
          'time': DateTime.now().toIso8601String(),
        });
      });
      await _persistPoints();
    }

    nameController.dispose();
    noteController.dispose();
  }

  Future<void> _deletePoint(int index) async {
    final photoPath = _savedPoints[index]['photo_path'] as String?;
    if (photoPath != null && File(photoPath).existsSync()) {
      await File(photoPath).delete();
    }
    setState(() {
      _savedPoints.removeAt(index);
    });
    await _persistPoints();
  }

  Future<void> _clearAllPoints() async {
    for (final point in _savedPoints) {
      final photoPath = point['photo_path'] as String?;
      if (photoPath != null && File(photoPath).existsSync()) {
        await File(photoPath).delete();
      }
    }
    setState(() {
      _savedPoints.clear();
    });
    await _persistPoints();
  }

  String _escapeCsv(String value) => '"${value.replaceAll('"', '""')}"';
  String _escapeXml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  String _buildCsvContent(List<Map<String, dynamic>> orderedPoints) {
    final buffer = StringBuffer();
    buffer.writeln(
      'Name,Note,Latitude,Longitude,UTM48N_Easting,UTM48N_Northing,Altitude_m,Accuracy_m,Photo_File,Timestamp',
    );
    for (final p in orderedPoints) {
      final lat = (p['lat'] as num).toDouble();
      final lng = (p['lng'] as num).toDouble();
      final utm = _latLngToUtm48N(lat, lng);
      final easting = (p['utm_e'] as num?)?.toDouble() ?? utm['easting']!;
      final northing = (p['utm_n'] as num?)?.toDouble() ?? utm['northing']!;
      final name = _escapeCsv((p['name'] ?? '').toString());
      final note = _escapeCsv((p['note'] ?? '').toString());
      final photoPath = p['photo_path'] as String?;
      final photoName = photoPath != null ? 'photos/${photoPath.split('/').last}' : '';

      buffer.writeln(
        '$name,$note,$lat,$lng,${easting.toStringAsFixed(2)},${northing.toStringAsFixed(2)},${(p['alt'] as num).toStringAsFixed(2)},${(p['acc'] as num).toStringAsFixed(2)},$photoName,${p['time']}',
      );
    }
    return buffer.toString();
  }

  String _buildKmlContent(List<Map<String, dynamic>> orderedPoints) {
    final savedDistance = _calculateDistanceMeters(orderedPoints);
    final trackDistance = _calculateDistanceMeters(_trackPoints);

    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<kml xmlns="http://www.opengis.net/kml/2.2">');
    buffer.writeln('<Document>');
    buffer.writeln('  <name>GPS Survey Points &amp; Tracks</name>');

    for (final p in orderedPoints) {
      final name = _escapeXml((p['name'] ?? '').toString());
      final note = _escapeXml((p['note'] ?? '').toString());
      final desc = note.isNotEmpty
          ? '$note | Accuracy: ±${(p['acc'] as num).toStringAsFixed(1)}m | Time: ${p['time']}'
          : 'Accuracy: ±${(p['acc'] as num).toStringAsFixed(1)}m | Time: ${p['time']}';

      buffer.writeln('  <Placemark>');
      buffer.writeln('    <name>$name</name>');
      buffer.writeln('    <description>$desc</description>');
      buffer.writeln('    <Point>');
      buffer.writeln(
        '      <coordinates>${p['lng']},${p['lat']},${(p['alt'] as num).toStringAsFixed(2)}</coordinates>',
      );
      buffer.writeln('    </Point>');
      buffer.writeln('  </Placemark>');
    }

    if (orderedPoints.length >= 2) {
      buffer.writeln('  <Placemark>');
      buffer.writeln('    <name>Survey Line (${savedDistance.toStringAsFixed(1)} m)</name>');
      buffer.writeln('    <Style><LineStyle><color>ff0088ff</color><width>3</width></LineStyle></Style>');
      buffer.writeln('    <LineString>');
      buffer.writeln('      <tessellate>1</tessellate>');
      buffer.writeln('      <coordinates>');
      for (final p in orderedPoints) {
        buffer.writeln(
          '        ${p['lng']},${p['lat']},${(p['alt'] as num).toStringAsFixed(2)}',
        );
      }
      buffer.writeln('      </coordinates>');
      buffer.writeln('    </LineString>');
      buffer.writeln('  </Placemark>');
    }

    // បន្ថែមខ្សែផ្លូវ Real-time Tracking ទៅក្នុង KML
    if (_trackPoints.length >= 2) {
      buffer.writeln('  <Placemark>');
      buffer.writeln('    <name>Real-time Track (${trackDistance.toStringAsFixed(1)} m)</name>');
      buffer.writeln('    <Style><LineStyle><color>ff00cc44</color><width>4</width></LineStyle></Style>');
      buffer.writeln('    <LineString>');
      buffer.writeln('      <tessellate>1</tessellate>');
      buffer.writeln('      <coordinates>');
      for (final p in _trackPoints) {
        buffer.writeln(
          '        ${p['lng']},${p['lat']},${(p['alt'] as num).toStringAsFixed(2)}',
        );
      }
      buffer.writeln('      </coordinates>');
      buffer.writeln('    </LineString>');
      buffer.writeln('  </Placemark>');
    }

    buffer.writeln('</Document>');
    buffer.writeln('</kml>');
    return buffer.toString();
  }

  Future<void> _exportPoints(String format) async {
    if (_savedPoints.isEmpty && _trackPoints.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('មិនទាន់មានទិន្នន័យ GPS សម្រាប់ Export ទេ!')),
      );
      return;
    }

    try {
      final directory = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final orderedPoints = _savedPoints.reversed.toList();
      late File outputFile;

      if (format == 'csv') {
        outputFile = File('${directory.path}/gps_points_$timestamp.csv');
        await outputFile.writeAsString(_buildCsvContent(orderedPoints));
      } else if (format == 'kml') {
        outputFile = File('${directory.path}/gps_points_$timestamp.kml');
        await outputFile.writeAsString(_buildKmlContent(orderedPoints));
      } else if (format == 'zip') {
        final archive = Archive();

        final csvBytes = utf8.encode(_buildCsvContent(orderedPoints));
        archive.addFile(ArchiveFile('gps_points.csv', csvBytes.length, csvBytes));

        final kmlBytes = utf8.encode(_buildKmlContent(orderedPoints));
        archive.addFile(ArchiveFile('gps_points.kml', kmlBytes.length, kmlBytes));

        for (final p in orderedPoints) {
          final photoPath = p['photo_path'] as String?;
          if (photoPath != null) {
            final photoFile = File(photoPath);
            if (photoFile.existsSync()) {
              final bytes = await photoFile.readAsBytes();
              final fileName = photoPath.split('/').last;
              archive.addFile(ArchiveFile('photos/$fileName', bytes.length, bytes));
            }
          }
        }

        final zipBytes = ZipEncoder().encode(archive);
        if (zipBytes == null) {
          throw Exception('មិនអាចបង្កើត File ZIP បានទេ');
        }
        outputFile = File('${directory.path}/gps_survey_$timestamp.zip');
        await outputFile.writeAsBytes(zipBytes);
      }

      await Share.shareXFiles(
        [XFile(outputFile.path)],
        text: format == 'zip'
            ? 'កញ្ចប់ទិន្នន័យ GPS (CSV, KML, Track និងរូបភាព)'
            : 'ទិន្នន័យចំណុចទីតាំង GPS (${format.toUpperCase()})',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('មានបញ្ហាក្នុងការ Export៖ $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final orderedPoints = _savedPoints.reversed.toList();
    final List<LatLng> savedPolyline = orderedPoints
        .map(
          (p) => LatLng(
            (p['lat'] as num).toDouble(),
            (p['lng'] as num).toDouble(),
          ),
        )
        .toList();

    final List<LatLng> trackPolyline = _trackPoints
        .map(
          (p) => LatLng(
            (p['lat'] as num).toDouble(),
            (p['lng'] as num).toDouble(),
          ),
        )
        .toList();

    final double savedDistanceMeters = _calculateDistanceMeters(orderedPoints);
    final double trackDistanceMeters = _calculateDistanceMeters(_trackPoints);

    final List<Marker> markers = [
      if (_currentPosition != null)
        Marker(
          point: _currentLatLng,
          width: 40,
          height: 40,
          child: Icon(
            Icons.my_location,
            color: _isTracking ? Colors.green : Colors.blue,
            size: 32,
          ),
        ),
      ..._savedPoints.map(
        (point) => Marker(
          point: LatLng(
            (point['lat'] as num).toDouble(),
            (point['lng'] as num).toDouble(),
          ),
          width: 40,
          height: 40,
          child: const Icon(Icons.location_on, color: Colors.red, size: 36),
        ),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('GPS ផែនទី និង Tracking'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              if (value == 'clear_points') {
                _clearAllPoints();
              } else if (value == 'clear_track') {
                _clearTrack();
              } else {
                _exportPoints(value);
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'zip',
                child: Row(
                  children: [
                    Icon(Icons.folder_zip, size: 20, color: Colors.blue),
                    SizedBox(width: 8),
                    Text(
                      'Export ជា ZIP (CSV + KML + រូបភាព)',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'csv',
                child: Row(
                  children: [
                    Icon(Icons.table_chart, size: 20),
                    SizedBox(width: 8),
                    Text('Export តែ CSV (មានទាំង UTM)'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'kml',
                child: Row(
                  children: [
                    Icon(Icons.public, size: 20),
                    SizedBox(width: 8),
                    Text('Export តែ KML (ចំណុច + ខ្សែផ្លូវ)'),
                  ],
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'clear_track',
                child: Row(
                  children: [
                    Icon(Icons.route, size: 20, color: Colors.orange),
                    SizedBox(width: 8),
                    Text('លុបខ្សែផ្លូវ Tracking'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'clear_points',
                child: Row(
                  children: [
                    Icon(Icons.delete_forever, size: 20, color: Colors.red),
                    SizedBox(width: 8),
                    Text('លុបចំណុចទាំងអស់', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _currentLatLng,
                    initialZoom: 13.0,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: _isSatellite
                          ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                          : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.gps_locator',
                    ),
                    // ខ្សែផ្លូវ Real-time Tracking (ពណ៌បៃតង)
                    if (trackPolyline.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: trackPolyline,
                            strokeWidth: 4.5,
                            color: Colors.green,
                          ),
                        ],
                      ),
                    // ខ្សែបន្ទាត់ភ្ជាប់ចំណុចដែលបានរក្សាទុក (ពណ៌ទឹកក្រូច)
                    if (_showPolyline && savedPolyline.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: savedPolyline,
                            strokeWidth: 3.5,
                            color: Colors.orange,
                          ),
                        ],
                      ),
                    MarkerLayer(markers: markers),
                  ],
                ),
                // ផ្ទាំងបង្ហាញប្រវែងសរុប (ទាំងចំណុច និង Tracking)
                if (_savedPoints.length >= 2 || _trackPoints.length >= 2)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_trackPoints.length >= 2)
                            Text(
                              'ផ្លូវ Tracking៖ ${trackDistanceMeters.toStringAsFixed(1)} m (${_trackPoints.length} ចំណុច)',
                              style: const TextStyle(
                                color: Colors.lightGreenAccent,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          if (_savedPoints.length >= 2)
                            Text(
                              'ខ្សែចំណុច៖ ${savedDistanceMeters.toStringAsFixed(1)} m',
                              style: const TextStyle(
                                color: Colors.orangeAccent,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                // ប៊ូតុងបញ្ជាលើផែនទី៖ Satellite, Polyline និង Start/Stop Tracking
                Positioned(
                  top: 12,
                  right: 12,
                  child: Column(
                    children: [
                      FloatingActionButton.small(
                        heroTag: 'toggle_tracking',
                        backgroundColor: _isTracking ? Colors.red : Colors.green,
                        foregroundColor: Colors.white,
                        tooltip: _isTracking ? 'ផ្អាក Tracking' : 'ចាប់ផ្តើម Tracking',
                        onPressed: _toggleTracking,
                        child: Icon(_isTracking ? Icons.stop : Icons.play_arrow),
                      ),
                      const SizedBox(height: 8),
                      FloatingActionButton.small(
                        heroTag: 'toggle_map_layer',
                        tooltip: _isSatellite ? 'ប្តូរទៅ OpenStreetMap' : 'ប្តូរទៅ Satellite',
                        onPressed: () {
                          setState(() {
                            _isSatellite = !_isSatellite;
                          });
                        },
                        child: Icon(_isSatellite ? Icons.map : Icons.satellite_alt),
                      ),
                      const SizedBox(height: 8),
                      FloatingActionButton.small(
                        heroTag: 'toggle_polyline',
                        backgroundColor: _showPolyline ? Colors.orange.shade100 : null,
                        tooltip: _showPolyline ? 'លាក់ខ្សែបន្ទាត់' : 'បង្ហាញខ្សែបន្ទាត់',
                        onPressed: () {
                          setState(() {
                            _showPolyline = !_showPolyline;
                          });
                        },
                        child: Icon(
                          Icons.timeline,
                          color: _showPolyline ? Colors.deepOrange : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12.0),
            color: Colors.grey.shade100,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _statusMessage,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isLoading ? null : _getCurrentLocation,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.my_location),
                        label: const Text('ចាប់យកទីតាំង'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: _currentPosition == null ? null : _showSavePointDialog,
                      icon: const Icon(Icons.add_a_photo),
                      label: const Text('រក្សាទុក'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: _savedPoints.isEmpty
                ? const Center(child: Text('មិនទាន់មានទីតាំងដែលបានរក្សាទុកទេ'))
                : ListView.builder(
                    itemCount: _savedPoints.length,
                    itemBuilder: (context, index) {
                      final point = _savedPoints[index];
                      final lat = (point['lat'] as num).toDouble();
                      final lng = (point['lng'] as num).toDouble();
                      final acc = (point['acc'] as num).toDouble();
                      final note = (point['note'] ?? '').toString();
                      final photoPath = point['photo_path'] as String?;
                      final hasPhoto = photoPath != null && File(photoPath).existsSync();
                      final utm = _latLngToUtm48N(lat, lng);
                      final easting = (point['utm_e'] as num?)?.toDouble() ?? utm['easting']!;
                      final northing = (point['utm_n'] as num?)?.toDouble() ?? utm['northing']!;

                      return ListTile(
                        dense: true,
                        leading: hasPhoto
                            ? GestureDetector(
                                onTap: () => _showPhotoPreview(photoPath, point['name']),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Image.file(
                                    File(photoPath),
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              )
                            : const Icon(Icons.location_on, color: Colors.red, size: 32),
                        title: Text(
                          '${point['name']} (E: ${easting.toStringAsFixed(1)}, N: ${northing.toStringAsFixed(1)})',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        subtitle: Text(
                          note.isNotEmpty
                              ? '$note\nLat/Lng: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)} (±${acc.toStringAsFixed(1)}m)'
                              : 'Lat/Lng: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)} (±${acc.toStringAsFixed(1)}m)',
                        ),
                        isThreeLine: note.isNotEmpty,
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () => _deletePoint(index),
                        ),
                        onTap: () {
                          _mapController.move(LatLng(lat, lng), 18.0);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
