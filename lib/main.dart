import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/server_connection.dart';
import 'screens/home_screen.dart';
//import 'screens/pairing_screen.dart';
import 'screens/upload_screen.dart';
import 'share_intent_handler.dart';

final navigatorKey = GlobalKey<NavigatorState>();
final uploadScreenKey = GlobalKey<UploadScreenState>();

void main() {
  runApp(const PhodtyApp());
}

class PhodtyApp extends StatelessWidget {
  const PhodtyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => ServerConnection(),
        ),
      ],
      child: ShareIntentHandler(
        navigatorKey: navigatorKey,
        child: MaterialApp(
          title: 'Phody',
          debugShowCheckedModeBanner: false,
          navigatorKey: navigatorKey,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blue,
              brightness: Brightness.light,
            ),
            fontFamily: 'Roboto',
          ),
          home: const AppInitializer(),
          routes: {
            '/pairing': (context) => const HomeScreen(),
            '/upload': (context) => UploadScreen(key: uploadScreenKey),
          },
        ),
      ),
    );
  }
}

/// Initial screen that checks pairing status on app launch
/// Routes to upload screen if connected, pairing screen if not
class AppInitializer extends StatefulWidget {
  const AppInitializer({Key? key}) : super(key: key);

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> {
  @override
  void initState() {
    super.initState();
    _checkConnectionAndRoute();
  }

  Future<void> _checkConnectionAndRoute() async {
    final connection = context.read<ServerConnection>();
    
    //print('[APP_INIT] Checking for saved pair code and connection status...');
    
    // Load saved pair code from SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    final savedCode = prefs.getString('tv_code');
    
    bool isConnected = false;
    
    if (savedCode != null && savedCode.isNotEmpty) {
      //print('[APP_INIT] Found saved pair code: $savedCode');
      // Try to connect using saved code
      isConnected = await connection.connectUsingCode(savedCode);
      //print('[APP_INIT] Connection attempt with saved code: $isConnected');
      
      if (!isConnected) {
        //print('[APP_INIT] Failed to connect with saved code, showing pairing screen');
      }
    } else {
      //print('[APP_INIT] No saved pair code found');
    }
    
    if (!mounted) return;
    
    if (isConnected) {
      //print('[APP_INIT] Device is connected, routing to upload screen');
      // Device is successfully connected, show upload screen
      Navigator.of(context).pushReplacementNamed('/upload');
    } else {
      //print('[APP_INIT] Device is not connected, routing to pairing screen');
      // Device is not connected or connection failed, show pairing screen
      Navigator.of(context).pushReplacementNamed('/pairing');
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
