import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'dart:ui'; // ImageFilter (flou de la photo)

// ============================================================================
// CLASSE DE GESTION DES NOTIFICATIONS
// ============================================================================

class NotificationManager {
  static final FlutterLocalNotificationsPlugin _notifications =
  FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  // 🔧 INITIALISER LES NOTIFICATIONS
  static Future<void> initialize() async {
    if (_initialized) return;

    try {
      // Initialiser les fuseaux horaires
      tz.initializeTimeZones();

      // ✅ Vérifier que le fuseau horaire existe
      try {
        tz.setLocalLocation(tz.getLocation('Europe/Paris'));
        print('✅ Fuseau horaire configuré: Europe/Paris');
      } catch (e) {
        print('⚠️ Erreur fuseau horaire, utilisation de UTC: $e');
        tz.setLocalLocation(tz.getLocation('UTC'));
      }

      // Configuration Android
      const AndroidInitializationSettings androidSettings =
      AndroidInitializationSettings('@mipmap/ic_launcher');

      // Configuration iOS
      const DarwinInitializationSettings iosSettings =
      DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const InitializationSettings settings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      final initialized = await _notifications.initialize(
        settings,
        onDidReceiveNotificationResponse: _onNotificationTap,
      );

      if (initialized == true) {
        _initialized = true;
        print('✅ Notifications initialisées avec succès');
      } else {
        print('❌ Échec de l\'initialisation des notifications');
      }
    } catch (e, stackTrace) {
      print('❌ ERREUR CRITIQUE lors de l\'initialisation: $e');
      print('Stack trace: $stackTrace');
    }
  }

  // 🎯 DEMANDER LA PERMISSION (obligatoire pour Android 13+)
  static Future<bool> requestPermission() async {
    try {
      if (Platform.isAndroid) {
        final AndroidFlutterLocalNotificationsPlugin? androidPlugin =
        _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

        if (androidPlugin == null) {
          print('❌ Plugin Android non disponible');
          return false;
        }

        final bool? granted = await androidPlugin.requestNotificationsPermission();

        if (granted == true) {
          print('✅ Permission Android accordée');
          return true;
        } else {
          print('❌ Permission Android refusée');
          return false;
        }
      } else if (Platform.isIOS) {
        final bool? result = await _notifications
            .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, badge: true, sound: true);

        if (result == true) {
          print('✅ Permission iOS accordée');
          return true;
        } else {
          print('❌ Permission iOS refusée');
          return false;
        }
      }
      return true;
    } catch (e) {
      print('❌ Erreur lors de la demande de permission: $e');
      return false;
    }
  }

  // 🔔 PLANIFIER LA NOTIFICATION À MINUIT (VERSION CORRIGÉE)
  static Future<void> scheduleMidnightNotification() async {
    try {
      await initialize();

      // ✅ Calculer la prochaine minuit CORRECTEMENT
      final now = tz.TZDateTime.now(tz.local);

      // Si on est avant minuit aujourd'hui, planifier pour ce soir
      // Sinon, planifier pour demain soir
      var scheduledDate = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        0, // Minuit (00:00)
        0,
        0,
      );

      // Si on a dépassé minuit, ajouter 1 jour
      if (scheduledDate.isBefore(now)) {
        scheduledDate = scheduledDate.add(Duration(days: 1));
      }

      print('📅 Heure actuelle: ${now.toString()}');
      print('📅 Notification planifiée pour: ${scheduledDate.toString()}');

      // Configuration de la notification Android
      const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
        'psgdle_daily', // ID du canal
        'Notifications Quotidiennes', // Nom du canal
        channelDescription: 'Notifications pour les nouveaux défis quotidiens',
        importance: Importance.max, // ✅ Changé de high à max
        priority: Priority.high,
        ticker: 'Nouveau défi PSGDLE disponible',
        styleInformation: BigTextStyleInformation(
          'Un nouveau joueur et un nouveau XI sont disponibles ! Viens tester tes connaissances sur le PSG 🔴🔵',
        ),
        playSound: true, // ✅ Ajouté
        enableVibration: true, // ✅ Ajouté
        icon: '@mipmap/ic_launcher',
        color: Color(0xFF004170),
      );

      // Configuration iOS
      const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const NotificationDetails details = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      // ✅ CORRECTION PRINCIPALE : Retirer matchDateTimeComponents pour une notification unique
      await _notifications.zonedSchedule(
        0, // ID de la notification
        '🎮 Nouveau défi PSGDLE !',
        'Nouveau joueur et nouveau XI disponibles 🔴🔵⚽',
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
        UILocalNotificationDateInterpretation.absoluteTime,
        // ❌ RETIRÉ : matchDateTimeComponents (cause le problème)
      );

      // ✅ Vérifier que la notification a bien été planifiée
      final pendingNotifications = await _notifications.pendingNotificationRequests();

      if (pendingNotifications.isEmpty) {
        print('❌ ERREUR : Aucune notification planifiée !');
      } else {
        print('✅ Notification planifiée avec succès');
        print('📋 Détails: ID=${pendingNotifications[0].id}, '
            'Title="${pendingNotifications[0].title}", '
            'Body="${pendingNotifications[0].body}"');
      }

      print('🔔 Notification planifiée pour ${scheduledDate.hour}h${scheduledDate.minute.toString().padLeft(2, '0')}');

    } catch (e, stackTrace) {
      print('❌ ERREUR lors de la planification: $e');
      print('Stack trace: $stackTrace');
    }
  }

  // 🎯 ANNULER TOUTES LES NOTIFICATIONS
  static Future<void> cancelAll() async {
    await _notifications.cancelAll();
    print('❌ Toutes les notifications annulées');
  }

  // 📱 GESTION DU CLIC SUR LA NOTIFICATION
  static void _onNotificationTap(NotificationResponse response) {
    print('👆 Notification cliquée: ${response.payload}');
    scheduleMidnightNotification();
  }

  // 🧪 FONCTION DE TEST (à retirer en production)
  static Future<void> testNotificationIn5Seconds() async {
    await initialize();

    final now = tz.TZDateTime.now(tz.local);
    final testTime = now.add(Duration(seconds: 5));

    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'psgdle_test',
      'Notifications de Test',
      channelDescription: 'Pour tester les notifications',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );

    const NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    await _notifications.zonedSchedule(
      999,
      '🧪 Test PSGDLE',
      'Si tu vois ça, les notifications fonctionnent ! ✅',
      testTime,
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
    );

    print('🧪 Notification de test planifiée dans 5 secondes');
  }
}

// ============================================================================
// CLASSES DE DONNÉES
// ============================================================================

class GameStats {
  int gamesPlayed;
  int gamesWon;
  int currentStreak;
  int maxStreak;
  Map<String, int> guessDistribution;
  List<int> allAttempts;
  String? lastPlayedDate;

  GameStats({
    this.gamesPlayed = 0,
    this.gamesWon = 0,
    this.currentStreak = 0,
    this.maxStreak = 0,
    Map<String, int>? guessDistribution,
    List<int>? allAttempts,
    this.lastPlayedDate,
  })  : guessDistribution = guessDistribution ?? {'1': 0, '2': 0, '3': 0, '4': 0, '5': 0, '6': 0, '7': 0, '8': 0, '9': 0, '10': 0, '11+': 0},
        allAttempts = allAttempts ?? [];

  factory GameStats.fromJson(Map<String, dynamic> json) {
    return GameStats(
      gamesPlayed: json['gamesPlayed'] ?? 0,
      gamesWon: json['gamesWon'] ?? 0,
      currentStreak: json['currentStreak'] ?? 0,
      maxStreak: json['maxStreak'] ?? 0,
      guessDistribution: Map<String, int>.from(json['guessDistribution'] ?? {}),
      allAttempts: List<int>.from(json['allAttempts'] ?? []),
      lastPlayedDate: json['lastPlayedDate'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'gamesPlayed': gamesPlayed,
      'gamesWon': gamesWon,
      'currentStreak': currentStreak,
      'maxStreak': maxStreak,
      'guessDistribution': guessDistribution,
      'allAttempts': allAttempts,
      'lastPlayedDate': lastPlayedDate,
    };
  }
}

class XIMatch {
  final int id;
  final String opponent;
  final String score;
  final String date;
  final String competition;
  final String formation;
  final Map<String, List<int>> lineup;

  XIMatch({
    required this.id,
    required this.opponent,
    required this.score,
    required this.date,
    required this.competition,
    required this.formation,
    required this.lineup,
  });

  factory XIMatch.fromJson(Map<String, dynamic> json) {
    return XIMatch(
      id: json['id'],
      opponent: json['opponent'],
      score: json['score'],
      date: json['date'],
      competition: json['competition'],
      formation: json['formation'],
      lineup: Map<String, List<int>>.from(
          json['lineup'].map((key, value) => MapEntry(key, List<int>.from(value)))
      ),
    );
  }
}

class Formation {
  final String name;
  final List<FormationLine> structure;

  Formation({required this.name, required this.structure});

  factory Formation.fromJson(Map<String, dynamic> json) {
    return Formation(
      name: json['name'],
      structure: (json['structure'] as List).map((line) => FormationLine.fromJson(line)).toList(),
    );
  }
}

class FormationLine {
  final String line;
  final List<String> positions;

  FormationLine({required this.line, required this.positions});

  factory FormationLine.fromJson(Map<String, dynamic> json) {
    return FormationLine(
      line: json['line'],
      positions: List<String>.from(json['positions']),
    );
  }
}

class XIGameStats {
  int totalGames;
  int wins;
  int totalAttempts;
  int? bestScore;
  int streak;
  int maxStreak;
  String? lastWinDate;
  Map<String, int> playerFrequency;

  XIGameStats({
    this.totalGames = 0,
    this.wins = 0,
    this.totalAttempts = 0,
    this.bestScore,
    this.streak = 0,
    this.maxStreak = 0,
    this.lastWinDate,
    Map<String, int>? playerFrequency,
  }) : playerFrequency = playerFrequency ?? {};

  factory XIGameStats.fromJson(Map<String, dynamic> json) {
    return XIGameStats(
      totalGames: json['totalGames'] ?? 0,
      wins: json['wins'] ?? 0,
      totalAttempts: json['totalAttempts'] ?? 0,
      bestScore: json['bestScore'],
      streak: json['streak'] ?? 0,
      maxStreak: json['maxStreak'] ?? 0,
      lastWinDate: json['lastWinDate'],
      playerFrequency: Map<String, int>.from(json['playerFrequency'] ?? {}),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'totalGames': totalGames,
      'wins': wins,
      'totalAttempts': totalAttempts,
      'bestScore': bestScore,
      'streak': streak,
      'maxStreak': maxStreak,
      'lastWinDate': lastWinDate,
      'playerFrequency': playerFrequency,
    };
  }
}


// ============================================================================
// AD MANAGER - GESTION CENTRALISÉE DES PUBS
// ============================================================================

class AdManager {
  static BannerAd? _bannerAd;
  static InterstitialAd? _interstitialAd;
  static bool _isInterstitialReady = false;
  static DateTime? _lastInterstitialShown;

  // 🎯 MODE SANS PUB (Easter Egg)
  static bool _adFreeMode = false;

  // 🔑 IDs ANDROID (remplace par tes vrais IDs)
  static const String _androidBannerAdUnitId = 'ca-app-pub-123456/111111';
  static const String _androidInterstitialAdUnitId = 'ca-app-pub-123456/222222';

  // 🔑 IDs iOS (remplace par tes vrais IDs)
  static const String _iosBannerAdUnitId = 'ca-app-pub-123456/333333';
  static const String _iosInterstitialAdUnitId = 'ca-app-pub-123456/444444';

  // 🔑 IDs de TEST (pour le développement)
  static const String _testBannerAdUnitId = 'ca-app-pub-3940256099942544/6300978111';
  static const String _testInterstitialAdUnitId = 'ca-app-pub-3940256099942544/1033173712';

  // ✅ Sélection automatique selon la plateforme
  static String get bannerAdUnitId {
    if (Platform.isAndroid) {
      return _testBannerAdUnitId; // Change en _androidBannerAdUnitId pour prod
    } else if (Platform.isIOS) {
      return _testBannerAdUnitId; // Change en _iosBannerAdUnitId pour prod
    }
    return _testBannerAdUnitId;
  }

  static String get interstitialAdUnitId {
    if (Platform.isAndroid) {
      return _testInterstitialAdUnitId; // Change en _androidInterstitialAdUnitId pour prod
    } else if (Platform.isIOS) {
      return _testInterstitialAdUnitId; // Change en _iosInterstitialAdUnitId pour prod
    }
    return _testInterstitialAdUnitId;
  }

  // Minimum 3 minutes entre deux interstitiels
  static const int interstitialCooldownMinutes = 3;

  // 🎯 Vérifier si le mode sans pub est actif
  static bool get isAdFree => _adFreeMode;

  // 🎯 Activer/désactiver le mode sans pub
  static Future<void> setAdFreeMode(bool enabled) async {
    _adFreeMode = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('psgdle_ad_free', enabled);

    if (enabled) {
      // Nettoyer les pubs existantes
      _bannerAd?.dispose();
      _bannerAd = null;
      _interstitialAd?.dispose();
      _interstitialAd = null;
      _isInterstitialReady = false;
    }
  }

  // 🎯 Charger l'état du mode sans pub
  static Future<void> loadAdFreeMode() async {
    final prefs = await SharedPreferences.getInstance();
    _adFreeMode = prefs.getBool('psgdle_ad_free') ?? false;
  }

  // Initialiser la bannière
  static void loadBannerAd(Function(BannerAd) onLoaded) {
    if (_adFreeMode) {
      print('🚫 Mode sans pub activé - Bannière désactivée');
      return;
    }

    _bannerAd = BannerAd(
      adUnitId: bannerAdUnitId,
      size: AdSize.banner,
      request: AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          print('✅ Bannière chargée');
          if (!_adFreeMode) {
            onLoaded(ad as BannerAd);
          } else {
            ad.dispose();
          }
        },
        onAdFailedToLoad: (ad, error) {
          print('❌ Erreur bannière: $error');
          ad.dispose();
        },
      ),
    );
    _bannerAd!.load();
  }

  // Charger l'interstitiel en avance
  static void loadInterstitialAd() {
    if (_adFreeMode) {
      print('🚫 Mode sans pub activé - Interstitiel désactivé');
      return;
    }

    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          print('✅ Interstitiel chargé');
          if (!_adFreeMode) {
            _interstitialAd = ad;
            _isInterstitialReady = true;

            ad.fullScreenContentCallback = FullScreenContentCallback(
              onAdDismissedFullScreenContent: (ad) {
                print('Interstitiel fermé');
                ad.dispose();
                _isInterstitialReady = false;
                // Recharger pour la prochaine fois
                loadInterstitialAd();
              },
              onAdFailedToShowFullScreenContent: (ad, error) {
                print('❌ Erreur affichage: $error');
                ad.dispose();
                _isInterstitialReady = false;
                loadInterstitialAd();
              },
            );
          } else {
            ad.dispose();
          }
        },
        onAdFailedToLoad: (error) {
          print('❌ Erreur chargement interstitiel: $error');
          _isInterstitialReady = false;
        },
      ),
    );
  }

  // Afficher l'interstitiel avec cooldown
  static void showInterstitialAd() {
    if (_adFreeMode) {
      print('🚫 Mode sans pub activé - Interstitiel bloqué');
      return;
    }

    // Vérifier le cooldown
    if (_lastInterstitialShown != null) {
      final timeSinceLastAd = DateTime.now().difference(_lastInterstitialShown!);
      if (timeSinceLastAd.inMinutes < interstitialCooldownMinutes) {
        print('⏱️ Cooldown actif (${interstitialCooldownMinutes - timeSinceLastAd.inMinutes} min restantes)');
        return;
      }
    }

    if (_isInterstitialReady && _interstitialAd != null) {
      _interstitialAd!.show();
      _lastInterstitialShown = DateTime.now();
      _isInterstitialReady = false;
    } else {
      print('⚠️ Interstitiel pas encore prêt');
      loadInterstitialAd(); // Charger si pas déjà fait
    }
  }

  // Nettoyer les ressources
  static void dispose() {
    _bannerAd?.dispose();
    _interstitialAd?.dispose();
  }
}

// ============================================================================
// APPLICATION PRINCIPALE
// ============================================================================

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);

    await MobileAds.instance.initialize();
    await AdManager.loadAdFreeMode();

    // 🔔 INITIALISER LES NOTIFICATIONS
    await NotificationManager.initialize();

    // ✅ DEMANDER LA PERMISSION ET VÉRIFIER
    final hasPermission = await NotificationManager.requestPermission();

    if (hasPermission) {
      print('✅ Permission accordée, planification de la notification...');
      await NotificationManager.scheduleMidnightNotification();

      // 🧪 TEST : Décommenter cette ligne pour tester dans 5 secondes
      // await NotificationManager.testNotificationIn5Seconds();
    } else {
      print('⚠️ Permission de notification refusée par l\'utilisateur');
    }

    if (!AdManager.isAdFree) {
      AdManager.loadInterstitialAd();
    }

    runApp(PSGDLEApp());

  } catch (e, stackTrace) {
    print('❌ ERREUR CRITIQUE AU DÉMARRAGE: $e');
    print('Stack trace: $stackTrace');
    runApp(PSGDLEApp());
  }
}

class PSGDLEApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PSGDLE',
      theme: ThemeData(
        primaryColor: Color(0xFF004170),
        scaffoldBackgroundColor: Colors.black,
        fontFamily: 'Poppins',
      ),
      home: HomeScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

// ============================================================================
// ÉCRAN PRINCIPAL AVEC SÉLECTEUR DE MODE
// ============================================================================

class HomeScreen extends StatefulWidget {
  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedMode = 0; // 0 = PSGDLE, 1 = XI, 2 = PHOTO
  final PageController _pageController = PageController();
  final GlobalKey<_PSGDLEModeState> _psgdleKey = GlobalKey<_PSGDLEModeState>();
  final GlobalKey<_XIModeState> _xiKey = GlobalKey<_XIModeState>();
  final GlobalKey<_PhotoModeState> _photoKey = GlobalKey<_PhotoModeState>(); // ✅ AJOUT

  BannerAd? _bannerAd;
  bool _isBannerLoaded = false;

  int _secretTapCount = 0;
  Timer? _secretTapTimer;

  @override
  void initState() {
    super.initState();
    if (!AdManager.isAdFree) {
      _loadBannerAd();
    }
  }

  void _loadBannerAd() {
    if (AdManager.isAdFree) {
      print('🚫 Mode sans pub activé - Pas de bannière');
      return;
    }

    print('🔄 Tentative chargement bannière...');
    AdManager.loadBannerAd((ad) {
      print('✅ Bannière reçue dans HomeScreen');
      if (mounted && !AdManager.isAdFree) {
        setState(() {
          _bannerAd = ad;
          _isBannerLoaded = true;
        });
        print('✅ Bannière affichée : $_isBannerLoaded');
      } else {
        ad.dispose();
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _bannerAd?.dispose();
    _secretTapTimer?.cancel();
    super.dispose();
  }

  void _switchMode(int index) {
    setState(() {
      _selectedMode = index;
    });
    _pageController.animateToPage(
      index,
      duration: Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  void _handleLogoTap() {
    if (_selectedMode == 0) {
      _psgdleKey.currentState?._handleLogoTap();
    } else if (_selectedMode == 1) {
      _xiKey.currentState?._handleLogoTap();
    } else if (_selectedMode == 2) {
      _photoKey.currentState?._handleLogoTap(); // ✅ AJOUT
    }

    _secretTapCount++;
    _secretTapTimer?.cancel();
    _secretTapTimer = Timer(Duration(seconds: 3), () {
      setState(() {
        _secretTapCount = 0;
      });
    });

    if (_secretTapCount >= 10) {
      _activateAdFreeMode();
      _secretTapCount = 0;
      _secretTapTimer?.cancel();
    }
  }

  Future<void> _activateAdFreeMode() async {
    final currentMode = AdManager.isAdFree;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Row(
          children: [
            Text(currentMode ? '📢 ' : '🎉 ', style: TextStyle(fontSize: 24)),
            Text(
              currentMode ? 'Réactiver les pubs' : 'Mode Sans Pub',
              style: TextStyle(color: Color(0xFF0066cc)),
            ),
          ],
        ),
        content: Text(
          currentMode
              ? 'Voulez-vous réactiver les publicités ?'
              : 'Félicitations ! Vous avez débloqué le mode sans publicité !\n\nVoulez-vous désactiver toutes les pubs de l\'application ?',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Annuler', style: TextStyle(color: Colors.white70)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              currentMode ? 'Réactiver' : 'Activer',
              style: TextStyle(color: Color(0xFF0066cc)),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await AdManager.setAdFreeMode(!currentMode);

      setState(() {
        if (AdManager.isAdFree) {
          _bannerAd?.dispose();
          _bannerAd = null;
          _isBannerLoaded = false;
        } else {
          _loadBannerAd();
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AdManager.isAdFree
                ? '🎉 Mode sans pub activé ! Profitez de l\'app sans interruption !'
                : '📢 Publicités réactivées',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: AdManager.isAdFree ? Color(0xFF10b981) : Color(0xFF004170),
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        constraints: BoxConstraints.expand(),
        decoration: BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/bg.png'),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              GestureDetector(
                onTap: _handleLogoTap,
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Image.asset('assets/lg.png', height: 100),
                ),
              ),

              Container(
                margin: EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(
                  color: Color(0xFF000814).withOpacity(0.95),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFF004170).withOpacity(0.5),
                      blurRadius: 30,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildModeTab(
                        index: 0,
                        icon: '🎮',
                        label: 'CLASSIQUE',
                        isSelected: _selectedMode == 0,
                      ),
                    ),
                    Expanded(
                      child: _buildModeTab(
                        index: 1,
                        icon: '⚽',
                        label: 'LE XI',
                        isSelected: _selectedMode == 1,
                      ),
                    ),
                    Expanded(
                      child: _buildModeTab(
                        index: 2,
                        icon: '📸',
                        label: 'PHOTOMYSTERE',
                        isSelected: _selectedMode == 2,
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 20),

              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (index) {
                    setState(() {
                      _selectedMode = index;
                    });
                  },
                  children: [
                    PSGDLEMode(key: _psgdleKey),
                    XIMode(key: _xiKey),
                    PhotoMode(key: _photoKey), // ✅ AJOUT DU MODE PHOTO
                  ],
                ),
              ),

              // 🎯 BANNIÈRE ADMOB EN BAS (seulement si mode pub activé)
              if (!AdManager.isAdFree && _isBannerLoaded && _bannerAd != null)
                Container(
                  alignment: Alignment.center,
                  width: _bannerAd!.size.width.toDouble(),
                  height: _bannerAd!.size.height.toDouble(),
                  child: AdWidget(ad: _bannerAd!),
                )
              else if (AdManager.isAdFree)
                Container(
                  padding: EdgeInsets.all(8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.block, color: Colors.green, size: 16),
                      SizedBox(width: 8),
                      Text(
                        'Mode Sans Pub Activé',
                        style: TextStyle(
                          color: Colors.green,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeTab({
    required int index,
    required String icon,
    required String label,
    required bool isSelected,
    String? badge,
  }) {
    // Calcul dynamique de la taille selon la longueur du texte
    double fontSize;
    if (label.length <= 6) {
      fontSize = 12;
    } else if (label.length <= 8) {
      fontSize = 12;
    } else if (label.length <= 10) {
      fontSize = 10;
    } else {
      fontSize = 10;
    }

    return GestureDetector(
      onTap: () => _switchMode(index),
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 16, horizontal: 2),
        decoration: BoxDecoration(
          color: isSelected ? Color(0xFF004170).withOpacity(0.3) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(icon, style: TextStyle(fontSize: 16)),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: fontSize,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      letterSpacing: label.length > 10 ? -0.5 : 0,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (badge != null)
              Positioned(
                top: 0,
                right: 10,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Color(0xFFfbbf24),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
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

// ============================================================================
// MODE 1 - PSGDLE (TON CODE EXISTANT - INCHANGÉ)
// ============================================================================

class PSGDLEMode extends StatefulWidget {
  const PSGDLEMode({Key? key}) : super(key: key);
  @override
  _PSGDLEModeState createState() => _PSGDLEModeState();

}

class _PSGDLEModeState extends State<PSGDLEMode> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<dynamic> joueurs = [];
  Map<String, dynamic>? joueurDuJour;
  List<dynamic> joueursSelectionnes = [];
  bool isLoading = true;
  bool hasWon = false;
  bool _showVictoryAnimation = false;
  bool _isCarouselMode = true;

  int _logoTapCount = 0;
  Timer? _logoTapTimer;
  Timer? _countdownTimer;
  String _timeUntilMidnight = '';

  TextEditingController _searchController = TextEditingController();
  List<dynamic> _searchResults = [];
  bool _showSuggestions = false;

  AnimationController? _victoryAnimationController;
  dynamic _lastAddedPlayerId;

  final ScrollController _mainScrollController = ScrollController();
  final ScrollController _headerScrollController = ScrollController();
  final List<ScrollController> _playerScrollControllers = [];

  String _normalizeString(String text) {
    return text
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('ë', 'e')
        .replaceAll('à', 'a')
        .replaceAll('â', 'a')
        .replaceAll('ä', 'a')
        .replaceAll('ô', 'o')
        .replaceAll('ö', 'o')
        .replaceAll('û', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ù', 'u')
        .replaceAll('ï', 'i')
        .replaceAll('î', 'i')
        .replaceAll('ç', 'c')
        .replaceAll('ñ', 'n');
  }

  Map<String, Map<String, dynamic>> hintButtons = {
    'montant_transfert': {'unlockAt': 5, 'visible': false, 'unlocked': false, 'revealed': false},
    'periode_psg': {'unlockAt': 9, 'visible': false, 'unlocked': false, 'revealed': false},
    'parcours': {'unlockAt': 13, 'visible': false, 'unlocked': false, 'revealed': false},
  };

  @override
  void initState() {
    super.initState();
    loadData();
    _startCountdownTimer();
    _searchController.addListener(_onSearchChanged);
    _headerScrollController.addListener(_syncScrolls);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _searchController.dispose();
    _logoTapTimer?.cancel();
    _victoryAnimationController?.dispose();
    _mainScrollController.dispose();
    _headerScrollController.dispose();
    for (var controller in _playerScrollControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _scrollToVictory() {
    if (_mainScrollController.hasClients) {
      _mainScrollController.animateTo(
        _mainScrollController.position.maxScrollExtent,
        duration: Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _handleLogoTap() {
    _logoTapCount++;
    _logoTapTimer?.cancel();
    _logoTapTimer = Timer(Duration(seconds: 2), () {
      setState(() {
        _logoTapCount = 0;
      });
    });

    if (_logoTapCount >= 7) {
      _activateUnlimitedMode();
      _logoTapCount = 0;
      _logoTapTimer?.cancel();
    }
  }

  Future<void> _activateUnlimitedMode() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Row(
          children: [
            Text('🎮 ', style: TextStyle(fontSize: 24)),
            Text('Mode Illimité', style: TextStyle(color: Color(0xFF0066cc))),
          ],
        ),
        content: Text(
          'Félicitations, vous avez découvert le mode secret !\n\nVoulez-vous réinitialiser la partie pour jouer à nouveau ?',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Annuler', style: TextStyle(color: Colors.white70)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Réinitialiser', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _resetCurrentGame();
    }
  }

  Future<void> _resetCurrentGame() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('psgQuizState');

    setState(() {
      joueurDuJour = selectRandomPlayer();
      joueursSelectionnes = [];
      hasWon = false;
      _showVictoryAnimation = false;
      _lastAddedPlayerId = null;

      hintButtons['montant_transfert'] = {'unlockAt': 5, 'visible': false, 'unlocked': false, 'revealed': false};
      hintButtons['periode_psg'] = {'unlockAt': 9, 'visible': false, 'unlocked': false, 'revealed': false};
      hintButtons['parcours'] = {'unlockAt': 13, 'visible': false, 'unlocked': false, 'revealed': false};

      for (var controller in _playerScrollControllers) {
        controller.dispose();
      }
      _playerScrollControllers.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('✨ Nouvelle partie ! Devinez le nouveau joueur !', style: TextStyle(color: Colors.white)),
        backgroundColor: Color(0xFF004170),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _syncScrolls() {
    final offset = _headerScrollController.offset;
    for (var controller in _playerScrollControllers) {
      if (controller.hasClients && controller.offset != offset) {
        controller.jumpTo(offset);
      }
    }
  }

  void _onPlayerScroll(ScrollController controller) {
    final offset = controller.offset;
    if (_headerScrollController.hasClients && _headerScrollController.offset != offset) {
      _headerScrollController.jumpTo(offset);
    }
    for (var c in _playerScrollControllers) {
      if (c != controller && c.hasClients && c.offset != offset) {
        c.jumpTo(offset);
      }
    }
  }

  void _startCountdownTimer() {
    _updateCountdown();
    _countdownTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      _updateCountdown();
    });
  }

  void _updateCountdown() {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 0, 0, 0);
    final difference = tomorrow.difference(now);

    final hours = difference.inHours;
    final minutes = difference.inMinutes % 60;
    final seconds = difference.inSeconds % 60;

    setState(() {
      _timeUntilMidnight = '${hours}h ${minutes}m ${seconds}s';
    });
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _showSuggestions = false;
      });
      return;
    }

    final normalizedQuery = _normalizeString(query);

    final results = joueurs.where((j) {
      final nom = _normalizeString(j['nom'] as String);
      return nom.contains(normalizedQuery) &&
          !joueursSelectionnes.any((s) => s['id'] == j['id']);
    }).take(8).toList();

    setState(() {
      _searchResults = results;
      _showSuggestions = true;
    });
  }

  Future<void> loadData() async {
    try {
      final String response = await rootBundle.loadString('assets/data.json');
      final data = json.decode(response);
      setState(() {
        joueurs = data['joueurs'];
        joueurDuJour = selectDailyPlayer();
        isLoading = false;
      });

      await loadGameState();
    } catch (e) {
      print('Erreur chargement: $e');
      setState(() => isLoading = false);
    }
  }

  Map<String, dynamic> selectDailyPlayer() {
    if (joueurs.isEmpty) return {};

    final now = DateTime.now();
    final seed = now.year * 10000 + now.month * 100 + now.day + 1000;

    double seededRandom(int seed) {
      final x = (seed.toDouble() * 9301 + 49297) % 233280;
      return x / 233280;
    }

    final randomValue = seededRandom(seed);
    final index = (randomValue * joueurs.length).floor();
    return joueurs[index];
  }

  Map<String, dynamic> selectRandomPlayer() {
    if (joueurs.isEmpty) return {};

    final now = DateTime.now().millisecondsSinceEpoch;

    double randomFromTime(int time) {
      final x = (time.toDouble() * 9301 + 49297) % 233280;
      return x / 233280;
    }

    final randomValue = randomFromTime(now);
    final index = (randomValue * joueurs.length).floor();
    return joueurs[index];
  }

  Future<void> loadGameState() async {
    final prefs = await SharedPreferences.getInstance();
    final savedState = prefs.getString('psgQuizState');

    if (savedState != null) {
      final state = json.decode(savedState);
      final today = DateTime.now();
      final savedDate = today.year * 10000 + today.month * 100 + today.day;

      if (state['date'] == savedDate) {
        setState(() {
          joueursSelectionnes = (state['attempts'] as List)
              .map((id) => joueurs.firstWhere((j) => j['id'] == id, orElse: () => null))
              .where((j) => j != null)
              .toList();
          hasWon = state['hasWon'] ?? false;
          if (hasWon) {
            _showVictoryAnimation = true;
          }
        });
        updateHintButtons();
      } else {
        prefs.remove('psgQuizState');
      }
    }
  }

  Future<void> saveGameState() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now();
    final dateKey = today.year * 10000 + today.month * 100 + today.day;

    final state = {
      'date': dateKey,
      'attempts': joueursSelectionnes.map((j) => j['id']).toList(),
      'hasWon': hasWon,
    };

    await prefs.setString('psgQuizState', json.encode(state));
  }

  void updateHintButtons() {
    final attempts = joueursSelectionnes.length;

    setState(() {
      if (attempts >= 1) {
        hintButtons['montant_transfert']!['visible'] = true;
        hintButtons['periode_psg']!['visible'] = true;
        hintButtons['parcours']!['visible'] = true;
      }

      if (attempts >= 5) hintButtons['montant_transfert']!['unlocked'] = true;
      if (attempts >= 9) hintButtons['periode_psg']!['unlocked'] = true;
      if (attempts >= 13) hintButtons['parcours']!['unlocked'] = true;
    });
  }

  void toggleHint(String hintType) {
    if (hintButtons[hintType]!['unlocked']) {
      setState(() {
        hintButtons[hintType]!['revealed'] = !hintButtons[hintType]!['revealed'];
      });
    }
  }

  Map<String, dynamic> comparePlayer(Map<String, dynamic> player) {
    if (joueurDuJour == null) return {};

    String compareNumeric(dynamic val1, dynamic val2) {
      if (val1 == val2) return 'correct';
      return val1 < val2 ? 'up' : 'down';
    }

    String compareTaille(String t1, String t2) {
      final v1 = double.tryParse(t1.replaceAll('m', '').replaceAll(',', '.')) ?? 0;
      final v2 = double.tryParse(t2.replaceAll('m', '').replaceAll(',', '.')) ?? 0;
      if (v1 == v2) return 'correct';
      return v1 < v2 ? 'up' : 'down';
    }

    return {
      'nationalite': player['nationalite'] == joueurDuJour!['nationalite'],
      'age': compareNumeric(player['age'], joueurDuJour!['age']),
      'poste': player['poste'] == joueurDuJour!['poste'],
      'numero': compareNumeric(player['numero'], joueurDuJour!['numero']),
      'taille': compareTaille(player['taille'], joueurDuJour!['taille']),
      'forme_au_club': player['forme_au_club'] == joueurDuJour!['forme_au_club'],
      'nombre_matchs': compareNumeric(player['nombre_matchs'], joueurDuJour!['nombre_matchs']),
      'isCorrect': player['id'] == joueurDuJour!['id'],
    };
  }

  void selectPlayer(Map<String, dynamic> player) {
    if (hasWon || joueursSelectionnes.any((p) => p['id'] == player['id'])) return;

    final comparison = comparePlayer(player);
    final isCorrect = comparison['isCorrect'] == true;
    FocusScope.of(context).unfocus();

    setState(() {
      joueursSelectionnes.add(player);
      _lastAddedPlayerId = player['id'];
      _searchController.clear();
      _showSuggestions = false;
    });

    updateHintButtons();
    saveGameState();

    if (isCorrect) {
      final totalAnimationDelay = 8 * 300 + 500;

      Future.delayed(Duration(milliseconds: totalAnimationDelay), () {
        if (mounted) {
          setState(() {
            hasWon = true;
            _showVictoryAnimation = true;
            _lastAddedPlayerId = null;
          });
          saveGameState();
          updateStatsAfterGame(joueursSelectionnes.length, true);

          Future.delayed(Duration(milliseconds: 300), () {
            if (mounted) {
              _scrollToVictory();
              // 🎯 AFFICHER INTERSTITIEL APRÈS VICTOIRE
              Future.delayed(Duration(seconds: 2), () {
                if (mounted) {
                  print('🎬 Tentative affichage interstitiel PSGDLE');
                  AdManager.showInterstitialAd();
                }
              });
            }
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (isLoading) {
      return Center(
        child: CircularProgressIndicator(color: Color(0xFF004170)),
      );
    }

    return SingleChildScrollView(
      controller: _mainScrollController,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: MediaQuery.of(context).size.height - MediaQuery.of(context).padding.top - MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          children: [
            _buildNavMenu(),
            SizedBox(height: 20),
            _buildMainBox(),
            SizedBox(height: 20),
            if (!hasWon) _buildSearchWithSuggestions(),
            SizedBox(height: 20),
            if (joueursSelectionnes.isNotEmpty) _buildViewToggleButton(),
            SizedBox(height: 10),
            _buildSelectedPlayers(),
            if (_showVictoryAnimation) _buildVictoryBox(),
            SizedBox(height: 20),
            _buildColorIndicators(),
            SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildViewToggleButton() {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 20),
      child: ElevatedButton.icon(
        onPressed: () {
          setState(() {
            _isCarouselMode = !_isCarouselMode;
          });
        },
        icon: Icon(_isCarouselMode ? Icons.view_column : Icons.view_carousel, color: Colors.white),
        label: Text(
          _isCarouselMode ? 'Vue complète' : 'Vue carrousel',
          style: TextStyle(color: Colors.white),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Color(0xFF004170),
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget _buildNavMenu() {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 20),
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Color(0xFF000814).withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Color(0xFF004170).withOpacity(0.5),
            blurRadius: 30,
            spreadRadius: 5,
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildNavButton(Icons.bar_chart, 'Statistiques', () => _showStatsModal()),
          _buildNavButton(Icons.help_outline, 'Comment jouer', () => _showHowToPlayModal()),
          _buildNavButton(Icons.info_outline, 'À propos', () => _showAboutModal()),
        ],
      ),
    );
  }

  Widget _buildNavButton(IconData icon, String tooltip, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Duration(milliseconds: 200),
        padding: EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Color(0xFF004170).withOpacity(0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Icon(icon, color: Colors.white, size: 24),
      ),
    );
  }

  Widget _buildMainBox() {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 20),
      padding: EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Color(0xFF000814).withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Color(0xFF004170).withOpacity(0.5),
            blurRadius: 30,
            spreadRadius: 5,
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            'Devine le joueur du PSG',
            style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 20),
          _buildHintButtons(),
          if (joueursSelectionnes.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text(
                'Tape n\'importe quel joueur pour commencer.',
                style: TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHintButtons() {
    final hints = [
      {'type': 'montant_transfert', 'icon': '💰', 'label': 'Montant\n transfert'},
      {'type': 'periode_psg', 'icon': '📅', 'label': 'Période\nau PSG'},
      {'type': 'parcours', 'icon': '🏆', 'label': 'Parcours'},
    ];

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: hints.map((hint) {
        final config = hintButtons[hint['type']]!;
        final isVisible = config['visible'] as bool;
        final isUnlocked = config['unlocked'] as bool;
        final isRevealed = config['revealed'] as bool;
        final attemptsNeeded = (hint['type'] == 'montant_transfert' ? 5 : hint['type'] == 'periode_psg' ? 9 : 13) - joueursSelectionnes.length;

        if (!isVisible) return SizedBox.shrink();

        return Expanded(
          child: GestureDetector(
            onTap: isUnlocked ? () => toggleHint(hint['type'] as String) : null,
            child: AnimatedContainer(
              duration: Duration(milliseconds: 300),
              margin: EdgeInsets.symmetric(horizontal: 4),
              padding: EdgeInsets.all(12),
              height: 159,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isUnlocked ? [Color(0xFF001E3C), Color(0xFF003264)] : [Color(0xFF141428), Color(0xFF0A0A19)],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isUnlocked ? Color(0xFF004D9B).withOpacity(0.5) : Colors.white.withOpacity(0.3),
                  width: 2,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(hint['icon'] as String, style: TextStyle(fontSize: 24)),
                  SizedBox(height: 8),
                  Text(
                    hint['label'] as String,
                    style: TextStyle(
                      color: isUnlocked ? Colors.white : Colors.white60,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                  ),
                  SizedBox(height: 8),
                  if (!isUnlocked)
                    Column(
                      children: [
                        Text('🔒', style: TextStyle(fontSize: 16)),
                        Text(
                          attemptsNeeded > 0 ? '$attemptsNeeded essai${attemptsNeeded > 1 ? 's' : ''}' : 'Bientôt...',
                          style: TextStyle(color: Colors.white60, fontSize: 9),
                        ),
                      ],
                    )
                  else if (isRevealed)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _showFullHintDialog(hint['type'] as String),
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: 300),
                          margin: EdgeInsets.only(top: 8),
                          padding: EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.3),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Color(0xFF0078FF).withOpacity(0.3)),
                          ),
                          child: Center(
                            child: SingleChildScrollView(
                              child: Text(
                                joueurDuJour?[hint['type']] ?? 'N/A',
                                style: TextStyle(color: Colors.white, fontSize: 9),
                                textAlign: TextAlign.center,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  void _showFullHintDialog(String hintType) {
    final labels = {
      'montant_transfert': '💰 Montant transfert',
      'periode_psg': '📅 Période au PSG',
      'parcours': '🏆 Parcours',
    };

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Text(labels[hintType]!, style: TextStyle(color: Color(0xFF0066cc))),
        content: SingleChildScrollView(
          child: Text(
            joueurDuJour?[hintType] ?? 'N/A',
            style: TextStyle(color: Colors.white, fontSize: 14),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Fermer', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchWithSuggestions() {
    return AnimatedContainer(
      duration: Duration(milliseconds: 300),
      margin: EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            style: TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Devine le joueur du PSG...',
              hintStyle: TextStyle(color: Colors.white60),
              filled: true,
              fillColor: Color(0xFF000814).withOpacity(0.95),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide(color: Color(0xFFDC143C), width: 2),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide(color: Color(0xFFDC143C), width: 2),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide(color: Color(0xFFDC143C), width: 2),
              ),
              suffixIcon: Icon(Icons.search, color: Colors.white),
            ),
          ),
          if (_showSuggestions && _searchResults.isNotEmpty)
            Container(
              margin: EdgeInsets.only(top: 8),
              decoration: BoxDecoration(
                color: Color(0xFF000814).withOpacity(0.95),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withOpacity(0.1)),
              ),
              constraints: BoxConstraints(maxHeight: 300),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _searchResults.length,
                itemBuilder: (context, index) {
                  final player = _searchResults[index];
                  return ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        'assets/${player['photo']}',
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stack) => Container(
                          width: 40,
                          height: 40,
                          color: Color(0xFF004170),
                          child: Center(
                            child: Text(
                              player['nom'][0],
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                    ),
                    title: Text(player['nom'], style: TextStyle(color: Colors.white)),
                    subtitle: Text(
                      '${player['poste']} • ${player['nationalite']}',
                      style: TextStyle(color: Colors.white70),
                    ),
                    onTap: () => selectPlayer(player),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSelectedPlayers() {
    if (joueursSelectionnes.isEmpty) return SizedBox.shrink();

    while (_playerScrollControllers.length < joueursSelectionnes.length) {
      final controller = ScrollController();
      controller.addListener(() => _onPlayerScroll(controller));
      _playerScrollControllers.add(controller);
    }

    while (_playerScrollControllers.length > joueursSelectionnes.length) {
      final controller = _playerScrollControllers.removeLast();
      controller.dispose();
    }

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        children: [
          _buildCategoriesHeader(),
          SizedBox(height: 8),
          ...joueursSelectionnes.reversed.toList().asMap().entries.map((entry) {
            final index = entry.key;
            final player = entry.value;
            final comparison = comparePlayer(player);
            final isNewPlayer = player['id'] == _lastAddedPlayerId;
            final controllerIndex = joueursSelectionnes.length - 1 - index;
            return _buildPlayerCard(player, comparison, isNewPlayer, controllerIndex);
          }),
          if (_isCarouselMode)
            Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                '← Défiler horizontalement pour voir plus →',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.6),
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                ),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCategoriesHeader() {
    final headers = ['Joueur', 'NAT', 'Âge', 'Poste', 'N°', 'Taille', 'Formé', 'Matchs'];

    if (_isCarouselMode) {
      final screenWidth = MediaQuery.of(context).size.width;
      final categoryWidth = screenWidth / 5;

      return Container(
        height: 40,
        margin: EdgeInsets.symmetric(horizontal: 10),
        child: SingleChildScrollView(
          controller: _headerScrollController,
          scrollDirection: Axis.horizontal,
          physics: ClampingScrollPhysics(),
          child: Row(
            children: headers.map((header) {
              return Container(
                width: categoryWidth,
                margin: EdgeInsets.symmetric(horizontal: 2),
                padding: EdgeInsets.symmetric(horizontal: 2),
                alignment: Alignment.center,
                child: Text(
                  header,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                ),
              );
            }).toList(),
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: headers.map((header) => Expanded(
          child: Text(
            header,
            style: TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
          ),
        )).toList(),
      ),
    );
  }

  Widget _buildPlayerCard(Map<String, dynamic> player, Map<String, dynamic> comparison, bool isNewPlayer, int controllerIndex) {
    final categories = [
      {'value': player['nom'], 'isCorrect': true, 'isPhoto': true, 'photoUrl': player['photo']},
      {'value': player['nationalite'], 'isCorrect': comparison['nationalite'], 'arrow': null},
      {'value': '${player['age']}', 'isCorrect': comparison['age'] == 'correct', 'arrow': comparison['age']},
      {'value': player['poste'], 'isCorrect': comparison['poste'], 'arrow': null},
      {'value': '${player['numero']}', 'isCorrect': comparison['numero'] == 'correct', 'arrow': comparison['numero']},
      {'value': player['taille'], 'isCorrect': comparison['taille'] == 'correct', 'arrow': comparison['taille']},
      {'value': player['forme_au_club'] ? 'Oui' : 'Non', 'isCorrect': comparison['forme_au_club'], 'arrow': null},
      {'value': '${player['nombre_matchs']}', 'isCorrect': comparison['nombre_matchs'] == 'correct', 'arrow': comparison['nombre_matchs']},
    ];

    if (_isCarouselMode) {
      final screenWidth = MediaQuery.of(context).size.width;
      final categoryWidth = screenWidth / 5;

      return Container(
        margin: EdgeInsets.only(bottom: 8, left: 10, right: 10),
        height: categoryWidth,
        child: SingleChildScrollView(
          controller: _playerScrollControllers[controllerIndex],
          scrollDirection: Axis.horizontal,
          physics: ClampingScrollPhysics(),
          child: Row(
            children: [
              ...categories.map((cat) {
                final index = categories.indexOf(cat);
                return _AnimatedCategory(
                  key: ValueKey('${player['id']}_$index'),
                  value: cat['value'] as String,
                  isCorrect: cat['isCorrect'] as bool,
                  isNewPlayer: isNewPlayer,
                  delay: index * 300,
                  isPhoto: cat['isPhoto'] as bool? ?? false,
                  photoUrl: cat['photoUrl'] as String?,
                  arrow: cat['arrow'] as String?,
                  isCarouselMode: true,
                );
              }).toList(),
              SizedBox(width: categoryWidth),
            ],
          ),
        ),
      );
    }

    return Container(
      margin: EdgeInsets.only(bottom: 8),
      child: Row(
        children: categories.map((cat) {
          final index = categories.indexOf(cat);
          return _AnimatedCategory(
            key: ValueKey('${player['id']}_$index'),
            value: cat['value'] as String,
            isCorrect: cat['isCorrect'] as bool,
            isNewPlayer: isNewPlayer,
            delay: index * 300,
            isPhoto: cat['isPhoto'] as bool? ?? false,
            photoUrl: cat['photoUrl'] as String?,
            arrow: cat['arrow'] as String?,
            isCarouselMode: false,
          );
        }).toList(),
      ),
    );
  }

  Widget _buildVictoryBox() {
    return TweenAnimationBuilder(
      duration: Duration(milliseconds: 1000),
      tween: Tween<double>(begin: 0, end: 1),
      builder: (context, double value, child) {
        return Transform.scale(
          scale: value,
          child: Opacity(
            opacity: value,
            child: child,
          ),
        );
      },
      child: Container(
        margin: EdgeInsets.all(20),
        padding: EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Color(0xFF000814).withOpacity(0.95),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
          boxShadow: [
            BoxShadow(
              color: Color(0xFF004170).withOpacity(0.5),
              blurRadius: 30,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              '🎉 VICTOIRE ! 🎉',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 20),
            if (joueurDuJour?['photo'] != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(75),
                child: Image.asset(
                  'assets/${joueurDuJour!['photo']}',
                  width: 150,
                  height: 150,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      color: Color(0xFF004170),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        joueurDuJour!['nom'][0],
                        style: TextStyle(color: Colors.white, fontSize: 60, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
              ),
            SizedBox(height: 20),
            Text(
              'Bravo tu as trouvé ${joueurDuJour!['nom']} !',
              style: TextStyle(color: Colors.white, fontSize: 18),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 20),
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Nombre d\'essais :', style: TextStyle(color: Colors.white70)),
                      Text(
                        '${joueursSelectionnes.length}',
                        style: TextStyle(
                          color: Color(0xFF4A9EFF),
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Joueur suivant dans :', style: TextStyle(color: Colors.white70)),
                      Text(
                        _timeUntilMidnight,
                        style: TextStyle(
                          color: Color(0xFF4A9EFF),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildColorIndicators() {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 20),
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Color(0xFF000814).withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        children: [
          Text(
            'Indicateurs de couleur',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildIndicator(Color(0xFF004170), 'Correct'),
              _buildIndicator(Color(0xFFE30613), 'Incorrect'),
              _buildIndicator(Color(0xFFE30613), 'Supérieur', icon: Icons.arrow_upward),
              _buildIndicator(Color(0xFFE30613), 'Inférieur', icon: Icons.arrow_downward),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildIndicator(Color color, String label, {IconData? icon}) {
    return Column(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
          ),
          child: icon != null ? Icon(icon, color: Colors.white.withOpacity(0.5), size: 25) : null,
        ),
        SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(color: Colors.white, fontSize: 12),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  void _showStatsModal() async {
    final stats = await getStats();

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          constraints: BoxConstraints(maxWidth: 500, maxHeight: 600),
          decoration: BoxDecoration(
            color: Color(0xFF1a1a2e),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withOpacity(0.1)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Color(0xFF004170).withOpacity(0.3),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '📊 Mes Statistiques',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(20),
                  child: stats.gamesPlayed == 0 ? _buildEmptyStats() : _buildStatsContent(stats),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyStats() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('🎮', style: TextStyle(fontSize: 60)),
          SizedBox(height: 20),
          Text(
            'Aucune partie jouée pour le moment.',
            style: TextStyle(color: Colors.white, fontSize: 16),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 10),
          Text(
            'Lancez votre première partie\npour voir vos statistiques !',
            style: TextStyle(color: Colors.white70, fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStatsContent(GameStats stats) {
    final winRate = stats.gamesPlayed > 0 ? ((stats.gamesWon / stats.gamesPlayed) * 100).round() : 0;
    final avgAttempts = calculateAverageAttempts(stats);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              _buildStatCard(stats.gamesPlayed.toString(), 'Parties\njouées'),
              _buildStatCard('$winRate%', 'Taux de\nréussite'),
              _buildStatCard(stats.currentStreak.toString(), 'Série\nactuelle'),
              _buildStatCard(stats.maxStreak.toString(), 'Meilleure\nsérie'),
              _buildStatCard(avgAttempts, 'Moy.\nd\'essais'),
              _buildStatCard(stats.gamesWon.toString(), 'Victoires'),
            ],
          ),
        ),
        SizedBox(height: 20),
        Text(
          '📈 Distribution des essais',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        SizedBox(height: 10),
        _buildDistributionChart(stats),
        SizedBox(height: 15),
        Center(
          child: SizedBox(
            width: 200,
            child: ElevatedButton.icon(
              onPressed: () => _resetStats(context),
              icon: Icon(Icons.delete_outline, color: Colors.white, size: 18),
              label: Text('Réinitialiser', style: TextStyle(color: Colors.white, fontSize: 12)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Color(0xFFE30613),
                padding: EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String value, String label) {
    return Container(
      width: 100,
      height: 80,
      padding: EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Color(0xFF004170).withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(color: Colors.white70, fontSize: 9),
            textAlign: TextAlign.center,
            maxLines: 2,
          ),
        ],
      ),
    );
  }

  Widget _buildDistributionChart(GameStats stats) {
    final maxCount = stats.guessDistribution.values.reduce((a, b) => a > b ? a : b);

    return Column(
      children: [
        for (int i = 1; i <= 10; i++) _buildChartRow(i, stats, maxCount),
        _buildChartRow(11, stats, maxCount, isElevenPlus: true),
      ],
    );
  }

  Widget _buildChartRow(int attempts, GameStats stats, int maxCount, {bool isElevenPlus = false}) {
    final key = isElevenPlus ? '11+' : attempts.toString();
    final count = stats.guessDistribution[key] ?? 0;
    final percentage = maxCount > 0 ? (count / maxCount) : 0.0;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 70,
            child: Text(
              isElevenPlus ? '11+ essais' : '$attempts essai${attempts > 1 ? 's' : ''}',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                Container(
                  height: 25,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: percentage,
                  child: Container(
                    height: 25,
                    decoration: BoxDecoration(
                      color: Color(0xFF004170),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Center(
                      child: Text(
                        count.toString(),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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

  void _resetStats(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Text('⚠️ Confirmation', style: TextStyle(color: Colors.white)),
        content: Text(
          'Êtes-vous sûr de vouloir réinitialiser toutes vos statistiques ?\n\nCette action est irréversible.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Annuler', style: TextStyle(color: Colors.white70)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Réinitialiser', style: TextStyle(color: Color(0xFFE30613))),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('psgQuizStats');
      Navigator.pop(context);
      _showStatsModal();
    }
  }

  void _showHowToPlayModal() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Text('Comment jouer ?', style: TextStyle(color: Color(0xFF0066cc))),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Chaque jour, un joueur différent du Paris Saint-Germain est à deviner. Le joueur change automatiquement toutes les 24 heures à minuit (heure française).',
                style: TextStyle(color: Colors.white),
              ),
              SizedBox(height: 16),
              Text('Les couleurs t\'indiquent :', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text('🔵 Bleu : correspondance exacte', style: TextStyle(color: Colors.white70)),
              Text('🔴 Rouge : aucune correspondance', style: TextStyle(color: Colors.white70)),
              Text('⬆️ / ⬇️ : valeur plus haute ou plus basse', style: TextStyle(color: Colors.white70)),
              SizedBox(height: 16),
              Text('Indices :', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text('💰 Montant transfert : débloqué après 5 essais', style: TextStyle(color: Colors.white70)),
              Text('📅 Période au PSG : débloqué après 9 essais', style: TextStyle(color: Colors.white70)),
              Text('🏆 Parcours : débloqué après 13 essais', style: TextStyle(color: Colors.white70)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Fermer', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );
  }

  void _showAboutModal() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Text('À propos', style: TextStyle(color: Color(0xFF0066cc))),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'PSGDLE est un jeu indépendant, créé par un passionné, et n\'est ni affilié, ni soutenu par le Paris Saint-Germain.',
                style: TextStyle(color: Colors.white),
              ),
              SizedBox(height: 16),
              Text(
                'Le concept s\'inspire des grands succès tels que Wordle, Tusmo, Worldle, Cemantix ou encore Commander Codex, tout en apportant sa touche unique dédiée aux fans du PSG.',
                style: TextStyle(color: Colors.white70),
              ),
              SizedBox(height: 16),
              Text('Vos retours comptent !', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text(
                'Une suggestion, un bug, ou simplement envie de dire bonjour 😎 ?\nEnvoyez-nous un message en français à : Matt21Graphics@gmail.com',
                style: TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Fermer', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );
  }

  Future<GameStats> getStats() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('psgQuizStats');

    if (saved == null) {
      return GameStats();
    }

    try {
      final json = jsonDecode(saved);
      return GameStats.fromJson(json);
    } catch (e) {
      print('Erreur chargement stats: $e');
      return GameStats();
    }
  }

  Future<void> saveStats(GameStats stats) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('psgQuizStats', jsonEncode(stats.toJson()));
  }

  Future<void> updateStatsAfterGame(int attempts, bool won) async {
    final stats = await getStats();
    final currentDate = DateTime.now().toIso8601String();

    stats.gamesPlayed++;

    if (won) {
      stats.gamesWon++;
      stats.allAttempts.add(attempts);

      if (attempts <= 10) {
        final key = attempts.toString();
        stats.guessDistribution[key] = (stats.guessDistribution[key] ?? 0) + 1;
      } else {
        stats.guessDistribution['11+'] = (stats.guessDistribution['11+'] ?? 0) + 1;
      }

      if (stats.lastPlayedDate != null) {
        final lastDate = DateTime.parse(stats.lastPlayedDate!);
        final today = DateTime.parse(currentDate);
        final diffDays = today.difference(lastDate).inDays;

        if (diffDays == 1) {
          stats.currentStreak++;
        } else if (diffDays > 1) {
          stats.currentStreak = 1;
        }
      } else {
        stats.currentStreak = 1;
      }

      if (stats.currentStreak > stats.maxStreak) {
        stats.maxStreak = stats.currentStreak;
      }
    } else {
      stats.currentStreak = 0;
    }

    stats.lastPlayedDate = currentDate;
    await saveStats(stats);
  }

  String calculateAverageAttempts(GameStats stats) {
    if (stats.allAttempts.isNotEmpty) {
      final sum = stats.allAttempts.reduce((a, b) => a + b);
      return (sum / stats.allAttempts.length).toStringAsFixed(1);
    }

    int totalAttempts = 0;
    int totalWins = 0;

    for (int i = 1; i <= 10; i++) {
      final count = stats.guessDistribution[i.toString()] ?? 0;
      totalAttempts += i * count;
      totalWins += count;
    }

    final elevenPlus = stats.guessDistribution['11+'] ?? 0;
    totalAttempts += 11 * elevenPlus;
    totalWins += elevenPlus;

    return totalWins > 0 ? (totalAttempts / totalWins).toStringAsFixed(1) : '0.0';
  }
}

// Widget d'animation pour les catégories
class _AnimatedCategory extends StatefulWidget {
  final String value;
  final bool isCorrect;
  final bool isNewPlayer;
  final int delay;
  final bool isPhoto;
  final String? photoUrl;
  final String? arrow;
  final bool isCarouselMode;

  _AnimatedCategory({
    Key? key,
    required this.value,
    required this.isCorrect,
    this.isNewPlayer = false,
    this.delay = 0,
    this.isPhoto = false,
    this.photoUrl,
    this.arrow,
    this.isCarouselMode = false,
  }) : super(key: key);

  @override
  _AnimatedCategoryState createState() => _AnimatedCategoryState();
}

class _AnimatedCategoryState extends State<_AnimatedCategory> with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _animation;
  bool _hasStartedAnimation = false;

  @override
  void initState() {
    super.initState();
    if (widget.isNewPlayer) {
      _controller = AnimationController(
        duration: Duration(milliseconds: 500),
        vsync: this,
      );
      _animation = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _controller!, curve: Curves.easeOut),
      );

      Future.delayed(Duration(milliseconds: widget.delay), () {
        if (mounted && !_hasStartedAnimation) {
          _hasStartedAnimation = true;
          _controller?.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final categoryWidth = widget.isCarouselMode ? screenWidth / 5 : (screenWidth - 20 - 16) / 8;

    double fontSize = 10;
    final textLength = widget.value.length;

    if (textLength <= 3) {
      fontSize = categoryWidth * 0.22;
    } else if (textLength > 15) {
      fontSize = categoryWidth * 0.08;
    } else if (textLength > 9) {
      fontSize = categoryWidth * 0.10;
    } else if (textLength > 8) {
      fontSize = categoryWidth * 0.12;
    } else if (textLength > 6) {
      fontSize = categoryWidth * 0.14;
    } else {
      fontSize = categoryWidth * 0.16;
    }

    fontSize = fontSize.clamp(5.0, 15.0);

    final maxLines = textLength >= 16 ? 2 : 1;
    final categoryHeight = widget.isCarouselMode ? categoryWidth : 70.0;

    Widget content = Container(
      width: widget.isCarouselMode ? categoryWidth : null,
      height: categoryHeight,
      margin: EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: widget.isCorrect ? Color(0xFF004170) : Color(0xFFE30613),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.arrow != null && widget.arrow != 'correct')
            Icon(
              widget.arrow == 'up' ? Icons.arrow_upward : Icons.arrow_downward,
              color: Colors.white.withOpacity(0.3),
              size: 40,
            ),
          if (widget.isPhoto && widget.photoUrl != null)
            GestureDetector(
              onTap: () {
                showDialog(
                  context: context,
                  barrierDismissible: true,
                  barrierColor: Colors.black.withOpacity(0.7),
                  builder: (context) => Center(
                    child: Material(
                      color: Colors.transparent,
                      child: Container(
                        margin: EdgeInsets.symmetric(horizontal: 40),
                        padding: EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Color(0xFF000814).withOpacity(0.95),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Color(0xFF004170), width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0xFF004170).withOpacity(0.8),
                              blurRadius: 40,
                              spreadRadius: 10,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(75),
                              child: Image.asset(
                                'assets/${widget.photoUrl}',
                                width: 120,
                                height: 120,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stack) => Container(
                                  width: 120,
                                  height: 120,
                                  decoration: BoxDecoration(
                                    color: Color(0xFF004170),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Text(
                                      widget.value[0],
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 50,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: 20),
                            Text(
                              widget.value,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: 16),
                            Text(
                              'Appuyez n’importe où pour fermer',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/${widget.photoUrl}',
                  width: double.infinity,
                  height: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => Container(
                    width: double.infinity,
                    height: double.infinity,
                    color: Color(0xFF004170),
                    child: Center(
                      child: Text(
                        widget.value[0],
                        style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: EdgeInsets.all(3),
              child: Text(
                widget.value,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: fontSize,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
                textAlign: TextAlign.center,
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );

    if (widget.isNewPlayer && _animation != null) {
      return widget.isCarouselMode
          ? AnimatedBuilder(
        animation: _animation!,
        builder: (context, child) {
          return Opacity(
            opacity: _animation!.value,
            child: Transform.translate(
              offset: Offset(-30 * (1 - _animation!.value), 0),
              child: content,
            ),
          );
        },
      )
          : Expanded(
        child: AnimatedBuilder(
          animation: _animation!,
          builder: (context, child) {
            return Opacity(
              opacity: _animation!.value,
              child: Transform.translate(
                offset: Offset(-30 * (1 - _animation!.value), 0),
                child: content,
              ),
            );
          },
        ),
      );
    }

    return widget.isCarouselMode ? content : Expanded(child: content);
  }
}

// ============================================================================
// MODE 2 - LE XI (NOUVEAU)
// ============================================================================

class XIMode extends StatefulWidget {
  const XIMode({Key? key}) : super(key: key);
  @override
  _XIModeState createState() => _XIModeState();
}

class _XIModeState extends State<XIMode> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<dynamic> playersData = [];
  Map<String, dynamic> matchesData = {};
  Map<String, dynamic>? lastValidationResults;
  String? _draggedPosition;
  int? _draggedPlayerId;
  XIMatch? currentMatch;
  Formation? currentFormation;
  Map<String, int> playerPlacements = {};
  Set<int> usedPlayerIds = {};
  int validationAttempts = 0;
  bool gameWon = false;
  bool isLoading = true;
  final ScrollController _scrollController = ScrollController();


  TextEditingController _searchController = TextEditingController();
  List<dynamic> _searchResults = [];
  String? _selectedPosition;

  Timer? _countdownTimer;
  String _timeUntilMidnight = '';

  int _logoTapCount = 0;
  Timer? _logoTapTimer;


  String _normalizeString(String text) {
    return text
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('ë', 'e')
        .replaceAll('à', 'a')
        .replaceAll('â', 'a')
        .replaceAll('ä', 'a')
        .replaceAll('ô', 'o')
        .replaceAll('ö', 'o')
        .replaceAll('û', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ù', 'u')
        .replaceAll('ï', 'i')
        .replaceAll('î', 'i')
        .replaceAll('ç', 'c')
        .replaceAll('ñ', 'n');
  }

  @override
  void initState() {
    super.initState();
    _initGame();
    _startCountdownTimer();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _countdownTimer?.cancel();
    _scrollController.dispose();
    _logoTapTimer?.cancel();
    super.dispose();
  }

  void _handleLogoTap() {
    _logoTapCount++;
    _logoTapTimer?.cancel();
    _logoTapTimer = Timer(Duration(seconds: 2), () {
      setState(() {
        _logoTapCount = 0;
      });
    });

    if (_logoTapCount >= 7) {
      _activateUnlimitedMode();
      _logoTapCount = 0;
      _logoTapTimer?.cancel();
    }
  }

  Future<void> _activateUnlimitedMode() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Row(
          children: [
            Text('🎮 ', style: TextStyle(fontSize: 24)),
            Text('Mode Illimité', style: TextStyle(color: Color(0xFF0066cc))),
          ],
        ),
        content: Text(
          'Félicitations, vous avez découvert le mode secret !\n\nVoulez-vous réinitialiser la partie pour jouer à nouveau ?',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Annuler', style: TextStyle(color: Colors.white70)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Réinitialiser', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _resetCurrentMatch();
    }
  }

  Future<void> _resetCurrentMatch() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('psgdle_xi_save');

    setState(() {
      currentMatch = _selectRandomMatch();
      currentFormation = Formation.fromJson(matchesData['formations'][currentMatch!.formation]);

      playerPlacements.clear();
      usedPlayerIds.clear();
      validationAttempts = 0;
      gameWon = false;
      lastValidationResults = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('✨ Nouveau match ! Reconstitue le XI !', style: TextStyle(color: Colors.white)),
        backgroundColor: Color(0xFF004170),
        duration: Duration(seconds: 2),
      ),
    );
  }

  XIMatch _selectRandomMatch() {
    final now = DateTime.now().millisecondsSinceEpoch;

    double randomFromTime(int time) {
      final x = (time * 9301 + 49297) % 233280;
      return x / 233280;
    }

    final randomValue = randomFromTime(now);
    final index = (randomValue * matchesData['matches'].length).floor();
    return XIMatch.fromJson(matchesData['matches'][index]);
  }

  void _scrollToVictory() {
    if (_scrollController.hasClients) {
      Future.delayed(Duration(milliseconds: 300), () {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: Duration(milliseconds: 800),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  Future<void> _initGame() async {
    await _loadData();
    _selectDailyMatch();
    await _loadGameState();
    setState(() {
      isLoading = false;
    });
  }

  Future<void> _loadData() async {
    try {
      final playersResponse = await rootBundle.loadString('assets/data.json');
      final playersJson = json.decode(playersResponse);
      playersData = playersJson['joueurs'];

      final matchesResponse = await rootBundle.loadString('assets/xi.json');
      matchesData = json.decode(matchesResponse);

      print('✅ XI Mode - Données chargées: ${playersData.length} joueurs, ${matchesData['matches'].length} matchs');
    } catch (e) {
      print('❌ Erreur chargement données XI: $e');
    }
  }

  void _selectDailyMatch() {
    final today = DateTime.now();
    final seed = today.year * 10000 + today.month * 100 + today.day;

    double seededRandom(int seed) {
      final x = (seed * 9301 + 49297) % 233280;
      return x / 233280;
    }

    final randomIndex = (seededRandom(seed) * matchesData['matches'].length).floor();
    currentMatch = XIMatch.fromJson(matchesData['matches'][randomIndex]);
    currentFormation = Formation.fromJson(matchesData['formations'][currentMatch!.formation]);

    print('🎯 Match du jour: ${currentMatch!.opponent} (${currentMatch!.formation})');
  }


  void _swapPlayers(String fromPosition, String toPosition) {
    if (gameWon) return;

    final fromPlayerId = playerPlacements[fromPosition];
    final toPlayerId = playerPlacements[toPosition];

    // Si le joueur cible est correct (vert), on refuse le swap
    if (lastValidationResults != null &&
        lastValidationResults!['details'] != null &&
        lastValidationResults!['details'][toPosition] == 'correct') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Ce joueur est déjà bien placé !'),
          backgroundColor: Color(0xFFE30613),
          duration: Duration(seconds: 1),
        ),
      );
      return;
    }

    setState(() {
      if (fromPlayerId != null && toPlayerId != null) {
        // Swap des deux joueurs
        playerPlacements[fromPosition] = toPlayerId;
        playerPlacements[toPosition] = fromPlayerId;
      } else if (fromPlayerId != null && toPlayerId == null) {
        // Déplacer vers une case vide
        playerPlacements[toPosition] = fromPlayerId;
        playerPlacements.remove(fromPosition);
      }

      // Retirer les validations des deux positions
      if (lastValidationResults != null && lastValidationResults!['details'] != null) {
        (lastValidationResults!['details'] as Map<String, String>).remove(fromPosition);
        (lastValidationResults!['details'] as Map<String, String>).remove(toPosition);
      }
    });

    _saveGameState();
  }

  String _getTodayDate() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadGameState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('psgdle_xi_save');

      if (saved != null) {
        final state = json.decode(saved);
        final todayDate = _getTodayDate();

        // Vérifier que c'est bien le même jour ET le même match
        if (state['date'] == todayDate &&
            state['matchId'] == currentMatch!.id.toString()) {
          setState(() {
            gameWon = state['won'] ?? false;
            validationAttempts = state['attempts'] ?? 0;
            playerPlacements = Map<String, int>.from(state['placements'] ?? {});
            usedPlayerIds = Set<int>.from(playerPlacements.values);

            // Recalculer les résultats si on a déjà validé au moins une fois
            if (validationAttempts > 0) {
              lastValidationResults = _checkComposition();
            }
          });
          if (gameWon) {
            print('🏆 Partie déjà gagnée aujourd\'hui');
          } else {
            print('📝 Partie en cours chargée');
          }
        } else if (state['date'] != todayDate) {
          // Nouveau jour, effacer l'ancienne sauvegarde
          await prefs.remove('psgdle_xi_save');
        }
      }
    } catch (e) {
      print('❌ Erreur chargement état: $e');
    }
  }

  Future<void> _saveGameState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final state = {
        'date': _getTodayDate(),
        'matchId': currentMatch!.id.toString(),
        'won': gameWon,
        'attempts': validationAttempts,
        'placements': playerPlacements,
      };
      await prefs.setString('psgdle_xi_save', json.encode(state));
      print('💾 État sauvegardé (won: $gameWon)');
    } catch (e) {
      print('❌ Erreur sauvegarde: $e');
    }
  }

  void _startCountdownTimer() {
    _updateCountdown();
    _countdownTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (mounted) _updateCountdown();
    });
  }

  void _updateCountdown() {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 0, 0, 0);
    final difference = tomorrow.difference(now);

    final hours = difference.inHours;
    final minutes = difference.inMinutes % 60;
    final seconds = difference.inSeconds % 60;

    if (mounted) {
      setState(() {
        _timeUntilMidnight = '${hours}h ${minutes}m ${seconds}s';
      });
    }
  }

  String _getEmojiForPosition(String pos) {
    const emojis = {
      'ATT': '⚽',
      'ST': '🎯',
      'MIL': '🏃',
      'MOC': '🎨',
      'DEF': '🛡️',
      'GK': '🧤',
    };
    return emojis[pos] ?? '👤';
  }

  dynamic _getPlayerById(int id) {
    return playersData.firstWhere((p) => p['id'] == id, orElse: () => null);
  }

  void _selectPosition(String position) {
    if (gameWon) return;

    setState(() {
      _selectedPosition = position;
      _searchController.clear();
      _searchResults = playersData
          .where((p) => !usedPlayerIds.contains(p['id']))
          .take(10)
          .toList();
    });

    _showSearchModal();
  }

  void _showSearchModal() {

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return Container(
            height: MediaQuery.of(context).size.height * 0.7,
            decoration: BoxDecoration(
              color: Color(0xFF000814).withOpacity(0.98),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
              border: Border.all(color: Colors.white.withOpacity(0.1)),
            ),
            child: Column(
              children: [
                Container(
                  padding: EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Colors.white.withOpacity(0.1)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Rechercher un joueur',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close, color: Colors.white),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(16),
                  child: TextField(
                    controller: _searchController,
                    style: TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Tapez le nom d\'un joueur...',
                      hintStyle: TextStyle(color: Colors.white60),
                      filled: true,
                      fillColor: Color(0xFF001E3C).withOpacity(0.5),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Color(0xFF0078FF).withOpacity(0.3)),
                      ),
                      prefixIcon: Icon(Icons.search, color: Colors.white60),
                    ),
                    onChanged: (query) {
                      setModalState(() {
                        if (query.isEmpty) {
                          _searchResults = playersData.where((p) => !usedPlayerIds.contains(p['id'])).take(10).toList();
                        } else {
                          final normalizedQuery = _normalizeString(query);
                          _searchResults = playersData
                              .where((p) {
                            final isUsed = usedPlayerIds.contains(p['id']);
                            final normalizedName = _normalizeString(p['nom'] as String);
                            return !isUsed && normalizedName.contains(normalizedQuery);
                          })
                              .take(8)
                              .toList();
                        }
                      });
                    },
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: _searchResults.length,
                    itemBuilder: (context, index) {
                      final player = _searchResults[index];
                      return ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.asset(
                            'assets/${player['photo']}',
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => Container(
                              width: 40,
                              height: 40,
                              color: Color(0xFF004170),
                              child: Center(
                                child: Text(
                                  player['nom'][0],
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ),
                        ),
                        title: Text(
                          player['nom'],
                          style: TextStyle(color: Colors.white, fontSize: 14),
                        ),
                        subtitle: Text(
                          '${player['poste']} • N°${player['numero']} • ${player['nationalite']}',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        onTap: () {
                          _placePlayer(player);
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _placePlayer(dynamic player) {
    if (_selectedPosition == null) return;

    setState(() {
      playerPlacements[_selectedPosition!] = player['id'];
      usedPlayerIds.add(player['id']);

      // Retirer le statut de validation pour cette position
      if (lastValidationResults != null && lastValidationResults!['details'] != null) {
        (lastValidationResults!['details'] as Map<String, String>).remove(_selectedPosition!);
      }

      _selectedPosition = null;
    });

    // Sauvegarder après chaque placement
    _saveGameState();
  }

  void _removePlayer(String position) {
    if (gameWon) return;

    setState(() {
      final playerId = playerPlacements[position];
      if (playerId != null) {
        usedPlayerIds.remove(playerId);
        playerPlacements.remove(position);

        // Retirer le statut de validation pour cette position
        if (lastValidationResults != null && lastValidationResults!['details'] != null) {
          (lastValidationResults!['details'] as Map<String, String>).remove(position);
        }
      }
    });

    // Sauvegarder après chaque retrait
    _saveGameState();
  }

  void _validateComposition() {
    if (gameWon) return;

    final totalPositions = currentFormation!.structure.fold<int>(
      0,
          (sum, line) => sum + line.positions.length,
    );

    if (playerPlacements.length != totalPositions) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Veuillez remplir toutes les positions !'),
          backgroundColor: Color(0xFFE30613),
        ),
      );
      return;
    }

    setState(() {
      validationAttempts++;
      // Stocker les résultats de validation
      lastValidationResults = _checkComposition();
    });

    if (lastValidationResults!['correct'] != lastValidationResults!['total']) {
      _showProgressiveHints(lastValidationResults!);
      // Sauvegarder après validation
      _saveGameState();
    }

    if (lastValidationResults!['correct'] == lastValidationResults!['total']) {
      Future.delayed(Duration(milliseconds: 500), () {
        setState(() {
          gameWon = true;
        });
        _saveGameState();
        _updateXIStats();
        _scrollToVictory();
        // 🎯 AFFICHER INTERSTITIEL APRÈS VICTOIRE
        Future.delayed(Duration(seconds: 2), () {
          if (mounted) {
            print('🎬 Tentative affichage interstitiel XI');
            AdManager.showInterstitialAd();
          }
        });
      });
    }
  }

  Map<String, dynamic> _checkComposition() {
    final results = {
      'correct': 0,
      'misplaced': 0,
      'incorrect': 0,
      'total': 0,
      'details': <String, String>{},
    };

    final allCorrectIds = currentMatch!.lineup.values.expand((list) => list).toList();

    currentMatch!.lineup.forEach((lineType, correctPlayerIds) {
      for (int index = 0; index < correctPlayerIds.length; index++) {
        results['total'] = (results['total'] as int) + 1;

        final correctId = correctPlayerIds[index];
        final normalizedLineType = lineType == 'MID' ? 'MIL' : lineType;

        final lineStructure = currentFormation!.structure.firstWhere(
              (l) => l.line == normalizedLineType,
          orElse: () => currentFormation!.structure.firstWhere(
                (l) => (l.line == 'MIL' && normalizedLineType == 'MID') || (l.line == 'MID' && normalizedLineType == 'MIL'),
          ),
        );

        final position = lineStructure.positions[index];
        final placedId = playerPlacements[position];
        final details = results['details'] as Map<String, String>;

        if (placedId == correctId) {
          results['correct'] = (results['correct'] as int) + 1;
          (results['details'] as Map<String, String>)[position] = 'correct';
        } else if (allCorrectIds.contains(placedId)) {
          results['misplaced'] = (results['misplaced'] as int) + 1;
          (results['details'] as Map<String, String>)[position] = 'misplaced';
        } else {
          results['incorrect'] = (results['incorrect'] as int) + 1;
          (results['details'] as Map<String, String>)[position] = 'incorrect';
        }
      }
    });

    return results;
  }

  void _showProgressiveHints(Map<String, dynamic> results) {
    final wrongPositions = (results['details'] as Map<String, String>)
        .entries
        .where((entry) => entry.value != 'correct')
        .map((entry) => entry.key)
        .toList();

    if (wrongPositions.isEmpty) return;

    if (validationAttempts == 1) {
      _revealHeights(wrongPositions);
    } else if (validationAttempts == 2) {
      _revealNumbers(wrongPositions);
    } else if (validationAttempts == 3) {
      _revealNationalities(wrongPositions);
    }
  }

  void _revealHeights(List<String> positions) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('💡 Indice 1/3 : Tailles révélées ! 📏'),
        backgroundColor: Color(0xFF667eea),
        duration: Duration(seconds: 3),
      ),
    );
    setState(() {});
  }

  void _revealNumbers(List<String> positions) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('💡 Indice 2/3 : Numéros révélés ! #️⃣'),
        backgroundColor: Color(0xFF667eea),
        duration: Duration(seconds: 3),
      ),
    );
    setState(() {});
  }

  void _revealNationalities(List<String> positions) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('💡 Indice 3/3 : Nationalités révélées ! 🌍'),
        backgroundColor: Color(0xFF667eea),
        duration: Duration(seconds: 3),
      ),
    );
    setState(() {});
  }

  int? _getCorrectPlayerIdForPosition(String position) {
    final lineStructure = currentFormation!.structure.firstWhere(
          (line) => line.positions.contains(position),
      orElse: () => currentFormation!.structure.first,
    );

    final positionIndex = lineStructure.positions.indexOf(position);

    var correctPlayerIds = currentMatch!.lineup[lineStructure.line];

    if (correctPlayerIds == null && lineStructure.line == 'MIL') {
      correctPlayerIds = currentMatch!.lineup['MID'];
    }
    if (correctPlayerIds == null && lineStructure.line == 'MID') {
      correctPlayerIds = currentMatch!.lineup['MIL'];
    }

    if (correctPlayerIds == null || positionIndex >= correctPlayerIds.length) {
      return null;
    }

    return correctPlayerIds[positionIndex];
  }

  Future<void> _updateXIStats() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('psgdle_xi_stats');
      final stats = saved != null ? XIGameStats.fromJson(json.decode(saved)) : XIGameStats();

      stats.totalGames++;
      stats.wins++;
      stats.totalAttempts += validationAttempts;

      if (stats.bestScore == null || validationAttempts < stats.bestScore!) {
        stats.bestScore = validationAttempts;
      }

      final today = _getTodayDate();
      if (stats.lastWinDate != null) {
        final lastDate = DateTime.parse(stats.lastWinDate!);
        final todayDate = DateTime.parse(today);
        final diffDays = todayDate.difference(lastDate).inDays;

        if (diffDays == 1) {
          stats.streak++;
        } else if (diffDays > 1) {
          stats.streak = 1;
        }
      } else {
        stats.streak = 1;
      }
      stats.lastWinDate = today;

      if (stats.streak > stats.maxStreak) {
        stats.maxStreak = stats.streak;
      }

      final correctIds = currentMatch!.lineup.values.expand((list) => list).toList();
      for (final id in correctIds) {
        final player = _getPlayerById(id);
        if (player != null) {
          final name = player['nom'];
          stats.playerFrequency[name] = (stats.playerFrequency[name] ?? 0) + 1;
        }
      }

      await prefs.setString('psgdle_xi_stats', json.encode(stats.toJson()));
      print('📊 Stats XI sauvegardées');
    } catch (e) {
      print('❌ Erreur sauvegarde stats XI: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (isLoading) {
      return Center(
        child: CircularProgressIndicator(color: Color(0xFF004170)),
      );
    }

    if (currentMatch == null || currentFormation == null) {
      return Center(
        child: Text(
          'Erreur de chargement du match',
          style: TextStyle(color: Colors.white),
        ),
      );
    }

    return SingleChildScrollView(
      controller: _scrollController,
      padding: EdgeInsets.all(16),
      child: Column(
        children: [
          _buildNavMenu(),
          SizedBox(height: 20),
          _buildMatchHeader(),
          SizedBox(height: 20),
          _buildField(),
          SizedBox(height: 20),
          _buildValidateButton(),
          if (gameWon) ...[
            SizedBox(height: 20),
            _buildVictoryBox(),
          ],
        ],
      ),
    );
  }

  Widget _buildNavMenu() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Color(0xFF000814).withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildNavButton(Icons.bar_chart, 'Stats', () => _showStatsModal()),
          _buildNavButton(Icons.help_outline, 'Aide', () => _showHelpModal()),
          _buildNavButton(Icons.info_outline, 'À propos', () => _showAboutModal()),
        ],
      ),
    );
  }

  Widget _buildNavButton(IconData icon, String tooltip, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Color(0xFF004170).withOpacity(0.2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }

  Widget _buildMatchHeader() {
    return Container(
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Color(0xFF000814).withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Color(0xFF004170).withOpacity(0.5),
            blurRadius: 30,
            spreadRadius: 5,
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            'PSG ${currentMatch!.score} ${currentMatch!.opponent}',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 8),
          Text(
            '${currentMatch!.date} • ${currentMatch!.competition}',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 12),
          Container(
            padding: EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Color(0xFFfbbf24).withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Color(0xFFfbbf24).withOpacity(0.2)),
            ),
            child: Text(
              '🎯 Reconstitue le XI titulaire (${currentMatch!.formation})',
              style: TextStyle(
                color: Color(0xFFfbbf24),
                fontSize: 13,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildField() {
    final results = lastValidationResults;

    return Container(
      height: 500,
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        // Bordure qui suit le thème de l'app
        border: Border.all(color: Color(0xFF004170).withOpacity(0.5), width: 2),
        boxShadow: [
          BoxShadow(
            color: Color(0xFF004170).withOpacity(0.3),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
        // Fond noir avec légère teinte PSG
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF000814).withOpacity(0.95), // Même couleur que les cards
            Color(0xFF001428).withOpacity(0.95),
            Color(0xFF000814).withOpacity(0.95),
          ],
          stops: [0.0, 0.5, 1.0],
        ),
      ),
      child: Stack(
        children: [
          // Lignes du terrain
          Positioned.fill(
            child: CustomPaint(
              painter: _FieldLinesPainter(),
            ),
          ),

          // Joueurs
          Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: currentFormation!.structure.map((line) {
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: line.positions.map((position) {
                        return Expanded(
                          child: Center(
                            child: _buildPlayerCard(position, results),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

// ✅ FONCTION HELPER POUR DESSINER LES LIGNES
  Widget _buildFieldLines() {
    return CustomPaint(
      size: Size.infinite,
      painter: _FieldLinesPainter(), // ⚠️ Classe à ajouter à la fin
    );
  }

  Widget _buildPlayerCard(String position, Map<String, dynamic>? results) {
    final playerId = playerPlacements[position];
    final player = playerId != null ? _getPlayerById(playerId) : null;
    final posLabel = position.split('-')[0];
    final emoji = _getEmojiForPosition(posLabel);

    String? status;
    if (results != null && results['details'] != null && player != null) {
      status = results['details'][position];
    }

    // ✅ COULEURS PAR DÉFAUT
    Color borderColor = Colors.white.withOpacity(0.8);
    Color bgColor = Color(0xFF004170).withOpacity(0.85);
    Color? glowColor;

    // ✅ COULEURS SELON STATUT (après validation)
    if (player != null && status != null) {
      if (status == 'correct') {
        borderColor = Color(0xFF0d7a4f);
        bgColor = Color(0xFF0d7a4f).withOpacity(0.25);
        glowColor = Color(0xFF0d7a4f);
      } else if (status == 'misplaced') {
        borderColor = Color(0xFFfbbf24);
        bgColor = Color(0xFFfbbf24).withOpacity(0.3);
        glowColor = Color(0xFFfbbf24);
      } else if (status == 'incorrect') {
        borderColor = Color(0xFFE30613);
        bgColor = Color(0xFFE30613).withOpacity(0.3);
        glowColor = Color(0xFFE30613);
      }
    }

    final isLocked = status == 'correct';
    final showHints = validationAttempts > 0;

    return LongPressDraggable<String>(
      data: position,
      feedback: Material(
        color: Colors.transparent,
        child: Opacity(
          opacity: 0.8,
          child: Container(
            width: 75,
            height: 100, // ✅ Augmenté de 95 à 100
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor, width: 3),
              boxShadow: glowColor != null
                  ? [
                BoxShadow(
                  color: glowColor.withOpacity(0.6),
                  blurRadius: 15,
                  spreadRadius: 3,
                ),
              ]
                  : [],
            ),
            child: _buildPlayerCardContent(player, position, emoji, posLabel, status, showHints, isLocked),
          ),
        ),
      ),
      childWhenDragging: Container(
        width: 75,
        height: 100, // ✅ Augmenté
        decoration: BoxDecoration(
          color: Colors.grey.withOpacity(0.4),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.withOpacity(0.6), width: 2),
        ),
      ),
      onDragStarted: () {
        if (!gameWon && !isLocked && player != null) {
          setState(() {
            _draggedPosition = position;
            _draggedPlayerId = playerId;
          });
        }
      },
      onDragEnd: (details) {
        setState(() {
          _draggedPosition = null;
          _draggedPlayerId = null;
        });
      },
      child: DragTarget<String>(
        onWillAccept: (fromPosition) {
          return !gameWon && fromPosition != null && fromPosition != position && !isLocked;
        },
        onAccept: (fromPosition) {
          _swapPlayers(fromPosition, position);
        },
        builder: (context, candidateData, rejectedData) {
          final isHovering = candidateData.isNotEmpty;

          return GestureDetector(
            onTap: () {
              if (gameWon || isLocked) return;
              if (player != null) {
                _removePlayer(position);
              } else {
                _selectPosition(position);
              }
            },
            child: AnimatedContainer(
              duration: Duration(milliseconds: 200),
              width: 75,
              height: 100, // ✅ Augmenté
              decoration: BoxDecoration(
                color: isHovering ? bgColor.withOpacity(0.9) : bgColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isHovering ? Colors.white : borderColor,
                  width: isHovering ? 4 : 3,
                ),
                boxShadow: [
                  if (glowColor != null)
                    BoxShadow(
                      color: glowColor.withOpacity(0.6),
                      blurRadius: isHovering ? 20 : 15,
                      spreadRadius: isHovering ? 5 : 3,
                    )
                  else if (isHovering)
                    BoxShadow(
                      color: Colors.white.withOpacity(0.5),
                      blurRadius: 15,
                      spreadRadius: 3,
                    ),
                ],
              ),
              child: _buildPlayerCardContent(player, position, emoji, posLabel, status, showHints, isLocked),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPlayerCardContent(dynamic player, String position, String emoji, String posLabel, String? status, bool showHints, bool isLocked) {
    return Stack(
      children: [
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (player != null) ...[
                // ✅ NUMÉRO DU JOUEUR (style maillot)
                if (player['numero'] != null)
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 1), // ✅ Réduit
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${player['numero']}',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10, // ✅ Réduit de 11 à 10
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                SizedBox(height: 3), // ✅ Réduit de 4 à 3

// ✅ PHOTO DU JOUEUR (si correct) - CLIQUABLE
                if (status == 'correct' && player['photo'] != null)
                  GestureDetector(
                    onTap: () {
                      showDialog(
                        context: context,
                        barrierDismissible: true,
                        barrierColor: Colors.black.withOpacity(0.7),
                        builder: (context) => Center(
                          child: Material(
                            color: Colors.transparent,
                            child: Container(
                              margin: EdgeInsets.symmetric(horizontal: 40),
                              padding: EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: Color(0xFF000814).withOpacity(0.95),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Color(0xFF0d7a4f), width: 3),
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0xFF0d7a4f).withOpacity(0.8),
                                    blurRadius: 40,
                                    spreadRadius: 10,
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(75),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        border: Border.all(color: Colors.white, width: 3),
                                        shape: BoxShape.circle,
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(72),
                                        child: Image.asset(
                                          'assets/${player['photo']}',
                                          width: 120,
                                          height: 120,
                                          fit: BoxFit.cover,
                                          errorBuilder: (context, error, stack) => Container(
                                            width: 120,
                                            height: 120,
                                            decoration: BoxDecoration(
                                              color: Color(0xFF004170),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Center(
                                              child: Text(
                                                player['nom'][0],
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 50,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: 20),
                                  Text(
                                    player['nom'],
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  SizedBox(height: 8),
                                  Container(
                                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Color(0xFF0d7a4f).withOpacity(0.3),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: Color(0xFF0d7a4f), width: 1),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.check_circle, color: Color(0xFF0d7a4f), size: 16),
                                        SizedBox(width: 6),
                                        Text(
                                          'Correct',
                                          style: TextStyle(
                                            color: Color(0xFF0d7a4f),
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(height: 16),
                                  Text(
                                    'Appuyez n’importe où pour fermer',
                                    style: TextStyle(
                                      color: Colors.white60,
                                      fontSize: 12,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white, width: 2),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            'assets/${player['photo']}',
                            width: 36,
                            height: 36,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Color(0xFF004170),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text(
                                  player['nom'][0],
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                else
// ✅ INITIALE DU JOUEUR (si pas correct)
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Center(
                      child: Text(
                        player['nom'][0],
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                SizedBox(height: 2), // ✅ Réduit de 3 à 2

                // ✅ NOM DU JOUEUR (style maillot)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 3, vertical: 1), // ✅ Réduit
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    player['nom'].split(' ').last.toUpperCase(),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 7, // ✅ Réduit de 8 à 7
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
              ] else ...[
                // ✅ CASE VIDE (aucun joueur placé) - VERSION COMPACTE
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1), // ✅ Réduit
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    posLabel, // ✅ CORRIGÉ : posLabel au lieu de position
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 7, // ✅ Réduit de 8 à 7
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                SizedBox(height: 4), // ✅ Réduit de 6 à 4
                Container(
                  width: 38, // ✅ Réduit de 45 à 38
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withOpacity(0.4), width: 2),
                  ),
                  child: Center(
                    child: Text(
                      emoji,
                      style: TextStyle(fontSize: 18), // ✅ Réduit de 22 à 18
                    ),
                  ),
                ),
                SizedBox(height: 2), // ✅ Réduit de 4 à 2
                Text(
                  'TAP',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 6, // ✅ Réduit de 7 à 6
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ],
          ),
        ),

        // ✅ INDICES (taille, numéro, nationalité)
        if (showHints && status != 'correct') ...[
          if (validationAttempts >= 1) _buildHintBadge('📏 ${_getCorrectPlayerTaille(position)}', Alignment.bottomCenter),
          if (validationAttempts >= 2) _buildHintBadge('#${_getCorrectPlayerNumero(position)}', Alignment.topRight),
          if (validationAttempts >= 3) _buildHintBadge(_getCorrectPlayerNationalite(position), Alignment.topLeft),
        ],

        // ✅ CADENAS (si joueur correct)
        if (isLocked)
          Positioned(
            top: 4,
            right: 4,
            child: Container(
              padding: EdgeInsets.all(3), // ✅ Réduit de 4 à 3
              decoration: BoxDecoration(
                color: Color(0xFF0d7a4f),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFF0d7a4f).withOpacity(0.6),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Icon(Icons.lock, color: Colors.white, size: 10), // ✅ Réduit de 12 à 10
            ),
          ),
      ],
    );
  }

  Widget _buildHintBadge(String text, Alignment alignment) {
    return Positioned.fill(
      child: Align(
        alignment: alignment,
        child: Transform.translate(
          offset: alignment == Alignment.bottomCenter
              ? Offset(0, 8)
              : alignment == Alignment.topRight
              ? Offset(8, -8)
              : Offset(-8, -8),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              color: alignment == Alignment.bottomCenter
                  ? Color(0xFFffd700)
                  : alignment == Alignment.topRight
                  ? Color(0xFFff4500)
                  : Color(0xFF1e90ff),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white, width: 1),
            ),
            child: Text(
              text,
              style: TextStyle(
                color: alignment == Alignment.bottomCenter ? Colors.black : Colors.white,
                fontSize: 7,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _getCorrectPlayerTaille(String position) {
    final correctId = _getCorrectPlayerIdForPosition(position);
    if (correctId == null) return '-';
    final player = _getPlayerById(correctId);
    return player?['taille'] ?? '-';
  }

  String _getCorrectPlayerNumero(String position) {
    final correctId = _getCorrectPlayerIdForPosition(position);
    if (correctId == null) return '-';
    final player = _getPlayerById(correctId);
    return player?['numero']?.toString() ?? '-';
  }

  String _getCorrectPlayerNationalite(String position) {
    final correctId = _getCorrectPlayerIdForPosition(position);
    if (correctId == null) return '-';
    final player = _getPlayerById(correctId);
    return player?['nationalite'] ?? '-';
  }

  Widget _buildValidateButton() {
    final totalPositions = currentFormation!.structure.fold<int>(
      0,
          (sum, line) => sum + line.positions.length,
    );
    final placedCount = playerPlacements.length;
    final isEnabled = placedCount == totalPositions && !gameWon;

    return ElevatedButton(
      onPressed: isEnabled ? _validateComposition : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: Color(0xFF004170),
        disabledBackgroundColor: Colors.grey.withOpacity(0.3),
        padding: EdgeInsets.symmetric(horizontal: 40, vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: Text(
        gameWon
            ? '🎉 Composition trouvée !'
            : 'Valider la composition ($placedCount/$totalPositions)',
        style: TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildVictoryBox() {
    return TweenAnimationBuilder(
      duration: Duration(milliseconds: 1000),
      tween: Tween<double>(begin: 0, end: 1),
      builder: (context, double value, child) {
        return Transform.scale(
          scale: value,
          child: Opacity(
            opacity: value,
            child: child,
          ),
        );
      },
      child: Container(
        padding: EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Color(0xFF000814).withOpacity(0.95),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
          boxShadow: [
            BoxShadow(
              color: Color(0xFF004170).withOpacity(0.5),
              blurRadius: 30,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              '🎉 VICTOIRE ! 🎉',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 16),
            Text(
              'Bravo ! Tu as reconstitué le XI titulaire en $validationAttempts tentative(s) !',
              style: TextStyle(color: Colors.white, fontSize: 14),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 20),
            _buildStatRow('Match :', 'PSG ${currentMatch!.score} ${currentMatch!.opponent}'),
            _buildStatRow('Formation :', currentMatch!.formation),
            _buildStatRow('Nombre de tentatives :', '$validationAttempts'),
            _buildStatRow('Prochain match dans :', _timeUntilMidnight),
          ],
        ),
      ),
    );
  }

  Widget _buildStatRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          Text(
            value,
            style: TextStyle(
              color: Color(0xFF4a9eff),
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  void _showStatsModal() {
    showDialog(
      context: context,
      builder: (context) => _XIStatsModal(),
    );
  }

  void _showHelpModal() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Text('⚽ Le XI – Aide', style: TextStyle(color: Color(0xFF0066cc))),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('🎯 Objectif', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text(
                'Reconstitue la composition exacte (11 titulaires) d\'un match historique du PSG.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              SizedBox(height: 16),
              Text('🎮 Comment jouer', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text(
                '1️⃣ Clique sur un poste vide\n'
                    '2️⃣ Cherche et sélectionne un joueur\n'
                    '3️⃣ Valide quand les 11 postes sont remplis',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              SizedBox(height: 16),
              Text('🧩 Indices automatiques', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text(
                '1️⃣ Après 1 tentative : Tailles\n'
                    '2️⃣ Après 2 tentatives : Numéros\n'
                    '3️⃣ Après 3 tentatives : Nationalités',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              SizedBox(height: 16),
              Text('✅ Vert : bon joueur, bon poste', style: TextStyle(color: Color(0xFF10b981), fontSize: 12)),
              Text('🟠 Orange : bon joueur, mauvais poste', style: TextStyle(color: Color(0xFFfbbf24), fontSize: 12)),
              Text('❌ Rouge : joueur incorrect', style: TextStyle(color: Color(0xFFE30613), fontSize: 12)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Fermer', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );
  }


  void _showAboutModal() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Text('À propos', style: TextStyle(color: Color(0xFF0066cc))),
        content: SingleChildScrollView(
          child: Text(
            'PSGDLE est un jeu indépendant créé par un passionné. '
                'Contact : Matt21Graphics@gmail.com',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Fermer', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );
  }
}

class _FieldLinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Lignes principales (style minimaliste)
    final paint = Paint()
      ..color = Color(0xFF004170).withOpacity(0.4)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    // Ligne centrale
    final dashPaint = Paint()
      ..color = Color(0xFF004170).withOpacity(0.3)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final centerY = size.height / 2;
    _drawDashedLine(canvas, Offset(0, centerY), Offset(size.width, centerY), dashPaint);

    // Cercle central
    canvas.drawCircle(
      Offset(size.width / 2, centerY),
      30,
      paint,
    );

    // Point central
    canvas.drawCircle(
      Offset(size.width / 2, centerY),
      3,
      Paint()
        ..color = Color(0xFF004170).withOpacity(0.6)
        ..style = PaintingStyle.fill,
    );

    // Surface de réparation en haut
    final topBoxWidth = size.width * 0.5;
    final topBoxHeight = size.height * 0.15;
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(size.width / 2, topBoxHeight / 2),
        width: topBoxWidth,
        height: topBoxHeight,
      ),
      paint,
    );

    // Petite surface en haut
    final topSmallBoxWidth = size.width * 0.3;
    final topSmallBoxHeight = size.height * 0.08;
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(size.width / 2, topSmallBoxHeight / 2),
        width: topSmallBoxWidth,
        height: topSmallBoxHeight,
      ),
      paint,
    );

    // Surface de réparation en bas
    final bottomBoxWidth = size.width * 0.5;
    final bottomBoxHeight = size.height * 0.15;
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height - bottomBoxHeight / 2),
        width: bottomBoxWidth,
        height: bottomBoxHeight,
      ),
      paint,
    );

    // Petite surface en bas
    final bottomSmallBoxWidth = size.width * 0.3;
    final bottomSmallBoxHeight = size.height * 0.08;
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height - bottomSmallBoxHeight / 2),
        width: bottomSmallBoxWidth,
        height: bottomSmallBoxHeight,
      ),
      paint,
    );
  }

  void _drawDashedLine(Canvas canvas, Offset start, Offset end, Paint paint) {
    const dashWidth = 10.0;
    const dashSpace = 8.0;
    double distance = (end - start).distance;
    double dashCount = distance / (dashWidth + dashSpace);

    for (int i = 0; i < dashCount; i++) {
      double startX = start.dx + (end.dx - start.dx) * (i * (dashWidth + dashSpace) / distance);
      double startY = start.dy + (end.dy - start.dy) * (i * (dashWidth + dashSpace) / distance);
      double endX = start.dx + (end.dx - start.dx) * ((i * (dashWidth + dashSpace) + dashWidth) / distance);
      double endY = start.dy + (end.dy - start.dy) * ((i * (dashWidth + dashSpace) + dashWidth) / distance);

      canvas.drawLine(Offset(startX, startY), Offset(endX, endY), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _XIStatsModal extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<XIGameStats>(
      future: _loadStats(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Center(child: CircularProgressIndicator());
        }

        final stats = snapshot.data!;
        final winRate = stats.totalGames > 0 ? ((stats.wins / stats.totalGames) * 100).round() : 0;
        final avgAttempts = stats.wins > 0 ? (stats.totalAttempts / stats.wins).toStringAsFixed(1) : '-';
        final topPlayers = stats.playerFrequency.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final topPlayersText = topPlayers.take(3).map((e) => e.key).join(', ');

        return AlertDialog(
          backgroundColor: Color(0xFF1a1a2e),
          title: Text('📊 Mes Statistiques', style: TextStyle(color: Color(0xFF0066cc))),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildStatCard('${stats.streak}', '🔥 Série actuelle'),
                _buildStatCard('${stats.wins}', '🏆 Total victoires'),
                _buildStatCard(avgAttempts, '⚽ Moy. tentatives'),
                _buildStatCard('$winRate%', '📈 Taux de réussite'),
                _buildStatCard('${stats.bestScore ?? "-"}', '🧩 Meilleur score'),
                _buildStatCard(
                  topPlayersText.isEmpty ? '-' : topPlayersText,
                  '🎯 Joueurs favoris',
                  isClickable: topPlayers.isNotEmpty,
                  onTap: topPlayers.isNotEmpty
                      ? () => _showAllFavoritePlayers(context, topPlayers)
                      : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.remove('psgdle_xi_stats');
                Navigator.pop(context);
              },
              child: Text('Réinitialiser', style: TextStyle(color: Color(0xFFE30613))),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Fermer', style: TextStyle(color: Color(0xFF0066cc))),
            ),
          ],
        );
      },
    );
  }

  void _showAllFavoritePlayers(BuildContext context, List<MapEntry<String, int>> players) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Row(
          children: [
            Text('🎯 ', style: TextStyle(fontSize: 24)),
            Text('Tous les joueurs', style: TextStyle(color: Color(0xFF0066cc), fontSize: 18)),
          ],
        ),
        content: Container(
          width: double.maxFinite,
          constraints: BoxConstraints(maxHeight: 400),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: players.length,
            itemBuilder: (context, index) {
              final player = players[index];
              return Container(
                margin: EdgeInsets.only(bottom: 8),
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Color(0xFF004170).withOpacity(0.3),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white.withOpacity(0.1)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        player.key,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Color(0xFF0066cc).withOpacity(0.3),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${player.value}x',
                        style: TextStyle(
                          color: Color(0xFF4a9eff),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Fermer', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );
  }

  Future<XIGameStats> _loadStats() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('psgdle_xi_stats');
    return saved != null ? XIGameStats.fromJson(json.decode(saved)) : XIGameStats();
  }

  Widget _buildStatCard(String value, String label, {bool isClickable = false, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: isClickable ? onTap : null,
      child: Container(
        margin: EdgeInsets.only(bottom: 12),
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Color(0xFF004170).withOpacity(0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              flex: 2,
              child: Text(
                label,
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: Text(
                      value,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isClickable) ...[
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward_ios, color: Colors.white70, size: 14),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// MODE 3 - PHOTO MYSTÈRE
// ============================================================================

class PhotoMode extends StatefulWidget {
  const PhotoMode({Key? key}) : super(key: key);

  @override
  _PhotoModeState createState() => _PhotoModeState();
}

class _PhotoModeState extends State<PhotoMode> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<dynamic> playersData = [];
  Map<String, dynamic>? dailyPlayer;
  int currentAttempt = 0;
  final int maxAttempts = 6;
  bool gameWon = false;
  bool gameLost = false;
  List<Map<String, dynamic>> attempts = [];
  bool isLoading = true;

  TextEditingController _searchController = TextEditingController();
  List<dynamic> _searchResults = [];
  bool _showSuggestions = false;

  Timer? _countdownTimer;
  String _timeUntilMidnight = '';

  int _logoTapCount = 0;
  Timer? _logoTapTimer;

  final ScrollController _scrollController = ScrollController();

  String _normalizeString(String text) {
    return text
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('ë', 'e')
        .replaceAll('à', 'a')
        .replaceAll('â', 'a')
        .replaceAll('ä', 'a')
        .replaceAll('ô', 'o')
        .replaceAll('ö', 'o')
        .replaceAll('û', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ù', 'u')
        .replaceAll('ï', 'i')
        .replaceAll('î', 'i')
        .replaceAll('ç', 'c')
        .replaceAll('ñ', 'n');
  }

  @override
  void initState() {
    super.initState();
    _initGame();
    _startCountdownTimer();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _countdownTimer?.cancel();
    _logoTapTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleLogoTap() {
    _logoTapCount++;
    _logoTapTimer?.cancel();
    _logoTapTimer = Timer(Duration(seconds: 2), () {
      setState(() {
        _logoTapCount = 0;
      });
    });

    if (_logoTapCount >= 7) {
      _activateUnlimitedMode();
      _logoTapCount = 0;
      _logoTapTimer?.cancel();
    }
  }

  Future<void> _activateUnlimitedMode() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Row(
          children: [
            Text('📸 ', style: TextStyle(fontSize: 24)),
            Text('Mode Illimité', style: TextStyle(color: Color(0xFF0066cc))),
          ],
        ),
        content: Text(
          'Félicitations ! Veux-tu réinitialiser pour jouer à nouveau ?',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Annuler', style: TextStyle(color: Colors.white70)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Réinitialiser', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _resetCurrentGame();
    }
  }

  Future<void> _resetCurrentGame() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('psgdle_photo_save');

    setState(() {
      dailyPlayer = _selectRandomPlayer();
      currentAttempt = 0;
      gameWon = false;
      gameLost = false;
      attempts.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('✨ Nouveau joueur ! Devine qui c\'est !', style: TextStyle(color: Colors.white)),
        backgroundColor: Color(0xFF004170),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Map<String, dynamic> _selectRandomPlayer() {
    if (playersData.isEmpty) return {};

    final now = DateTime.now().millisecondsSinceEpoch;

    double randomFromTime(int time) {
      final x = (time * 9301 + 49297) % 233280;
      return x / 233280;
    }

    final randomValue = randomFromTime(now);
    final index = (randomValue * playersData.length).floor();
    return playersData[index];
  }

  void _startCountdownTimer() {
    _updateCountdown();
    _countdownTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (mounted) _updateCountdown();
    });
  }

  void _updateCountdown() {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 0, 0, 0);
    final difference = tomorrow.difference(now);

    final hours = difference.inHours;
    final minutes = difference.inMinutes % 60;
    final seconds = difference.inSeconds % 60;

    if (mounted) {
      setState(() {
        _timeUntilMidnight = '${hours}h ${minutes}m ${seconds}s';
      });
    }
  }

  Future<void> _initGame() async {
    await _loadData();
    _selectDailyPlayer();
    await _loadGameState();
    setState(() {
      isLoading = false;
    });
  }

  Future<void> _loadData() async {
    try {
      final String response = await rootBundle.loadString('assets/data.json');
      final data = json.decode(response);
      final allPlayers = data['joueurs'] as List;

      // Filtrer uniquement les joueurs avec photos
      playersData = allPlayers.where((p) => p['photo'] != null && p['photo'].toString().trim().isNotEmpty).toList();

      print('✅ Photo Mode - ${playersData.length} joueurs avec photos chargés');
    } catch (e) {
      print('❌ Erreur chargement données Photo: $e');
    }
  }

  void _selectDailyPlayer() {
    final today = DateTime.now();
    final seed = today.year * 10000 + today.month * 100 + today.day;

    double seededRandom(int seed) {
      final x = (seed * 9301 + 49297) % 233280;
      return x / 233280;
    }

    final randomIndex = (seededRandom(seed) * playersData.length).floor();
    dailyPlayer = playersData[randomIndex];

    print('📸 Joueur photo du jour: ${dailyPlayer!['nom']}');
  }

  String _getTodayDate() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadGameState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('psgdle_photo_save');

      if (saved != null) {
        final state = json.decode(saved);
        final todayDate = _getTodayDate();

        if (state['date'] == todayDate && state['playerId'] == dailyPlayer!['id']) {
          setState(() {
            currentAttempt = state['currentAttempt'] ?? 0;
            gameWon = state['gameWon'] ?? false;
            gameLost = state['gameLost'] ?? false;
            attempts = List<Map<String, dynamic>>.from(state['attempts'] ?? []);
          });

          if (gameWon || gameLost) {
            print('🏁 Partie terminée restaurée');
          } else {
            print('📝 Partie en cours restaurée');
          }
        } else if (state['date'] != todayDate) {
          await prefs.remove('psgdle_photo_save');
        }
      }
    } catch (e) {
      print('❌ Erreur chargement état: $e');
    }
  }

  Future<void> _saveGameState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final state = {
        'date': _getTodayDate(),
        'playerId': dailyPlayer!['id'],
        'currentAttempt': currentAttempt,
        'attempts': attempts,
        'gameWon': gameWon,
        'gameLost': gameLost,
      };
      await prefs.setString('psgdle_photo_save', json.encode(state));
    } catch (e) {
      print('❌ Erreur sauvegarde: $e');
    }
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _showSuggestions = false;
      });
      return;
    }

    final normalizedQuery = _normalizeString(query);

    final results = playersData.where((p) {
      final alreadyGuessed = attempts.any((a) => a['playerId'] == p['id']);
      if (alreadyGuessed) return false;

      final nom = _normalizeString(p['nom'] as String);
      return nom.contains(normalizedQuery);
    }).take(8).toList();

    setState(() {
      _searchResults = results;
      _showSuggestions = true;
    });
  }

  void _makeGuess(Map<String, dynamic> player) {
    if (gameWon || gameLost) return;
    FocusScope.of(context).unfocus();

    setState(() {
      currentAttempt++;
      final isCorrect = player['id'] == dailyPlayer!['id'];

      attempts.insert(0, {
        'playerId': player['id'],
        'playerName': player['nom'],
        'attemptNumber': currentAttempt,
        'correct': isCorrect,
      });

      _searchController.clear();
      _showSuggestions = false;

      if (isCorrect) {
        gameWon = true;
        _updateStats(true);
        _saveGameState();

        Future.delayed(Duration(milliseconds: 500), () {
          _scrollToVictory();
          // 🎯 AFFICHER INTERSTITIEL APRÈS VICTOIRE
          Future.delayed(Duration(seconds: 2), () {
            if (mounted) {
              print('🎬 Tentative affichage interstitiel Photo');
              AdManager.showInterstitialAd();
            }
          });
        });
      } else if (currentAttempt >= maxAttempts) {
        gameLost = true;
        _updateStats(false);
        _saveGameState();

        Future.delayed(Duration(milliseconds: 500), () {
          _scrollToVictory();
        });
      } else {
        _saveGameState();
      }
    });
  }

  void _scrollToVictory() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _updateStats(bool won) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('psgdle_photo_stats');
      final stats = saved != null ? PhotoGameStats.fromJson(json.decode(saved)) : PhotoGameStats();

      stats.gamesPlayed++;

      if (won) {
        stats.gamesWon++;
        stats.totalAttempts += currentAttempt;

        if (stats.bestScore == null || currentAttempt < stats.bestScore!) {
          stats.bestScore = currentAttempt;
        }

        final key = currentAttempt.toString();
        stats.distribution[key] = (stats.distribution[key] ?? 0) + 1;

        final today = _getTodayDate();
        if (stats.lastWinDate != null) {
          final lastDate = DateTime.parse(stats.lastWinDate!);
          final todayDate = DateTime.parse(today);
          final diffDays = todayDate.difference(lastDate).inDays;

          if (diffDays == 1) {
            stats.currentStreak++;
          } else if (diffDays > 1) {
            stats.currentStreak = 1;
          }
        } else {
          stats.currentStreak = 1;
        }
        stats.lastWinDate = today;

        if (stats.currentStreak > stats.maxStreak) {
          stats.maxStreak = stats.currentStreak;
        }
      } else {
        stats.currentStreak = 0;
      }

      await prefs.setString('psgdle_photo_stats', json.encode(stats.toJson()));
    } catch (e) {
      print('❌ Erreur stats: $e');
    }
  }

  double _getBlurAmount() {
    if (gameWon || gameLost) return 0;
    final blurLevels = [50.0, 40.0, 30.0, 20.0, 10.0, 3.0];
    final index = currentAttempt.clamp(0, blurLevels.length - 1);
    return blurLevels[index];
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (isLoading) {
      return Center(
        child: CircularProgressIndicator(color: Color(0xFF004170)),
      );
    }

    return SingleChildScrollView(
      controller: _scrollController,
      padding: EdgeInsets.all(16),
      child: Column(
        children: [
          _buildNavMenu(),
          SizedBox(height: 20),
          _buildMainBox(),
          SizedBox(height: 20),
          _buildPhotoContainer(),
          SizedBox(height: 20),
          if (!gameWon && !gameLost) _buildSearchBar(),
          SizedBox(height: 20),
          _buildAttemptsHistory(),
          if (gameWon || gameLost) ...[
            SizedBox(height: 20),
            _buildResultBox(),
          ],
        ],
      ),
    );
  }

  Widget _buildNavMenu() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Color(0xFF000814).withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildNavButton(Icons.bar_chart, 'Stats', () => _showStatsModal()),
          _buildNavButton(Icons.help_outline, 'Aide', () => _showHelpModal()),
          _buildNavButton(Icons.info_outline, 'À propos', () => _showAboutModal()),
        ],
      ),
    );
  }

  Widget _buildNavButton(IconData icon, String tooltip, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Color(0xFF004170).withOpacity(0.2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }

  Widget _buildMainBox() {
    return Container(
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Color(0xFF000814).withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Color(0xFF004170).withOpacity(0.5),
            blurRadius: 30,
            spreadRadius: 5,
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            'Devine le joueur du PSG',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 12),
          Text(
            'Qui se cache derrière cette photo ?',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 14,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 16),
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Color(0xFF004170).withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Color(0xFF0078FF).withOpacity(0.3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Tentative : ',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '$currentAttempt',
                  style: TextStyle(
                    color: Color(0xFF4a9eff),
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  ' / $maxAttempts',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoContainer() {
    return Container(
      width: double.infinity,
      height: 300,
      decoration: BoxDecoration(
        color: Color(0xFF000814).withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Color(0xFF0078FF).withOpacity(0.3), width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.4),
            blurRadius: 20,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: dailyPlayer != null && dailyPlayer!['photo'] != null
            ? ImageFiltered(
          imageFilter: ImageFilter.blur(
            sigmaX: _getBlurAmount(),
            sigmaY: _getBlurAmount(),
          ),
          child: Image.asset(
            'assets/${dailyPlayer!['photo']}',
            fit: BoxFit.cover,
            errorBuilder: (context, error, stack) => Container(
              color: Color(0xFF004170),
              child: Center(
                child: Icon(Icons.person, size: 80, color: Colors.white),
              ),
            ),
          ),
        )
            : Container(
          color: Color(0xFF004170),
          child: Center(
            child: Icon(Icons.person, size: 80, color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Column(
      children: [
        TextField(
          controller: _searchController,
          style: TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Entre le nom d\'un joueur...',
            hintStyle: TextStyle(color: Colors.white60),
            filled: true,
            fillColor: Color(0xFF000814).withOpacity(0.95),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(color: Color(0xFFDC143C), width: 2),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(color: Color(0xFFDC143C), width: 2),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(color: Color(0xFFDC143C), width: 2),
            ),
            suffixIcon: Icon(Icons.search, color: Colors.white),
          ),
        ),
        if (_showSuggestions && _searchResults.isNotEmpty)
          Container(
            margin: EdgeInsets.only(top: 8),
            decoration: BoxDecoration(
              color: Color(0xFF000814).withOpacity(0.95),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withOpacity(0.1)),
            ),
            constraints: BoxConstraints(maxHeight: 300),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _searchResults.length,
              itemBuilder: (context, index) {
                final player = _searchResults[index];
                return ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/${player['photo']}',
                      width: 40,
                      height: 40,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) => Container(
                        width: 40,
                        height: 40,
                        color: Color(0xFF004170),
                        child: Center(
                          child: Text(
                            player['nom'][0],
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ),
                  ),
                  title: Text(
                    player['nom'],
                    style: TextStyle(color: Colors.white, fontSize: 14),
                  ),
                  subtitle: Text(
                    '${player['poste']} • ${player['nationalite']}',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  onTap: () => _makeGuess(player),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildAttemptsHistory() {
    if (attempts.isEmpty) return SizedBox.shrink();

    return Column(
      children: attempts.map((attempt) {
        final isCorrect = attempt['correct'] as bool;
        return Container(
          margin: EdgeInsets.only(bottom: 10),
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Color(0xFF000814).withOpacity(0.95),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isCorrect ? Color(0xFF10b981) : Color(0xFFE30613),
              width: 2,
            ),
            boxShadow: isCorrect
                ? [
              BoxShadow(
                color: Color(0xFF10b981).withOpacity(0.3),
                blurRadius: 15,
                spreadRadius: 2,
              ),
            ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '#${attempt['attemptNumber']}',
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 12,
                ),
              ),
              Expanded(
                child: Text(
                  attempt['playerName'],
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              Text(
                isCorrect ? '✅' : '❌',
                style: TextStyle(fontSize: 20),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildResultBox() {
    return TweenAnimationBuilder(
      duration: Duration(milliseconds: 1000),
      tween: Tween<double>(begin: 0, end: 1),
      builder: (context, double value, child) {
        return Transform.scale(
          scale: value,
          child: Opacity(
            opacity: value,
            child: child,
          ),
        );
      },
      child: Container(
        padding: EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Color(0xFF000814).withOpacity(0.95),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
          boxShadow: [
            BoxShadow(
              color: Color(0xFF004170).withOpacity(0.5),
              blurRadius: 30,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              gameWon ? '🎉 BRAVO ! 🎉' : '😢 PERDU !',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 20),
            if (dailyPlayer?['photo'] != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(75),
                child: Image.asset(
                  'assets/${dailyPlayer!['photo']}',
                  width: 150,
                  height: 150,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      color: Color(0xFF004170),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        dailyPlayer!['nom'][0],
                        style: TextStyle(color: Colors.white, fontSize: 60, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
              ),
            SizedBox(height: 20),
            Text(
              gameWon
                  ? 'Tu as trouvé ${dailyPlayer!['nom']} en $currentAttempt tentative${currentAttempt > 1 ? 's' : ''} !'
                  : 'C\'était ${dailyPlayer!['nom']} !',
              style: TextStyle(color: Colors.white, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 20),
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Prochain joueur dans :', style: TextStyle(color: Colors.white70)),
                  Text(
                    _timeUntilMidnight,
                    style: TextStyle(
                      color: Color(0xFF4A9EFF),
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showStatsModal() {
    showDialog(
      context: context,
      builder: (context) => _PhotoStatsModal(),
    );
  }

  void _showHelpModal() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Text('📸 Mode Photo - Aide', style: TextStyle(color: Color(0xFF0066cc))),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('🎯 Objectif', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text(
                'Devine l\'identité d\'un joueur du PSG à partir de sa photo floue !',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              SizedBox(height: 16),
              Text('🎮 Comment jouer', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text(
                '• Une photo floue est affichée\n'
                    '• Tu as 6 tentatives maximum\n'
                    '• À chaque erreur, le flou diminue\n'
                    '• Plus tu devines vite, mieux c\'est !',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              SizedBox(height: 16),
              Text('🔍 Niveaux de flou', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text(
                '1️⃣ Flou maximum (très difficile)\n'
                    '2️⃣-3️⃣ Flou important\n'
                    '4️⃣-5️⃣ Flou modéré\n'
                    '6️⃣ Flou léger (presque visible)',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Fermer', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );
  }

  void _showAboutModal() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF1a1a2e),
        title: Text('À propos', style: TextStyle(color: Color(0xFF0066cc))),
        content: SingleChildScrollView(
          child: Text(
            'PSGDLE est un jeu indépendant créé par un passionné. '
                'Contact : Matt21Graphics@gmail.com',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Fermer', style: TextStyle(color: Color(0xFF0066cc))),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// CLASSE DE STATISTIQUES POUR LE MODE PHOTO
// ============================================================================

class PhotoGameStats {
  int gamesPlayed;
  int gamesWon;
  int totalAttempts;
  int? bestScore;
  int currentStreak;
  int maxStreak;
  String? lastWinDate;
  Map<String, int> distribution;

  PhotoGameStats({
    this.gamesPlayed = 0,
    this.gamesWon = 0,
    this.totalAttempts = 0,
    this.bestScore,
    this.currentStreak = 0,
    this.maxStreak = 0,
    this.lastWinDate,
    Map<String, int>? distribution,
  }) : distribution = distribution ?? {};

  factory PhotoGameStats.fromJson(Map<String, dynamic> json) {
    return PhotoGameStats(
      gamesPlayed: json['gamesPlayed'] ?? 0,
      gamesWon: json['gamesWon'] ?? 0,
      totalAttempts: json['totalAttempts'] ?? 0,
      bestScore: json['bestScore'],
      currentStreak: json['currentStreak'] ?? 0,
      maxStreak: json['maxStreak'] ?? 0,
      lastWinDate: json['lastWinDate'],
      distribution: Map<String, int>.from(json['distribution'] ?? {}),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'gamesPlayed': gamesPlayed,
      'gamesWon': gamesWon,
      'totalAttempts': totalAttempts,
      'bestScore': bestScore,
      'currentStreak': currentStreak,
      'maxStreak': maxStreak,
      'lastWinDate': lastWinDate,
      'distribution': distribution,
    };
  }
}

// ============================================================================
// MODAL DE STATISTIQUES POUR LE MODE PHOTO
// ============================================================================

class _PhotoStatsModal extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PhotoGameStats>(
      future: _loadStats(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Center(child: CircularProgressIndicator());
        }

        final stats = snapshot.data!;
        final winRate = stats.gamesPlayed > 0 ? ((stats.gamesWon / stats.gamesPlayed) * 100).round() : 0;
        final avgAttempts = stats.gamesWon > 0 ? (stats.totalAttempts / stats.gamesWon).toStringAsFixed(1) : '-';

        return AlertDialog(
          backgroundColor: Color(0xFF1a1a2e),
          title: Text('📊 Mes Statistiques - Photo', style: TextStyle(color: Color(0xFF0066cc))),
          content: SingleChildScrollView(
            child: stats.gamesPlayed == 0
                ? _buildEmptyStats()
                : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildStatCard('${stats.gamesPlayed}', '🎮 Parties jouées'),
                _buildStatCard('$winRate%', '📈 Taux de réussite'),
                _buildStatCard('${stats.currentStreak}', '🔥 Série actuelle'),
                _buildStatCard('${stats.maxStreak}', '🏆 Meilleure série'),
                _buildStatCard(avgAttempts, '⚽ Moy. tentatives'),
                _buildStatCard('${stats.bestScore ?? "-"}', '🎯 Meilleur score'),
                SizedBox(height: 20),
                Text(
                  '📊 Distribution',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 10),
                _buildDistributionChart(stats),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.remove('psgdle_photo_stats');
                Navigator.pop(context);
              },
              child: Text('Réinitialiser', style: TextStyle(color: Color(0xFFE30613))),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Fermer', style: TextStyle(color: Color(0xFF0066cc))),
            ),
          ],
        );
      },
    );
  }

  Future<PhotoGameStats> _loadStats() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('psgdle_photo_stats');
    return saved != null ? PhotoGameStats.fromJson(json.decode(saved)) : PhotoGameStats();
  }

  Widget _buildEmptyStats() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('📸', style: TextStyle(fontSize: 60)),
          SizedBox(height: 20),
          Text(
            'Aucune partie jouée pour le moment.',
            style: TextStyle(color: Colors.white, fontSize: 16),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 10),
          Text(
            'Lance ta première partie\npour voir tes statistiques !',
            style: TextStyle(color: Colors.white70, fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String value, String label) {
    return Container(
      margin: EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color(0xFF004170).withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            flex: 1,
            child: Text(
              value,
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDistributionChart(PhotoGameStats stats) {
    final maxCount = stats.distribution.values.isEmpty ? 1 : stats.distribution.values.reduce((a, b) => a > b ? a : b);

    return Column(
      children: [
        for (int i = 1; i <= 6; i++) _buildChartRow(i, stats, maxCount),
      ],
    );
  }

  Widget _buildChartRow(int attempts, PhotoGameStats stats, int maxCount) {
    final key = attempts.toString();
    final count = stats.distribution[key] ?? 0;
    final percentage = maxCount > 0 ? (count / maxCount) : 0.0;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$attempts tentative${attempts > 1 ? 's' : ''}',
              style: TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                Container(
                  height: 25,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: percentage,
                  child: Container(
                    height: 25,
                    decoration: BoxDecoration(
                      color: Color(0xFF004170),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Center(
                      child: Text(
                        count.toString(),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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
}

