import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'screens/upload_screen.dart';
import 'screens/upload_screen.dart' show UploadScreenState;

// Platform channel for handling open with intents
const shareIntentChannel = MethodChannel('com.phody.study/shareintent');

/// Simple handler for share/open with intents
/// Only navigates to pairing if app was not running
class ShareIntentHandler extends StatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;

  const ShareIntentHandler({
    required this.child,
    required this.navigatorKey,
    Key? key,
  }) : super(key: key);

  @override
  State<ShareIntentHandler> createState() => _ShareIntentHandlerState();
}

class _ShareIntentHandlerState extends State<ShareIntentHandler> {
  StreamSubscription? _intentDataStreamSubscription;
  bool _isFirstLaunch = true;

  @override
  void initState() {
    super.initState();
    _setupIntentListeners();
  }

  void _setupIntentListeners() {
    print('[SHARE_INIT] ========== Setting up intent listeners ==========');
    print('[SHARE_INIT] Timestamp: ${DateTime.now().toIso8601String()}');
    
    // Listen for share intents (ACTION_SEND)
    print('[SHARE_INIT] Setting up getMediaStream listener...');
    _intentDataStreamSubscription =
        ReceiveSharingIntent.instance.getMediaStream().listen(
          (List<SharedMediaFile> files) {
            print('[SHARE_STREAM] ========== File received via stream ==========');
            print('[SHARE_STREAM] Timestamp: ${DateTime.now().toIso8601String()}');
            print('[SHARE_STREAM] Files count: ${files.length}');
            if (files.isNotEmpty) {
              final file = files.first;
              print('[SHARE_STREAM] ✓ Processing first file');
              print('[SHARE_STREAM] Path: ${file.path}');
              print('[SHARE_STREAM] Type: ${file.type}');
              print('[SHARE_STREAM] Duration: ${file.duration}');
              print('[SHARE_STREAM] Thumbnail: ${file.thumbnail}');
              print('[SHARE_STREAM] Is first launch: $_isFirstLaunch');
              print('[SHARE_STREAM] Calling _onFileReceived(isAppRunning=false)');
              _onFileReceived(isAppRunning: false);
            } else {
              print('[SHARE_STREAM] No files received');
            }
          },
          onError: (err) {
            print('[SHARE_STREAM_ERROR] ✗ Error in getMediaStream: $err');
            print('[SHARE_STREAM_ERROR] Exception type: ${err.runtimeType}');
            print('[SHARE_STREAM_ERROR] Stack trace: ${err.toString()}');
          },
        );

    // For app launch via share
    print('[SHARE_INIT] Calling getInitialMedia for launch intents...');
    ReceiveSharingIntent.instance.getInitialMedia().then((files) {
      print('[SHARE_INITIAL] ========== getInitialMedia completed ==========');
      print('[SHARE_INITIAL] Timestamp: ${DateTime.now().toIso8601String()}');
      print('[SHARE_INITIAL] Received ${files.length} file(s)');
      if (files.isNotEmpty) {
        final file = files.first;
        print('[SHARE_INITIAL] ✓ Processing first file from initial media');
        print('[SHARE_INITIAL] File path: ${file.path}');
        print('[SHARE_INITIAL] File type: ${file.type}');
        print('[SHARE_INITIAL] Duration: ${file.duration}');
        print('[SHARE_INITIAL] Thumbnail: ${file.thumbnail}');
        print('[SHARE_INITIAL] Is first launch: $_isFirstLaunch');
        print('[SHARE_INITIAL] Calling _onFileReceived(isAppRunning=$_isFirstLaunch)');
        _onFileReceived(isAppRunning: _isFirstLaunch);
        _isFirstLaunch = false;
      } else {
        print('[SHARE_INITIAL] No files in initial media');
      }
    }).catchError((err) {
      print('[SHARE_INITIAL_ERROR] ✗ Error in getInitialMedia: $err');
      print('[SHARE_INITIAL_ERROR] Exception type: ${err.runtimeType}');
      print('[SHARE_INITIAL_ERROR] Stack trace: ${err.toString()}');
    });

    // Listen for open with intents (ACTION_VIEW)
    print('[SHARE_INIT] Setting up open with method handler...');
    shareIntentChannel.setMethodCallHandler((call) async {
      print('[OPEN_WITH_HANDLER] ========== Method call received ==========');
      print('[OPEN_WITH_HANDLER] Timestamp: ${DateTime.now().toIso8601String()}');
      print('[OPEN_WITH_HANDLER] Method: ${call.method}');
      print('[OPEN_WITH_HANDLER] Arguments: ${call.arguments}');
      
      if (call.method == 'openWithFile') {
        final filePath = call.arguments as String?;
        print('[OPEN_WITH_HANDLER] File path: $filePath');
        print('[OPEN_WITH_HANDLER] Is first launch: $_isFirstLaunch');
        print('[OPEN_WITH_HANDLER] Path is not null/empty: ${filePath != null && filePath.isNotEmpty}');
        
        if (filePath != null && filePath.isNotEmpty) {
          // Extract file name from path
          final fileName = filePath.split('/').last;
          final fileSize = File(filePath).lengthSync();
          
          print('[OPEN_WITH_HANDLER] Extracted fileName: $fileName');
          print('[OPEN_WITH_HANDLER] File size: $fileSize bytes');
          
          // Set pending file for upload screen to process
          print('[OPEN_WITH_HANDLER] Setting pendingSharedFile');
          UploadScreenState.pendingSharedFile = {
            'fileName': fileName,
            'filePath': filePath,
            'fileSize': fileSize,
          };
          
          // If app was just launched (first time), navigate to pairing
          // Otherwise, app is already running - don't navigate
          final shouldNavigate = _isFirstLaunch;
          print('[OPEN_WITH_HANDLER] Should navigate to pairing: $shouldNavigate');
          print('[OPEN_WITH_HANDLER] Calling _onFileReceived(isAppRunning=${!_isFirstLaunch})');
          _onFileReceived(isAppRunning: !_isFirstLaunch, fileName: fileName);
          _isFirstLaunch = false;
        } else {
          print('[OPEN_WITH_HANDLER] ✗ File path is null or empty - IGNORING');
        }
      } else {
        print('[OPEN_WITH_HANDLER] ✗ Unknown method: ${call.method} - IGNORING');
      }
      return null;
    });
    print('[SHARE_INIT] ========== Intent listeners setup complete ==========');
  }

  void _onFileReceived({required bool isAppRunning, String? fileName}) {
    print('[ON_FILE_RECEIVED] ========== _onFileReceived called ==========');
    print('[ON_FILE_RECEIVED] Timestamp: ${DateTime.now().toIso8601String()}');
    print('[ON_FILE_RECEIVED] isAppRunning: $isAppRunning');
    print('[ON_FILE_RECEIVED] fileName: $fileName');
    print('[ON_FILE_RECEIVED] Navigator available: ${widget.navigatorKey.currentState != null}');
    
    if (!isAppRunning) {
      // App was not running (first launch), navigate to pairing screen
      print('[ON_FILE_RECEIVED] ✓ App was not running - will navigate to pairing screen');
      print('[ON_FILE_RECEIVED] Scheduling navigation with 500ms delay...');
      
      Future.delayed(const Duration(milliseconds: 500), () {
        print('[ON_FILE_RECEIVED] ========== Executing delayed navigation ==========');
        print('[ON_FILE_RECEIVED] Timestamp: ${DateTime.now().toIso8601String()}');
        print('[ON_FILE_RECEIVED] Navigator state: ${widget.navigatorKey.currentState}');
        
        try {
          print('[ON_FILE_RECEIVED] Calling pushNamedAndRemoveUntil to /pairing');
          widget.navigatorKey.currentState?.pushNamedAndRemoveUntil('/pairing', (route) {
            print('[ON_FILE_RECEIVED] Route predicate - route: ${route.settings.name}');
            return false;
          });
          print('[ON_FILE_RECEIVED] ✓ Navigation to pairing successful');
        } catch (e) {
          print('[ON_FILE_RECEIVED_ERROR] ✗ Navigation failed with exception');
          print('[ON_FILE_RECEIVED_ERROR] Exception: $e');
          print('[ON_FILE_RECEIVED_ERROR] Exception type: ${e.runtimeType}');
          print('[ON_FILE_RECEIVED_ERROR] Stack trace: ${StackTrace.current}');
        }
      });
    } else {
      // App is already running, keep current state
      print('[ON_FILE_RECEIVED] ✓ App is already running');
      print('[ON_FILE_RECEIVED] ✓ Keeping current state (no navigation)');
      
      // Check if currently on upload screen
      final currentRoute = widget.navigatorKey.currentState?.widget.runtimeType.toString();
      print('[ON_FILE_RECEIVED] Current route widget: $currentRoute');
      
      // Show snackbar with received filename
      if (fileName != null && fileName.isNotEmpty) {
        print('[ON_FILE_RECEIVED] Showing snackbar for $fileName');
        Future.delayed(const Duration(milliseconds: 300), () {
          try {
            final context = widget.navigatorKey.currentContext;
            if (context != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('📄 Received: $fileName'),
                  backgroundColor: Colors.blue.shade700,
                  duration: const Duration(seconds: 3),
                ),
              );
              print('[ON_FILE_RECEIVED] ✓ Snackbar shown successfully');
            } else {
              print('[ON_FILE_RECEIVED] ✗ Context not available for snackbar');
            }
          } catch (e) {
            print('[ON_FILE_RECEIVED_ERROR] Failed to show snackbar: $e');
          }
        });
      }
      
      // If app is running, try to process the pending file automatically
      print('[ON_FILE_RECEIVED] Attempting to process pending file automatically...');
      Future.delayed(const Duration(milliseconds: 100), () {
        try {
          print('[ON_FILE_RECEIVED] Calling UploadScreenState.processPendingSharedFile()');
          UploadScreenState.processPendingSharedFile();
          print('[ON_FILE_RECEIVED] ✓ processPendingSharedFile called successfully');
        } catch (e) {
          print('[ON_FILE_RECEIVED_ERROR] Failed to call processPendingSharedFile: $e');
        }
      });
    }
    print('[ON_FILE_RECEIVED] ========== _onFileReceived completed ==========');
  }

  @override
  void dispose() {
    _intentDataStreamSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
