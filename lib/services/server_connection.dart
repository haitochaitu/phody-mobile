import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'dart:io';

class ServerConnection extends ChangeNotifier {
  String? _serverIp;
  int _serverPort = 8080;
  WebSocketChannel? _wsChannel;
  String? _tvName; // TV device name/model
  
  // Connection state
  bool _isConnected = false;
  bool _isPaired = false;
  String? _currentPairingCode;
  String? _connectionError;
  
  // Track active HTTP clients to close them
  final List<http.Client> _activeClients = [];

  // Getters
  String? get serverIp => _serverIp;
  int get serverPort => _serverPort;
  String? get tvName => _tvName;
  bool get isConnected => _isConnected;
  bool get isPaired => _isPaired;
  String? get currentPairingCode => _currentPairingCode;
  String? get connectionError => _connectionError;

  // Stream for incoming WebSocket messages
  Stream<dynamic>? get wsStream => _wsChannel?.stream;

  /// Encode IP address to 8-digit hex code
  static String encodeIPToCode(String ip) {
    try {
      final parts = ip.split('.');
      if (parts.length != 4) {
        throw Exception('Invalid IP format');
      }
      
      final octets = parts.map((p) => int.parse(p)).toList();
      final encoded = octets
          .map((o) => o.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join();
      
      return encoded;
    } catch (e) {
      return '';
    }
  }

  /// Decode 8-digit hex code to IP address
  static String decodeCodeToIP(String code) {
    try {
      code = code.toUpperCase().trim();
      if (code.length != 8) {
        throw Exception('Code must be 8 hex digits');
      }
      
      final octets = <int>[];
      for (int i = 0; i < 4; i++) {
        final hex = code.substring(i * 2, i * 2 + 2);
        octets.add(int.parse(hex, radix: 16));
      }
      
      return octets.join('.');
    } catch (e) {
      return '';
    }
  }

  /// Discover Phody TV on the network by scanning the local subnet
  Future<String?> discoverTV() async {
    try {
      // Get local IP first
      final localIp = await _getLocalIP();
      if (localIp == null || localIp.isEmpty) {
        _connectionError = 'Could not determine local IP';
        notifyListeners();
        return null;
      }

      // Extract subnet from local IP
      final parts = localIp.split('.');
      if (parts.length != 4) {
        _connectionError = 'Invalid IP format';
        notifyListeners();
        return null;
      }

      final subnet = '${parts[0]}.${parts[1]}.${parts[2]}.';
      
      // Scan all IPs in the subnet
      for (int i = 1; i < 255; i++) {
        final testIp = '$subnet$i';
        
        try {
          final response = await http.get(
            Uri.http('$testIp:8080', '/api/pairing-status'),
          ).timeout(const Duration(milliseconds: 500));

          if (response.statusCode == 200) {
            _serverIp = testIp;
            _isConnected = true;
            _connectionError = null;
            notifyListeners();
            return testIp;
          }
        } catch (e) {
          continue; // Try next IP
        }
      }

      _connectionError = 'No Phody TV found on network';
      notifyListeners();
      return null;
    } catch (e) {
      _connectionError = 'Discovery error: ${e.toString()}';
      notifyListeners();
      return null;
    }
  }

  /// Get local device IP address
  Future<String?> _getLocalIP() async {
    try {
      for (var interface in await NetworkInterface.list()) {
        for (var addr in interface.addresses) {
          if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
            return addr.address;
          }
        }
      }
      return null;
    } catch (e) {
      //print('Error getting local IP: $e');
      return null;
    }
  }

  /// Connect using 8-digit hex code
  Future<bool> connectUsingCode(String code) async {
    try {
      final ip = decodeCodeToIP(code);
      if (ip.isEmpty) {
        _connectionError = 'Invalid code format. Use 8 hex digits';
        notifyListeners();
        return false;
      }
      
      await connectToServer(ip, code);
      return _isConnected;
    } catch (e) {
      _connectionError = 'Failed to connect: ${e.toString()}';
      notifyListeners();
      return false;
    }
  }

  /// Set server IP and connect
  Future<void> connectToServer(String ip, [String? hexCode]) async {
    try {
      final timestamp = DateTime.now().toString();
      print('[CONNECT] [$timestamp] ========== CONNECTION INITIATED ==========');
      print('[CONNECT] [$timestamp] Target IP: $ip');
      print('[CONNECT] [$timestamp] Target Port: $_serverPort');
      print('[CONNECT] [$timestamp] Hex Code: ${hexCode ?? "auto-derived from IP"}');
      
      _serverIp = ip;
      _connectionError = null;
      
      print('[CONNECT] [$timestamp] Testing HTTP connection...');
      print('[CONNECT] [$timestamp] URL: http://$ip:$_serverPort/api/pairing-code');
      print('[CONNECT] [$timestamp] Timeout: 5 seconds');
      
      // Test HTTP connection
      final response = await http.get(
        Uri.http('$ip:$_serverPort', '/api/pairing-code'),
      ).timeout(const Duration(seconds: 5));

      print('[CONNECT] [$timestamp] ✓ HTTP response received');
      print('[CONNECT] [$timestamp] Status: ${response.statusCode}');
      print('[CONNECT] [$timestamp] Response body length: ${response.body.length}');
      print('[CONNECT] [$timestamp] Headers: ${response.headers}');

      if (response.statusCode == 200) {
        _isConnected = true;
        _connectionError = null;
        
        print('[CONNECT] [$timestamp] ✓✓ HTTP connection successful');
        print('[CONNECT] [$timestamp] Set _isConnected = true');
        print('[CONNECT] [$timestamp] Verifying hex code...');
        
        // Verify pairing with the hex code (use provided code or derive from IP)
        final codeToVerify = hexCode ?? encodeIPToCode(ip);
        print('[CONNECT] [$timestamp] Code to verify: $codeToVerify');
        
        await verifyPairingCode(codeToVerify);
        
        // Try to establish WebSocket
        print('[CONNECT] [$timestamp] Attempting to establish WebSocket connection');
        _connectWebSocket();
        
        print('[CONNECT] [$timestamp] ========== CONNECTION SETUP COMPLETED ==========');
        notifyListeners();
      } else {
        throw Exception('Server returned ${response.statusCode}');
      }
    } catch (e) {
      final timestamp = DateTime.now().toString();
      _isConnected = false;
      _connectionError = 'Failed to connect: ${e.toString()}';
      print('[CONNECT_ERROR] [$timestamp] Connection failed');
      print('[CONNECT_ERROR] [$timestamp] Error: $_connectionError');
      print('[CONNECT_ERROR] [$timestamp] Exception type: ${e.runtimeType}');
      print('[CONNECT_ERROR] [$timestamp] Stack trace: $e');
      notifyListeners();
    }
  }

  /// Fetch new pairing code
  Future<void> fetchPairingCode() async {
    try {
      final timestamp = DateTime.now().toString();
      print('[FETCH_CODE] [$timestamp] Fetching pairing code from $_serverIp:$_serverPort');
      
      final response = await http.get(
        Uri.http('$_serverIp:$_serverPort', '/api/pairing-code'),
      ).timeout(const Duration(seconds: 5));

      print('[FETCH_CODE] [$timestamp] Response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _currentPairingCode = data['pairingCode'];
        print('[FETCH_CODE] [$timestamp] Pairing code fetched: $_currentPairingCode');
        notifyListeners();
      } else {
        throw Exception('Failed to fetch pairing code');
      }
    } catch (e) {
      final timestamp = DateTime.now().toString();
      _connectionError = 'Failed to fetch pairing code: ${e.toString()}';
      print('[FETCH_CODE_ERROR] [$timestamp] Error: $_connectionError');
      notifyListeners();
    }
  }

  /// Verify pairing with hex code (IP address)
  Future<bool> verifyPairingCode(String hexCode) async {
    try {
      final timestamp = DateTime.now().toString();
      print('[VERIFY] [$timestamp] ========== VERIFYING PAIRING CODE ==========');
      print('[VERIFY] [$timestamp] Server: $_serverIp:$_serverPort');
      print('[VERIFY] [$timestamp] Hex code: $hexCode');
      print('[VERIFY] [$timestamp] Current _isPaired: $_isPaired');
      print('[VERIFY] [$timestamp] Current _isConnected: $_isConnected');
      
      final response = await http.post(
        Uri.http('$_serverIp:$_serverPort', '/api/verify-pairing'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'pairingCode': hexCode}),
      ).timeout(const Duration(seconds: 5));

      print('[VERIFY] [$timestamp] ✓ Response received');
      print('[VERIFY] [$timestamp] Response status: ${response.statusCode}');
      print('[VERIFY] [$timestamp] Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _isPaired = true;
          _connectionError = null;
          // Capture TV name if available
          _tvName = data['deviceName'] ?? data['tvName'] ?? 'TV';
          print('[VERIFY] [$timestamp] ✓✓ PAIRING SUCCESSFUL!');
          print('[VERIFY] [$timestamp] Set _isPaired = true');
          print('[VERIFY] [$timestamp] TV Name: $_tvName');
          print('[VERIFY] [$timestamp] ========== PAIRING VERIFICATION COMPLETED ==========');
          notifyListeners();
          return true;
        } else {
          print('[VERIFY] [$timestamp] ✗ Pairing verification failed: ${data['message']}');
          _isPaired = false;
          notifyListeners();
        }
      } else {
        print('[VERIFY] [$timestamp] ✗ Pairing verification returned status ${response.statusCode}');
      }
      return false;
    } catch (e) {
      final timestamp = DateTime.now().toString();
      _connectionError = 'Pairing failed: ${e.toString()}';
      print('[VERIFY_ERROR] [$timestamp] ========== PAIRING VERIFICATION FAILED ==========');
      print('[VERIFY_ERROR] [$timestamp] Exception: $e');
      print('[VERIFY_ERROR] [$timestamp] Exception type: ${e.runtimeType}');
      print('[VERIFY_ERROR] [$timestamp] Connection error: $_connectionError');
      print('[VERIFY_ERROR] [$timestamp] Set _isPaired = false');
      _isPaired = false;
      notifyListeners();
      return false;
    }
  }

  /// Check if device is already paired/connected via pairing status API endpoint
  /// Returns true if connected, false if not connected or API fails
  /// Does NOT retry or wait on failure
  Future<bool> checkPairingStatus() async {
    try {
      final timestamp = DateTime.now().toString();
      if (_serverIp == null || _serverPort == 0) {
        print('[PAIRING_STATUS] [$timestamp] ✗ No server IP configured');
        return false;
      }

      print('[PAIRING_STATUS] [$timestamp] ========== CHECKING PAIRING STATUS ==========');
      print('[PAIRING_STATUS] [$timestamp] Server: $_serverIp:$_serverPort');
      print('[PAIRING_STATUS] [$timestamp] Current _isConnected: $_isConnected');
      print('[PAIRING_STATUS] [$timestamp] Current _isPaired: $_isPaired');
      print('[PAIRING_STATUS] [$timestamp] Sending HTTP GET request...');
      
      final response = await http.get(
        Uri.http('$_serverIp:$_serverPort', '/api/pairing-status'),
      ).timeout(const Duration(seconds: 5));

      print('[PAIRING_STATUS] [$timestamp] Response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final isPaired = data['isPaired'] == true || data['connected'] == true;
        
        if (isPaired) {
          _isPaired = true;
          _isConnected = true;
          _tvName = data['deviceName'] ?? data['tvName'] ?? 'TV';
          _connectionError = null;
          print('[PAIRING_STATUS] [$timestamp] Device is paired and connected. TV Name: $_tvName');
          notifyListeners();
          return true;
        } else {
          print('[PAIRING_STATUS] [$timestamp] Device is not paired');
          return false;
        }
      } else {
        print('[PAIRING_STATUS] [$timestamp] API returned status ${response.statusCode}');
        return false;
      }
    } on TimeoutException {
      final timestamp = DateTime.now().toString();
      print('[PAIRING_STATUS_ERROR] [$timestamp] API timeout - device not connected');
      _connectionError = 'Connection check timed out';
      notifyListeners();
      return false;
    } catch (e) {
      final timestamp = DateTime.now().toString();
      print('[PAIRING_STATUS_ERROR] [$timestamp] Error checking pairing status: $e');
      print('[PAIRING_STATUS_ERROR] [$timestamp] Exception type: ${e.runtimeType}');
      _connectionError = 'Failed to check connection: ${e.toString()}';
      notifyListeners();
      return false;
    }
  }

  /// Validate connection is alive with a quick ping test
  Future<bool> validateConnection() async {
    try {
      final timestamp = DateTime.now().toString();
      if (!_isConnected || _serverIp == null) {
        print('[VALIDATE] [$timestamp] Connection flag is false or no server IP');
        _isConnected = false;
        _connectionError = 'Not connected to server';
        notifyListeners();
        return false;
      }

      print('[VALIDATE] [$timestamp] Testing connection to $_serverIp:$_serverPort');
      print('[VALIDATE] [$timestamp] Time: ${DateTime.now().toIso8601String()}');
      
      // Quick ping test with short 5-second timeout
      final response = await http.get(
        Uri.http('$_serverIp:$_serverPort', '/api/pairing-status'),
      ).timeout(const Duration(seconds: 5));

      print('[VALIDATE] [$timestamp] Response status: ${response.statusCode}');
      print('[VALIDATE] [$timestamp] Time: ${DateTime.now().toIso8601String()}');
      
      if (response.statusCode == 200) {
        print('[VALIDATE] [$timestamp] Connection is alive ✓');
        _isConnected = true;
        _connectionError = null;
        notifyListeners();
        return true;
      } else {
        print('[VALIDATE] [$timestamp] Connection test failed with status ${response.statusCode}');
        _isConnected = false;
        _connectionError = 'Server not responding';
        notifyListeners();
        return false;
      }
    } catch (e) {
      final timestamp = DateTime.now().toString();
      print('[VALIDATE_ERROR] [$timestamp] Connection test failed: $e');
      print('[VALIDATE_ERROR] [$timestamp] Exception type: ${e.runtimeType}');
      _isConnected = false;
      _connectionError = 'Connection lost: ${e.toString()}';
      notifyListeners();
      return false;
    }
  }

  /// Upload file to server with fresh connection and retry logic
  Future<bool> uploadFile(String filePath, String fileName) async {
    final timestamp = DateTime.now().toString();
    final maxRetries = 3;
    int retryCount = 0;
    
    print('[UPLOAD] [$timestamp] ========== UPLOAD STARTED ==========');
    print('[UPLOAD] [$timestamp] File: $fileName');
    print('[UPLOAD] [$timestamp] Path: $filePath');
    print('[UPLOAD] [$timestamp] Server: $_serverIp:$_serverPort');
    print('[UPLOAD] [$timestamp] Is connected: $_isConnected');
    print('[UPLOAD] [$timestamp] Is paired: $_isPaired');
    
    // Get file size to calculate dynamic timeout
    File file;
    int fileSize = 0;
    try {
      file = File(filePath);
      fileSize = file.lengthSync();
      final fileSizeMB = (fileSize / (1024 * 1024)).toStringAsFixed(1);
      print('[UPLOAD] [$timestamp] File size: $fileSizeMB MB ($fileSize bytes)');
      print('[UPLOAD] [$timestamp] File exists: ${file.existsSync()}');
    } catch (e) {
      print('[UPLOAD_ERROR] [$timestamp] Error reading file size: $e');
      print('[UPLOAD_ERROR] [$timestamp] Exception type: ${e.runtimeType}');
      _connectionError = 'Cannot read file: $e';
      notifyListeners();
      return false;
    }
    
    // Calculate timeout based on file size: 2 seconds per MB + 30 second buffer
    // This ensures slow connections don't timeout
    int timeoutSeconds;
    if (fileSize > 0) {
      int fileSizeMB = (fileSize / (1024 * 1024)).ceil();
      timeoutSeconds = (fileSizeMB * 2) + 30;
    } else {
      timeoutSeconds = 60; // Default fallback
    }
    print('[UPLOAD] [$timestamp] Calculated timeout: $timeoutSeconds seconds');
    
    // Close all previous connections before starting new upload
    print('[UPLOAD] [$timestamp] ===== CLEANING UP PREVIOUS CONNECTIONS =====');
    print('[UPLOAD] [$timestamp] Total previous connections: ${_activeClients.length}');
    
    for (int i = 0; i < _activeClients.length; i++) {
      try {
        final client = _activeClients[i];
        client.close();
        print('[UPLOAD] [$timestamp] Closed previous connection ${i + 1}/${_activeClients.length}');
      } catch (e) {
        print('[UPLOAD_ERROR] [$timestamp] Error closing previous connection ${i + 1}: $e');
      }
    }
    
    if (_activeClients.isNotEmpty) {
      print('[UPLOAD] [$timestamp] All ${_activeClients.length} previous connections closed');
    } else {
      print('[UPLOAD] [$timestamp] No previous connections to clean up');
    }
    _activeClients.clear();
    print('[UPLOAD] [$timestamp] ===== CLEANUP COMPLETE =====');
    
    while (retryCount < maxRetries) {
      final freshClient = http.Client(); // Create fresh connection for this upload
      _activeClients.add(freshClient); // Track this connection
      
      try {
        print('[UPLOAD] [$timestamp] ========== FRESH CONNECTION CREATED ==========');
        print('[UPLOAD] [$timestamp] Attempt: ${retryCount + 1}/$maxRetries');
        print('[UPLOAD] [$timestamp] Time: ${DateTime.now().toIso8601String()}');
        
        final uri = Uri.http('$_serverIp:$_serverPort', '/api/upload');
        print('[UPLOAD] [$timestamp] Target URL: http://$_serverIp:$_serverPort/api/upload');
        print('[UPLOAD] [$timestamp] Creating multipart request...');
        
        final request = http.MultipartRequest('POST', uri);
        
        try {
          print('[UPLOAD] [$timestamp] Reading file into multipart...');
          final file = await http.MultipartFile.fromPath('file', filePath);
          print('[UPLOAD] [$timestamp] ✓ File loaded - size: ${file.length} bytes');
          request.files.add(file);
          print('[UPLOAD] [$timestamp] ✓ File added to multipart request');
        } catch (e) {
          print('[UPLOAD_ERROR] [$timestamp] ✗ Failed to read file: $e');
          print('[UPLOAD_ERROR] [$timestamp] Exception type: ${e.runtimeType}');
          _connectionError = 'Failed to read file: $e';
          notifyListeners();
          throw Exception('Failed to read file: $e');
        }

        print('[UPLOAD] [$timestamp] Sending upload request...');
        print('[UPLOAD] [$timestamp] Timeout: $timeoutSeconds seconds');
        print('[UPLOAD] [$timestamp] Time started: ${DateTime.now().toIso8601String()}');
        
        http.StreamedResponse response;
        try {
          // Use calculated timeout based on file size (2 sec per MB + 30 sec buffer)
          response = await freshClient.send(request)
              .timeout(Duration(seconds: timeoutSeconds));
          print('[UPLOAD] [$timestamp] ✓ Response received from server');
          print('[UPLOAD] [$timestamp] Time received: ${DateTime.now().toIso8601String()}');
        } catch (e) {
          print('[UPLOAD_ERROR] [$timestamp] ✗ Upload request failed/timeout: $e');
          print('[UPLOAD_ERROR] [$timestamp] Exception type: ${e.runtimeType}');
          print('[UPLOAD_ERROR] [$timestamp] Time of error: ${DateTime.now().toIso8601String()}');
          throw Exception('Upload request failed: $e');
        }

        print('[UPLOAD] [$timestamp] Response status: ${response.statusCode}');
        print('[UPLOAD] [$timestamp] Response headers: ${response.headers}');
        print('[UPLOAD] [$timestamp] Time: ${DateTime.now().toIso8601String()}');

        if (response.statusCode == 200) {
          try {
            print('[UPLOAD] [$timestamp] Reading response body...');
            final responseBody = await response.stream.bytesToString();
            print('[UPLOAD] [$timestamp] Response body: $responseBody');
            final data = jsonDecode(responseBody);
            if (data['success'] == true) {
              _connectionError = null;
              print('[UPLOAD] [$timestamp] ✓✓✓ UPLOAD SUCCESSFUL on attempt ${retryCount + 1} ✓✓✓');
              print('[UPLOAD] [$timestamp] ========== UPLOAD COMPLETED SUCCESSFULLY ==========');
              
              // Notify TV app asynchronously (non-blocking)
              print('[UPLOAD] [$timestamp] Sending file uploaded notification (non-blocking)...');
              notifyFileUploaded(fileName).catchError((e) {
                print('[NOTIFY] [$timestamp] Notification error (non-blocking): $e');
              });
              
              notifyListeners();
              return true;
            } else {
              _connectionError = 'Upload failed: Please try with a smaller file';
              print('[UPLOAD_ERROR] [$timestamp] Server returned success=false');
              notifyListeners();
              return false;
            }
          } catch (e) {
            _connectionError = 'Failed to parse response: $e';
            print('[UPLOAD_ERROR] [$timestamp] Failed to parse response: $e');
            print('[UPLOAD_ERROR] [$timestamp] Exception type: ${e.runtimeType}');
            notifyListeners();
            return false;
          }
        } else if (response.statusCode == 507) {
          // Insufficient storage on TV
          print('[UPLOAD_ERROR] [$timestamp] ✗ TV out of storage (HTTP 507)');
          _connectionError = 'Upload failed: Please try with a smaller file';
          notifyListeners();
          return false;
        } else {
          print('[UPLOAD_ERROR] [$timestamp] ✗ Upload failed with status ${response.statusCode}');
          _connectionError = 'Upload failed: Please try with a smaller file';
          notifyListeners();
          return false;
        }
      } catch (e) {
        retryCount++;
        String errorMsg = e.toString();
        print('[UPLOAD_ERROR] [$timestamp] ========== ERROR ON ATTEMPT $retryCount/$maxRetries ==========');
        print('[UPLOAD_ERROR] [$timestamp] Error: $errorMsg');
        print('[UPLOAD_ERROR] [$timestamp] Exception type: ${e.runtimeType}');
        print('[UPLOAD_ERROR] [$timestamp] Time: ${DateTime.now().toIso8601String()}');
        
        // Check if error is connection refused (server down/unreachable)
        bool isConnectionRefused = errorMsg.contains('refused') || 
                                   errorMsg.contains('refused the network connection') ||
                                   errorMsg.contains('Connection refused');
        
        if (isConnectionRefused) {
          print('[UPLOAD_ERROR] [$timestamp] ========== CRITICAL: CONNECTION REFUSED ==========');
          print('[UPLOAD_ERROR] [$timestamp] Server is no longer reachable - disconnecting');
          print('[UPLOAD_ERROR] [$timestamp] Previous _isConnected: $_isConnected');
          print('[UPLOAD_ERROR] [$timestamp] Previous _isPaired: $_isPaired');
          
          // Force disconnect and reset pairing state on mobile
          _isConnected = false;
          _isPaired = false;
          _connectionError = 'Server connection lost. Please pair again.';
          notifyListeners();
          
          print('[UPLOAD_ERROR] [$timestamp] Set _isConnected: $_isConnected');
          print('[UPLOAD_ERROR] [$timestamp] Set _isPaired: $_isPaired');
          print('[UPLOAD_ERROR] [$timestamp] Notifying TV app to reset pairing...');
          
          // Notify TV app to reset pairing too (non-blocking)
          _notifyTVResetPairing();
          
          return false; // Don't retry, let user re-pair
        }
        
        // Check if error is connection-related but not refused (should retry)
        bool isConnectionError = errorMsg.contains('timeout') ||
                               errorMsg.contains('TimeoutException');
        
        if (isConnectionError && retryCount < maxRetries) {
          print('[UPLOAD_ERROR] [$timestamp] Connection timeout - will retry after 2 seconds');
          print('[UPLOAD_ERROR] [$timestamp] Current time: ${DateTime.now().toIso8601String()}');
          
          // Wait 2 seconds before retry
          await Future.delayed(const Duration(seconds: 2));
          print('[UPLOAD_ERROR] [$timestamp] Resuming after retry delay...');
          continue;
        } else if (retryCount >= maxRetries) {
          _connectionError = 'Upload failed after $maxRetries attempts: ${e.toString()}';
          print('[UPLOAD_ERROR] [$timestamp] ✗✗✗ ALL $maxRetries ATTEMPTS FAILED ✗✗✗');
          print('[UPLOAD_ERROR] [$timestamp] Final error: $_connectionError');
          notifyListeners();
          return false;
        } else {
          // Non-connection error, don't retry
          _connectionError = 'Upload failed: ${e.toString()}';
          print('[UPLOAD_ERROR] [$timestamp] Non-retryable error: $_connectionError');
          notifyListeners();
          return false;
        }
      } finally {
        // Close the fresh connection after upload attempt
        print('[UPLOAD] [$timestamp] ===== CLOSING FRESH CONNECTION =====');
        print('[UPLOAD] [$timestamp] Time: ${DateTime.now().toIso8601String()}');
        try {
          freshClient.close();
          _activeClients.remove(freshClient); // Remove from tracking
          print('[UPLOAD] [$timestamp] ✓ Connection closed successfully');
        } catch (e) {
          print('[UPLOAD_ERROR] [$timestamp] Error closing connection: $e');
        }
      }
    }
    
    print('[UPLOAD] [$timestamp] ========== UPLOAD PROCESS ENDED - NO RETRIES LEFT ==========');
    return false;
  }

  /// Notify TV app that file was uploaded (push notification)
  Future<void> notifyFileUploaded(String fileName) async {
    final timestamp = DateTime.now().toString();
    try {
      print('[NOTIFY] [$timestamp] Sending file upload notification: $fileName');
      final response = await http.post(
        Uri.http('$_serverIp:$_serverPort', '/api/notify-file-uploaded'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'filename': fileName, 'size': 0}),
      ).timeout(const Duration(seconds: 5));

      print('[NOTIFY] [$timestamp] Response status: ${response.statusCode}');
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        print('[NOTIFY] [$timestamp] Notification sent successfully: ${data['message']}');
      } else {
        //print('[NOTIFY] Notification failed with status ${response.statusCode}');
      }
    } catch (e) {
      //print('[NOTIFY] Error sending notification: $e');
      // Don't fail upload if notification fails
    }
  }

  /// Notify TV app to reset pairing (non-blocking)
  Future<void> _notifyTVResetPairing() async {
    try {
      //print('[RESET] Sending reset pairing notification to TV');
      await http.post(
        Uri.http('$_serverIp:$_serverPort', '/api/reset-pairing'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'reset_pairing'}),
      ).timeout(const Duration(seconds: 3)).catchError((e) {
        //print('[RESET] Error sending reset notification (non-blocking): $e');
      });
    } catch (e) {
      //print('[RESET] Error: $e');
    }
  }

  /// Connect WebSocket (currently disabled - using HTTP instead)
  void _connectWebSocket() {
    try {
      //print('[INFO] WebSocket not required - using HTTP polling for communication');
      // WebSocket support not yet implemented on TV server (NanoHTTPD limitation)
      // Mobile app uses HTTP endpoints for all communication
    } catch (e) {
      //print('[WS] Connection failed: $e');
      // WebSocket is optional, don't fail if it doesn't connect
    }
  }

  /// Send WebSocket message
  void sendWSMessage(Map<String, dynamic> message) {
    try {
      _wsChannel?.sink.add(jsonEncode(message));
    } catch (e) {
      //print('[WS] Send error: $e');
    }
  }

  /// Disconnect from server
  void disconnect() {
    final timestamp = DateTime.now().toString();
    print('[DISCONNECT] [$timestamp] ========== DISCONNECT INITIATED ==========');
    print('[DISCONNECT] [$timestamp] Previous _isConnected: $_isConnected');
    print('[DISCONNECT] [$timestamp] Previous _isPaired: $_isPaired');
    print('[DISCONNECT] [$timestamp] Previous _serverIp: $_serverIp');
    
    try {
      _wsChannel?.sink.close();
      print('[DISCONNECT] [$timestamp] WebSocket closed');
    } catch (e) {
      print('[DISCONNECT] [$timestamp] Error closing WebSocket: $e');
    }
    
    _isConnected = false;
    _isPaired = false;
    _connectionError = null;
    
    print('[DISCONNECT] [$timestamp] Set _isConnected = false');
    print('[DISCONNECT] [$timestamp] Set _isPaired = false');
    print('[DISCONNECT] [$timestamp] ========== DISCONNECT COMPLETED ==========');
    notifyListeners();
  }

  @override
  void dispose() {
    _wsChannel?.sink.close();
    super.dispose();
  }
}
