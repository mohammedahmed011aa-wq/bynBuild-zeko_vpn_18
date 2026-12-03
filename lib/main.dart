import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_v2ray/flutter_v2ray.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ZekoTunnelApp());
}

class ZekoTunnelApp extends StatelessWidget {
  const ZekoTunnelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ZEKO',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF10B981),
          secondary: Color(0xFF38BDF8),
          tertiary: Color(0xFFA855F7),
          surface: Color(0xFF0F172A),
        ),
        scaffoldBackgroundColor: const Color(0xFF060911),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const ZekoAuthGate(),
    );
  }
}

/// Access control gate:
/// Requires a Username + Access PIN that the admin (ZEKO) shares with users.
/// Also lets the admin edit the active Username & PIN right inside the app,
/// or disable the gate if desired.
class ZekoAuthGate extends StatefulWidget {
  const ZekoAuthGate({super.key});

  @override
  State<ZekoAuthGate> createState() => _ZekoAuthGateState();
}

class _ZekoAuthGateState extends State<ZekoAuthGate> {
  static const String _keyUser = 'zeko_auth_username_v1';
  static const String _keyPin = 'zeko_auth_pin_v1';
  static const String _keyEnabled = 'zeko_auth_enabled_v1';

  // Default admin credentials (you can change them anytime from inside the app!)
  static const String _defaultUser = 'zeko';
  static const String _defaultPin = '2026';

  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _pinCtrl = TextEditingController();

  String _expectedUser = _defaultUser;
  String _expectedPin = _defaultPin;
  bool _authEnabled = true;
  bool _unlocked = false;
  bool _obscurePin = true;
  bool _loading = true;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _loadAuthSettings();
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAuthSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUser = prefs.getString(_keyUser);
      final savedPin = prefs.getString(_keyPin);
      final enabled = prefs.getBool(_keyEnabled);

      _expectedUser = (savedUser != null && savedUser.trim().isNotEmpty)
          ? savedUser.trim()
          : _defaultUser;
      _expectedPin = (savedPin != null && savedPin.trim().isNotEmpty)
          ? savedPin.trim()
          : _defaultPin;
      _authEnabled = enabled ?? true;

      if (!_authEnabled) {
        _unlocked = true;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _attemptLogin() {
    final u = _userCtrl.text.trim().toLowerCase();
    final p = _pinCtrl.text.trim();

    if (u.isEmpty || p.isEmpty) {
      setState(() => _errorText = 'أدخل اسم المستخدم والرقم السري أولًا');
      return;
    }

    if (u == _expectedUser.toLowerCase() && p == _expectedPin) {
      setState(() {
        _errorText = null;
        _unlocked = true;
      });
    } else {
      setState(() =>
          _errorText = 'اسم المستخدم أو الرقم السري غير صحيح — راجع المسؤول');
    }
  }

  Future<void> _openAdminCredentialEditor() async {
    final editUserCtrl = TextEditingController(text: _expectedUser);
    final editPinCtrl = TextEditingController(text: _expectedPin);
    bool tempEnabled = _authEnabled;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          title: const Row(
            children: [
              Icon(Icons.admin_panel_settings_rounded,
                  color: Color(0xFF10B981)),
              SizedBox(width: 8),
              Text('إعدادات الدخول والرقم السري',
                  style: TextStyle(fontSize: 16)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'البيانات التي تحفظها هنا هي التي تعطيها لأي شخص يريد تشغيل التطبيق:',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: editUserCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم المستخدم المعتمد',
                    prefixIcon: Icon(Icons.person_rounded),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: editPinCtrl,
                  decoration: const InputDecoration(
                    labelText: 'الرقم السري / كلمة المرور',
                    prefixIcon: Icon(Icons.lock_rounded),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تفعيل شاشة اسم المستخدم والرقم السري',
                      style: TextStyle(fontSize: 13)),
                  value: tempEnabled,
                  onChanged: (v) => setLocal(() => tempEnabled = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton.icon(
              onPressed: () {
                if (editUserCtrl.text.trim().isEmpty ||
                    editPinCtrl.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(ctx, true);
              },
              icon: const Icon(Icons.save_rounded, size: 18),
              label: const Text('حفظ البيانات'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final newU = editUserCtrl.text.trim();
      final newP = editPinCtrl.text.trim();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyUser, newU);
      await prefs.setString(_keyPin, newP);
      await prefs.setBool(_keyEnabled, tempEnabled);
      if (!mounted) return;
      setState(() {
        _expectedUser = newU;
        _expectedPin = newP;
        _authEnabled = tempEnabled;
        _userCtrl.text = newU;
        _pinCtrl.text = newP;
        _errorText = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'تم حفظ الدخول: المستخدم ($newU) • الرقم السري ($newP)'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_unlocked) {
      return ZekoHomeScreen(
        onLockApp: () {
          setState(() {
            _unlocked = false;
            _pinCtrl.clear();
            _errorText = null;
          });
        },
        onOpenAuthSettings: _openAdminCredentialEditor,
      );
    }

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0B1528),
              Color(0xFF060911),
              Color(0xFF090D18),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A).withOpacity(0.92),
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(
                            color: const Color(0xFF10B981).withOpacity(0.35)),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF10B981).withOpacity(0.12),
                            blurRadius: 30,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 74,
                            height: 74,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFF10B981),
                                  Color(0xFF38BDF8),
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      const Color(0xFF10B981).withOpacity(0.35),
                                  blurRadius: 20,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.shield_rounded,
                                size: 38, color: Color(0xFF060911)),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'ZEKO TUNNEL PRO',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.4,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'تسجيل دخول المشتركين — أدخل البيانات الممنوحة لك',
                            textAlign: TextAlign.center,
                            style:
                                TextStyle(fontSize: 12, color: Colors.white60),
                          ),
                          const SizedBox(height: 20),
                          TextField(
                            controller: _userCtrl,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: 'اسم المستخدم',
                              hintText: 'مثال: zeko',
                              filled: true,
                              fillColor: const Color(0xFF060911),
                              prefixIcon: const Icon(Icons.person_outline,
                                  color: Color(0xFF38BDF8)),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _pinCtrl,
                            obscureText: _obscurePin,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _attemptLogin(),
                            decoration: InputDecoration(
                              labelText: 'الرقم السري / كود التفعيل',
                              hintText: 'أدخل الرقم السري',
                              filled: true,
                              fillColor: const Color(0xFF060911),
                              prefixIcon: const Icon(Icons.lock_outline,
                                  color: Color(0xFF10B981)),
                              suffixIcon: IconButton(
                                icon: Icon(_obscurePin
                                    ? Icons.visibility_off
                                    : Icons.visibility),
                                onPressed: () => setState(
                                    () => _obscurePin = !_obscurePin),
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                          if (_errorText != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.redAccent.withOpacity(0.14),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: Colors.redAccent.withOpacity(0.4)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline,
                                      size: 18, color: Colors.redAccent),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _errorText!,
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.redAccent),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: FilledButton.icon(
                              onPressed: _attemptLogin,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                                foregroundColor: const Color(0xFF060911),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.login_rounded),
                              label: const Text(
                                'دخول وتشغيل النفق',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextButton.icon(
                            onPressed: _openAdminCredentialEditor,
                            icon: const Icon(Icons.tune_rounded,
                                size: 16, color: Color(0xFF38BDF8)),
                            label: const Text(
                              'تغيير اسم المستخدم والرقم السري للموزّع',
                              style: TextStyle(
                                  fontSize: 12, color: Color(0xFF38BDF8)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class VpnServerModel {
  String name;
  String serverIpHost;
  String subname;
  String openVpnTcpPort;
  String openVpnSslPort;
  int protocol;
  String cloudfrontDns;
  String serverHttp;
  String flag;
  int udpMode;
  String obfs;
  int udpAuthMode;
  String username;
  String password;
  bool useCustomCert;
  String customCert;
  String uri;
  Map<String, dynamic>? v2ray;

  VpnServerModel({
    required this.name,
    required this.serverIpHost,
    required this.subname,
    required this.openVpnTcpPort,
    required this.openVpnSslPort,
    required this.protocol,
    this.cloudfrontDns = '',
    this.serverHttp = '',
    this.flag = '',
    this.udpMode = 0,
    this.obfs = '',
    this.udpAuthMode = 0,
    this.username = '',
    this.password = '',
    this.useCustomCert = false,
    this.customCert = '',
    this.uri = '',
    this.v2ray,
  });

  factory VpnServerModel.fromJson(Map<String, dynamic> j) {
    return VpnServerModel(
      name: (j['Name'] ?? '').toString(),
      serverIpHost: (j['ServerIPHost'] ?? '').toString().trim(),
      subname: (j['Subname'] ?? '').toString(),
      openVpnTcpPort: (j['OpenVPNTCPPort'] ?? '').toString(),
      openVpnSslPort: (j['OpenVPNSSLPort'] ?? '').toString(),
      protocol: _toInt(j['Protocol'], 0),
      cloudfrontDns: (j['CloudfrontDNS'] ?? '').toString(),
      serverHttp: (j['ServerHTTP'] ?? '').toString(),
      flag: (j['flag'] ?? '').toString(),
      udpMode: _toInt(j['UDPMode'], 0),
      obfs: (j['Obfs'] ?? '').toString(),
      udpAuthMode: _toInt(j['UdpAuthMode'], 0),
      username: (j['Username'] ?? '').toString(),
      password: (j['Password'] ?? '').toString(),
      useCustomCert: j['UseCustomCert'] == true,
      customCert: (j['CustomCert'] ?? '').toString(),
      uri: (j['Uri'] ?? '').toString(),
      v2ray: j['V2Ray'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(j['V2Ray'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'Name': name,
      'ServerIPHost': serverIpHost,
      'Subname': subname,
      'OpenVPNTCPPort': openVpnTcpPort,
      'OpenVPNSSLPort': openVpnSslPort,
      'Protocol': protocol,
      'CloudfrontDNS': cloudfrontDns,
      'ServerHTTP': serverHttp,
      'flag': flag,
      'UDPMode': udpMode,
      'Obfs': obfs,
      'UdpAuthMode': udpAuthMode,
      'Username': username,
      'Password': password,
      'UseCustomCert': useCustomCert,
      'CustomCert': customCert,
      'Uri': uri,
    };
    if (v2ray != null) map['V2Ray'] = v2ray;
    return map;
  }

  bool get isXraySupported =>
      protocol == 3 ||
      uri.trim().isNotEmpty ||
      (v2ray != null && v2ray!.isNotEmpty);

  String get protocolLabel {
    switch (protocol) {
      case 0:
        return 'OpenVPN / Cert';
      case 1:
        return 'SSH / TCP-SSL';
      case 2:
        return 'UDP';
      case 3:
        return 'Xray / V2Ray ⚡';
      case 4:
        return 'SlowDNS';
      default:
        return 'Tunnel #$protocol';
    }
  }
}

class NetworkTweakModel {
  String name;
  String sniHost;
  String payload;
  int serverProtocol;
  String info;
  int tunnelType;
  String uri;
  Map<String, dynamic>? v2ray;

  NetworkTweakModel({
    required this.name,
    required this.sniHost,
    required this.payload,
    required this.serverProtocol,
    required this.info,
    required this.tunnelType,
    this.uri = '',
    this.v2ray,
  });

  factory NetworkTweakModel.fromJson(Map<String, dynamic> j) {
    return NetworkTweakModel(
      name: (j['Name'] ?? '').toString(),
      sniHost: (j['SNIHost'] ?? '').toString().trim(),
      payload: (j['Payload'] ?? '').toString(),
      serverProtocol: _toInt(j['ServerProtocol'], 0),
      info: (j['Info'] ?? '').toString(),
      tunnelType: _toInt(j['TunnelType'], 0),
      uri: (j['Uri'] ?? '').toString(),
      v2ray: j['V2Ray'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(j['V2Ray'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'Name': name,
      'SNIHost': sniHost,
      'Payload': payload,
      'ServerProtocol': serverProtocol,
      'Info': info,
      'TunnelType': tunnelType,
      'Uri': uri,
    };
    if (v2ray != null) map['V2Ray'] = v2ray;
    return map;
  }

  bool get hasXrayUri => uri.trim().isNotEmpty;
}

int _toInt(dynamic val, int fallback) {
  if (val is int) return val;
  if (val is String) return int.tryParse(val.trim()) ?? fallback;
  return fallback;
}

String _cleanZekoName(String input) {
  final replacements = <String, String>{
    '𝒉𝒂𝒎𝒐 𝒕𝒖𝒏𝒏𝒆𝒍 𝒑𝒍𝒖𝒔🥇': 'ZEKO',
    '𝒉𝒂𝒎𝒐 𝒕𝒖𝒏𝒏𝒆𝒍 𝒑𝒍𝒖𝒔': 'ZEKO',
    'Hamo Tunnel Plus': 'ZEKO',
    'Hamo toonel plas': 'ZEKO',
    'hamo tunnel plus': 'ZEKO',
    'hamotunnelplus': 'zekotunnelplus',
    'apihamoeg': 'apizekoeg',
    'Hamo2': 'ZEKO2',
    'حمو تونيل بلس': 'ZEKO',
    'حمو': 'ZEKO',
    'Hamo': 'ZEKO',
    'hamo': 'ZEKO',
    'الأهلي': 'ZEKO',
    'الاهلي': 'ZEKO',
    'أهلي': 'ZEKO',
    'اهلي': 'ZEKO',
  };
  var out = input;
  replacements.forEach((k, v) {
    out = out.replaceAll(k, v);
  });
  return out.trim();
}

String _flagToEmoji(String code) {
  final c = code.trim().toLowerCase();
  if (c.length != 2 || c == 'empty') return '🌐';
  final first = c.codeUnitAt(0) - 0x61 + 0x1F1E6;
  final second = c.codeUnitAt(1) - 0x61 + 0x1F1E6;
  if (first < 0x1F1E6 || second < 0x1F1E6) return '🌐';
  return String.fromCharCodes([first, second]);
}

class ZekoHomeScreen extends StatefulWidget {
  final VoidCallback? onLockApp;
  final VoidCallback? onOpenAuthSettings;

  const ZekoHomeScreen({
    super.key,
    this.onLockApp,
    this.onOpenAuthSettings,
  });

  @override
  State<ZekoHomeScreen> createState() => _ZekoHomeScreenState();
}

class _ZekoHomeScreenState extends State<ZekoHomeScreen>
    with SingleTickerProviderStateMixin {
  static const String _prefKey = 'zeko_config_json_v6';

  late final FlutterV2ray _flutterV2ray;
  V2RayStatus _v2rayStatus = V2RayStatus();
  bool _engineReady = false;

  List<VpnServerModel> _servers = [];
  List<NetworkTweakModel> _networks = [];
  String _version = '27.509';
  int _selectedServerIndex = 0;
  int _selectedNetworkIndex = 0;
  int _currentTabIndex = 0;
  bool _isLoading = true;
  bool _isConnected = false;
  bool _isConnecting = false;
  bool _hasInternet = true;
  int? _lastPingMs;
  String _activeUriPreview = '';
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..repeat(reverse: true);
    _initV2rayEngine();
    _initData();
    _checkConnectivity();
  }

  Future<void> _initV2rayEngine() async {
    _flutterV2ray = FlutterV2ray(
      onStatusChanged: (status) {
        if (!mounted) return;
        setState(() {
          _v2rayStatus = status;
          final st = status.state.toUpperCase();
          _isConnected = st == 'CONNECTED';
          if (st == 'CONNECTED' || st == 'DISCONNECTED') {
            _isConnecting = false;
          }
        });
      },
    );
    try {
      await _flutterV2ray.initializeV2Ray(
        notificationIconResourceType: 'mipmap',
        notificationIconResourceName: 'ic_launcher',
      );
      if (mounted) setState(() => _engineReady = true);
    } catch (e) {
      _showSnack('تعذر تهيئة محرك Xray: $e');
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _checkConnectivity() async {
    try {
      final result = await Connectivity().checkConnectivity();
      final online = result.any((r) => r != ConnectivityResult.none);
      if (mounted) setState(() => _hasInternet = online);
    } catch (_) {}
  }

  Future<void> _initData() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved != null && saved.isNotEmpty) {
        _loadFromJsonString(saved);
      } else {
        _loadFromJsonString(_defaultConfigJson);
        await prefs.setString(_prefKey, _defaultConfigJson);
      }
    } catch (_) {
      _loadFromJsonString(_defaultConfigJson);
      _showSnack('تم تحميل الإعدادات الجاهزة لـ ZEKO');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _loadFromJsonString(String jsonStr) {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    _version = (decoded['Version'] ?? '27.503').toString();
    final rawServers = (decoded['Servers'] as List<dynamic>? ?? []);
    final rawNetworks = (decoded['Networks'] as List<dynamic>? ?? []);

    _servers = rawServers.whereType<Map<String, dynamic>>().map((e) {
      final s = VpnServerModel.fromJson(e);
      s.name = _cleanZekoName(s.name);
      s.subname = _cleanZekoName(s.subname);
      s.uri = _cleanZekoName(s.uri);
      return s;
    }).toList();

    _networks = rawNetworks.whereType<Map<String, dynamic>>().map((e) {
      final n = NetworkTweakModel.fromJson(e);
      n.name = _cleanZekoName(n.name);
      n.info = _cleanZekoName(n.info);
      n.payload = _cleanZekoName(n.payload);
      n.uri = _cleanZekoName(n.uri);
      return n;
    }).toList();

    // Index 0 is the verified working VLESS server & network
    _selectedServerIndex = 0;
    _selectedNetworkIndex = 0;
  }

  Future<void> _saveCurrentConfig() async {
    try {
      final payload = {
        'Version': _version,
        'Servers': _servers.map((e) => e.toJson()).toList(),
        'Networks': _networks.map((e) => e.toJson()).toList(),
      };
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, jsonEncode(payload));
    } catch (e) {
      _showSnack('خطأ أثناء حفظ البيانات: $e');
    }
  }

  String? _buildResolvedTunnelUri(VpnServerModel srv, NetworkTweakModel net) {
    String rawUri = net.uri.trim().isNotEmpty ? net.uri.trim() : srv.uri.trim();

    VpnServerModel effectiveSrv = srv;
    if (!effectiveSrv.isXraySupported) {
      final fallback = _servers.where((s) => s.isXraySupported).toList();
      if (fallback.isNotEmpty) {
        effectiveSrv = fallback.first;
      }
    }

    final uuid = (effectiveSrv.v2ray?['UUID'] ?? effectiveSrv.username)
        .toString()
        .trim();
    final v2Host = (effectiveSrv.v2ray?['V2RayHost'] ??
            effectiveSrv.serverIpHost)
        .toString()
        .trim();
    final v2Path = (effectiveSrv.v2ray?['PATH'] ?? '/').toString().trim();

    if (rawUri.isNotEmpty) {
      if (rawUri.contains('[id]')) {
        if (uuid.isEmpty) return null;
        rawUri = rawUri.replaceAll('[id]', uuid);
      }
      if (rawUri.contains('[server]')) {
        if (v2Host.isEmpty) return null;
        rawUri = rawUri.replaceAll('[server]', v2Host);
      }
      if (rawUri.contains('[path]')) {
        rawUri = rawUri.replaceAll('[path]', Uri.encodeComponent(v2Path));
      }

      if (net.sniHost.isNotEmpty &&
          !net.sniHost.startsWith('[') &&
          rawUri.startsWith('vless://') &&
          net.uri.contains('[server]')) {
        rawUri = rawUri.replaceAll('sni=$v2Host', 'sni=${net.sniHost}');
      }
      return rawUri;
    }

    if (effectiveSrv.isXraySupported &&
        uuid.isNotEmpty &&
        v2Host.isNotEmpty &&
        net.sniHost.isNotEmpty &&
        !net.sniHost.startsWith('[')) {
      final cleanSni = net.sniHost.split(':').first.trim();
      final encodedPath = Uri.encodeComponent(v2Path.isEmpty ? '/' : v2Path);
      final tag = Uri.encodeComponent('ZEKO - ${net.name}');
      return 'vless://$uuid@$cleanSni:443?path=$encodedPath&security=tls&encryption=none&insecure=1&allowInsecure=1&host=$v2Host&type=ws&sni=$v2Host#$tag';
    }

    return null;
  }

  Future<void> _toggleConnection() async {
    await _checkConnectivity();

    if (_isConnected || _isConnecting) {
      try {
        await _flutterV2ray.stopV2Ray();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _isConnected = false;
          _isConnecting = false;
          _lastPingMs = null;
        });
      }
      _showSnack('تم إيقاف نفق VPN');
      return;
    }

    if (!_hasInternet) {
      _showSnack('لا يوجد اتصال بالشبكة، فعّل البيانات أو الواي فاي أولًا');
      return;
    }
    if (_servers.isEmpty || _networks.isEmpty) {
      _showSnack('يرجى إضافة سيرفر وشبكة أولًا');
      return;
    }
    if (!_engineReady) {
      await _initV2rayEngine();
    }

    final srv = _servers[_selectedServerIndex];
    final net = _networks[_selectedNetworkIndex];
    final resolvedUri = _buildResolvedTunnelUri(srv, net);

    if (resolvedUri == null || resolvedUri.isEmpty) {
      _showSnack(
          'اختر سيرفر أو شبكة V2Ray/Xray نشطة أو أضف رابط اتصال مباشر');
      return;
    }

    setState(() {
      _isConnecting = true;
      _activeUriPreview = resolvedUri;
    });

    try {
      final V2RayURL parser = FlutterV2ray.parseFromURL(resolvedUri);
      final configJson = parser.getFullConfiguration();

      final bool granted = await _flutterV2ray.requestPermission();
      if (!granted) {
        if (mounted) setState(() => _isConnecting = false);
        _showSnack('يجب الموافقة على إذن اتصال VPN لتشغيل الإنترنت');
        return;
      }

      await _flutterV2ray.startV2Ray(
        remark: 'ZEKO - ${net.name}',
        config: configJson,
        blockedApps: null,
        bypassSubnets: null,
        proxyOnly: false,
      );

      Future.delayed(const Duration(milliseconds: 900), () async {
        try {
          final delay = await _flutterV2ray.getConnectedServerDelay();
          if (mounted) setState(() => _lastPingMs = delay);
        } catch (_) {}
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isConnecting = false;
          _isConnected = false;
        });
      }
      _showSnack('فشل تشغيل النفق: $e');
    }
  }

  Future<void> _testServerPing() async {
    if (_servers.isEmpty || _networks.isEmpty) return;
    final srv = _servers[_selectedServerIndex];
    final net = _networks[_selectedNetworkIndex];
    final resolvedUri = _buildResolvedTunnelUri(srv, net);
    if (resolvedUri == null) {
      _showSnack('اختبار البينج متاح لسيرفرات وشبكات V2Ray / Xray فقط');
      return;
    }
    _showSnack('جاري فحص استجابة السيرفر...');
    try {
      final parser = FlutterV2ray.parseFromURL(resolvedUri);
      final delay = await _flutterV2ray.getServerDelay(
        config: parser.getFullConfiguration(),
      );
      if (mounted) setState(() => _lastPingMs = delay);
      if (delay >= 0) {
        _showSnack('السيرفر يستجيب بنجاح • Ping: ${delay}ms');
      } else {
        _showSnack('السيرفر لم يستجب على الشبكة الحالية (Timeout)');
      }
    } catch (e) {
      _showSnack('تعذر قياس البينج: $e');
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, textDirection: TextDirection.rtl),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _openServerPicker() async {
    if (_servers.isEmpty) return;
    String query = '';
    bool onlyXray = false;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            final filtered = _servers.asMap().entries.where((entry) {
              if (onlyXray && !entry.value.isXraySupported) return false;
              if (query.trim().isEmpty) return true;
              final q = query.toLowerCase();
              return entry.value.name.toLowerCase().contains(q) ||
                  entry.value.serverIpHost.toLowerCase().contains(q);
            }).toList();

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.80,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                      child: TextField(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'بحث في سيرفرات ZEKO...',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => setLocal(() => query = v),
                      ),
                    ),
                    SwitchListTile(
                      dense: true,
                      title: const Text('سيرفرات Xray/V2Ray المدعومة للنفق فقط'),
                      value: onlyXray,
                      onChanged: (v) => setLocal(() => onlyXray = v),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final origIdx = filtered[idx].key;
                          final s = filtered[idx].value;
                          final selected = origIdx == _selectedServerIndex;
                          return ListTile(
                            leading: Text(
                              _flagToEmoji(s.flag),
                              style: const TextStyle(fontSize: 22),
                            ),
                            title: Text(
                              s.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${s.serverIpHost} • ${s.protocolLabel}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: s.isXraySupported
                                    ? const Color(0xFF10B981)
                                    : Colors.white60,
                              ),
                            ),
                            trailing: selected
                                ? const Icon(Icons.check_circle,
                                    color: Color(0xFF10B981))
                                : const Icon(Icons.chevron_left),
                            onTap: () => Navigator.pop(ctx, origIdx),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedServerIndex = picked;
        _lastPingMs = null;
      });
      _showSnack('تم اختيار السيرفر: ${_servers[picked].name}');
    }
  }

  Future<void> _openNetworkPicker() async {
    if (_networks.isEmpty) return;
    String query = '';
    bool onlyWithUri = false;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            final filtered = _networks.asMap().entries.where((entry) {
              if (onlyWithUri && !entry.value.hasXrayUri) return false;
              if (query.trim().isEmpty) return true;
              final q = query.toLowerCase();
              return entry.value.name.toLowerCase().contains(q) ||
                  entry.value.sniHost.toLowerCase().contains(q);
            }).toList();

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.80,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                      child: TextField(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'بحث في شبكات / SNI / V2Ray...',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => setLocal(() => query = v),
                      ),
                    ),
                    SwitchListTile(
                      dense: true,
                      title: const Text('الشبكات الجاهزة بـ V2Ray/Trojan/SS فقط'),
                      value: onlyWithUri,
                      onChanged: (v) => setLocal(() => onlyWithUri = v),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final origIdx = filtered[idx].key;
                          final n = filtered[idx].value;
                          final selected = origIdx == _selectedNetworkIndex;
                          return ListTile(
                            leading: Icon(
                              n.hasXrayUri
                                  ? Icons.bolt_rounded
                                  : Icons.network_check,
                              color: n.hasXrayUri
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF38BDF8),
                            ),
                            title: Text(
                              n.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              n.sniHost.isNotEmpty
                                  ? 'SNI: ${n.sniHost}'
                                  : (n.uri.isNotEmpty
                                      ? n.uri
                                      : 'Type ${n.tunnelType}'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: selected
                                ? const Icon(Icons.check_circle,
                                    color: Color(0xFF10B981))
                                : const Icon(Icons.chevron_left),
                            onTap: () => Navigator.pop(ctx, origIdx),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedNetworkIndex = picked;
        _lastPingMs = null;
      });
      _showSnack('تم اختيار الشبكة: ${_networks[picked].name}');
    }
  }

  Future<void> _openPasteUriDialog() async {
    final uriCtrl = TextEditingController();
    final nameCtrl = TextEditingController(text: 'ZEKO Custom V2Ray');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('إضافة رابط VLESS / VMess / Trojan / SS'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'اسم البروفايل'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: uriCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'الرابط (vless:// أو vmess:// أو trojan:// أو ss://)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final u = uriCtrl.text.trim();
              if (!u.startsWith('vless://') &&
                  !u.startsWith('vmess://') &&
                  !u.startsWith('trojan://') &&
                  !u.startsWith('ss://')) {
                _showSnack(
                    'أدخل رابط V2Ray صحيح يبدأ بـ vless أو vmess أو trojan أو ss');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('حفظ وتحديد'),
          ),
        ],
      ),
    );

    if (saved == true) {
      final cleanUri = uriCtrl.text.trim();
      final label = _cleanZekoName(
          nameCtrl.text.trim().isEmpty ? 'ZEKO Custom' : nameCtrl.text.trim());
      setState(() {
        _servers.insert(
            0,
            VpnServerModel(
              name: label,
              serverIpHost: 'Custom Xray URI',
              subname: 'ZEKO Direct ⚡',
              openVpnTcpPort: '443',
              openVpnSslPort: '443',
              protocol: 3,
              flag: 'eg',
              uri: cleanUri,
            ));
        _networks.insert(
            0,
            NetworkTweakModel(
              name: label,
              sniHost: '',
              payload: '',
              serverProtocol: 3,
              info: 'Custom URI',
              tunnelType: 9,
              uri: cleanUri,
            ));
        _selectedServerIndex = 0;
        _selectedNetworkIndex = 0;
      });
      await _saveCurrentConfig();
      _showSnack('تم حفظ الرابط الجديد وتحديده كافتراضي');
    }
  }

  Future<void> _openAddServerDialog() async {
    final nameCtrl = TextEditingController(text: 'ZEKO V2Ray Server');
    final hostCtrl = TextEditingController();
    final subCtrl = TextEditingController(text: 'ZEKO VIP⚡');
    final tcpCtrl = TextEditingController(text: '443');
    final sslCtrl = TextEditingController(text: '443');
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final pathCtrl = TextEditingController(text: '/');
    final flagCtrl = TextEditingController(text: 'eg');
    int protocol = 3;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          title: const Text('إضافة سيرفر جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'اسم السيرفر')),
                TextField(
                    controller: hostCtrl,
                    decoration: const InputDecoration(labelText: 'Host / IP *')),
                TextField(
                    controller: subCtrl,
                    decoration: const InputDecoration(labelText: 'الوصف الفرعي')),
                DropdownButtonFormField<int>(
                  value: protocol,
                  decoration: const InputDecoration(labelText: 'البروتوكول'),
                  items: const [
                    DropdownMenuItem(
                        value: 3,
                        child: Text('V2Ray / VLESS / Xray (نفق مباشر)')),
                    DropdownMenuItem(value: 0, child: Text('OpenVPN / Cert')),
                    DropdownMenuItem(value: 1, child: Text('SSH / TCP-SSL')),
                    DropdownMenuItem(value: 2, child: Text('UDP')),
                    DropdownMenuItem(value: 4, child: Text('SlowDNS')),
                  ],
                  onChanged: (v) => setLocal(() => protocol = v ?? 3),
                ),
                Row(
                  children: [
                    Expanded(
                        child: TextField(
                            controller: tcpCtrl,
                            decoration:
                                const InputDecoration(labelText: 'Port'))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: TextField(
                            controller: pathCtrl,
                            decoration:
                                const InputDecoration(labelText: 'WS Path'))),
                  ],
                ),
                TextField(
                    controller: userCtrl,
                    decoration:
                        const InputDecoration(labelText: 'UUID / Username')),
                TextField(
                    controller: passCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Password (اختياري)')),
                TextField(
                    controller: flagCtrl,
                    decoration: const InputDecoration(labelText: 'رمز العلم')),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                if (hostCtrl.text.trim().isEmpty) {
                  _showSnack('أدخل Host أو IP السيرفر');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final host = hostCtrl.text.trim();
      final uuid = userCtrl.text.trim();
      final path = pathCtrl.text.trim().isEmpty ? '/' : pathCtrl.text.trim();
      final port = tcpCtrl.text.trim().isEmpty ? '443' : tcpCtrl.text.trim();
      final cleanName =
          _cleanZekoName(nameCtrl.text.isEmpty ? 'ZEKO' : nameCtrl.text);
      String builtUri = '';
      if (protocol == 3 && uuid.isNotEmpty) {
        builtUri =
            'vless://$uuid@$host:$port?path=${Uri.encodeComponent(path)}&security=tls&encryption=none&insecure=1&allowInsecure=1&host=$host&type=ws&sni=$host#${Uri.encodeComponent(cleanName)}';
      }
      setState(() {
        _servers.add(VpnServerModel(
          name: cleanName,
          serverIpHost: host,
          subname: _cleanZekoName(subCtrl.text),
          openVpnTcpPort: port,
          openVpnSslPort: sslCtrl.text.trim(),
          protocol: protocol,
          flag: flagCtrl.text.trim().toLowerCase(),
          username: uuid,
          password: passCtrl.text.trim(),
          uri: builtUri,
          v2ray: protocol == 3
              ? {
                  'V2RayType': 3,
                  'V2RayHost': host,
                  'UUID': uuid,
                  'PATH': path,
                  'DNSMode': 0,
                }
              : null,
        ));
        _selectedServerIndex = _servers.length - 1;
      });
      await _saveCurrentConfig();
      _showSnack('تمت إضافة السيرفر وحفظه');
    }
  }

  Future<void> _openAddNetworkDialog() async {
    final nameCtrl = TextEditingController(text: 'ZEKO Network');
    final sniCtrl = TextEditingController();
    final uriCtrl = TextEditingController();
    final infoCtrl = TextEditingController(text: 'ZEKO');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('إضافة شبكة / تويك جديد'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'اسم الشبكة *')),
              TextField(
                  controller: sniCtrl,
                  decoration: const InputDecoration(labelText: 'SNIHost')),
              TextField(
                  controller: uriCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'رابط Config (اختياري vless/vmess/trojan)')),
              TextField(
                  controller: infoCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظة')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty) {
                _showSnack('أدخل اسم الشبكة');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    if (saved == true) {
      setState(() {
        _networks.add(NetworkTweakModel(
          name: _cleanZekoName(nameCtrl.text),
          sniHost: sniCtrl.text.trim(),
          payload: '',
          serverProtocol: 3,
          info: _cleanZekoName(infoCtrl.text),
          tunnelType: 9,
          uri: uriCtrl.text.trim(),
        ));
        _selectedNetworkIndex = _networks.length - 1;
      });
      await _saveCurrentConfig();
      _showSnack('تمت إضافة الشبكة وحفظها');
    }
  }

  Future<void> _openJsonEditorDialog() async {
    final currentJson = const JsonEncoder.withIndent('  ').convert({
      'Version': _version,
      'Servers': _servers.map((e) => e.toJson()).toList(),
      'Networks': _networks.map((e) => e.toJson()).toList(),
    });
    final ctrl = TextEditingController(text: currentJson);

    final applied = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('استيراد / تعديل JSON كامل'),
        content: SizedBox(
          width: double.maxFinite,
          height: 360,
          child: TextField(
            controller: ctrl,
            maxLines: null,
            expands: true,
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تطبيق وحفظ')),
        ],
      ),
    );

    if (applied == true) {
      try {
        _loadFromJsonString(ctrl.text);
        await _saveCurrentConfig();
        _showSnack('تم تحديث وحفظ ملف JSON بنجاح');
      } catch (e) {
        _showSnack('صيغة JSON غير صحيحة: $e');
      }
    }
  }

  void _copyActiveDetails() {
    if (_servers.isEmpty || _networks.isEmpty) return;
    final srv = _servers[_selectedServerIndex];
    final net = _networks[_selectedNetworkIndex];
    final resolved = _buildResolvedTunnelUri(srv, net);
    final text = [
      'ZEKO Tunnel Profile',
      'Server: ${srv.name} (${srv.serverIpHost})',
      'Protocol: ${srv.protocolLabel}',
      if (resolved != null) 'Resolved URI: $resolved',
      'Network: ${net.name}',
      if (net.sniHost.isNotEmpty) 'SNI: ${net.sniHost}',
      if (net.uri.isNotEmpty) 'Config: ${net.uri}',
    ].join('\n');
    Clipboard.setData(ClipboardData(text: text));
    _showSnack('تم نسخ بيانات البروفايل');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        backgroundColor: const Color(0xFF090E1A).withOpacity(0.92),
        elevation: 0,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withOpacity(0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: const Color(0xFF10B981).withOpacity(0.45)),
              ),
              child: const Icon(Icons.bolt_rounded,
                  size: 18, color: Color(0xFF10B981)),
            ),
            const SizedBox(width: 8),
            const Text('ZEKO TUNNEL',
                style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1)),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'إعدادات اسم المستخدم والرقم السري',
            icon: const Icon(Icons.admin_panel_settings_outlined,
                color: Color(0xFF38BDF8)),
            onPressed: widget.onOpenAuthSettings,
          ),
          IconButton(
            tooltip: 'قفل التطبيق الآن',
            icon: const Icon(Icons.lock_outline_rounded,
                color: Color(0xFFFBBF24)),
            onPressed: widget.onLockApp,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _currentTabIndex == 0
              ? _buildTunnelHomeTab()
              : _buildToolsTab(),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF0B1120),
          border: Border(top: BorderSide(color: Colors.white10)),
        ),
        child: NavigationBar(
          height: 66,
          backgroundColor: Colors.transparent,
          indicatorColor: const Color(0xFF10B981).withOpacity(0.18),
          selectedIndex: _currentTabIndex,
          onDestinationSelected: (idx) => setState(() => _currentTabIndex = idx),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.vpn_key_outlined),
              selectedIcon: Icon(Icons.vpn_key_rounded, color: Color(0xFF10B981)),
              label: 'النفق الرئيسي',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded, color: Color(0xFF38BDF8)),
              label: 'الإدارة والتحكم',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTunnelHomeTab() {
    final activeServer =
        _servers.isNotEmpty ? _servers[_selectedServerIndex] : null;
    final activeNetwork =
        _networks.isNotEmpty ? _networks[_selectedNetworkIndex] : null;

    return RefreshIndicator(
      onRefresh: () async {
        await _checkConnectivity();
        await _initData();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
        children: [
          _buildHeroStatusCard(),
          const SizedBox(height: 18),
          _buildPowerButton(),
          const SizedBox(height: 18),
          if (_isConnected || _v2rayStatus.duration != '00:00:00') ...[
            _buildLiveStatsCard(),
            const SizedBox(height: 16),
          ],
          _buildSelectorCard(
            title: 'السيرفر المحدد (${_servers.length})',
            icon: Icons.public_rounded,
            mainText: activeServer == null
                ? 'لا يوجد سيرفر'
                : '${_flagToEmoji(activeServer.flag)} ${activeServer.name}',
            subText: activeServer == null
                ? ''
                : '${activeServer.serverIpHost} • ${activeServer.protocolLabel}',
            badgeText: activeServer?.subname ?? 'ZEKO',
            onTap: _openServerPicker,
          ),
          const SizedBox(height: 12),
          _buildSelectorCard(
            title: 'الشبكة / التويك (${_networks.length})',
            icon: Icons.router_rounded,
            mainText: activeNetwork == null
                ? 'لا توجد شبكة'
                : activeNetwork.name,
            subText: activeNetwork == null
                ? ''
                : (activeNetwork.sniHost.isNotEmpty
                    ? 'SNI: ${activeNetwork.sniHost}'
                    : (activeNetwork.uri.isNotEmpty
                        ? activeNetwork.uri
                        : activeNetwork.info)),
            badgeText: activeNetwork?.sniHost.isNotEmpty == true
                ? activeNetwork!.sniHost
                : 'Type ${activeNetwork?.tunnelType ?? 0}',
            onTap: _openNetworkPicker,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _testServerPing,
                  icon: const Icon(Icons.speed_rounded, size: 18),
                  label: Text(_lastPingMs != null && _lastPingMs! >= 0
                      ? 'Ping: ${_lastPingMs}ms'
                      : 'فحص البينج'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _openPasteUriDialog,
                  icon: const Icon(Icons.add_link_rounded, size: 18),
                  label: const Text('إضافة رابط سريع'),
                ),
              ),
            ],
          ),
          if (_activeUriPreview.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: Text(
                'البروفايل النشط: $_activeUriPreview',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Center(
            child: Text(
              'ZEKO Xray Engine • الإصدار $_version',
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF10B981).withOpacity(0.18),
                const Color(0xFF38BDF8).withOpacity(0.12),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border:
                Border.all(color: const Color(0xFF10B981).withOpacity(0.3)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('لوحة التحكم وإدارة المستخدمين',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              SizedBox(height: 4),
              Text(
                'تحكم في اسم المستخدم والرقم السري، أضف سيرفرات أو شبكات أو روابط، أو عدّل JSON بالكامل.',
                style: TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _buildActionTile(
          icon: Icons.admin_panel_settings_rounded,
          color: const Color(0xFF10B981),
          title: 'اسم المستخدم والرقم السري للمستخدمين',
          subtitle: 'تحديد البيانات التي تعطيها لأي شخص يفتح التطبيق',
          onTap: widget.onOpenAuthSettings ?? () {},
        ),
        _buildActionTile(
          icon: Icons.add_link_rounded,
          color: const Color(0xFF38BDF8),
          title: 'إضافة رابط سريع (VLESS / VMess / Trojan / SS)',
          subtitle: 'لصق رابط جاهز وتحديده كإعداد رئيسي فورًا',
          onTap: _openPasteUriDialog,
        ),
        _buildActionTile(
          icon: Icons.dns_rounded,
          color: const Color(0xFFA855F7),
          title: 'إضافة سيرفر جديد',
          subtitle: 'إضافة خادم V2Ray أو بروتوكول آخر للقائمة',
          onTap: _openAddServerDialog,
        ),
        _buildActionTile(
          icon: Icons.wifi_find_rounded,
          color: const Color(0xFF38BDF8),
          title: 'إضافة شبكة / تويك جديد',
          subtitle: 'إضافة SNI أو إعداد شبكة مخصص',
          onTap: _openAddNetworkDialog,
        ),
        _buildActionTile(
          icon: Icons.data_object_rounded,
          color: const Color(0xFFFBBF24),
          title: 'استيراد / تحرير JSON كامل',
          subtitle: 'تعديل أو نسخ كامل قائمة السيرفرات والشبكات',
          onTap: _openJsonEditorDialog,
        ),
        _buildActionTile(
          icon: Icons.copy_rounded,
          color: Colors.white70,
          title: 'نسخ بيانات البروفايل الحالي',
          subtitle: 'نسخ تفاصيل السيرفر والشبكة والرابط المفعّل',
          onTap: _copyActiveDetails,
        ),
        _buildActionTile(
          icon: Icons.restore_rounded,
          color: Colors.redAccent,
          title: 'استعادة الإعدادات الأصلية',
          subtitle: 'العودة إلى القائمة الافتراضية المدمجة في التطبيق',
          onTap: () async {
            if (_isConnected) {
              try {
                await _flutterV2ray.stopV2Ray();
              } catch (_) {}
            }
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefKey, _defaultConfigJson);
            _loadFromJsonString(_defaultConfigJson);
            setState(() {
              _isConnected = false;
              _isConnecting = false;
              _lastPingMs = null;
            });
            _showSnack('تمت استعادة الإعدادات الأصلية');
          },
        ),
      ],
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withOpacity(0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(subtitle,
            style: const TextStyle(fontSize: 12, color: Colors.white60)),
        trailing: const Icon(Icons.chevron_left, color: Colors.white54),
        onTap: onTap,
      ),
    );
  }

  Widget _buildHeroStatusCard() {
    final statusColor = _isConnected
        ? const Color(0xFF10B981)
        : (_isConnecting ? const Color(0xFFFBBF24) : const Color(0xFF94A3B8));
    final statusLabel = _isConnected
        ? 'نفق VPN متصل (مفتاح VPN نشط)'
        : (_isConnecting ? 'جاري تشغيل محرك Xray...' : 'غير متصل');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF111C33),
            const Color(0xFF0D1322),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: statusColor.withOpacity(0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.vpn_lock_rounded, color: statusColor, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text('الحالة: $statusLabel',
                style:
                    TextStyle(fontWeight: FontWeight.bold, color: statusColor)),
          ),
          Icon(
            _hasInternet ? Icons.wifi_rounded : Icons.wifi_off_rounded,
            size: 18,
            color: _hasInternet ? const Color(0xFF38BDF8) : Colors.redAccent,
          ),
          const SizedBox(width: 6),
          Text(
            _hasInternet ? 'متاح' : 'بدون نت',
            style: TextStyle(
                fontSize: 12,
                color: _hasInternet ? Colors.white70 : Colors.redAccent),
          ),
        ],
      ),
    );
  }

  Widget _buildPowerButton() {
    final activeColor = _isConnected
        ? const Color(0xFF10B981)
        : (_isConnecting ? const Color(0xFFFBBF24) : const Color(0xFF38BDF8));

    return Center(
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (_, __) {
          final scale =
              _isConnecting ? (0.96 + _pulseController.value * 0.06) : 1.0;
          return Transform.scale(
            scale: scale,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _toggleConnection,
              child: Container(
                width: 156,
                height: 156,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      activeColor.withOpacity(0.18),
                      const Color(0xFF0F172A),
                    ],
                  ),
                  border: Border.all(color: activeColor, width: 3.5),
                  boxShadow: [
                    BoxShadow(
                      color: activeColor.withOpacity(0.28),
                      blurRadius: 28,
                      spreadRadius: 3,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _isConnected
                          ? Icons.power_settings_new_rounded
                          : Icons.play_arrow_rounded,
                      size: 48,
                      color: activeColor,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isConnected
                          ? 'إيقاف'
                          : (_isConnecting ? 'انتظار...' : 'اتصال VPN'),
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: activeColor),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLiveStatsCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF10B981).withOpacity(0.35)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _statItem('المدة', _v2rayStatus.duration),
          _statItem('التحميل', '${_v2rayStatus.downloadSpeed}'),
          _statItem('الرفع', '${_v2rayStatus.uploadSpeed}'),
        ],
      ),
    );
  }

  Widget _statItem(String label, String val) {
    return Column(
      children: [
        Text(label,
            style: const TextStyle(fontSize: 11, color: Colors.white54)),
        const SizedBox(height: 2),
        Text(val,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF10B981))),
      ],
    );
  }

  Widget _buildSelectorCard({
    required String title,
    required IconData icon,
    required String mainText,
    required String subText,
    required String badgeText,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: const Color(0xFF10B981)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title,
                      style:
                          const TextStyle(fontSize: 12, color: Colors.white60)),
                ),
                const Icon(Icons.expand_more, color: Colors.white54),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              mainText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            if (subText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
            if (badgeText.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8).withOpacity(0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badgeText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: 11, color: Color(0xFF38BDF8)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final String _defaultConfigJson = r'''
{
  "Version": "27.509",
  "TotalDecryptedServers": 30,
  "TotalDecryptedNetworks": 30,
  "ParsedNetworksInBatch": 30,
  "Servers": [
    {
      "Name": "ZEKO🟢💯 ⚡",
      "ServerIPHost": "209.94.61.245",
      "Subname": "ZEKO VLESS #1",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "1e444bf7-f850-40c0-9462-e0fb48af132a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://1e444bf7-f850-40c0-9462-e0fb48af132a@209.94.61.245:443?path=%2Festefano&security=tls&encryption=none&host=pst-sample.hcaptcha.com&type=ws&sni=pst-sample.hcaptcha.com#ZEKO%F0%9F%9F%A2%F0%9F%92%AF",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "pst-sample.hcaptcha.com",
        "UUID": "1e444bf7-f850-40c0-9462-e0fb48af132a",
        "PATH": "/estefano",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO🟢💯 ⚡",
      "ServerIPHost": "209.94.61.245",
      "Subname": "ZEKO VLESS #2",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "1e444bf7-f850-40c0-9462-e0fb48af132a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://1e444bf7-f850-40c0-9462-e0fb48af132a@209.94.61.245:443?path=%2Festefano&security=tls&encryption=none&host=jedeviensclient.gbp.ma&type=ws&sni=jedeviensclient.gbp.ma#ZEKO%F0%9F%9F%A2%F0%9F%92%AF",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "jedeviensclient.gbp.ma",
        "UUID": "1e444bf7-f850-40c0-9462-e0fb48af132a",
        "PATH": "/estefano",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO2🟢 (ipa.litronx.xyz) ⚡",
      "ServerIPHost": "www.nagwa.com",
      "Subname": "ZEKO VMESS #3",
      "OpenVPNTCPPort": "8080",
      "OpenVPNSSLPort": "8080",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "57d47754-e683-44fb-91cf-1987a28a5175",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vmess://eyJhZGQiOiJ3d3cubmFnd2EuY29tIiwiYWlkIjoiMCIsImFscG4iOiIiLCJmcCI6IiIsImhvc3QiOiJpcGEubGl0cm9ueC54eXoiLCJpZCI6IjU3ZDQ3NzU0LWU2ODMtNDRmYi05MWNmLTE5ODdhMjhhNTE3NSIsIm5ldCI6IndzIiwicGF0aCI6Ii92bWVzcyIsInBvcnQiOiI4MDgwIiwicHMiOiJaRUtPMvCfn6IiLCJzY3kiOiJhdXRvIiwic25pIjoiIiwidGxzIjoiIiwidHlwZSI6Ii0tLSIsInYiOiIyIn0=",
      "V2Ray": {
        "V2RayType": 1,
        "V2RayHost": "ipa.litronx.xyz",
        "UUID": "57d47754-e683-44fb-91cf-1987a28a5175",
        "PATH": "/vmess",
        "DNSMode": 0
      }
    },
    {
      "Name": "🇳🇱[فودافون سوشيال ZEKO] ss-NL ⚡",
      "ServerIPHost": "82.38.31.216",
      "Subname": "ZEKO SS #4",
      "OpenVPNTCPPort": "8080",
      "OpenVPNSSLPort": "8080",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "Y2hhY2hhMjAtaWV0Zi1wb2x5MTMwNTprMWRCT21PQjRvcWk3VW1wMzdhMWJR",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "ss://Y2hhY2hhMjAtaWV0Zi1wb2x5MTMwNTprMWRCT21PQjRvcWk3VW1wMzdhMWJR@82.38.31.216:8080#%F0%9F%87%B3%F0%9F%87%B1%5B%D9%81%D9%88%D8%AF%D8%A7%D9%81%D9%88%D9%86%20%D8%B3%D9%88%D8%B4%D9%8A%D8%A7%D9%84%20ZEKO%5D%20ss-NL",
      "V2Ray": {
        "V2RayType": 4,
        "V2RayHost": "82.38.31.216",
        "UUID": "Y2hhY2hhMjAtaWV0Zi1wb2x5MTMwNTprMWRCT21PQjRvcWk3VW1wMzdhMWJR",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO976 (easternbank.ap.gateway.mastercard.com) ⚡",
      "ServerIPHost": "146.59.103.71",
      "Subname": "ZEKO TROJAN #5",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "30gbchanneltriall1655",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://30gbchanneltriall1655@146.59.103.71:443?security=tls&alpn=h2&headerType=none&fp=chrome&type=tcp&sni=easternbank.ap.gateway.mastercard.com#ZEKO976",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "easternbank.ap.gateway.mastercard.com",
        "UUID": "30gbchanneltriall1655",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO2🟢 (ipa.litronx.xyz) ⚡",
      "ServerIPHost": "moss.gov.eg",
      "Subname": "ZEKO VMESS #6",
      "OpenVPNTCPPort": "8080",
      "OpenVPNSSLPort": "8080",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "57d47754-e683-44fb-91cf-1987a28a5175",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vmess://eyJhZGQiOiJtb3NzLmdvdi5lZyIsImFpZCI6IjAiLCJhbHBuIjoiIiwiZnAiOiIiLCJob3N0IjoiaXBhLmxpdHJvbngueHl6IiwiaWQiOiI1N2Q0Nzc1NC1lNjgzLTQ0ZmItOTFjZi0xOTg3YTI4YTUxNzUiLCJuZXQiOiJ3cyIsInBhdGgiOiIvdm1lc3MiLCJwb3J0IjoiODA4MCIsInBzIjoiWkVLTzLwn5+iIiwic2N5IjoiYXV0byIsInNuaSI6IiIsInRscyI6IiIsInR5cGUiOiItLS0iLCJ2IjoiMiJ9",
      "V2Ray": {
        "V2RayType": 1,
        "V2RayHost": "ipa.litronx.xyz",
        "UUID": "57d47754-e683-44fb-91cf-1987a28a5175",
        "PATH": "/vmess",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO976 (ap.gateway.mastercard.com) ⚡",
      "ServerIPHost": "146.59.103.71",
      "Subname": "ZEKO TROJAN #7",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "30gbchanneltriall1655",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://30gbchanneltriall1655@146.59.103.71:443?security=tls&alpn=h2&headerType=none&fp=chrome&type=tcp&sni=ap.gateway.mastercard.com#ZEKO976",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "ap.gateway.mastercard.com",
        "UUID": "30gbchanneltriall1655",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO_» ⚡",
      "ServerIPHost": "206.189.144.100",
      "Subname": "ZEKO VLESS #8",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "1afe3188-3c17-4fcf-ad94-652d508ab7a1",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://1afe3188-3c17-4fcf-ad94-652d508ab7a1@206.189.144.100:443?security=tls&encryption=none&headerType=none&type=tcp&sni=oauth2.gbp.ma#ZEKO_%C2%BB",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "206.189.144.100",
        "UUID": "1afe3188-3c17-4fcf-ad94-652d508ab7a1",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO_» ⚡",
      "ServerIPHost": "206.189.144.100",
      "Subname": "ZEKO VLESS #9",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "1afe3188-3c17-4fcf-ad94-652d508ab7a1",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://1afe3188-3c17-4fcf-ad94-652d508ab7a1@206.189.144.100:443?security=tls&encryption=none&headerType=none&type=tcp&sni=easternbank.ap.gateway.mastercard.com#ZEKO_%C2%BB",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "206.189.144.100",
        "UUID": "1afe3188-3c17-4fcf-ad94-652d508ab7a1",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO_» ⚡",
      "ServerIPHost": "206.189.144.100",
      "Subname": "ZEKO VLESS #10",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "1afe3188-3c17-4fcf-ad94-652d508ab7a1",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://1afe3188-3c17-4fcf-ad94-652d508ab7a1@206.189.144.100:443?security=tls&encryption=none&headerType=none&type=tcp&sni=3ds.mdp-eg.com#ZEKO_%C2%BB",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "206.189.144.100",
        "UUID": "1afe3188-3c17-4fcf-ad94-652d508ab7a1",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "[أستاذك ZEKO⚡] CA ⚡",
      "ServerIPHost": "104.18.6.178",
      "Subname": "ZEKO VLESS #11",
      "OpenVPNTCPPort": "2082",
      "OpenVPNSSLPort": "2082",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "e5cc16a6-ea42-46b2-82ae-ad2157e1641b",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://e5cc16a6-ea42-46b2-82ae-ad2157e1641b@104.18.6.178:2082?path=%2Ffp&security=none&encryption=none&host=hhlfy.twiladaphne.ndjp.net&type=ws#%5B%D8%A3%D8%B3%D8%AA%D8%A7%D8%B0%D9%83%20ZEKO%E2%9A%A1%5D%20CA",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "hhlfy.twiladaphne.ndjp.net",
        "UUID": "e5cc16a6-ea42-46b2-82ae-ad2157e1641b",
        "PATH": "/fp",
        "DNSMode": 0
      }
    },
    {
      "Name": "[أستاذك ZEKO⚡] CA ⚡",
      "ServerIPHost": "experimental.speedtest.net",
      "Subname": "ZEKO VLESS #12",
      "OpenVPNTCPPort": "2082",
      "OpenVPNSSLPort": "2082",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "e5cc16a6-ea42-46b2-82ae-ad2157e1641b",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://e5cc16a6-ea42-46b2-82ae-ad2157e1641b@experimental.speedtest.net:2082?path=%2Ffp&security=none&encryption=none&host=hhlfy.twiladaphne.ndjp.net&type=ws#%5B%D8%A3%D8%B3%D8%AA%D8%A7%D8%B0%D9%83%20ZEKO%E2%9A%A1%5D%20CA",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "hhlfy.twiladaphne.ndjp.net",
        "UUID": "e5cc16a6-ea42-46b2-82ae-ad2157e1641b",
        "PATH": "/fp",
        "DNSMode": 0
      }
    },
    {
      "Name": "[أستاذك ZEKO⚡] CA ⚡",
      "ServerIPHost": "ahang-alpha.ir",
      "Subname": "ZEKO VLESS #13",
      "OpenVPNTCPPort": "2082",
      "OpenVPNSSLPort": "2082",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "e5cc16a6-ea42-46b2-82ae-ad2157e1641b",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://e5cc16a6-ea42-46b2-82ae-ad2157e1641b@ahang-alpha.ir:2082?path=%2Ffp&security=none&encryption=none&host=hhlfy.twiladaphne.ndjp.net&type=ws#%5B%D8%A3%D8%B3%D8%AA%D8%A7%D8%B0%D9%83%20ZEKO%E2%9A%A1%5D%20CA",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "hhlfy.twiladaphne.ndjp.net",
        "UUID": "e5cc16a6-ea42-46b2-82ae-ad2157e1641b",
        "PATH": "/fp",
        "DNSMode": 0
      }
    },
    {
      "Name": "vip (www.nagwa.com.etis.bahgat.indevs.in) ⚡",
      "ServerIPHost": "www.nagwa.com",
      "Subname": "ZEKO VMESS #14",
      "OpenVPNTCPPort": "80",
      "OpenVPNSSLPort": "80",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "d4484488-b383-11f1-8e1f-6343401fb9d8",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vmess://eyJhZGQiOiJ3d3cubmFnd2EuY29tIiwiYWlkIjoiMCIsImFscG4iOiIiLCJmcCI6IiIsImhvc3QiOiJ3d3cubmFnd2EuY29tLmV0aXMuYmFoZ2F0LmluZGV2cy5pbiIsImlkIjoiZDQ0ODQ0ODgtYjM4My0xMWYxLThlMWYtNjM0MzQwMWZiOWQ4IiwibmV0Ijoid3MiLCJwYXRoIjoiL3ZwbmphbnRpdCIsInBvcnQiOiI4MCIsInBzIjoidmlwIiwic2N5IjoiYXV0byIsInNuaSI6IiIsInRscyI6IiIsInR5cGUiOiItLS0iLCJ2IjoiMiJ9",
      "V2Ray": {
        "V2RayType": 1,
        "V2RayHost": "www.nagwa.com.etis.bahgat.indevs.in",
        "UUID": "d4484488-b383-11f1-8e1f-6343401fb9d8",
        "PATH": "/vpnjantit",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO (Google.com) ⚡",
      "ServerIPHost": "66.163.127.215",
      "Subname": "ZEKO TROJAN #15",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@66.163.127.215:443?security=tls&headerType=none&type=tcp&sni=Google.com#ZEKO",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "Google.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO (smarty.co.uk) ⚡",
      "ServerIPHost": "216.238.104.154",
      "Subname": "ZEKO TROJAN #16",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@216.238.104.154:443?security=tls&headerType=none&type=tcp&sni=smarty.co.uk#ZEKO",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "smarty.co.uk",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO (a-trust.at) ⚡",
      "ServerIPHost": "66.163.112.13",
      "Subname": "ZEKO TROJAN #17",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@66.163.112.13:443?security=tls&headerType=none&type=tcp&sni=a-trust.at#ZEKO",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "a-trust.at",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ببجي = ZEKO (store.epicgames.com) ⚡",
      "ServerIPHost": "tipsdunya.com",
      "Subname": "ZEKO TROJAN #18",
      "OpenVPNTCPPort": "8443",
      "OpenVPNSSLPort": "8443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "9f49e514-ff69-4510-a2d2-2c11f74c5352",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://9f49e514-ff69-4510-a2d2-2c11f74c5352@tipsdunya.com:8443?security=tls&headerType=none&type=tcp&sni=store.epicgames.com#%D8%A8%D8%A8%D8%AC%D9%8A%20%3D%20ZEKO",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "store.epicgames.com",
        "UUID": "9f49e514-ff69-4510-a2d2-2c11f74c5352",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (www.my-od.facebook.com) ⚡",
      "ServerIPHost": "45.63.30.142",
      "Subname": "ZEKO TROJAN #19",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=www.my-od.facebook.com#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "www.my-od.facebook.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (faq.whatsapp.com) ⚡",
      "ServerIPHost": "45.63.30.142",
      "Subname": "ZEKO TROJAN #20",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=faq.whatsapp.com#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "faq.whatsapp.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (business.tiktok.com) ⚡",
      "ServerIPHost": "45.63.30.142",
      "Subname": "ZEKO TROJAN #21",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=business.tiktok.com#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "business.tiktok.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (cms.virginmobile.sa) ⚡",
      "ServerIPHost": "45.63.30.142",
      "Subname": "ZEKO TROJAN #22",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=cms.virginmobile.sa#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "cms.virginmobile.sa",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (compass-service-prod.ecosec.on.epicgames.com) ⚡",
      "ServerIPHost": "45.63.30.142",
      "Subname": "ZEKO TROJAN #23",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=compass-service-prod.ecosec.on.epicgames.com#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "compass-service-prod.ecosec.on.epicgames.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO (alt13.yt3.ggpht.com) ⚡",
      "ServerIPHost": "216.238.104.154",
      "Subname": "ZEKO TROJAN #24",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@216.238.104.154:443?security=tls&headerType=none&type=tcp&sni=alt13.yt3.ggpht.com#ZEKO",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "alt13.yt3.ggpht.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (www.gossipglove.com) ⚡",
      "ServerIPHost": "45.63.30.142",
      "Subname": "ZEKO TROJAN #25",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "tcp",
      "UdpAuthMode": 0,
      "Username": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=www.gossipglove.com#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "www.gossipglove.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "Server  - VIPV2 (1) ⚡",
      "ServerIPHost": "gr2.grantbantom.com",
      "Subname": "ZEKO VLESS #26",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "c1af7975-db67-407f-a194-38d70d545618",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://c1af7975-db67-407f-a194-38d70d545618@gr2.grantbantom.com:443?path=/dkws&security=tls&encryption=none&host=gr2.grantbantom.com&type=ws&sni=gr2.grantbantom.com#Server%20%20-%20VIPV2%20%281%29",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "gr2.grantbantom.com",
        "UUID": "c1af7975-db67-407f-a194-38d70d545618",
        "PATH": "/dkws",
        "DNSMode": 0
      }
    },
    {
      "Name": "Server  - VIPV2 (2) ⚡",
      "ServerIPHost": "gr2.grantbantom.com",
      "Subname": "ZEKO VLESS #27",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "c1af7975-db67-407f-a194-38d70d545618",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://c1af7975-db67-407f-a194-38d70d545618@gr2.grantbantom.com:443?path=/dkws&security=tls&encryption=none&host=gr2.grantbantom.com&type=ws&sni=gr2.grantbantom.com#Server%20%20-%20VIPV2%20%282%29",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "gr2.grantbantom.com",
        "UUID": "c1af7975-db67-407f-a194-38d70d545618",
        "PATH": "/dkws",
        "DNSMode": 0
      }
    },
    {
      "Name": "Server  - VIPV2 (3) ⚡",
      "ServerIPHost": "gr2.grantbantom.com",
      "Subname": "ZEKO VLESS #28",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "c1af7975-db67-407f-a194-38d70d545618",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://c1af7975-db67-407f-a194-38d70d545618@gr2.grantbantom.com:443?path=/dkws&security=tls&encryption=none&host=gr2.grantbantom.com&type=ws&sni=gr2.grantbantom.com#Server%20%20-%20VIPV2%20%283%29",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "gr2.grantbantom.com",
        "UUID": "c1af7975-db67-407f-a194-38d70d545618",
        "PATH": "/dkws",
        "DNSMode": 0
      }
    },
    {
      "Name": "Server  - VIPV2 (4) ⚡",
      "ServerIPHost": "freeceshi6.frii.site",
      "Subname": "ZEKO VLESS #29",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "53bbdad4-2f4e-45db-8df4-fa491a6a7227",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://53bbdad4-2f4e-45db-8df4-fa491a6a7227@freeceshi6.frii.site:443?path=/proxyip%3DProxyIP.JP.CMLiussss.net&security=tls&encryption=none&host=freeceshi6.frii.site&type=ws&sni=freeceshi6.frii.site#Server%20%20-%20VIPV2%20%284%29",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "freeceshi6.frii.site",
        "UUID": "53bbdad4-2f4e-45db-8df4-fa491a6a7227",
        "PATH": "/proxyip=ProxyIP.JP.CMLiussss.net",
        "DNSMode": 0
      }
    },
    {
      "Name": "Server  - VIPV2 (5) ⚡",
      "ServerIPHost": "freeceshi6.frii.site",
      "Subname": "ZEKO VLESS #30",
      "OpenVPNTCPPort": "443",
      "OpenVPNSSLPort": "443",
      "Protocol": 3,
      "CloudfrontDNS": "",
      "ServerHTTP": "",
      "flag": "eg",
      "UDPMode": 0,
      "Obfs": "ws",
      "UdpAuthMode": 0,
      "Username": "53bbdad4-2f4e-45db-8df4-fa491a6a7227",
      "Password": "",
      "UseCustomCert": false,
      "CustomCert": "",
      "Uri": "vless://53bbdad4-2f4e-45db-8df4-fa491a6a7227@freeceshi6.frii.site:443?path=/proxyip%3DProxyIP.JP.CMLiussss.net&security=tls&encryption=none&host=freeceshi6.frii.site&type=ws&sni=freeceshi6.frii.site#Server%20%20-%20VIPV2%20%285%29",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "freeceshi6.frii.site",
        "UUID": "53bbdad4-2f4e-45db-8df4-fa491a6a7227",
        "PATH": "/proxyip=ProxyIP.JP.CMLiussss.net",
        "DNSMode": 0
      }
    }
  ],
  "Networks": [
    {
      "Name": "ZEKO🟢💯 • pst-sample.hcaptcha.com",
      "SNIHost": "pst-sample.hcaptcha.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://1e444bf7-f850-40c0-9462-e0fb48af132a@209.94.61.245:443?path=%2Festefano&security=tls&encryption=none&host=pst-sample.hcaptcha.com&type=ws&sni=pst-sample.hcaptcha.com#ZEKO%F0%9F%9F%A2%F0%9F%92%AF",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "pst-sample.hcaptcha.com",
        "UUID": "1e444bf7-f850-40c0-9462-e0fb48af132a",
        "PATH": "/estefano",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO🟢💯 • jedeviensclient.gbp.ma",
      "SNIHost": "jedeviensclient.gbp.ma",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://1e444bf7-f850-40c0-9462-e0fb48af132a@209.94.61.245:443?path=%2Festefano&security=tls&encryption=none&host=jedeviensclient.gbp.ma&type=ws&sni=jedeviensclient.gbp.ma#ZEKO%F0%9F%9F%A2%F0%9F%92%AF",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "jedeviensclient.gbp.ma",
        "UUID": "1e444bf7-f850-40c0-9462-e0fb48af132a",
        "PATH": "/estefano",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO2🟢 (ipa.litronx.xyz) • ipa.litronx.xyz",
      "SNIHost": "ipa.litronx.xyz",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VMESS)",
      "TunnelType": 9,
      "Uri": "vmess://eyJhZGQiOiJ3d3cubmFnd2EuY29tIiwiYWlkIjoiMCIsImFscG4iOiIiLCJmcCI6IiIsImhvc3QiOiJpcGEubGl0cm9ueC54eXoiLCJpZCI6IjU3ZDQ3NzU0LWU2ODMtNDRmYi05MWNmLTE5ODdhMjhhNTE3NSIsIm5ldCI6IndzIiwicGF0aCI6Ii92bWVzcyIsInBvcnQiOiI4MDgwIiwicHMiOiJaRUtPMvCfn6IiLCJzY3kiOiJhdXRvIiwic25pIjoiIiwidGxzIjoiIiwidHlwZSI6Ii0tLSIsInYiOiIyIn0=",
      "V2Ray": {
        "V2RayType": 1,
        "V2RayHost": "ipa.litronx.xyz",
        "UUID": "57d47754-e683-44fb-91cf-1987a28a5175",
        "PATH": "/vmess",
        "DNSMode": 0
      }
    },
    {
      "Name": "🇳🇱[فودافون سوشيال ZEKO] ss-NL • 82.38.31.216",
      "SNIHost": "82.38.31.216",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (SS)",
      "TunnelType": 9,
      "Uri": "ss://Y2hhY2hhMjAtaWV0Zi1wb2x5MTMwNTprMWRCT21PQjRvcWk3VW1wMzdhMWJR@82.38.31.216:8080#%F0%9F%87%B3%F0%9F%87%B1%5B%D9%81%D9%88%D8%AF%D8%A7%D9%81%D9%88%D9%86%20%D8%B3%D9%88%D8%B4%D9%8A%D8%A7%D9%84%20ZEKO%5D%20ss-NL",
      "V2Ray": {
        "V2RayType": 4,
        "V2RayHost": "82.38.31.216",
        "UUID": "Y2hhY2hhMjAtaWV0Zi1wb2x5MTMwNTprMWRCT21PQjRvcWk3VW1wMzdhMWJR",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO976 (easternbank.ap.gateway.mastercard.com) • easternbank.ap.gateway.mastercard.com",
      "SNIHost": "easternbank.ap.gateway.mastercard.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://30gbchanneltriall1655@146.59.103.71:443?security=tls&alpn=h2&headerType=none&fp=chrome&type=tcp&sni=easternbank.ap.gateway.mastercard.com#ZEKO976",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "easternbank.ap.gateway.mastercard.com",
        "UUID": "30gbchanneltriall1655",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO2🟢 (ipa.litronx.xyz) • ipa.litronx.xyz",
      "SNIHost": "ipa.litronx.xyz",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VMESS)",
      "TunnelType": 9,
      "Uri": "vmess://eyJhZGQiOiJtb3NzLmdvdi5lZyIsImFpZCI6IjAiLCJhbHBuIjoiIiwiZnAiOiIiLCJob3N0IjoiaXBhLmxpdHJvbngueHl6IiwiaWQiOiI1N2Q0Nzc1NC1lNjgzLTQ0ZmItOTFjZi0xOTg3YTI4YTUxNzUiLCJuZXQiOiJ3cyIsInBhdGgiOiIvdm1lc3MiLCJwb3J0IjoiODA4MCIsInBzIjoiWkVLTzLwn5+iIiwic2N5IjoiYXV0byIsInNuaSI6IiIsInRscyI6IiIsInR5cGUiOiItLS0iLCJ2IjoiMiJ9",
      "V2Ray": {
        "V2RayType": 1,
        "V2RayHost": "ipa.litronx.xyz",
        "UUID": "57d47754-e683-44fb-91cf-1987a28a5175",
        "PATH": "/vmess",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO976 (ap.gateway.mastercard.com) • ap.gateway.mastercard.com",
      "SNIHost": "ap.gateway.mastercard.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://30gbchanneltriall1655@146.59.103.71:443?security=tls&alpn=h2&headerType=none&fp=chrome&type=tcp&sni=ap.gateway.mastercard.com#ZEKO976",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "ap.gateway.mastercard.com",
        "UUID": "30gbchanneltriall1655",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO_» • oauth2.gbp.ma",
      "SNIHost": "oauth2.gbp.ma",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://1afe3188-3c17-4fcf-ad94-652d508ab7a1@206.189.144.100:443?security=tls&encryption=none&headerType=none&type=tcp&sni=oauth2.gbp.ma#ZEKO_%C2%BB",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "206.189.144.100",
        "UUID": "1afe3188-3c17-4fcf-ad94-652d508ab7a1",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO_» • easternbank.ap.gateway.mastercard.com",
      "SNIHost": "easternbank.ap.gateway.mastercard.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://1afe3188-3c17-4fcf-ad94-652d508ab7a1@206.189.144.100:443?security=tls&encryption=none&headerType=none&type=tcp&sni=easternbank.ap.gateway.mastercard.com#ZEKO_%C2%BB",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "206.189.144.100",
        "UUID": "1afe3188-3c17-4fcf-ad94-652d508ab7a1",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO_» • 3ds.mdp-eg.com",
      "SNIHost": "3ds.mdp-eg.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://1afe3188-3c17-4fcf-ad94-652d508ab7a1@206.189.144.100:443?security=tls&encryption=none&headerType=none&type=tcp&sni=3ds.mdp-eg.com#ZEKO_%C2%BB",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "206.189.144.100",
        "UUID": "1afe3188-3c17-4fcf-ad94-652d508ab7a1",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "[أستاذك ZEKO⚡] CA • hhlfy.twiladaphne.ndjp.net",
      "SNIHost": "hhlfy.twiladaphne.ndjp.net",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://e5cc16a6-ea42-46b2-82ae-ad2157e1641b@104.18.6.178:2082?path=%2Ffp&security=none&encryption=none&host=hhlfy.twiladaphne.ndjp.net&type=ws#%5B%D8%A3%D8%B3%D8%AA%D8%A7%D8%B0%D9%83%20ZEKO%E2%9A%A1%5D%20CA",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "hhlfy.twiladaphne.ndjp.net",
        "UUID": "e5cc16a6-ea42-46b2-82ae-ad2157e1641b",
        "PATH": "/fp",
        "DNSMode": 0
      }
    },
    {
      "Name": "[أستاذك ZEKO⚡] CA • hhlfy.twiladaphne.ndjp.net",
      "SNIHost": "hhlfy.twiladaphne.ndjp.net",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://e5cc16a6-ea42-46b2-82ae-ad2157e1641b@experimental.speedtest.net:2082?path=%2Ffp&security=none&encryption=none&host=hhlfy.twiladaphne.ndjp.net&type=ws#%5B%D8%A3%D8%B3%D8%AA%D8%A7%D8%B0%D9%83%20ZEKO%E2%9A%A1%5D%20CA",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "hhlfy.twiladaphne.ndjp.net",
        "UUID": "e5cc16a6-ea42-46b2-82ae-ad2157e1641b",
        "PATH": "/fp",
        "DNSMode": 0
      }
    },
    {
      "Name": "[أستاذك ZEKO⚡] CA • hhlfy.twiladaphne.ndjp.net",
      "SNIHost": "hhlfy.twiladaphne.ndjp.net",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://e5cc16a6-ea42-46b2-82ae-ad2157e1641b@ahang-alpha.ir:2082?path=%2Ffp&security=none&encryption=none&host=hhlfy.twiladaphne.ndjp.net&type=ws#%5B%D8%A3%D8%B3%D8%AA%D8%A7%D8%B0%D9%83%20ZEKO%E2%9A%A1%5D%20CA",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "hhlfy.twiladaphne.ndjp.net",
        "UUID": "e5cc16a6-ea42-46b2-82ae-ad2157e1641b",
        "PATH": "/fp",
        "DNSMode": 0
      }
    },
    {
      "Name": "vip (www.nagwa.com.etis.bahgat.indevs.in) • www.nagwa.com.etis.bahgat.indevs.in",
      "SNIHost": "www.nagwa.com.etis.bahgat.indevs.in",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VMESS)",
      "TunnelType": 9,
      "Uri": "vmess://eyJhZGQiOiJ3d3cubmFnd2EuY29tIiwiYWlkIjoiMCIsImFscG4iOiIiLCJmcCI6IiIsImhvc3QiOiJ3d3cubmFnd2EuY29tLmV0aXMuYmFoZ2F0LmluZGV2cy5pbiIsImlkIjoiZDQ0ODQ0ODgtYjM4My0xMWYxLThlMWYtNjM0MzQwMWZiOWQ4IiwibmV0Ijoid3MiLCJwYXRoIjoiL3ZwbmphbnRpdCIsInBvcnQiOiI4MCIsInBzIjoidmlwIiwic2N5IjoiYXV0byIsInNuaSI6IiIsInRscyI6IiIsInR5cGUiOiItLS0iLCJ2IjoiMiJ9",
      "V2Ray": {
        "V2RayType": 1,
        "V2RayHost": "www.nagwa.com.etis.bahgat.indevs.in",
        "UUID": "d4484488-b383-11f1-8e1f-6343401fb9d8",
        "PATH": "/vpnjantit",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO (Google.com) • Google.com",
      "SNIHost": "Google.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@66.163.127.215:443?security=tls&headerType=none&type=tcp&sni=Google.com#ZEKO",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "Google.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO (smarty.co.uk) • smarty.co.uk",
      "SNIHost": "smarty.co.uk",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@216.238.104.154:443?security=tls&headerType=none&type=tcp&sni=smarty.co.uk#ZEKO",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "smarty.co.uk",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO (a-trust.at) • a-trust.at",
      "SNIHost": "a-trust.at",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@66.163.112.13:443?security=tls&headerType=none&type=tcp&sni=a-trust.at#ZEKO",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "a-trust.at",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ببجي = ZEKO (store.epicgames.com) • store.epicgames.com",
      "SNIHost": "store.epicgames.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://9f49e514-ff69-4510-a2d2-2c11f74c5352@tipsdunya.com:8443?security=tls&headerType=none&type=tcp&sni=store.epicgames.com#%D8%A8%D8%A8%D8%AC%D9%8A%20%3D%20ZEKO",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "store.epicgames.com",
        "UUID": "9f49e514-ff69-4510-a2d2-2c11f74c5352",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (www.my-od.facebook.com) • www.my-od.facebook.com",
      "SNIHost": "www.my-od.facebook.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=www.my-od.facebook.com#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "www.my-od.facebook.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (faq.whatsapp.com) • faq.whatsapp.com",
      "SNIHost": "faq.whatsapp.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=faq.whatsapp.com#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "faq.whatsapp.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (business.tiktok.com) • business.tiktok.com",
      "SNIHost": "business.tiktok.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=business.tiktok.com#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "business.tiktok.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (cms.virginmobile.sa) • cms.virginmobile.sa",
      "SNIHost": "cms.virginmobile.sa",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=cms.virginmobile.sa#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "cms.virginmobile.sa",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (compass-service-prod.ecosec.on.epicgames.com) • compass-service-prod.ecosec.on.epicgames.com",
      "SNIHost": "compass-service-prod.ecosec.on.epicgames.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=compass-service-prod.ecosec.on.epicgames.com#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "compass-service-prod.ecosec.on.epicgames.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO (alt13.yt3.ggpht.com) • alt13.yt3.ggpht.com",
      "SNIHost": "alt13.yt3.ggpht.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@216.238.104.154:443?security=tls&headerType=none&type=tcp&sni=alt13.yt3.ggpht.com#ZEKO",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "alt13.yt3.ggpht.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "ZEKO= تحويل ميجات (www.gossipglove.com) • www.gossipglove.com",
      "SNIHost": "www.gossipglove.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (TROJAN)",
      "TunnelType": 9,
      "Uri": "trojan://0ab6c98dae3b48e8b9c4a776b6c9c19a@45.63.30.142:443?security=tls&headerType=none&type=tcp&sni=www.gossipglove.com#ZEKO%3D%20%D8%AA%D8%AD%D9%88%D9%8A%D9%84%20%D9%85%D9%8A%D8%AC%D8%A7%D8%AA",
      "V2Ray": {
        "V2RayType": 2,
        "V2RayHost": "www.gossipglove.com",
        "UUID": "0ab6c98dae3b48e8b9c4a776b6c9c19a",
        "PATH": "/",
        "DNSMode": 0
      }
    },
    {
      "Name": "Server  - VIPV2 (1) • gr2.grantbantom.com",
      "SNIHost": "gr2.grantbantom.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://c1af7975-db67-407f-a194-38d70d545618@gr2.grantbantom.com:443?path=/dkws&security=tls&encryption=none&host=gr2.grantbantom.com&type=ws&sni=gr2.grantbantom.com#Server%20%20-%20VIPV2%20%281%29",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "gr2.grantbantom.com",
        "UUID": "c1af7975-db67-407f-a194-38d70d545618",
        "PATH": "/dkws",
        "DNSMode": 0
      }
    },
    {
      "Name": "Server  - VIPV2 (2) • gr2.grantbantom.com",
      "SNIHost": "gr2.grantbantom.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://c1af7975-db67-407f-a194-38d70d545618@gr2.grantbantom.com:443?path=/dkws&security=tls&encryption=none&host=gr2.grantbantom.com&type=ws&sni=gr2.grantbantom.com#Server%20%20-%20VIPV2%20%282%29",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "gr2.grantbantom.com",
        "UUID": "c1af7975-db67-407f-a194-38d70d545618",
        "PATH": "/dkws",
        "DNSMode": 0
      }
    },
    {
      "Name": "Server  - VIPV2 (3) • gr2.grantbantom.com",
      "SNIHost": "gr2.grantbantom.com",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://c1af7975-db67-407f-a194-38d70d545618@gr2.grantbantom.com:443?path=/dkws&security=tls&encryption=none&host=gr2.grantbantom.com&type=ws&sni=gr2.grantbantom.com#Server%20%20-%20VIPV2%20%283%29",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "gr2.grantbantom.com",
        "UUID": "c1af7975-db67-407f-a194-38d70d545618",
        "PATH": "/dkws",
        "DNSMode": 0
      }
    },
    {
      "Name": "Server  - VIPV2 (4) • freeceshi6.frii.site",
      "SNIHost": "freeceshi6.frii.site",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://53bbdad4-2f4e-45db-8df4-fa491a6a7227@freeceshi6.frii.site:443?path=/proxyip%3DProxyIP.JP.CMLiussss.net&security=tls&encryption=none&host=freeceshi6.frii.site&type=ws&sni=freeceshi6.frii.site#Server%20%20-%20VIPV2%20%284%29",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "freeceshi6.frii.site",
        "UUID": "53bbdad4-2f4e-45db-8df4-fa491a6a7227",
        "PATH": "/proxyip=ProxyIP.JP.CMLiussss.net",
        "DNSMode": 0
      }
    },
    {
      "Name": "Server  - VIPV2 (5) • freeceshi6.frii.site",
      "SNIHost": "freeceshi6.frii.site",
      "Payload": "",
      "ServerProtocol": 3,
      "Info": "ZEKO Verified Ready (VLESS)",
      "TunnelType": 9,
      "Uri": "vless://53bbdad4-2f4e-45db-8df4-fa491a6a7227@freeceshi6.frii.site:443?path=/proxyip%3DProxyIP.JP.CMLiussss.net&security=tls&encryption=none&host=freeceshi6.frii.site&type=ws&sni=freeceshi6.frii.site#Server%20%20-%20VIPV2%20%285%29",
      "V2Ray": {
        "V2RayType": 3,
        "V2RayHost": "freeceshi6.frii.site",
        "UUID": "53bbdad4-2f4e-45db-8df4-fa491a6a7227",
        "PATH": "/proxyip=ProxyIP.JP.CMLiussss.net",
        "DNSMode": 0
      }
    }
  ]
}
''';
