import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/server_connection.dart';

class UploadScreen extends StatefulWidget {
  const UploadScreen({Key? key}) : super(key: key);

  @override
  State<UploadScreen> createState() => UploadScreenState();
}

class UploadScreenState extends State<UploadScreen> {
    // Static pending file for share intent
    static Map<String, dynamic>? pendingSharedFile;
    // Static reference to current instance for share intent handler callback
    static UploadScreenState? _instance;
  String? _selectedFilePath;
  String? _selectedFileName;
  int? _selectedFileSize; // File size in bytes
  bool _isUploading = false;
  List<Map<String, dynamic>> _uploadedFiles = []; // {fileName, filePath, fileSize}
  String? _displayingFileName; // Track which file is being displayed
  late ScrollController _scrollController;
  
  /// Static method to process pending shared file if screen is already visible
  static Future<void> processPendingSharedFile() async {
    print('[STATIC_PROCESS] ========== processPendingSharedFile called ==========');
    print('[STATIC_PROCESS] Instance available: ${_instance != null}');
    print('[STATIC_PROCESS] Pending file: ${pendingSharedFile != null}');
    
    if (_instance != null && pendingSharedFile != null) {
      final fileName = pendingSharedFile!["fileName"] as String?;
      final filePath = pendingSharedFile!["filePath"] as String?;
      final fileSize = pendingSharedFile!["fileSize"] as int?;
      
      print('[STATIC_PROCESS] fileName: $fileName');
      print('[STATIC_PROCESS] filePath: $filePath');
      print('[STATIC_PROCESS] fileSize: $fileSize');
      
      if (fileName != null && filePath != null && fileSize != null) {
        print('[STATIC_PROCESS] ✓ Processing pending file for auto-display on TV');
        try {
          await _instance!.saveUploadedFile(fileName, filePath, fileSize);
          print('[STATIC_PROCESS] ✓ File saved');
          await _instance!.displayFileOnTV(fileName, filePath);
          print('[STATIC_PROCESS] ✓ File displayed on TV');
          pendingSharedFile = null;
          print('[STATIC_PROCESS] ✓ Cleared pendingSharedFile');
        } catch (e) {
          print('[STATIC_PROCESS] ✗ Error processing file: $e');
        }
      }
    } else {
      print('[STATIC_PROCESS] ✗ Cannot process: instance=${_instance != null}, file=${pendingSharedFile != null}');
    }
    print('[STATIC_PROCESS] ========== processPendingSharedFile completed ==========');
  }

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    // Store reference to this instance for static access
    _instance = this;
    print('[INIT] ✓ Set _instance reference for static access');
    
    // Set status bar text/icons to white for dark background
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent, // keep background transparent/black
      statusBarIconBrightness: Brightness.light, // Android
      statusBarBrightness: Brightness.light, // iOS
    ));
    //_clearAllUploadedFiles(); // Clear all files for fresh testing
    _loadUploadedFiles();
    _debugCheckSharedPreferences();
    // Listen for connection changes
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final connection = context.read<ServerConnection>();
      connection.addListener(_onConnectionChange);
    });

    // Process pending shared file if exists
    print('[PENDING_FILE] ========== Checking for pending shared file ==========');
    print('[PENDING_FILE] pendingSharedFile is null: ${pendingSharedFile == null}');
    if (pendingSharedFile != null) {
      print('[PENDING_FILE] pendingSharedFile contents: $pendingSharedFile');
      final fileName = pendingSharedFile!["fileName"] as String?;
      final filePath = pendingSharedFile!["filePath"] as String?;
      final fileSize = pendingSharedFile!["fileSize"] as int?;
      print('[PENDING_FILE] fileName: $fileName');
      print('[PENDING_FILE] filePath: $filePath');
      print('[PENDING_FILE] fileSize: $fileSize');
      if (fileName != null && filePath != null && fileSize != null) {
        print('[PENDING_FILE] ✓ All data valid for $fileName, scheduling save...');
        Future.microtask(() async {
          print('[PENDING_FILE] ✓ Microtask executing for $fileName');
          await saveUploadedFile(fileName, filePath, fileSize);
          print('[PENDING_FILE] ✓ saveUploadedFile completed for $fileName');
          await displayFileOnTV(fileName, filePath);
          print('[PENDING_FILE] ✓ displayFileOnTV completed for $fileName');
          pendingSharedFile = null;
          print('[PENDING_FILE] ✓ Cleared pendingSharedFile');
        });
      } else {
        print('[PENDING_FILE] ✗ Invalid data: fileName=$fileName, filePath=$filePath, fileSize=$fileSize');
      }
    } else {
      print('[PENDING_FILE] No pending shared file');
    }
  }

  void _onConnectionChange() {
    final connection = context.read<ServerConnection>();
    if (!connection.isConnected && mounted) {
      //print('[UPLOAD_SCREEN] Connection lost, navigating back to pairing screen');
      _navigateToHome();
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(2)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// Validate if a file is supported and readable
  bool _isFileSupported(String filePath, String fileName) {
    try {
      print('[UPLOAD] _isFileSupported: Checking fileName: "$fileName" (length: ${fileName.length})');
      print('[UPLOAD] _isFileSupported: Checking filePath: "$filePath"');
      
      // Check file extension - more robust extraction
      final fileExtension = fileName.contains('.') 
          ? fileName.split('.').last.toLowerCase()
          : '';
      
      print('[UPLOAD] _isFileSupported: Extracted extension: "$fileExtension"');
      final supportedExtensions = ['pdf', 'png', 'jpg', 'jpeg', 'gif'];
      
      if (!supportedExtensions.contains(fileExtension)) {
        print('[UPLOAD] Unsupported file type: "$fileExtension" from fileName: "$fileName"');
        return false;
      }
      
      // Check if file exists and is readable
      final file = File(filePath);
      if (!file.existsSync()) {
        print('[UPLOAD] File does not exist: $filePath');
        return false;
      }
      
      // Try to read file size to ensure it's readable
      final fileSize = file.lengthSync();
      print('[UPLOAD] File validated: "$fileName" (size: $fileSize bytes, extension: "$fileExtension")');
      return true;
    } catch (e) {
      print('[UPLOAD] Error validating file: $e');
      print('[UPLOAD] Error type: ${e.runtimeType}');
      return false;
    }
  }

  void _navigateToHome() {
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext dialogContext) {
          return AlertDialog(
            backgroundColor: Colors.grey.shade900,
            title: const Text(
              'Connection Lost',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: const Text(
              'Connection to TV has been lost. Please reconnect.',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 16,
              ),
            ),
            actions: [
              ElevatedButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop(); // Close dialog
                  Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false); // Navigate to home screen and clear stack
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFc41e3a),
                ),
                child: const Text(
                  'OK',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          );
        },
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _instance = null; // Clear the static reference when disposing
    try {
      final connection = context.read<ServerConnection>();
      connection.removeListener(_onConnectionChange);
    } catch (e) {
      //print('[DISPOSE] Error removing listener: $e');
    }
    super.dispose();
  }

  Future<void> _debugCheckSharedPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final filesList = prefs.getStringList('uploaded_files') ?? [];
      //print('[DEBUG] SharedPreferences contains ${filesList.length} files');
      for (int i = 0; i < filesList.length; i++) {
        //print('[DEBUG] File $i: ${filesList[i]}');
      }
    } catch (e) {
      //print('[DEBUG] Error checking SharedPreferences: $e');
    }
  }

  Future<void> _clearAllUploadedFiles() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('uploaded_files');
      //print('[CLEAR] All uploaded files cleared from SharedPreferences');
    } catch (e) {
      //print('[CLEAR] Error clearing files: $e');
    }
  }

  Future<void> _loadUploadedFiles() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final filesList = prefs.getStringList('uploaded_files') ?? [];
      //print('[INIT] Loading ${filesList.length} files from SharedPreferences');
      //print('[INIT] Raw filesList: $filesList');

      final parsedFiles = <Map<String, dynamic>>[];
      final now = DateTime.now();
      final tenDaysAgo = now.subtract(const Duration(days: 10));
      bool filesRemoved = false;
      for (int i = 0; i < filesList.length; i++) {
        try {
          //print('[INIT] Parsing file $i: ${filesList[i]}');
          final decoded = jsonDecode(filesList[i]) as Map<String, dynamic>;
          //print('[INIT] Decoded: $decoded');
          final createdAtStr = decoded['createdAt']?.toString();
          final createdAt = createdAtStr != null ? DateTime.tryParse(createdAtStr) : null;
          if (createdAt != null && createdAt.isBefore(tenDaysAgo)) {
            // Remove file from disk if it exists
            final filePath = decoded['filePath']?.toString();
            if (filePath != null && filePath.isNotEmpty) {
              final file = File(filePath);
              if (file.existsSync()) {
                try {
                  file.deleteSync();
                  //print('[CLEANUP] Deleted old file: $filePath');
                } catch (e) {
                  //print('[CLEANUP] Failed to delete file: $filePath, error: $e');
                }
              }
            }
            filesRemoved = true;
            continue; // Skip adding to parsedFiles
          }
          final file = {
            'fileName': decoded['fileName']?.toString() ?? '',
            'filePath': decoded['filePath']?.toString() ?? '',
            'fileSize': decoded['fileSize'] ?? 0,
            'createdAt': createdAtStr ?? now.toIso8601String(),
          };
          //print('[INIT] Converted to: $file');
          parsedFiles.add(file);
        } catch (e) {
          //print('[INIT] Error parsing file $i: $e');
        }
      }
      if (filesRemoved) {
        // Save cleaned list back to SharedPreferences
        final cleanedList = parsedFiles.map((f) => jsonEncode(f)).toList();
        await prefs.setStringList('uploaded_files', cleanedList);
        //print('[CLEANUP] Cleaned up old files from SharedPreferences');
      }
      // Sort files by createdAt (latest first)
      parsedFiles.sort((a, b) {
        final aTime = DateTime.tryParse(a['createdAt'] ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = DateTime.tryParse(b['createdAt'] ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime); // descending
      });
      // Sort files by createdAt descending (latest first)
      parsedFiles.sort((a, b) {
        final aTime = DateTime.tryParse(a['createdAt'] ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = DateTime.tryParse(b['createdAt'] ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });
      if (mounted) {
        setState(() {
          _uploadedFiles = parsedFiles;
        });
        print('[LOAD_FILES] ✓ Successfully loaded ${_uploadedFiles.length} files into state');
        for (int i = 0; i < _uploadedFiles.length; i++) {
          print('[LOAD_FILES] File $i: ${_uploadedFiles[i]["fileName"]} (size: ${_uploadedFiles[i]["fileSize"]} bytes)');
        }
      } else {
        print('[LOAD_FILES] ✗ Widget not mounted, cannot setState');
      }
    } catch (e) {
      print('[LOAD_FILES] ✗ Error loading files: $e');
      print('[LOAD_FILES] Exception type: ${e.runtimeType}');
    }
    print('[LOAD_FILES] ========== _loadUploadedFiles completed ==========');
  }

  Future<void> _loadUploadedFilesSync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final filesList = prefs.getStringList('uploaded_files') ?? [];
      
      //print('[FILES] Loaded ${filesList.length} files from storage');
      
      final parsedFiles = filesList
          .map((fileJson) {
            try {
              return jsonDecode(fileJson) as Map<String, String>;
            } catch (e) {
              //print('[FILES] Error parsing: $fileJson - $e');
              return null;
            }
          })
          .whereType<Map<String, String>>()
          .toList();
      
      //print('[FILES] Parsed files: $parsedFiles');
      
      if (mounted) {
        setState(() {
          _uploadedFiles = parsedFiles;
        });
      }
    } catch (e) {
      //print('Error loading files sync: $e');
    }
  }

  Future<void> saveUploadedFile(String fileName, String filePath, int fileSize) async {
    final timestamp = DateTime.now().toString();
    try {
      print('[SAVE] [$timestamp] === Saving uploaded file ===');
      print('[SAVE] [$timestamp] File: $fileName');
      print('[SAVE] [$timestamp] Path: $filePath');
      print('[SAVE] [$timestamp] Size: $fileSize bytes (${_formatFileSize(fileSize)})');
      
      // Validate file before saving
      if (!_isFileSupported(filePath, fileName)) {
        print('[SAVE_ERROR] [$timestamp] File validation failed for: $fileName');
        return;
      }
      
      print('[SAVE] [$timestamp] File validation passed');
      
      final prefs = await SharedPreferences.getInstance();
      final filesList = prefs.getStringList('uploaded_files') ?? [];
      
      print('[SAVE] [$timestamp] Current files count in prefs: ${filesList.length}');
      for (int i = 0; i < filesList.length; i++) {
        try {
          final existing = jsonDecode(filesList[i]) as Map<String, dynamic>;
          print('[SAVE] [$timestamp] Existing file $i: ${existing["fileName"]} (path: ${existing["filePath"]})');
        } catch (e) {
          print('[SAVE] [$timestamp] Error reading existing file $i: $e');
        }
      }
      
      // Check if file with same path already exists
      final fileExists = filesList.any((fileJson) {
        try {
          final file = jsonDecode(fileJson) as Map<String, dynamic>;
          return file['filePath'] == filePath;
        } catch (e) {
          return false;
        }
      });
      
      if (fileExists) {
        print('[SAVE] [$timestamp] File with path "$filePath" already exists, skipping duplicate');
        return;
      }
      
      // Add new file to the beginning of the list
      final newFileMap = {'fileName': fileName, 'filePath': filePath, 'fileSize': fileSize, 'createdAt': DateTime.now().toIso8601String()};
      final newFile = jsonEncode(newFileMap);
      print('[SAVE] [$timestamp] New file entry: $newFile');
      print('[SAVE] [$timestamp] Adding new file to SharedPreferences');
      
      filesList.insert(0, newFile);
      print('[SAVE] [$timestamp] List after insert: ${filesList.length} files');
      
      final success = await prefs.setStringList('uploaded_files', filesList);
      print('[SAVE] [$timestamp] SharedPreferences save success: $success');
      print('[SAVE] [$timestamp] Files count after save: ${filesList.length}');
      if (success) {
        print('[SAVE] [$timestamp] ✓ File "$fileName" saved successfully');
        // Verify the save by reading back
        final verify = prefs.getStringList('uploaded_files') ?? [];
        print('[SAVE] [$timestamp] Verification: ${verify.length} files in prefs');
        for (int i = 0; i < verify.length; i++) {
          try {
            final verifyFile = jsonDecode(verify[i]) as Map<String, dynamic>;
            print('[SAVE] [$timestamp] Verify file $i: ${verifyFile["fileName"]}');
          } catch (e) {
            print('[SAVE] [$timestamp] Error verifying file $i: $e');
          }
        }
      } else {
        print('[SAVE] [$timestamp] ✗ Failed to save to SharedPreferences');
      }

      // Reload files from SharedPreferences to update UI
      if (success && mounted) {
        await _loadUploadedFiles();
        print('[SAVE] [$timestamp] Reloaded files from SharedPreferences');
        print('[SAVE] [$timestamp] === Save completed successfully ===');
      }
      
    } catch (e) {
      final timestamp = DateTime.now().toString();
      print('[SAVE_ERROR] [$timestamp] Error saving file: $e');
      print('[SAVE_ERROR] [$timestamp] Exception type: ${e.runtimeType}');
    }
  }

  Future<void> _pickFile() async {
    const platform = MethodChannel('com.phody.study/filepicker');
    
    try {
      final timestamp = DateTime.now().toString();
      print('[PICKER] [$timestamp] File picker requested');
      
      final result = await platform.invokeMethod<Map<dynamic, dynamic>>('pickFile');
      
      if (result != null) {
        final filePath = result['filePath'] as String?;
        final fileName = result['fileName'] as String?;
        final fileSize = result['fileSize'] as int? ?? 0;
        
        if (filePath != null && fileName != null) {
          print('[PICKER] [$timestamp] File selected: $fileName');
          print('[PICKER] [$timestamp] File size: ${_formatFileSize(fileSize)}');
          print('[PICKER] [$timestamp] File path: $filePath');
          
          setState(() {
            _selectedFilePath = filePath;
            _selectedFileName = fileName;
            _selectedFileSize = fileSize;
          });
        }
      }
    } on PlatformException catch (e) {
      final timestamp = DateTime.now().toString();
      print('[PICKER_ERROR] [$timestamp] Error: ${e.code} - ${e.message}');
      if (mounted && e.code != 'CANCELLED') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error picking file: ${e.message}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      //print('[PICKER] Unexpected error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error picking file: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _uploadFile() async {
    //print('[FLOW] ===== SELECT FILES FLOW START ====');
    //print('[FLOW] selectedFilePath: $_selectedFilePath');
    //print('[FLOW] selectedFileName: $_selectedFileName');
    
    if (_selectedFilePath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please select a file first',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isUploading = true);
    //print('[FLOW] Set _isUploading = true');

    final connection = context.read<ServerConnection>();
    //print('[FLOW] Got connection reference');
    
    try {
      // Step 1: Create link locally with filename from source path (no file copy)
      //print('[UPLOAD] Step 1: Creating link locally with source path...');
      //print('[UPLOAD] Time: ${DateTime.now().toIso8601String()}');
      await saveUploadedFile(_selectedFileName!, _selectedFilePath!, _selectedFileSize ?? 0);
      //print('[UPLOAD] Step 1: Link created with source path: $_selectedFilePath');
      //print('[UPLOAD] Time: ${DateTime.now().toIso8601String()}');
      
      // Step 2: Upload document to TV server
      //print('[UPLOAD] Step 2: Uploading file to server...');
      //print('[UPLOAD] Time: ${DateTime.now().toIso8601String()}');
      final success = await connection.uploadFile(
        _selectedFilePath!,
        _selectedFileName!,
      );
      //print('[UPLOAD] Step 2: Upload returned, success=$success');
      //print('[UPLOAD] Time: ${DateTime.now().toIso8601String()}');

      setState(() => _isUploading = false);
      //print('[FLOW] Set _isUploading = false');

      if (!mounted) return;

      if (success) {
        //print('[UPLOAD] Step 2: Upload to server successful!');
        
        // Step 3: Add file to Previously Uploaded section in memory
        //print('[UPLOAD] Step 3: Adding file to Previously Uploaded section...');
        //print('[UPLOAD] Time: ${DateTime.now().toIso8601String()}');
        
        // Check if file already exists in the list to avoid duplicates
        final fileExists = _uploadedFiles.any((file) => file['filePath'] == _selectedFilePath);
        
        if (fileExists) {
          //print('[UPLOAD] Step 3: File with path "$_selectedFilePath" already exists, skipping duplicate in UI');
        } else {
          if (mounted) {
            setState(() {
              _uploadedFiles.insert(0, {
                'fileName': _selectedFileName!,
                'filePath': _selectedFilePath!,
              });
            });
            //print('[UPLOAD] Step 3: File added to list, length=${_uploadedFiles.length}');
          }
        }
        
        // Step 4: Reset UI - Clear selected file
        //print('[UPLOAD] Step 4: Resetting UI...');
        //print('[UPLOAD] Time: ${DateTime.now().toIso8601String()}');
        if (mounted) {
          setState(() {
            _selectedFilePath = null;
            _selectedFileName = null;
          });
        }
        
        // Step 5: Show success message
        //print('[UPLOAD] Step 5: Showing success message...');
        //print('[UPLOAD] Time: ${DateTime.now().toIso8601String()}');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('✓ Document uploaded successfully!'),
              backgroundColor: Colors.green.shade700,
              duration: const Duration(seconds: 3),
            ),
          );
        }
        //print('[FLOW] ===== SELECT FILES FLOW COMPLETE ====');
      } else {
        //print('[UPLOAD] Upload to server failed!');
        final connection = context.read<ServerConnection>();
        String errorMessage = connection.connectionError ?? 'Upload failed, please try with a smaller file1';
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
      }
    } catch (e) {
      //print('[UPLOAD] Error: $e');
      setState(() => _isUploading = false);
      
      if (mounted) {
        final connection = context.read<ServerConnection>();
        
        // Check if connection was lost
        if (!connection.isConnected) {
          //print('[UPLOAD] Connection lost during upload, navigating to pairing screen');
          _navigateToHome();
          return;
        }
        
        // Use specific error message from connection if available, otherwise generic message
        String message = connection.connectionError ?? 'Upload failed, please try with a smaller file3';
        
        if (e.toString().contains('TimeoutException') && !message.contains('timeout')) {
          message = 'Upload taking too long - check your connection';
        } else if (e.toString().contains('Not connected') || e.toString().contains('Connection refused')) {
          message = 'TV connection lost - please reconnect';
          _navigateToHome();
          return;
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> displayFileOnTV(String fileName, String filePath) async {
    final timestamp = DateTime.now().toString();
    print('[DISPLAY] [$timestamp] ===== DISPLAY FILE ON TV STARTED =====');
    print('[DISPLAY] [$timestamp] File name: $fileName');
    print('[DISPLAY] [$timestamp] File path: $filePath');
    
    try {
      print('[DISPLAY] [$timestamp] Getting connection reference...');
      final connection = context.read<ServerConnection>();
      
      print('[DISPLAY] [$timestamp] Checking connection status...');
      print('[DISPLAY] [$timestamp] isConnected: ${connection.isConnected}');
      print('[DISPLAY] [$timestamp] isPaired: ${connection.isPaired}');
      print('[DISPLAY] [$timestamp] serverIp: ${connection.serverIp}');
      
      if (!connection.isConnected) {
        print('[DISPLAY_ERROR] [$timestamp] Not connected to server');
        throw Exception('Not connected to server');
      }
      print('[DISPLAY] [$timestamp] Connection verified ✓');

      if (filePath.isEmpty) {
        print('[DISPLAY_ERROR] [$timestamp] File path is empty for $fileName');
        throw Exception('File path not found for $fileName');
      }
      print('[DISPLAY] [$timestamp] File path validated ✓');

      print('[DISPLAY] [$timestamp] Starting to send file to TV');
      print('[DISPLAY] [$timestamp] Time: ${DateTime.now().toIso8601String()}');

      // Set loading state
      print('[DISPLAY] [$timestamp] Setting loading state...');
      if (mounted) {
        setState(() {
          _displayingFileName = fileName;
        });
        print('[DISPLAY] [$timestamp] Loading state set, _displayingFileName=$_displayingFileName');
      }

      // Upload file to TV server
      print('[DISPLAY] [$timestamp] Calling uploadFile...');
      print('[DISPLAY] [$timestamp] Time: ${DateTime.now().toIso8601String()}');
      final success = await connection.uploadFile(filePath, fileName);
      print('[DISPLAY] [$timestamp] uploadFile returned, success=$success');
      print('[DISPLAY] [$timestamp] Connection status after upload - isConnected: ${connection.isConnected}');
      print('[DISPLAY] [$timestamp] Time: ${DateTime.now().toIso8601String()}');

      if (!mounted) {
        print('[DISPLAY_ERROR] [$timestamp] Widget unmounted, returning');
        return;
      }

      if (success) {
        print('[DISPLAY] [$timestamp] ✓ File uploaded successfully!');
        print('[DISPLAY] [$timestamp] ===== DISPLAY FILE ON TV COMPLETED SUCCESSFULLY =====');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✓ Now displaying: $fileName'),
            backgroundColor: Colors.green.shade700,
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        print('[DISPLAY_ERROR] [$timestamp] Upload returned false');
        throw Exception('Upload failed');
      }
    } catch (e) {
      final errorTimestamp = DateTime.now().toString();
      print('[DISPLAY_ERROR] [$errorTimestamp] Exception: $e');
      print('[DISPLAY_ERROR] [$errorTimestamp] Exception type: ${e.runtimeType}');
      
      if (mounted) {
        final connection = context.read<ServerConnection>();
        
        // Check if connection was lost
        print('[DISPLAY_ERROR] [$errorTimestamp] Current connection status - isConnected: ${connection.isConnected}');
        if (!connection.isConnected) {
          print('[DISPLAY_ERROR] [$errorTimestamp] Connection lost during display, navigating to pairing screen');
          _navigateToHome();
          return;
        }
        
        // Provide helpful message for timeout errors
        String message = 'Upload failed, please try with a smaller file';
        if (e.toString().contains('TimeoutException')) {
          message = 'Upload taking too long - check your connection';
          print('[DISPLAY_ERROR] [$errorTimestamp] Timeout detected');
        } else if (e.toString().contains('Not connected') || e.toString().contains('Connection refused')) {
          message = 'TV connection lost - please reconnect';
          print('[DISPLAY_ERROR] [$errorTimestamp] Connection refused detected');
          _navigateToHome();
          return;
        }
        
        print('[DISPLAY_ERROR] [$errorTimestamp] Showing error message: $message');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      // Clear loading state
      //print('[DISPLAY] Clearing loading state...');
      //print('[DISPLAY] Time: ${DateTime.now().toIso8601String()}');
      if (mounted) {
        setState(() {
          _displayingFileName = null;
        });
        //print('[DISPLAY] Loading state cleared');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final connection = context.watch<ServerConnection>();
    final isMobile = MediaQuery.of(context).size.width < 900;

    return WillPopScope(
      onWillPop: () async {
        connection.disconnect();
        return true;
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xFF1a1a1a),
                const Color(0xFF0f0f0f),
                const Color(0xFF1a1a1a),
              ],
              stops: const [0.0, 0.5, 1.0],
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header with Logo and Status
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Logo
                      Image.asset(
                        'assets/images/logo_text1.png',
                        height: 60,
                        fit: BoxFit.contain,
                      ),
                      // Connection Status Chip
                      Chip(
                        avatar: Icon(
                          connection.isConnected ? Icons.verified : Icons.error,
                          color: connection.isConnected ? Colors.green : Colors.red,
                          size: 18,
                        ),
                        label: Text(
                          connection.isConnected ? 'Connected' : 'Not Connected',
                          style: TextStyle(
                            color: connection.isConnected ? Colors.green : Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        backgroundColor: Colors.grey.shade900,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _buildUploadSection(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusCard(ServerConnection connection) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.grey.shade900,
        border: Border.all(
          color: Colors.grey.shade700,
          width: 1.5,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                connection.isConnected ? Icons.check_circle : Icons.error,
                color: connection.isConnected ? Colors.green.shade400 : Colors.red.shade400,
                size: 24,
              ),
              const SizedBox(width: 12),
              Text(
                connection.isConnected ? 'Connected to TV' : 'Not Connected',
                style: TextStyle(
                  fontSize: 14,
                  color: connection.isConnected ? Colors.green.shade400 : Colors.red.shade400,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            connection.isConnected 
                ? (connection.tvName ?? 'Connected to TV')
                : 'Connection lost - please go back to pair again',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Instructions
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.grey.shade900,
            border: Border.all(color: Colors.grey.shade700, width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'How it Works:',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '1. Select a PDF or image from your phone\n'
                '2. Tap "Upload to TV" to send it\n'
                '3. The content will appear on your TV\n'
                '4. Control with the TV remote',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade400,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Supported Formats
        const Text(
          'Supported Formats',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),

         // File Selection Section
        const Text(
          'Select File to Share',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 16),
        
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FormatChip(label: 'PDF', icon: Icons.picture_as_pdf),
            _FormatChip(label: 'PNG', icon: Icons.image),
            _FormatChip(label: 'JPG', icon: Icons.image),
            _FormatChip(label: 'GIF', icon: Icons.image),
          ],
        ),
        const SizedBox(height: 16),

        // File Pick Button
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _isUploading ? null : _pickFile,
            icon: const Icon(Icons.attach_file, color: Color(0xFFc41e3a)),
            label: const Text(
              'Choose PDF or Image',
              style: TextStyle(
                color: Color.fromARGB(255, 255, 255, 255),
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              side: const BorderSide(
                color: Color(0xFFc41e3a),
                width: 1.5,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Selected File Display
        if (_selectedFileName != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade900,
              border: Border.all(color: Colors.green.shade400, width: 1.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  _selectedFileName!.endsWith('.pdf')
                      ? Icons.picture_as_pdf
                      : Icons.image,
                  color: Colors.green.shade400,
                  size: 32,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Selected:',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _selectedFileName!,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '(${_formatFileSize(_selectedFileSize ?? 0)})',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _isUploading ? null : () {
                    setState(() {
                      _selectedFilePath = null;
                      _selectedFileName = null;
                      _selectedFileSize = null;
                    });
                  },
                  icon: Icon(
                    Icons.close,
                    color: _isUploading ? Colors.grey.shade600 : Colors.grey,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],

        // Upload Button
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _isUploading ? null : _uploadFile,
            icon: _isUploading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(Colors.white),
                    ),
                  )
                : const Icon(Icons.upload, color: Color.fromARGB(255, 255, 255, 255)),
            label: Text(
              _isUploading ? 'Uploading...' : 'Upload to TV',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color.fromARGB(255, 255, 255, 255),
              ),
            ),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              backgroundColor: const Color(0xFFc41e3a),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Previously Uploaded Section
        _buildPreviousFilesSection(),
        const SizedBox(height: 40),
      ],
    );
  }

  Widget _buildPreviousFilesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Previously Uploaded',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 16),
        if (_uploadedFiles.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.grey.shade900,
              border: Border.all(color: Colors.grey.shade700, width: 1.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                'No uploads yet',
                style: TextStyle(
                  color: Colors.grey.shade500,
                  fontSize: 14,
                ),
              ),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.grey.shade900,
              border: Border.all(color: Colors.grey.shade700, width: 1.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: _uploadedFiles.length > 3
                ? SizedBox(
                    height: 400,
                    child: Scrollbar(
                      controller: _scrollController,
                      thumbVisibility: true,
                      child: ListView.separated(
                        controller: _scrollController,
                        primary: false,
                        shrinkWrap: false,
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: _uploadedFiles.length,
                        separatorBuilder: (context, index) =>
                            Divider(color: Colors.grey.shade800, height: 1),
                        itemBuilder: (context, index) {
                final file = _uploadedFiles[index];
                final fileName = file['fileName'] ?? '';
                final filePath = file['filePath'] ?? '';
                final fileSize = file['fileSize'] ?? 0;
                final isPdf = fileName.toLowerCase().endsWith('.pdf');
                final isDisplaying = _displayingFileName == fileName;
                
                return ListTile(
                  leading: Icon(
                    isPdf ? Icons.picture_as_pdf : Icons.image,
                    color: isPdf ? Colors.red.shade400 : Colors.blue.shade400,
                  ),
                  title: Text(
                    fileName,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatFileSize(fileSize),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade400,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        filePath,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                  trailing: Tooltip(
                    message: isDisplaying ? 'Uploading...' : 'Display on TV',
                    child: IconButton(
                      onPressed: isDisplaying ? null : () => displayFileOnTV(fileName, filePath),
                      icon: isDisplaying
                          ? const SizedBox(
                              height: 24,
                              width: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation(Colors.white),
                              ),
                            )
                          : const Icon(Icons.play_arrow),
                      color: isDisplaying ? Colors.grey : Colors.green.shade400,
                    ),
                  ),
                  onTap: isDisplaying ? null : () => displayFileOnTV(fileName, filePath),
                );
                        },
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _uploadedFiles.length,
                    separatorBuilder: (context, index) =>
                        Divider(color: Colors.grey.shade800, height: 1),
                    itemBuilder: (context, index) {
                      final file = _uploadedFiles[index];
                      final fileName = file['fileName'] ?? '';
                      final filePath = file['filePath'] ?? '';
                      final fileSize = file['fileSize'] ?? 0;
                      final isPdf = fileName.toLowerCase().endsWith('.pdf');
                      final isDisplaying = _displayingFileName == fileName;
                      
                      return ListTile(
                        leading: Icon(
                          isPdf ? Icons.picture_as_pdf : Icons.image,
                          color: isPdf ? Colors.red.shade400 : Colors.blue.shade400,
                        ),
                        title: Text(
                          fileName,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _formatFileSize(fileSize),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade400,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              filePath,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade500,
                              ),
                            ),
                          ],
                        ),
                        trailing: Tooltip(
                          message: isDisplaying ? 'Uploading...' : 'Display on TV',
                          child: IconButton(
                            onPressed: isDisplaying ? null : () => displayFileOnTV(fileName, filePath),
                            icon: isDisplaying
                                ? const SizedBox(
                                    height: 24,
                                    width: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation(Colors.white),
                                    ),
                                  )
                                : const Icon(Icons.play_arrow),
                            color: isDisplaying ? Colors.grey : Colors.green.shade400,
                          ),
                        ),
                        onTap: isDisplaying ? null : () => displayFileOnTV(fileName, filePath),
                      );
                    },
                  ),
        ),
      ],
    );
  }
}

class _FormatChip extends StatelessWidget {
  final String label;
  final IconData icon;

  const _FormatChip({
    required this.label,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 18, color: Colors.white),
      label: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
      ),
      backgroundColor: Colors.grey.shade800,
      side: BorderSide(color: Colors.grey.shade700, width: 1),
    );
  }
}
