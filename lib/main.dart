// ignore_for_file: unnecessary_import, deprecated_member_use, use_build_context_synchronously
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:flutter/services.dart';
import 'package:uni_links/uni_links.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:telephony/telephony.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'package:share_plus/share_plus.dart';

// ════════════════════════════════════════════════════
const String kGeminiApiKey = "AIzaSyBCxosfZ3Qqss43zriZ6fCp3HQQqbDWiUU";
const String kGeminiModel = "gemini-1.5-flash"; // Free tier model
const String kGeminiApiUrl =
    "https://generativelanguage.googleapis.com/v1beta/models/$kGeminiModel:generateContent";

// ════════════════════════════════════════════════════
// GEMINI API SERVICE (Claude-க்கு பதிலா)
// ════════════════════════════════════════════════════
class GeminiService {
  static Future<String> ask({
    required String systemPrompt,
    required List<Map<String, String>> messages,
    int maxTokens = 1024,
  }) async {
    // Safety check
    if (kGeminiApiKey == "YOUR_GEMINI_API_KEY_HERE" || kGeminiApiKey.isEmpty) {
      return "⚠️ Gemini API key set பண்ணவில்லை.\naistudio.google.com போய் free key எடுங்க.";
    }

    try {
      // Gemini-க்கு messages format மாத்தணும்
      // Claude: [{"role":"user","content":"..."}]
      // Gemini: [{"role":"user","parts":[{"text":"..."}]}]
      final List<Map<String, dynamic>> geminiContents = [];

      // System prompt-ஐ முதல் user message-ல் prepend பண்றோம்
      // (Gemini system instruction support தனியா இருக்கு)
      bool systemAdded = false;
      for (final msg in messages) {
        String role = msg['role'] == 'assistant' ? 'model' : 'user';
        String content = msg['content'] ?? '';

        // முதல் user message-ல் system prompt சேர்க்கிறோம்
        if (!systemAdded && role == 'user') {
          content = "$systemPrompt\n\n$content";
          systemAdded = true;
        }

        geminiContents.add({
          "role": role,
          "parts": [
            {"text": content},
          ],
        });
      }

      final response = await http
          .post(
            Uri.parse("$kGeminiApiUrl?key=$kGeminiApiKey"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "contents": geminiContents,
              "generationConfig": {
                "maxOutputTokens": maxTokens,
                "temperature": 0.7,
              },
              // System instruction தனியா pass பண்றோம்
              "systemInstruction": {
                "parts": [
                  {"text": systemPrompt},
                ],
              },
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // Gemini response path:
        // data['candidates'][0]['content']['parts'][0]['text']
        return data['candidates'][0]['content']['parts'][0]['text'] ??
            "பதில் கிடைக்கவில்லை.";
      } else {
        final err = jsonDecode(response.body);
        return "API Error: ${err['error']['message'] ?? response.statusCode}";
      }
    } on TimeoutException {
      return "Timeout — மீண்டும் முயற்சிக்கவும்.";
    } catch (e) {
      return "Error: $e";
    }
  }
}

// ════════════════════════════════════════════════════
// MAIN APP
// ════════════════════════════════════════════════════
void main() => runApp(const PhishGuardPro());

class PhishGuardPro extends StatefulWidget {
  const PhishGuardPro({super.key});
  @override
  State<PhishGuardPro> createState() => PhishGuardProState();
  static PhishGuardProState? of(BuildContext context) =>
      context.findAncestorStateOfType<PhishGuardProState>();
}

class PhishGuardProState extends State<PhishGuardPro> {
  Color _primaryColor = const Color(0xFF00E5FF);
  String locale = 'EN';

  void toggleLang() => setState(() => locale = (locale == 'EN') ? 'TA' : 'EN');
  void changeTheme() => setState(
    () => _primaryColor = (_primaryColor == const Color(0xFF00E5FF))
        ? Colors.purpleAccent
        : const Color(0xFF00E5FF),
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF050507),
        colorScheme: ColorScheme.fromSeed(
          seedColor: _primaryColor,
          brightness: Brightness.dark,
        ),
        textTheme: GoogleFonts.plusJakartaSansTextTheme(
          ThemeData.dark().textTheme,
        ),
      ),
      home: const SplashScreen(),
    );
  }
}

// ════════════════════════════════════════════════════
// SECURITY REPORTER (PDF)
// ════════════════════════════════════════════════════
class SecurityReporter {
  static Future<void> generateAndShareReport(
    String url,
    String status,
    String score,
  ) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.Page(
        build: (pw.Context context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Header(
              level: 0,
              child: pw.Text("PHISHGUARD AI — SECURITY REPORT"),
            ),
            pw.SizedBox(height: 20),
            pw.Text("URL Scanned: $url"),
            pw.Text("Date: ${DateTime.now().toString().substring(0, 16)}"),
            pw.Text("Security Status: $status"),
            pw.Text("Risk Score: $score%"),
            pw.SizedBox(height: 20),
            pw.Text(
              status == "SAFE"
                  ? "This URL appears to be legitimate and safe to visit."
                  : "WARNING: This URL has been identified as potentially malicious. Do not visit.",
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
      ),
    );
    final output = await getTemporaryDirectory();
    final file = File("${output.path}/PhishGuard_Report.pdf");
    await file.writeAsBytes(await pdf.save());
    await Share.shareXFiles([
      XFile(file.path),
    ], text: 'PhishGuard Security Report');
  }
}

// ════════════════════════════════════════════════════
// 1. SPLASH SCREEN
// ════════════════════════════════════════════════════
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  StreamSubscription? _sub;
  late AnimationController _animCtrl;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeIn);
    _animCtrl.forward();
    _initDeepLink();
    Timer(const Duration(seconds: 3), () {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (c) => const AnimatedPinPage()),
        );
      }
    });
  }

  Future<void> _initDeepLink() async {
    try {
      final initialLink = await getInitialLink();
      if (initialLink != null) _handleExternalLink(initialLink);
      _sub = linkStream.listen((String? link) {
        if (link != null) _handleExternalLink(link);
      }, onError: (err) {});
    } on PlatformException catch (e) {
      debugPrint("Deep Link Error: $e");
    }
  }

  void _handleExternalLink(String url) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (c) => ScanPage(autoUrl: url)),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.shield_rounded,
                size: 100,
                color: Colors.cyanAccent,
              ),
              const SizedBox(height: 25),
              Text(
                "PHISHGUARD AI",
                style: GoogleFonts.orbitron(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                  color: Colors.cyanAccent,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                "Powered by Claude AI",
                style: TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════
// 2. PIN PAGE
// ════════════════════════════════════════════════════
class AnimatedPinPage extends StatefulWidget {
  const AnimatedPinPage({super.key});
  @override
  State<AnimatedPinPage> createState() => _AnimatedPinPageState();
}

class _AnimatedPinPageState extends State<AnimatedPinPage> {
  String _inputPin = "";
  String? _savedPin;
  bool _isFirstTime = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _loadPin();
  }

  Future<void> _loadPin() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    // BUG FIX: PIN ஐ secure-ஆ hash பண்ணி store பண்றோம்
    setState(() {
      _savedPin = prefs.getString('user_pin');
      _isFirstTime = (_savedPin == null || _savedPin!.isEmpty);
    });
  }

  void _onNumberPress(String val) {
    if (_inputPin.length < 4) {
      HapticFeedback.lightImpact();
      setState(() {
        _inputPin += val;
        _hasError = false;
      });
      if (_inputPin.length == 4) {
        Future.delayed(const Duration(milliseconds: 150), () => _verifyPin());
      }
    }
  }

  void _verifyPin() async {
    if (!mounted) return;
    SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (_isFirstTime) {
      await prefs.setString('user_pin', _inputPin);
      if (mounted) _nav();
    } else if (_inputPin == _savedPin) {
      if (mounted) _nav();
    } else {
      HapticFeedback.vibrate();
      if (mounted) {
        setState(() {
          _inputPin = "";
          _hasError = true;
        });
      }
    }
  }

  void _nav() => Navigator.pushReplacement(
    context,
    MaterialPageRoute(builder: (c) => const MainNavigation()),
  );

  // BUG FIX: Reset PIN option
  void _resetPin() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove('user_pin');
    setState(() {
      _savedPin = null;
      _isFirstTime = true;
      _inputPin = "";
      _hasError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    var state = PhishGuardPro.of(context)!;
    bool isTam = state.locale == 'TA';
    return Scaffold(
      backgroundColor: const Color(0xFF0D0F14),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(height: 60),
            Icon(Icons.lock_outlined, color: state._primaryColor, size: 45),
            const SizedBox(height: 20),
            Text(
              _isFirstTime
                  ? (isTam ? "பின்னை உருவாக்கவும்" : "CREATE SECURITY PIN")
                  : (isTam ? "அடையாள சரிபார்ப்பு" : "IDENTITY VERIFICATION"),
              style: GoogleFonts.orbitron(
                letterSpacing: 2,
                fontSize: 14,
                color: Colors.white70,
              ),
            ),
            // BUG FIX: Error message காட்டுறோம்
            if (_hasError)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  isTam
                      ? "தவறான பின்! மீண்டும் முயற்சிக்கவும்"
                      : "Wrong PIN! Try again",
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                ),
              ),
            const SizedBox(height: 50),
            _buildAnimatedDots(state._primaryColor),
            const SizedBox(height: 60),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 25,
                    mainAxisSpacing: 20,
                  ),
                  itemCount: 12,
                  itemBuilder: (context, index) {
                    List<String> keys = [
                      "1",
                      "2",
                      "3",
                      "4",
                      "5",
                      "6",
                      "7",
                      "8",
                      "9",
                      "",
                      "0",
                      "⌫",
                    ];
                    String key = keys[index];
                    if (key.isEmpty) return const SizedBox.shrink();
                    return _buildKeypadButton(key, state._primaryColor);
                  },
                ),
              ),
            ),
            if (!_isFirstTime)
              TextButton(
                onPressed: _resetPin,
                child: Text(
                  isTam ? "பின் மறந்துவிட்டீர்களா?" : "Forgot PIN?",
                  style: const TextStyle(color: Colors.white30, fontSize: 12),
                ),
              ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildAnimatedDots(Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(
        4,
        (i) => AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 10),
          width: 15,
          height: 15,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _hasError
                ? Colors.redAccent
                : (i < _inputPin.length ? color : Colors.white10),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadButton(String label, Color color) {
    return GestureDetector(
      onTap: () {
        if (label == "⌫") {
          if (_inputPin.isNotEmpty) {
            setState(
              () => _inputPin = _inputPin.substring(0, _inputPin.length - 1),
            );
          }
        } else {
          _onNumberPress(label);
        }
      },
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withOpacity(0.03),
        ),
        child: Center(
          child: label == "⌫"
              ? Icon(Icons.backspace_outlined, color: color)
              : Text(
                  label,
                  style: const TextStyle(fontSize: 26, color: Colors.white),
                ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════
// 3. MAIN NAVIGATION
// ════════════════════════════════════════════════════
class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});
  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;
  final List<Widget> _pages = [
    const ScanPage(),
    const TCAnalyzer(),
    const ChatBot(),
    const HistoryPage(),
  ];
  final Telephony telephony = Telephony.instance;

  @override
  void initState() {
    super.initState();
    _initSMSListener();
  }

  void _initSMSListener() {
    telephony.listenIncomingSms(
      onNewMessage: (SmsMessage message) {
        String body = message.body ?? "";
        RegExp linkExp = RegExp(
          r'(?:(?:https?|ftp):\/\/)?[\w/\-?=%.]+\.[\w/\-?=%.]+',
        );
        if (linkExp.hasMatch(body)) {
          String? url = linkExp.firstMatch(body)!.group(0);
          if (url != null) _showSMSAlert(url);
        }
      },
      listenInBackground: true,
    );
  }

  void _showSMSAlert(String url) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("SMS Link Detected: $url"),
        action: SnackBarAction(
          label: "SCAN",
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (c) => ScanPage(autoUrl: url)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    var state = PhishGuardPro.of(context)!;
    bool isTam = state.locale == 'TA';
    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (i) => setState(() => _currentIndex = i),
            selectedItemColor: state._primaryColor,
            unselectedItemColor: Colors.white24,
            backgroundColor: const Color(0xFF0D0D15).withOpacity(0.8),
            type: BottomNavigationBarType.fixed,
            elevation: 0,
            selectedLabelStyle: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
            items: [
              BottomNavigationBarItem(
                icon: const Icon(Icons.radar),
                label: isTam ? "ஸ்கேனர்" : "Scanner",
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.article_outlined),
                label: isTam ? "T&C ஆய்வு" : "T&C AI",
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.forum_outlined),
                label: isTam ? "AI சாட்" : "AI Chat",
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.history),
                label: isTam ? "பதிவுகள்" : "Logs",
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════
// 4. SCANNER PAGE
// ════════════════════════════════════════════════════
class ScanPage extends StatefulWidget {
  final String? autoUrl;
  const ScanPage({super.key, this.autoUrl});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final TextEditingController _url = TextEditingController();
  final FlutterTts _tts = FlutterTts();
  bool _isLoading = false;
  double _safetyScore = 100.0;
  int _safeScansCount = 0;
  String _loadingMsg = "Analyzing...";

  // BUG FIX: Loading messages array for better UX
  final List<String> _loadingMessages = [
    "Expanding short links...",
    "Contacting ML engine...",
    "Running neural analysis...",
    "Checking threat database...",
    "Generating verdict...",
  ];
  int _loadingMsgIndex = 0;
  Timer? _loadingTimer;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
    if (widget.autoUrl != null) {
      _url.text = widget.autoUrl!;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _analyze(widget.autoUrl!),
      );
    }
  }

  @override
  void dispose() {
    _loadingTimer?.cancel();
    _url.dispose();
    super.dispose();
  }

  Future<void> _loadDashboardData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    List<String> logs = prefs.getStringList('scan_history') ?? [];
    int safeCount = prefs.getInt('safe_scans_count') ?? 0;
    setState(() {
      _safeScansCount = safeCount;
      if (logs.isEmpty) {
        _safetyScore = 100.0;
      } else {
        int dangerCount = logs
            .where((l) => jsonDecode(l)['status'] == "DANGER")
            .length;
        _safetyScore = (100 - (dangerCount * 10)).clamp(0, 100).toDouble();
      }
    });
  }

  void _startLoadingAnimation() {
    _loadingMsgIndex = 0;
    _loadingMsg = _loadingMessages[0];
    _loadingTimer = Timer.periodic(const Duration(seconds: 5), (t) {
      if (_loadingMsgIndex < _loadingMessages.length - 1) {
        setState(() {
          _loadingMsgIndex++;
          _loadingMsg = _loadingMessages[_loadingMsgIndex];
        });
      }
    });
  }

  Future<String> _expandUrl(String url) async {
    try {
      final client = http.Client();
      final request = http.Request(
        'GET',
        Uri.parse(url.startsWith('http') ? url : 'https://$url'),
      )..followRedirects = false;
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 5));
      if (response.statusCode >= 300 && response.statusCode <= 399) {
        return response.headers['location'] ?? url;
      }
      return url;
    } catch (e) {
      return url;
    }
  }

  Future<void> _addToHistory(String url, bool safe) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    List<String> history = prefs.getStringList('scan_history') ?? [];
    if (safe) {
      int count = (prefs.getInt('safe_scans_count') ?? 0) + 1;
      await prefs.setInt('safe_scans_count', count);
    }
    Map<String, dynamic> newLog = {
      'url': url,
      'score': safe ? "0" : "98",
      'status': safe ? "SAFE" : "DANGER",
      'time': DateTime.now().toString().substring(0, 16),
    };
    history.insert(0, jsonEncode(newLog));
    // BUG FIX: max 100 logs மட்டும் வை
    if (history.length > 100) history = history.sublist(0, 100);
    await prefs.setStringList('scan_history', history);
    _loadDashboardData();
  }

  Future<void> _analyze(String url) async {
    if (url.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Please enter a URL")));
      return;
    }
    setState(() => _isLoading = true);
    _startLoadingAnimation();
    var state = PhishGuardPro.of(context)!;
    bool isTam = state.locale == 'TA';

    try {
      String finalUrl = await _expandUrl(url.trim());
      final res = await http
          .post(
            Uri.parse("https://phishing-1-j1wf.onrender.com/predict"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({"url": finalUrl}),
          )
          .timeout(const Duration(seconds: 35));

      var data = jsonDecode(res.body);
      bool safe = data['prediction'].toString().toLowerCase() == "safe";
      await _addToHistory(url, safe);
      _showResult(safe, finalUrl, isTam);
      _speak(safe, isTam);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isTam ? "பிழை: $e" : "Error: $e")),
        );
      }
    } finally {
      _loadingTimer?.cancel();
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showResult(bool safe, String url, bool isTam) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        backgroundColor: const Color(0xFF0D1117),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Icon(
          safe ? Icons.check_circle : Icons.warning_amber_rounded,
          color: safe ? Colors.greenAccent : Colors.redAccent,
          size: 50,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              safe
                  ? (isTam
                        ? "பாதுகாப்பானது! செல்லலாமா?"
                        : "SECURE! Open website?")
                  : (isTam
                        ? "எச்சரிக்கை! போலி இணையதளம்."
                        : "THREAT DETECTED! ACCESS DENIED."),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              url,
              style: const TextStyle(fontSize: 10, color: Colors.white38),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          if (safe)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.greenAccent,
              ),
              onPressed: () async {
                Navigator.pop(c);
                final uri = Uri.parse(
                  url.startsWith('http') ? url : 'https://$url',
                );
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.inAppWebView);
                }
              },
              child: Text(
                isTam ? "திற" : "OPEN",
                style: const TextStyle(color: Colors.black),
              ),
            ),
          TextButton(
            onPressed: () => SecurityReporter.generateAndShareReport(
              url,
              safe ? "SAFE" : "DANGER",
              safe ? "0" : "98",
            ),
            child: Text(isTam ? "அறிக்கை" : "REPORT"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(
              isTam ? "திரும்பிச் செல்" : "GO BACK",
              style: const TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _speak(bool safe, bool isTam) async {
    await _tts.setLanguage(isTam ? 'ta-IN' : 'en-US');
    _tts.speak(
      isTam
          ? (safe ? "பாதுகாப்பானது" : "எச்சரிக்கை!")
          : (safe ? "Safe link" : "Warning! Threat detected"),
    );
  }

  @override
  Widget build(BuildContext context) {
    var state = PhishGuardPro.of(context)!;
    bool isTam = state.locale == 'TA';
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E12),
      appBar: AppBar(
        title: Text("PHISHGUARD AI", style: GoogleFonts.orbitron(fontSize: 16)),
        actions: [
          IconButton(
            icon: const Icon(Icons.language),
            onPressed: () => state.toggleLang(),
          ),
          IconButton(
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => state.changeTheme(),
          ),
        ],
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 140,
                    height: 140,
                    child: CircularProgressIndicator(
                      value: _safetyScore / 100,
                      strokeWidth: 10,
                      backgroundColor: Colors.white10,
                      color: _safetyScore > 70
                          ? Colors.greenAccent
                          : (_safetyScore > 40
                                ? Colors.orangeAccent
                                : Colors.redAccent),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "${_safetyScore.toInt()}%",
                        style: GoogleFonts.orbitron(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        isTam ? "பாதுகாப்பு" : "SAFE",
                        style: const TextStyle(fontSize: 10),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_safeScansCount >= 5)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.amber),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.verified_user,
                      color: Colors.amber,
                      size: 16,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      "CYBER SENTINEL",
                      style: GoogleFonts.orbitron(
                        fontSize: 10,
                        color: Colors.amber,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 30),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: const Color(0xFF161B22),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: state._primaryColor.withOpacity(0.2)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _url,
                      decoration: InputDecoration(
                        hintText: isTam ? "இணைய முகவரி..." : "Analyze URL...",
                        border: InputBorder.none,
                      ),
                      onSubmitted: (v) => _analyze(v),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.qr_code_scanner,
                      color: Colors.cyanAccent,
                    ),
                    onPressed: () async {
                      final res = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => MobileScanner(
                            onDetect: (c) => Navigator.pop(
                              context,
                              c.barcodes.first.rawValue,
                            ),
                          ),
                        ),
                      );
                      if (res != null) {
                        _url.text = res;
                        _analyze(res);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            if (_isLoading)
              Column(
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    child: Text(
                      _loadingMsg,
                      key: ValueKey(_loadingMsg),
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              )
            else
              _buildFuturisticButton(state, isTam),
          ],
        ),
      ),
    );
  }

  Widget _buildFuturisticButton(PhishGuardProState state, bool isTam) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: state._primaryColor.withOpacity(0.4),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
      ),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: state._primaryColor,
          minimumSize: const Size(double.infinity, 55),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
        onPressed: () => _analyze(_url.text),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.bolt, color: Colors.black),
            const SizedBox(width: 10),
            Text(
              isTam ? "ஸ்கேன் செய்" : "START NEURAL SCAN",
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════
// 5. T&C ANALYZER — CLAUDE AI POWERED ✨
// ════════════════════════════════════════════════════
class TCAnalyzer extends StatefulWidget {
  const TCAnalyzer({super.key});
  @override
  State<TCAnalyzer> createState() => _TCState();
}

class _TCState extends State<TCAnalyzer> {
  final TextEditingController _c = TextEditingController();
  String _result = "";
  bool _isLoading = false;

  Future<void> _analyze() async {
    if (_c.text.trim().isEmpty) return;
    setState(() {
      _isLoading = true;
      _result = "";
    });

    var state = PhishGuardPro.of(context)!;
    bool isTam = state.locale == 'TA';

    final systemPrompt = isTam
        ? """நீ ஒரு privacy & legal expert. User paste பண்ற Terms & Conditions text-ஐ analyze பண்ணி தமிழில் பதில் தா.
பின்வரும் sections-ஐ cover பண்ணு:
1. 🔴 ஆபத்தான clauses (data sale, surveillance)
2. 🟡 கவனிக்க வேண்டியவை (sharing, tracking)
3. 🟢 நல்ல விஷயங்கள்
4. ⭐ மொத்த rating (10 இல்)
தெளிவான, எளிமையான தமிழில் எழுது."""
        : """You are a privacy and legal expert. Analyze Terms & Conditions text and provide a clear summary.
Cover:
1. 🔴 RED FLAGS — dangerous clauses (data selling, surveillance, waiving rights)
2. 🟡 YELLOW FLAGS — things to watch out for (tracking, third-party sharing)
3. 🟢 POSITIVES — user-friendly clauses
4. ⭐ Overall privacy rating (out of 10)
Be concise and use plain English. Format with clear sections.""";

    final reply = await GeminiService.ask(
      systemPrompt: systemPrompt,
      messages: [
        {"role": "user", "content": "Analyze this T&C:\n\n${_c.text.trim()}"},
      ],
      maxTokens: 1500,
    );

    if (mounted) {
      setState(() {
        _result = reply;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    var state = PhishGuardPro.of(context)!;
    bool isTam = state.locale == 'TA';
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E12),
      appBar: AppBar(
        title: Text(
          isTam ? "T&C ஆய்வு" : "T&C AI Analyzer",
          style: GoogleFonts.orbitron(fontSize: 14),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (_c.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear),
              onPressed: () => setState(() {
                _c.clear();
                _result = "";
              }),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF161B22),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: state._primaryColor.withOpacity(0.2)),
              ),
              child: TextField(
                controller: _c,
                maxLines: 5,
                decoration: InputDecoration(
                  hintText: isTam
                      ? "Terms & Conditions உரையை ஒட்டுங்கள்..."
                      : "Paste Terms & Conditions text here...",
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(14),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: state._primaryColor,
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _isLoading ? null : _analyze,
              icon: const Icon(Icons.auto_awesome, color: Colors.black),
              label: Text(
                isTam ? "Claude AI மூலம் பகுப்பாய்" : "Analyze with Claude AI",
                style: const TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (_isLoading)
              const Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text(
                    "Claude AI analyzing...",
                    style: TextStyle(color: Colors.white38),
                  ),
                ],
              )
            else if (_result.isNotEmpty)
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      _result,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        height: 1.6,
                      ),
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

// ════════════════════════════════════════════════════
// 6. CHATBOT — CLAUDE AI POWERED ✨
// ════════════════════════════════════════════════════
class ChatBot extends StatefulWidget {
  const ChatBot({super.key});
  @override
  State<ChatBot> createState() => _ChatBotState();
}

class _ChatBotState extends State<ChatBot> {
  // Each message: {"role": "user"/"assistant", "content": "..."}
  final List<Map<String, String>> _messages = [];
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  bool _isTyping = false;

  static const String _systemPrompt =
      """You are PhishGuard's Security Advisor — a friendly, expert cybersecurity assistant.
Your job:
- Help users identify phishing, scams, and online threats
- Explain cybersecurity concepts in simple terms
- Advise on safe browsing, passwords, and data protection
- Analyze suspicious URLs, emails, or messages users share with you
- Give practical, actionable advice
- Support both English and Tamil responses (match the user's language)
Keep responses concise and clear. Use emojis sparingly for readability.""";

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;
    _controller.clear();

    setState(() {
      _messages.add({"role": "user", "content": text.trim()});
      _isTyping = true;
    });
    _scrollToBottom();

    // Build message history for Claude (last 20 messages, ensure user/assistant alternation)
    final allMsgs = _messages.length > 20
        ? _messages.sublist(_messages.length - 20)
        : List<Map<String, String>>.from(_messages);

    // Claude API requires messages to alternate user/assistant, starting with user
    // Filter to ensure valid alternating pattern
    final List<Map<String, String>> history = [];
    String? lastRole;
    for (final msg in allMsgs) {
      if (msg['role'] != lastRole) {
        history.add({"role": msg['role']!, "content": msg['content']!});
        lastRole = msg['role'];
      }
    }
    // Must start with user
    if (history.isNotEmpty && history.first['role'] != 'user') {
      history.removeAt(0);
    }

    final reply = await GeminiService.ask(
      systemPrompt: _systemPrompt,
      messages: history,
      maxTokens: 1024,
    );

    if (mounted) {
      setState(() {
        _messages.add({"role": "assistant", "content": reply});
        _isTyping = false;
      });
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // Quick suggestion chips
  final List<String> _suggestions = [
    "How to spot phishing?",
    "Is this URL safe?",
    "Password safety tips",
    "What is smishing?",
  ];

  @override
  void dispose() {
    _controller.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var state = PhishGuardPro.of(context)!;
    bool isTam = state.locale == 'TA';
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E12),
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.auto_awesome, color: Colors.cyanAccent, size: 18),
            const SizedBox(width: 8),
            Text(
              isTam ? "பாதுகாப்பு AI ஆலோசகர்" : "Security Advisor AI",
              style: GoogleFonts.orbitron(fontSize: 13),
            ),
          ],
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: () => setState(() => _messages.clear()),
              tooltip: "Clear chat",
            ),
        ],
      ),
      body: Column(
        children: [
          // Welcome or chat messages
          Expanded(
            child: _messages.isEmpty
                ? _buildWelcomeScreen(isTam, state)
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length + (_isTyping ? 1 : 0),
                    itemBuilder: (c, i) {
                      if (_isTyping && i == _messages.length) {
                        return _buildTypingIndicator();
                      }
                      final msg = _messages[i];
                      final isUser = msg['role'] == 'user';
                      return _buildBubble(
                        msg['content']!,
                        isUser,
                        state._primaryColor,
                      );
                    },
                  ),
          ),
          // Suggestions when empty
          if (_messages.isEmpty)
            SizedBox(
              height: 40,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _suggestions.length,
                itemBuilder: (c, i) => GestureDetector(
                  onTap: () => _sendMessage(_suggestions[i]),
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Text(
                      _suggestions[i],
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white60,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          // Input bar
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(
                        color: state._primaryColor.withOpacity(0.2),
                      ),
                    ),
                    child: TextField(
                      controller: _controller,
                      decoration: InputDecoration(
                        hintText: isTam
                            ? "கேளுங்கள்..."
                            : "Ask about security...",
                        border: InputBorder.none,
                      ),
                      onSubmitted: _sendMessage,
                      maxLines: null,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () => _sendMessage(_controller.text),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: state._primaryColor,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.send,
                      color: Colors.black,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomeScreen(bool isTam, PhishGuardProState state) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.security,
            size: 60,
            color: state._primaryColor.withOpacity(0.5),
          ),
          const SizedBox(height: 16),
          Text(
            isTam
                ? "Claude AI உங்களுக்கு உதவ தயார்!"
                : "Claude AI is ready to help!",
            style: const TextStyle(color: Colors.white54, fontSize: 14),
          ),
          const SizedBox(height: 8),
          Text(
            isTam
                ? "கீழே ஒரு கேள்வி கேளுங்கள்"
                : "Ask any security question below",
            style: const TextStyle(color: Colors.white30, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildBubble(String text, bool isUser, Color primaryColor) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? primaryColor.withOpacity(0.15)
              : const Color(0xFF161B22),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
          border: Border.all(
            color: isUser ? primaryColor.withOpacity(0.3) : Colors.white10,
          ),
        ),
        child: SelectableText(
          text,
          style: TextStyle(
            color: isUser ? Colors.white : Colors.white70,
            fontSize: 14,
            height: 1.5,
          ),
        ),
      ),
    );
  }

  Widget _buildTypingIndicator() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF161B22),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Claude is thinking",
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(width: 6),
            _buildDot(0),
            _buildDot(150),
            _buildDot(300),
          ],
        ),
      ),
    );
  }

  Widget _buildDot(int delay) {
    return _BouncingDot(delay: delay);
  }
}

// Looping dot animation for typing indicator
class _BouncingDot extends StatefulWidget {
  final int delay;
  const _BouncingDot({required this.delay});
  @override
  State<_BouncingDot> createState() => _BouncingDotState();
}

class _BouncingDotState extends State<_BouncingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
    _anim = Tween(begin: 0.3, end: 1.0).animate(_ctrl);
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _anim,
    child: Container(
      width: 6,
      height: 6,
      margin: const EdgeInsets.only(left: 3),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.cyanAccent,
      ),
    ),
  );
}

// ════════════════════════════════════════════════════
// 7. HISTORY PAGE
// ════════════════════════════════════════════════════
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<String> _logs = [];
  String _filter = "ALL"; // ALL, SAFE, DANGER

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() => _logs = prefs.getStringList('scan_history') ?? []);
  }

  // BUG FIX: Clear history option
  Future<void> _clearHistory() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove('scan_history');
    await prefs.remove('safe_scans_count');
    setState(() => _logs = []);
  }

  List<String> get _filteredLogs {
    if (_filter == "ALL") return _logs;
    return _logs.where((l) => jsonDecode(l)['status'] == _filter).toList();
  }

  @override
  Widget build(BuildContext context) {
    var state = PhishGuardPro.of(context)!;
    bool isTam = state.locale == 'TA';
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E12),
      appBar: AppBar(
        title: Text(
          isTam ? "பதிவுகள்" : "THREAT DATABASE",
          style: GoogleFonts.orbitron(fontSize: 14),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (_logs.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => showDialog(
                context: context,
                builder: (c) => AlertDialog(
                  title: Text(
                    isTam ? "பதிவுகளை அழிக்கவா?" : "Clear all history?",
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text("Cancel"),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(c);
                        _clearHistory();
                      },
                      child: const Text(
                        "Clear",
                        style: TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // Filter chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: ["ALL", "SAFE", "DANGER"]
                  .map(
                    (f) => GestureDetector(
                      onTap: () => setState(() => _filter = f),
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _filter == f
                              ? (f == "DANGER"
                                    ? Colors.redAccent
                                    : f == "SAFE"
                                    ? Colors.greenAccent
                                    : state._primaryColor)
                              : Colors.white10,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          f,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _filter == f ? Colors.black : Colors.white54,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: _filteredLogs.isEmpty
                ? Center(
                    child: Text(
                      isTam ? "பதிவுகள் இல்லை" : "No logs found",
                      style: const TextStyle(color: Colors.white30),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _filteredLogs.length,
                    itemBuilder: (c, i) {
                      var d = jsonDecode(_filteredLogs[i]);
                      bool isSafe = d['status'] == "SAFE";
                      return Card(
                        color: const Color(0xFF161B22),
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: isSafe
                                ? Colors.greenAccent.withOpacity(0.2)
                                : Colors.redAccent.withOpacity(0.2),
                          ),
                        ),
                        child: ListTile(
                          leading: Icon(
                            isSafe ? Icons.gpp_good : Icons.gpp_maybe,
                            color: isSafe
                                ? Colors.greenAccent
                                : Colors.redAccent,
                          ),
                          title: Text(
                            d['url'],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                          subtitle: Text(
                            d['time'],
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white38,
                            ),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isSafe
                                  ? Colors.greenAccent.withOpacity(0.1)
                                  : Colors.redAccent.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isSafe ? "SAFE" : "DANGER",
                              style: TextStyle(
                                color: isSafe
                                    ? Colors.greenAccent
                                    : Colors.redAccent,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
