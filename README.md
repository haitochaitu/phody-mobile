# Phody Study TV - Mobile App

Flutter mobile application for Phody Study TV. Parents use this app to upload PDFs and images to the TV for kids to study.

## Features

- ✅ Connect to TV server via IP address
- ✅ Secure pairing with 6-digit code
- ✅ Upload PDF and image files
- ✅ Real-time WebSocket communication
- ✅ File picker support
- ✅ Connection status display
- ✅ Works on iOS and Android

## Setup

### Prerequisites

- Flutter SDK 3.0+
- Android SDK 21+ or iOS 12+
- Phody TV Server running

### Installation

```bash
# Get dependencies
flutter pub get

# Run the app
flutter run

# Or build for release
flutter build apk       # Android
flutter build ipa       # iOS
```

## Architecture

### Directory Structure

```
lib/
├── main.dart              # App entry point
├── screens/
│   ├── home_screen.dart   # IP input screen
│   ├── pairing_screen.dart # Pairing code verification
│   └── upload_screen.dart  # File upload interface
├── services/
│   └── server_connection.dart  # WebSocket + HTTP client
├── models/
│   └── (future models)
└── widgets/
    └── (reusable widgets)
```

### Key Classes

**ServerConnection** (ChangeNotifier)
- Manages connection to TV server
- Handles pairing verification
- Uploads files
- Manages WebSocket connection

**HomeScreen**
- IP address input
- Connection test

**PairingScreen**
- Shows pairing code from TV
- Takes user input for verification
- Confirms pairing status

**UploadScreen**
- File picker
- Upload progress
- Connection status

## API Integration

### Endpoints Used

```
GET  /api/pairing-code      → Get current pairing code
POST /api/verify-pairing    → Verify pairing code
POST /api/upload            → Upload file
GET  /api/latest-file       → Get latest file info
WS   /ws                    → WebSocket connection
```

## Dependencies

- `provider` - State management
- `http` - HTTP requests
- `web_socket_channel` - WebSocket client
- `file_picker` - File selection
- `google_fonts` - Typography
- `connectivity_plus` - Network status

See `pubspec.yaml` for complete list.

## Usage Flow

1. **Launch App** → Home Screen
2. **Enter TV IP** → Connect to server
3. **Pairing Screen** → Show TV code, input verification code
4. **Upload Screen** → Select file and upload
5. **Verification** → File appears on TV
6. **Control** → Use TV remote to view

## Testing

### Test Scenarios

1. **Connection Test**
   - Enter valid TV IP
   - Should show pairing code

2. **Pairing Test**
   - Enter correct 6-digit code
   - Should show success and navigate to upload

3. **File Upload Test**
   - Select PDF or image
   - Upload should succeed
   - Check TV displays file

4. **Error Handling**
   - Wrong IP → Connection error
   - Wrong pairing code → Invalid error
   - File upload fail → Error message

## Building for Production

### Android

```bash
# Create keystore
keytool -genkey -v -keystore ~/phody-key.jks -keyalg RSA -keysize 2048 -validity 10000 -alias phody

# Build APK
flutter build apk --release

# Build App Bundle
flutter build appbundle --release
```

### iOS

```bash
# Build
flutter build ios --release

# Create IPA
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release -derivedDataPath build/ios_build

```

## Troubleshooting

### Connection Issues
- Ensure TV and phone are on same network
- Check firewall settings
- Verify TV server is running

### File Upload Fails
- Check file size (max 100MB)
- Verify file format (PDF, PNG, JPG, GIF)
- Ensure TV has write permissions

### WebSocket Connection Fails
- Optional feature, app works without it
- Check network connection

## Future Enhancements

- [ ] App shortcuts for recent servers
- [ ] File upload progress bar
- [ ] Multiple file uploads
- [ ] Image preview before upload
- [ ] Dark mode support
- [ ] Offline mode
- [ ] Cloud sync
- [ ] Student progress tracking

## License

Proprietary - Phody Study TV

---

**Next Steps**: Build and test on device or emulator
