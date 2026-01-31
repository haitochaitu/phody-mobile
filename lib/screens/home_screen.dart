import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import '../services/server_connection.dart';
import 'upload_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _codeController = TextEditingController();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadSavedCode();
    
    // Check for pending shared file and show in snackbar
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (UploadScreenState.pendingSharedFile != null) {
        final fileName = UploadScreenState.pendingSharedFile!['fileName'] as String?;
        if (fileName != null && fileName.isNotEmpty) {
          print('[HOME_SCREEN] Showing pending file snackbar: $fileName');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('📄 Received: $fileName'),
              backgroundColor: Colors.blue.shade700,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    });
  }

  Future<void> _loadSavedCode() async {
    final prefs = await SharedPreferences.getInstance();
    final savedCode = prefs.getString('tv_code') ?? '';
    if (mounted && savedCode.isNotEmpty) {
      setState(() {
        _codeController.text = savedCode;
      });
    }
  }

  Future<void> _saveCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tv_code', code);
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _connectToTV() async {
    if (_codeController.text.isEmpty || _codeController.text.length != 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter 8-digit code from TV')),
      );
      return;
    }

    // Save code for next time
    _saveCode(_codeController.text);

    setState(() => _isLoading = true);

    final connection = context.read<ServerConnection>();
    final success = await connection.connectUsingCode(_codeController.text);

    setState(() => _isLoading = false);

    if (mounted) {
      if (success) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const UploadScreen()),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Make sure Phody is running on your TV and code is Valid.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCodeComplete = _codeController.text.length == 8;
    
    return Scaffold(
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
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
              const SizedBox(height: 20),
              // Logo
              ClipRRect(
                borderRadius: BorderRadius.circular(40),
                child: Image.asset(
                  'assets/images/logo.png',
                  width: 180,
                  height: 180,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 20),

              // Title
              // const Text(
              //   'Connect to TV',
              //   style: TextStyle(
              //     fontSize: 32,
              //     fontWeight: FontWeight.bold,
              //     color: Colors.white,
              //   ),
              // ),
              // const SizedBox(height: 12),

              // Subtitle
              Text(
                'Enter the code shown on your TV screen',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey.shade400,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),

              // Code Display Container
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.grey.shade900,
                  border: Border.all(
                    color: Colors.grey.shade700,
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    // Code Input Field with Dashes Effect
                    Column(
                      children: [
                        // Stack: Display + Input Field Overlay
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            // Invisible display (input field below will show the content)
                            SizedBox(
                              height: 40,
                              child: Center(
                                child: Container(),
                              ),
                            ),
                            // Input field overlay (for cursor and keyboard input)
                            SizedBox(
                              height: 35,
                              child: TextField(
                                controller: _codeController,
                                onChanged: (value) {
                                  setState(() {});
                                },
                                keyboardType: TextInputType.text,
                                maxLength: 8,
                                textAlign: TextAlign.center,
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(RegExp(r'[A-Z0-9]')),
                                ],
                                textCapitalization: TextCapitalization.characters,
                                style: const TextStyle(
                                  fontSize: 35,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 8,
                                  color: Colors.white,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'PAIRCODE',
                                  hintStyle: TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 8,
                                    color: Colors.grey.shade600,
                                  ),
                                  border: InputBorder.none,
                                  filled: false,
                                  counterText: '',
                                  contentPadding: EdgeInsets.zero,
                                  isDense: true,
                                ),
                                showCursor: true,
                                cursorColor: Colors.white,
                                cursorWidth: 2,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              
              // Code Status
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Code ${isCodeComplete ? 'complete' : 'incomplete'}',
                    style: TextStyle(
                      fontSize: 14,
                      color: isCodeComplete 
                          ? Colors.green.shade400 
                          : Colors.grey.shade500,
                    ),
                  ),
                  if (isCodeComplete) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.check,
                      size: 16,
                      color: Colors.green.shade400,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 32),

              // Connect Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _connectToTV,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: const Color(0xFFc41e3a),
                    disabledBackgroundColor: Colors.grey.shade700,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation(Colors.white),
                          ),
                        )
                      : const Text(
                          'Connect to TV',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 32),

              // Instructions Section
              Container(
                decoration: BoxDecoration(
                  color: Colors.grey.shade900,
                  border: Border.all(
                    color: Colors.grey.shade700,
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'How it works',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: Colors.grey.shade700,
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildInstructionItem(
                            Icons.wifi,
                            'Both devices (TV and mobile) must be on the same Wi-Fi network.',
                          ),
                          const SizedBox(height: 12),
                          _buildInstructionItem(
                            '1',
                            'Open Phody on your TV',
                          ),
                          const SizedBox(height: 12),
                          _buildInstructionItem(
                            '2',
                            'Enter the code shown there',
                          ),
                          const SizedBox(height: 12),
                          _buildInstructionItem(
                            '3',
                            'Tap Connect',
                          ),
                        ],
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
  );
}

  Widget _buildInstructionItem(dynamic numberOrIcon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (numberOrIcon is IconData)
          Icon(
            numberOrIcon,
            size: 20,
            color: Colors.orange.shade400,
          )
        else
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.grey.shade700,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: Text(
                numberOrIcon as String,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade300,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
