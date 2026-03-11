import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geolocator_android/geolocator_android.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:vibration/vibration.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GeoAlarmApp());
}

class GeoAlarmApp extends StatelessWidget {
  const GeoAlarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Geo Alarm',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Inter',
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF7C79E5)),
        useMaterial3: true,
      ),
      home: const AuthWrapper(),
    );
  }
}

// =========== AUTHENTICATION WRAPPER ===========
class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool? _isLoggedIn;

  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _isLoggedIn = prefs.getBool('is_logged_in') ?? false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoggedIn == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return _isLoggedIn! ? const HomeScreen() : const LoginScreen();
  }
}

// =========== AUTH SERVICE ===========
class AuthService {
  static const String _userKey = 'user_data';
  static const String _sessionKey = 'is_logged_in';

  static Future<bool> signup(String username, String password) async {
    final prefs = await SharedPreferences.getInstance();
    final usersJson = prefs.getString(_userKey) ?? '{}';
    final Map<String, dynamic> users = json.decode(usersJson);

    if (users.containsKey(username)) return false;

    users[username] = password;
    await prefs.setString(_userKey, json.encode(users));
    await prefs.setBool(_sessionKey, true);
    await prefs.setString('current_user', username);
    return true;
  }

  static Future<bool> login(String username, String password) async {
    final prefs = await SharedPreferences.getInstance();
    final usersJson = prefs.getString(_userKey) ?? '{}';
    final Map<String, dynamic> users = json.decode(usersJson);

    if (users.containsKey(username) && users[username] == password) {
      await prefs.setBool(_sessionKey, true);
      await prefs.setString('current_user', username);
      return true;
    }
    return false;
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sessionKey, false);
    await prefs.remove('current_user');
  }

  static Future<String?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('current_user');
  }
}

// =========== HISTORY SERVICE ===========
class HistoryService {
  static Future<void> saveTrigger(
      String username, String locationName, double lat, double lng) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'history_$username';
    final historyJson = prefs.getString(key) ?? '[]';
    final List<dynamic> history = json.decode(historyJson);

    final entry = {
      'name': locationName,
      'lat': lat,
      'lng': lng,
      'time': DateTime.now().toIso8601String(),
    };

    history.insert(0, entry);
    // Keep last 50 entries
    if (history.length > 50) history.removeLast();

    await prefs.setString(key, json.encode(history));
  }

  static Future<List<dynamic>> getHistory(String username) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'history_$username';
    final historyJson = prefs.getString(key) ?? '[]';
    return json.decode(historyJson);
  }

  static Future<void> deleteEntry(String username, int index) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'history_$username';
    final historyJson = prefs.getString(key) ?? '[]';
    final List<dynamic> history = json.decode(historyJson);
    if (index >= 0 && index < history.length) {
      history.removeAt(index);
      await prefs.setString(key, json.encode(history));
    }
  }

  static Future<void> updateEntry(
      String username, int index, String newName) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'history_$username';
    final historyJson = prefs.getString(key) ?? '[]';
    final List<dynamic> history = json.decode(historyJson);
    if (index >= 0 && index < history.length) {
      history[index]['name'] = newName;
      await prefs.setString(key, json.encode(history));
    }
  }
}

// =========== LOGIN SCREEN ===========
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  void _handleLogin() async {
    setState(() => _isLoading = true);
    final success = await AuthService.login(
      _usernameController.text.trim(),
      _passwordController.text.trim(),
    );
    setState(() => _isLoading = false);

    if (success) {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invalid username or password'),
            backgroundColor: Color(0xFFFF0055),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1E),
      body: Stack(
        children: [
          // Background Gradient Glow
          Positioned(
            top: -100,
            right: -100,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFBC13FE).withOpacity(0.15),
              ),
            ),
          ),
          Positioned(
            bottom: -50,
            left: -50,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF00F3FF).withOpacity(0.1),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 80),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFBC13FE),
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFBC13FE).withOpacity(0.5),
                          blurRadius: 15,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.lock_person_rounded,
                      size: 60,
                      color: Color(0xFFBC13FE),
                    ),
                  ),
                  const SizedBox(height: 30),
                  Text(
                    'GEO ALARM',
                    style: GoogleFonts.orbitron(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      letterSpacing: 4,
                      shadows: [
                        const Shadow(
                          color: Color(0xFF00F3FF),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'SIGN IN TO CONTINUE',
                    style: GoogleFonts.rajdhani(
                      fontSize: 14,
                      letterSpacing: 2,
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 60),
                  _buildNeonTextField(
                    _usernameController,
                    'USERNAME',
                    Icons.person_outline,
                    const Color(0xFF00F3FF),
                  ),
                  const SizedBox(height: 20),
                  _buildNeonTextField(
                    _passwordController,
                    'PASSWORD',
                    Icons.lock_outline,
                    const Color(0xFFBC13FE),
                    obscureText: true,
                  ),
                  const SizedBox(height: 40),
                  _isLoading
                      ? const CircularProgressIndicator(
                          color: Color(0xFF00F3FF),
                        )
                      : _buildNeonButton(
                          'LOGIN',
                          _handleLogin,
                          const Color(0xFF00F3FF),
                        ),
                  const SizedBox(height: 30),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        "DON'T HAVE AN ACCOUNT? ",
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const SignupScreen()),
                        ),
                        child: const Text(
                          'SIGN UP',
                          style: TextStyle(
                            color: Color(0xFFBC13FE),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNeonTextField(
    TextEditingController controller,
    String label,
    IconData icon,
    Color neonColor, {
    bool obscureText = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: neonColor.withOpacity(0.5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: neonColor.withOpacity(0.2),
            blurRadius: 8,
            spreadRadius: 1,
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(
            color: Colors.white54,
            fontSize: 12,
            letterSpacing: 1.5,
          ),
          prefixIcon: Icon(icon, color: neonColor, size: 20),
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        ),
      ),
    );
  }

  Widget _buildNeonButton(String text, VoidCallback onTap, Color neonColor) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: neonColor, width: 2),
          boxShadow: [
            BoxShadow(
              color: neonColor.withOpacity(0.4),
              blurRadius: 12,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Center(
          child: Text(
            text,
            style: GoogleFonts.rajdhani(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: 3,
            ),
          ),
        ),
      ),
    );
  }
}

// =========== SIGNUP SCREEN ===========
class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;

  void _handleSignup() async {
    if (_usernameController.text.trim().isEmpty ||
        _passwordController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill all fields'),
          backgroundColor: Color(0xFFFF0055),
        ),
      );
      return;
    }

    if (_passwordController.text != _confirmPasswordController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Passwords do not match'),
          backgroundColor: Color(0xFFFF0055),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    final success = await AuthService.signup(
      _usernameController.text.trim(),
      _passwordController.text.trim(),
    );
    setState(() => _isLoading = false);

    if (success) {
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('username already taken'),
            backgroundColor: Color(0xFFFF0055),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1E),
      body: Stack(
        children: [
          Positioned(
            top: -50,
            left: -100,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF00F3FF).withOpacity(0.1),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                children: [
                  const SizedBox(height: 60),
                  Text(
                    'CREATE ACCOUNT',
                    style: GoogleFonts.orbitron(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      letterSpacing: 2,
                      shadows: [
                        const Shadow(
                          color: Color(0xFFBC13FE),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 50),
                  _buildNeonTextField(
                    _usernameController,
                    'USERNAME',
                    Icons.person_outline,
                    const Color(0xFF00F3FF),
                  ),
                  const SizedBox(height: 20),
                  _buildNeonTextField(
                    _passwordController,
                    'PASSWORD',
                    Icons.lock_outline,
                    const Color(0xFFBC13FE),
                    obscureText: true,
                  ),
                  const SizedBox(height: 20),
                  _buildNeonTextField(
                    _confirmPasswordController,
                    'CONFIRM PASSWORD',
                    Icons.lock_reset,
                    const Color(0xFF00F3FF),
                    obscureText: true,
                  ),
                  const SizedBox(height: 40),
                  _isLoading
                      ? const CircularProgressIndicator(
                          color: Color(0xFFBC13FE),
                        )
                      : _buildNeonButton(
                          'SIGN UP',
                          _handleSignup,
                          const Color(0xFFBC13FE),
                        ),
                  const SizedBox(height: 20),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'ALREADY HAVE AN ACCOUNT? LOGIN',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                        letterSpacing: 1,
                      ),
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

  Widget _buildNeonTextField(
    TextEditingController controller,
    String label,
    IconData icon,
    Color neonColor, {
    bool obscureText = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: neonColor.withOpacity(0.5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: neonColor.withOpacity(0.2),
            blurRadius: 8,
            spreadRadius: 1,
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(
            color: Colors.white54,
            fontSize: 12,
            letterSpacing: 1.5,
          ),
          prefixIcon: Icon(icon, color: neonColor, size: 20),
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        ),
      ),
    );
  }

  Widget _buildNeonButton(String text, VoidCallback onTap, Color neonColor) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: neonColor, width: 2),
          boxShadow: [
            BoxShadow(
              color: neonColor.withOpacity(0.4),
              blurRadius: 12,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Center(
          child: Text(
            text,
            style: GoogleFonts.rajdhani(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: 3,
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum MapLayerType { street, satellite, modern }

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final AudioPlayer _audioPlayer = AudioPlayer();
  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  Timer? _alarmLoopTimer;

  LatLng? _userLocation;
  String? _userAddress;

  LatLng? _targetLocation;
  String? _targetAddress;

  double _radius = 1000;
  double _currentDistance = 0;
  bool _isConfirmed = false;
  bool _isInside = false;
  bool _isAlarmStopped = false;
  bool _isAlarmPlaying = false;
  bool _isSearching = false;

  MapLayerType _activeLayer = MapLayerType.modern;
  String? _customAudioPath;
  String? _customAudioName;
  double _customAudioDuration = 15.0; // Default 15s
  bool _isDetectingDuration = false;
  bool _isTestingAlarm = false;
  bool _isFollowingUser = true;

  final Map<MapLayerType, String> _layerUrls = {
    MapLayerType.street: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    MapLayerType.satellite:
        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
    MapLayerType.modern:
        'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initNotifications();
    _startTracking();
  }

  Future<void> _initNotifications() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _notificationsPlugin.initialize(initSettings);

    if (Platform.isAndroid) {
      final androidPlugin =
          _notificationsPlugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin
          ?.createNotificationChannel(const AndroidNotificationChannel(
        'alarm_channel',
        'Geo Alarm Notifications',
        description: 'Persistent notification for location tracking and alarms',
        importance: Importance.max,
        playSound: true,
      ));

      // Request permission for Android 13+
      await androidPlugin?.requestNotificationsPermission();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    _stopAlarmSound();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkProximity();
  }

  // =========== GEOCODING SERVICES ===========

  Future<void> _handleSearch(String query) async {
    if (query.isEmpty) return;
    setState(() => _isSearching = true);

    try {
      String searchQuery = query;
      String viewboxParam = "";
      if (_userLocation != null) {
        // Create a 50km viewbox around user to prioritize local results
        double minLat = _userLocation!.latitude - 0.5;
        double maxLat = _userLocation!.latitude + 0.5;
        double minLon = _userLocation!.longitude - 0.5;
        double maxLon = _userLocation!.longitude + 0.5;
        viewboxParam = "&viewbox=$minLon,$maxLat,$maxLon,$minLat&bounded=1";
      }

      final url = Uri.parse(
          'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(searchQuery)}&format=json&limit=5&addressdetails=1$viewboxParam');
      final response =
          await http.get(url, headers: {'User-Agent': 'GeoAlarmApp/1.0'});

      if (response.statusCode == 200) {
        final List results = json.decode(response.body);
        if (results.isNotEmpty) {
          // Find the best match
          final best = results[0];
          final lat = double.parse(best['lat']);
          final lon = double.parse(best['lon']);
          final name = best['display_name'];

          setState(() {
            _targetLocation = LatLng(lat, lon);
            _targetAddress = name;
            _isConfirmed = false;
          });

          _mapController.move(
              _targetLocation!, 18); // Zoom in tight for landmarks
          debugPrint('[SEARCH] Found: $name at $lat, $lon');
        } else {
          _showToast("No precise results found for '$query'");
        }
      }
    } catch (e) {
      debugPrint('[SEARCH] Error: $e');
      _showToast("Search failed. Check your connection.");
    } finally {
      setState(() => _isSearching = false);
    }
  }

  Future<void> _reverseGeocode(LatLng point, bool isUser) async {
    try {
      final url = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse?lat=${point.latitude}&lon=${point.longitude}&format=json&zoom=18');
      final response =
          await http.get(url, headers: {'User-Agent': 'GeoAlarmApp/1.0'});

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final name = data['display_name'] ?? "Unknown Location";
        setState(() {
          if (isUser) {
            _userAddress = name;
          } else {
            _targetAddress = name;
          }
        });
      }
    } catch (e) {
      debugPrint('[GEOCODE] Reverse failed: $e');
    }
  }

  void _showToast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  // =========== CUSTOM AUDIO PICKER & DURATION ===========
  Future<void> _pickCustomSound() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'mp3',
          'wav',
          'ogg',
          'aac',
          'wma',
          'm4a',
          'mpeg',
          'mpg'
        ],
        dialogTitle: 'Select Alarm Sound',
      );

      if (result != null && result.files.single.path != null) {
        final path = result.files.single.path!;
        final name = result.files.single.name;

        setState(() => _isDetectingDuration = true);
        double duration = await _getAudioDuration(path);

        setState(() {
          _customAudioPath = path;
          _customAudioName = name;
          _customAudioDuration = duration > 0 ? duration : 15.0;
          _isDetectingDuration = false;
        });
      }
    } catch (e) {
      debugPrint('[AUDIO] Error: $e');
      setState(() => _isDetectingDuration = false);
    }
  }

  Future<double> _getAudioDuration(String path) async {
    try {
      if (Platform.isWindows) {
        // Keep PowerShell for Windows duration as it's more reliable without extra setup
        final escaped = path.replaceAll("'", "''");
        final result = await Process.run('powershell', [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          '''
Add-Type -AssemblyName PresentationCore
\$p = New-Object System.Windows.Media.MediaPlayer
\$p.Open('$escaped')
Start-Sleep -Milliseconds 1500
if (\$p.NaturalDuration.HasTimeSpan) { Write-Output \$p.NaturalDuration.TimeSpan.TotalSeconds }
else { Write-Output 15.0 }
\$p.Close()
'''
        ]);
        return double.tryParse(result.stdout.toString().trim()) ?? 15.0;
      } else {
        final duration = await _audioPlayer.setFilePath(path);
        return duration?.inMilliseconds.toDouble() ?? 15000 / 1000.0;
      }
    } catch (e) {
      return 15.0;
    }
  }

  // =========== CROSS-PLATFORM AUDIO ===========
  Future<void> _playAlarmSound() async {
    if (_isAlarmPlaying) return;
    _isAlarmPlaying = true;

    try {
      // Start vibration IMMEDIATELY (non-blocking)
      if (!_isTestingAlarm && _isAlarmPlaying) {
        Vibration.hasVibrator().then((has) {
          if (has == true) {
            Vibration.vibrate(pattern: [500, 500], repeat: 0);
          }
        });
      }

      if (Platform.isWindows) {
        // Keep PowerShell loop for Windows
        double loopSeconds =
            _customAudioPath == null ? 2.0 : (_customAudioDuration + 0.5);
        _playOneBeep();
        _alarmLoopTimer = Timer.periodic(
            Duration(milliseconds: (loopSeconds * 1000).toInt()), (_) {
          if (_isAlarmPlaying) _playOneBeep();
        });
      } else {
        // Android Screen Wake & Sound (skip for test alarm)
        if (!_isTestingAlarm) {
          WakelockPlus.enable();
          _showWakeUpNotification();
        }

        if (_customAudioPath != null) {
          await _audioPlayer.setFilePath(_customAudioPath!);
        } else {
          await _audioPlayer
              .setUrl('https://www.soundjay.com/buttons/beep-01a.mp3');
        }
        await _audioPlayer.setLoopMode(LoopMode.one);
        await _audioPlayer.play();
      }
    } catch (e) {
      debugPrint('[AUDIO] Play failed: $e');
    }
  }

  Future<void> _showWakeUpNotification() async {
    const androidDetails = AndroidNotificationDetails(
      'alarm_channel',
      'ALARM TRIGGERED',
      channelDescription: 'Alarm is ringing!',
      importance: Importance.max,
      priority: Priority.high,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      ongoing: true,
    );
    const details = NotificationDetails(android: androidDetails);
    await _notificationsPlugin.show(
      0,
      'Geo Alarm Active!',
      'You have arrived at your destination!',
      details,
    );
  }

  void _playOneBeep() async {
    // Windows only PowerShell implementation
    if (!Platform.isWindows) return;
    try {
      if (_customAudioPath != null) {
        final escaped = _customAudioPath!.replaceAll("'", "''");
        await Process.start('powershell', [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          '''
\$c = "[System.Windows.Media.MediaPlayer]";
if (!(\$null -eq ([AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { \$_.FullName -like "*PresentationCore*" }))) { }
else { Add-Type -AssemblyName PresentationCore }
\$p = New-Object System.Windows.Media.MediaPlayer;
\$p.Open('$escaped');
\$p.Play();
Start-Sleep -Seconds ${(_customAudioDuration + 1).toInt()};
'''
        ]);
      } else {
        await Process.start('powershell', [
          '-NoProfile',
          '-Command',
          '[System.Media.SystemSounds]::Hand.Play()',
        ]);
      }
    } catch (e) {
      debugPrint('[AUDIO] Windows beep failed: $e');
    }
  }

  void _testAlarm() {
    setState(() {
      _isTestingAlarm = true;
      _isAlarmStopped = false;
    });
    _playAlarmSound();
  }

  void _stopAlarmSound() {
    _isAlarmPlaying = false;
    setState(() => _isTestingAlarm = false);
    if (Platform.isWindows) {
      _alarmLoopTimer?.cancel();
      _alarmLoopTimer = null;
    }
    Vibration.cancel();
    _audioPlayer.stop();
    if (!Platform.isWindows) {
      WakelockPlus.disable();
      _notificationsPlugin.cancel(0);
    }
  }

  // =========== LOCATION TRACKING ===========
  void _startTracking() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: const Color(0xFF1A1A2E),
            title: const Text('Location is Off',
                style: TextStyle(color: Colors.white)),
            content: const Text(
              'Your location is off, should I turn it on?',
              style: TextStyle(color: Colors.white70),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child:
                    const Text('Cancel', style: TextStyle(color: Colors.grey)),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  Geolocator.openLocationSettings().then((_) {
                    Future.delayed(const Duration(seconds: 2), () {
                      if (mounted) _startTracking();
                    });
                  });
                },
                child: const Text('Yes',
                    style: TextStyle(color: Color(0xFF00F3FF))),
              ),
            ],
          ),
        );
      }
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    Position initialPos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best);
    _handleLocationUpdate(initialPos);

    // Prepare Android settings for background tracking
    LocationSettings locationSettings;
    if (Platform.isAndroid) {
      locationSettings = AndroidSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 5,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: "Geo Alarm Tracking",
          notificationText: "App is monitoring location for your alarm",
          notificationIcon:
              AndroidResource(name: 'ic_launcher', defType: 'mipmap'),
          enableWakeLock: true,
        ),
      );
    } else {
      locationSettings = const LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 5,
      );
    }

    Geolocator.getPositionStream(locationSettings: locationSettings)
        .listen((pos) => _handleLocationUpdate(pos));
  }

  void _handleLocationUpdate(Position position) {
    LatLng newLoc = LatLng(position.latitude, position.longitude);
    if (_userLocation == null ||
        (Geolocator.distanceBetween(_userLocation!.latitude,
                _userLocation!.longitude, newLoc.latitude, newLoc.longitude) >
            20)) {
      _reverseGeocode(newLoc, true);
    }

    setState(() {
      _userLocation = newLoc;
      if (_isFollowingUser) _mapController.move(_userLocation!, 15);
    });
    _checkProximity();
  }

  void _checkProximity() {
    if (_userLocation == null || _targetLocation == null || !_isConfirmed) {
      return;
    }

    double distance = Geolocator.distanceBetween(
      _userLocation!.latitude,
      _userLocation!.longitude,
      _targetLocation!.latitude,
      _targetLocation!.longitude,
    );
    bool inRange = distance <= _radius;

    setState(() {
      _currentDistance = distance;
      if (inRange) {
        if (!_isInside && !_isAlarmStopped) {
          _isInside = true;
          _playAlarmSound();
          _logToHistory();
        }
      } else {
        if (_isInside) _stopAlarmSound();
        _isInside = false;
        _isAlarmStopped = false;
      }
    });
  }

  void _logToHistory() async {
    final user = await AuthService.getCurrentUser();
    if (user != null && _targetLocation != null) {
      String locationName = _targetAddress ?? "Unnamed Location";
      await HistoryService.saveTrigger(
        user,
        locationName,
        _targetLocation!.latitude,
        _targetLocation!.longitude,
      );
    }
  }

  // =========== UI ===========
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter:
                  const LatLng(22.6916, 72.8634), // Center on Nadiad initially
              initialZoom: 14,
              maxZoom: 20,
              minZoom: 3,
              onTap: (_, point) {
                if (!_isConfirmed) {
                  setState(() => _targetLocation = point);
                  _reverseGeocode(point, false);
                }
              },
              onPositionChanged: (pos, hasGesture) {
                if (hasGesture) {
                  setState(() => _isFollowingUser = false);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: _layerUrls[_activeLayer],
                userAgentPackageName: 'com.example.geo_alarm',
                maxZoom: 20,
              ),
              if (_targetLocation != null)
                PulsingRadiusOverlay(
                  center: _targetLocation!,
                  radiusInMeters: _radius,
                  mapController: _mapController,
                ),
              MarkerLayer(markers: [
                if (_userLocation != null)
                  Marker(
                      point: _userLocation!,
                      width: 45,
                      height: 45,
                      child:
                          _buildLocationMarker(Colors.red, Icons.my_location)),
                if (_targetLocation != null)
                  Marker(
                      point: _targetLocation!,
                      width: 45,
                      height: 45,
                      child: _buildLocationMarker(Colors.blue, Icons.flag)),
              ]),
            ],
          ),

          // Layer Toggle Button
          Positioned(
            right: 20,
            top: 50,
            child: Column(
              children: [
                _buildMapToolButton(
                    icon: Icons.layers_outlined,
                    onTap: _toggleMapLayer,
                    label: _activeLayer.name.toUpperCase()),
                const SizedBox(height: 12),
                _buildMapToolButton(
                  icon: Icons.gps_fixed,
                  onTap: () {
                    setState(() => _isFollowingUser = true);
                    if (_userLocation != null) {
                      _mapController.move(_userLocation!, 17);
                    }
                  },
                ),
                const SizedBox(height: 12),
                _buildMapToolButton(
                  icon: Icons.history,
                  onTap: _showHistory,
                  label: "HISTORY",
                ),
                const SizedBox(height: 12),
                _buildMapToolButton(
                  icon: Icons.logout,
                  onTap: () async {
                    await AuthService.logout();
                    if (mounted) {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                      );
                    }
                  },
                ),
              ],
            ),
          ),

          Positioned(top: 50, left: 20, child: _buildControlPanel()),
        ],
      ),
    );
  }

  Widget _buildLocationMarker(Color color, IconData icon) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)]),
          child: Icon(icon, color: color, size: 28),
        ),
        Icon(Icons.arrow_drop_down, color: color, size: 20),
      ],
    );
  }

  Widget _buildMapToolButton(
      {required IconData icon, required VoidCallback onTap, String? label}) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: const Color(0xFF0F0F1E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: const Color(0xFF00F3FF).withOpacity(0.5), width: 1),
                boxShadow: [
                  BoxShadow(
                      color: const Color(0xFF00F3FF).withOpacity(0.2),
                      blurRadius: 10)
                ]),
            child: Icon(icon, color: const Color(0xFF00F3FF), size: 24),
          ),
        ),
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(label,
                style: GoogleFonts.rajdhani(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 1,
                    shadows: [
                      const Shadow(color: Color(0xFF00F3FF), blurRadius: 4)
                    ])),
          ),
      ],
    );
  }

  void _toggleMapLayer() {
    setState(() {
      int next = (_activeLayer.index + 1) % MapLayerType.values.length;
      _activeLayer = MapLayerType.values[next];
    });
  }

  Widget _buildControlPanel() {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0F0F1E),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: const Color(0xFFBC13FE).withOpacity(0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFFBC13FE).withOpacity(0.2),
              blurRadius: 15,
              offset: const Offset(0, 5))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_isConfirmed) _buildSearchBar(),
          if (!_isConfirmed) const SizedBox(height: 10),
          _buildLocationSection("MY LOC", _userLocation, _userAddress, true,
              onTap: () {
            if (_userLocation != null) {
              setState(() => _isFollowingUser = true);
              _mapController.move(_userLocation!, 17);
            }
          }),
          const SizedBox(height: 6),
          _buildLocationSection("DEST", _targetLocation, _targetAddress, false,
              onTap: () {
            if (_targetLocation != null) {
              _mapController.move(_targetLocation!, 17);
              // Optionally stop following user when looking at destination
              setState(() => _isFollowingUser = false);
            }
          }),
          const Divider(height: 12),
          _buildSoundSelector(),
          const SizedBox(height: 6),
          if (!_isConfirmed) ...[
            Text("Radius: ${_radius.toInt()}m",
                style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.grey,
                    fontSize: 11)),
            Slider(
                value: _radius,
                min: 50,
                max: 5000,
                activeColor: const Color(0xFFBC13FE),
                inactiveColor: const Color(0xFFBC13FE).withOpacity(0.2),
                onChanged: (val) => setState(() => _radius = val)),
            SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _targetLocation == null
                      ? null
                      : () {
                          setState(() {
                            _isConfirmed = true;
                            _isAlarmStopped = false;
                            _isInside = false; // Reset session state
                          });
                          _checkProximity();
                        },
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFBC13FE),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 4,
                      shadowColor: const Color(0xFFBC13FE).withOpacity(0.5),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10))),
                  child: Text("ACTIVATE",
                      style: GoogleFonts.rajdhani(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          letterSpacing: 2)),
                )),
          ] else ...[
            _buildActiveStatusUI(),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
          color: const Color(0xFF1A1A2E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: const Color(0xFF00F3FF).withOpacity(0.3), width: 1)),
      child: TextField(
        controller: _searchController,
        onSubmitted: _handleSearch,
        decoration: InputDecoration(
          hintText: "Search...",
          hintStyle: const TextStyle(fontSize: 10, color: Colors.white38),
          prefixIcon:
              const Icon(Icons.search, color: Color(0xFF00F3FF), size: 16),
          suffixIcon: _isSearching
              ? const SizedBox(
                  width: 12,
                  height: 12,
                  child: Padding(
                      padding: EdgeInsets.all(10),
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Color(0xFF00F3FF))))
              : IconButton(
                  icon: const Icon(Icons.arrow_forward,
                      size: 14, color: Color(0xFF00F3FF)),
                  onPressed: () => _handleSearch(_searchController.text)),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
        ),
        style: const TextStyle(fontSize: 11, color: Colors.white),
      ),
    );
  }

  Widget _buildLocationSection(
      String title, LatLng? coords, String? address, bool isUser,
      {VoidCallback? onTap}) {
    Color themeColor =
        isUser ? const Color(0xFF00F3FF) : const Color(0xFFBC13FE);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: GoogleFonts.rajdhani(
                fontSize: 9,
                fontWeight: FontWeight.bold,
                color: themeColor,
                letterSpacing: 1)),
        const SizedBox(height: 3),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(5),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
                color: const Color(0xFF1A1A2E),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: themeColor.withOpacity(0.2))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(address ?? (coords == null ? 'None' : 'Fetching...'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 10,
                        color: Colors.white),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                if (coords != null)
                  Text(
                      '${coords.latitude.toStringAsFixed(3)}, ${coords.longitude.toStringAsFixed(3)}',
                      style:
                          const TextStyle(fontSize: 8, color: Colors.white54)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActiveStatusUI() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: const Color(0xFF7C79E5).withOpacity(0.05),
              borderRadius: BorderRadius.circular(12)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('${_currentDistance.toStringAsFixed(0)}m',
                  style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF2d3748))),
              const SizedBox(width: 8),
              const Text('DISTANCE',
                  style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          _buildStatusPill(),
          if (_isInside && !_isAlarmStopped)
            ElevatedButton(
                onPressed: () {
                  _stopAlarmSound();
                  setState(() => _isAlarmStopped = true);
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8))),
                child: const Text("STOP", style: TextStyle(fontSize: 11))),
          if (_isAlarmStopped)
            const Text('SILENCED',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                    fontSize: 10)),
        ]),
        const SizedBox(height: 12),
        SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () {
                _stopAlarmSound();
                setState(() => _isConfirmed = false);
              },
              style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF7C79E5),
                  side: const BorderSide(color: Color(0xFF7C79E5)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10))),
              child: const Text("Edit Target", style: TextStyle(fontSize: 12)),
            )),
      ],
    );
  }

  Widget _buildSoundSelector() {
    return Column(
      children: [
        InkWell(
          onTap: _pickCustomSound,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: const Color(0xFFF8F9FE),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFEDF2F7))),
            child: Row(children: [
              Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFEDF2F7))),
                  child: Icon(
                      _customAudioPath != null
                          ? Icons.music_note
                          : Icons.notifications,
                      color: const Color(0xFF7C79E5),
                      size: 16)),
              const SizedBox(width: 8),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const Text('SOUND',
                        style: TextStyle(
                            fontSize: 8,
                            color: Colors.grey,
                            fontWeight: FontWeight.bold)),
                    Text(
                        _isDetectingDuration
                            ? 'Analyzing...'
                            : (_customAudioName ?? 'Default'),
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis),
                  ])),
              if (_customAudioPath != null)
                IconButton(
                    icon: const Icon(Icons.close, size: 14),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => setState(() {
                          _customAudioPath = null;
                          _customAudioName = null;
                        }))
              else
                const Icon(Icons.chevron_right, color: Colors.grey, size: 20),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: TextButton(
            onPressed: _isTestingAlarm ? _stopAlarmSound : _testAlarm,
            style: TextButton.styleFrom(
              backgroundColor: _isTestingAlarm
                  ? Colors.red.withOpacity(0.1)
                  : const Color(0xFF7C79E5).withOpacity(0.1),
              foregroundColor:
                  _isTestingAlarm ? Colors.red : const Color(0xFF7C79E5),
              padding: const EdgeInsets.symmetric(vertical: 8),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(
              _isTestingAlarm ? "STOP TEST" : "Test Alarm",
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusPill() {
    bool active = _isInside && !_isAlarmStopped;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
          color: active
              ? Colors.green.withOpacity(0.1)
              : Colors.red.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
                color: active ? Colors.green : Colors.red,
                shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Text(_isInside ? "IN RANGE" : "TRACKING",
            style: TextStyle(
                color: active ? Colors.green : Colors.red,
                fontWeight: FontWeight.bold,
                fontSize: 11)),
      ]),
    );
  }

  void _showHistory() async {
    final user = await AuthService.getCurrentUser();
    if (user == null) return;

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return StatefulBuilder(builder: (context, setModalState) {
          return FutureBuilder<List<dynamic>>(
            future: HistoryService.getHistory(user),
            builder: (context, snapshot) {
              final history = snapshot.data ?? [];
              return Container(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.7),
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                          color: Colors.grey[300],
                          borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(height: 20),
                    const Text("TRIGGER HISTORY",
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Color(0xFF7C79E5))),
                    const SizedBox(height: 16),
                    if (history.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Text("No history yet.",
                            style: TextStyle(color: Colors.grey)),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: history.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final item = history[index];
                            final time = DateTime.parse(item['time']);
                            final displayTime =
                                "${time.day}/${time.month} ${time.hour}:${time.minute.toString().padLeft(2, '0')}";

                            return ListTile(
                              leading: const Icon(Icons.alarm_on,
                                  color: Color(0xFF7C79E5)),
                              title: Text(item['name'],
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              subtitle: Text(displayTime,
                                  style: const TextStyle(
                                      fontSize: 10, color: Colors.grey)),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.refresh,
                                        size: 18, color: Colors.green),
                                    onPressed: () {
                                      Navigator.pop(context);
                                      setState(() {
                                        _targetLocation =
                                            LatLng(item['lat'], item['lng']);
                                        _targetAddress = item['name'];
                                        _isConfirmed = false;
                                        _isFollowingUser = false;
                                      });
                                      _mapController.move(_targetLocation!, 17);
                                    },
                                    tooltip: "Reuse",
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.edit,
                                        size: 18, color: Colors.blue),
                                    onPressed: () => _editHistoryName(
                                        user, index, item['name'], () {
                                      setModalState(() {});
                                    }),
                                    tooltip: "Edit",
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete,
                                        size: 18, color: Colors.red),
                                    onPressed: () async {
                                      await HistoryService.deleteEntry(
                                          user, index);
                                      setModalState(() {});
                                    },
                                    tooltip: "Delete",
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        });
      },
    );
  }

  void _editHistoryName(
      String user, int index, String currentName, VoidCallback onRefresh) {
    final controller = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Edit Name", style: TextStyle(fontSize: 16)),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: "Location Name"),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancel")),
          TextButton(
            onPressed: () async {
              if (controller.text.trim().isNotEmpty) {
                await HistoryService.updateEntry(
                    user, index, controller.text.trim());
                onRefresh();
                if (mounted) Navigator.pop(context);
              }
            },
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }
}

// =========== CREATIVE RADIUS UI ===========
class PulsingRadiusOverlay extends StatefulWidget {
  final LatLng center;
  final double radiusInMeters;
  final MapController mapController;

  const PulsingRadiusOverlay({
    super.key,
    required this.center,
    required this.radiusInMeters,
    required this.mapController,
  });

  @override
  State<PulsingRadiusOverlay> createState() => _PulsingRadiusOverlayState();
}

class _PulsingRadiusOverlayState extends State<PulsingRadiusOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return MobileLayerTransformer(
          child: CustomPaint(
            painter: RadiusPainter(
              center: widget.center,
              radiusInMeters: widget.radiusInMeters,
              mapController: widget.mapController,
              animationValue: _controller.value,
            ),
            size: Size.infinite,
          ),
        );
      },
    );
  }
}

class RadiusPainter extends CustomPainter {
  final LatLng center;
  final double radiusInMeters;
  final MapController mapController;
  final double animationValue;

  RadiusPainter({
    required this.center,
    required this.radiusInMeters,
    required this.mapController,
    required this.animationValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Correct version for flutter_map v7
    final centerOffset = mapController.camera.getOffsetFromOrigin(center);
    final zoom = mapController.camera.zoom;

    // Calculate pixel radius from meters accurately
    // The number of meters per pixel at a given latitude and zoom level
    final double metersPerPixel = (156543.03392 *
        math.cos(center.latitude * math.pi / 180) /
        math.pow(2, zoom));
    final double radiusInPixels = radiusInMeters / metersPerPixel;

    // 1. Draw Inner Glow Area (Solid pulsing color)
    final fillPaint = Paint()
      ..color = const Color(0xFFBC13FE).withOpacity(
          0.1 + (0.05 * (math.sin(animationValue * 2 * math.pi).abs())))
      ..style = PaintingStyle.fill;
    canvas.drawCircle(centerOffset, radiusInPixels, fillPaint);

    // 2. Draw Pulsing Outer Shockwave
    final pulseRadius = radiusInPixels + (15 * animationValue);
    final pulsePaint = Paint()
      ..color = const Color(0xFF00F3FF).withOpacity(0.4 * (1 - animationValue))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(centerOffset, pulseRadius, pulsePaint);

    // 3. Draw Main Neon Border with thick glow
    final borderGlowPaint = Paint()
      ..color = const Color(0xFFBC13FE).withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(centerOffset, radiusInPixels, borderGlowPaint);

    final borderPaint = Paint()
      ..color = const Color(0xFFBC13FE)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawCircle(centerOffset, radiusInPixels, borderPaint);

    // 4. Draw Inner Core Bright Line
    final corePaint = Paint()
      ..color = Colors.white.withOpacity(0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(centerOffset, radiusInPixels, corePaint);

    // 5. Draw Sci-Fi Rotating Crosshairs
    final tickPaint = Paint()
      ..color = const Color(0xFF00F3FF).withOpacity(0.7)
      ..strokeWidth = 2.5;

    for (int i = 0; i < 4; i++) {
      double angle = (i * math.pi / 2) + (animationValue * math.pi / 4);
      Offset start = Offset(
        centerOffset.dx + (radiusInPixels - 12) * math.cos(angle),
        centerOffset.dy + (radiusInPixels - 12) * math.sin(angle),
      );
      Offset end = Offset(
        centerOffset.dx + (radiusInPixels + 12) * math.cos(angle),
        centerOffset.dy + (radiusInPixels + 12) * math.sin(angle),
      );
      canvas.drawLine(start, end, tickPaint);
    }
  }

  @override
  bool shouldRepaint(RadiusPainter oldDelegate) => true;
}
