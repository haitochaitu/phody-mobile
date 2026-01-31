package com.phody.study

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.net.Uri
import android.app.Activity
import android.util.Log
import java.io.File

class MainActivity : FlutterActivity() {
    private val FILE_PICKER_CHANNEL = "com.phody.study/filepicker"
    private val SHARE_INTENT_CHANNEL = "com.phody.study/shareintent"
    private var pendingResult: MethodChannel.Result? = null
    private val REQUEST_CODE = 42
    private val TAG = "PhodyApp"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        Log.d(TAG, "=== configureFlutterEngine called ===")
        
        // File picker channel (for manual file selection)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_PICKER_CHANNEL).setMethodCallHandler { call, result ->
            Log.d(TAG, "[FILE_PICKER] Method called: ${call.method}")
            when (call.method) {
                "pickFile" -> {
                    Log.d(TAG, "[FILE_PICKER] pickFile requested")
                    pendingResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        putExtra(Intent.EXTRA_MIME_TYPES, arrayOf(
                            "application/pdf",
                            "image/png",
                            "image/jpeg",
                            "image/gif"
                        ))
                    }
                    Log.d(TAG, "[FILE_PICKER] Starting file picker activity")
                    startActivityForResult(intent, REQUEST_CODE)
                }
                else -> {
                    Log.w(TAG, "[FILE_PICKER] Unknown method: ${call.method}")
                    result.notImplemented()
                }
            }
        }
        
        // Share intent channel (for open with intents)
        Log.d(TAG, "[SHARE_INTENT] Setting up SHARE_INTENT_CHANNEL handler")
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_INTENT_CHANNEL).setMethodCallHandler { call, result ->
            Log.d(TAG, "[SHARE_INTENT] Method called on Dart side: ${call.method}")
            result.notImplemented()
        }
        
        // Handle ACTION_VIEW intents (open with) from launch
        Log.d(TAG, "[LAUNCH] Checking for open with intent on app launch")
        Log.d(TAG, "[LAUNCH] Intent action: ${intent.action}")
        Log.d(TAG, "[LAUNCH] Intent data: ${intent.data}")
        
        if (intent.action == Intent.ACTION_SEND) {
            Log.d(TAG, "[LAUNCH] ACTION_SEND detected on app launch - handling PDF/image share")
            handleShareIntent(intent)
        } else {
            handleOpenWithIntent(intent)
        }
        
        Log.d(TAG, "=== configureFlutterEngine completed ===")
    }

    override fun onNewIntent(intent: Intent) {
        val timestamp = System.currentTimeMillis()
        Log.d(TAG, "[$timestamp] === onNewIntent called ===")
        Log.d(TAG, "[$timestamp] Intent action: ${intent.action}")
        Log.d(TAG, "[$timestamp] Intent data: ${intent.data}")
        
        // Handle ACTION_SEND intents (sharing files) BEFORE calling super
        // to prevent the receive_sharing_intent plugin from crashing on null file
        if (intent.action == Intent.ACTION_SEND) {
            Log.d(TAG, "[$timestamp] ACTION_SEND detected - handling without plugin")
            setIntent(intent)
            handleShareIntent(intent)
            return  // Don't call super to avoid plugin crash
        }
        
        // Handle ACTION_VIEW intents (open with) BEFORE calling super
        // to prevent the receive_sharing_intent plugin from crashing on null file
        if (intent.action == Intent.ACTION_VIEW) {
            Log.d(TAG, "[$timestamp] ACTION_VIEW detected - handling without plugin")
            setIntent(intent)
            handleOpenWithIntent(intent)
            return  // Don't call super to avoid plugin crash
        }
        
        // For other intents, call super normally
        super.onNewIntent(intent)
        setIntent(intent)
        Log.d(TAG, "[$timestamp] === onNewIntent completed ===")
    }
    
    private fun handleShareIntent(intent: Intent) {
        val timestamp = System.currentTimeMillis()
        Log.d(TAG, "[$timestamp] === handleShareIntent called ===")
        Log.d(TAG, "[$timestamp] Intent action: ${intent.action}")
        
        try {
            // ACTION_SEND sends one file via EXTRA_STREAM
            val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            if (uri == null) {
                Log.e(TAG, "[$timestamp] ERROR: ACTION_SEND but no EXTRA_STREAM URI")
                return
            }
            
            Log.d(TAG, "[$timestamp] Share URI: $uri")
            Log.d(TAG, "[$timestamp] URI scheme: ${uri.scheme}")
            
            val fileName = getFileName(uri)
            val fileSize = getFileSize(uri)
            
            Log.d(TAG, "[$timestamp] File name: $fileName")
            Log.d(TAG, "[$timestamp] File size: $fileSize bytes")
            
            // Validate file extension - be smart about it
            val supportedExtensions = listOf("pdf", "png", "jpg", "jpeg", "gif")
            var fileExtension = if (fileName.contains(".")) {
                fileName.substringAfterLast(".").lowercase()
            } else {
                "" // No dot means no extension
            }
            
            // If extension extraction failed, is empty, or is just a number, try to detect from MIME type
            if (fileExtension.isEmpty() || fileExtension.all { it.isDigit() }) {
                Log.d(TAG, "[$timestamp] No file extension found in '$fileName', trying MIME type detection")
                val mimeType = contentResolver.getType(uri) ?: ""
                Log.d(TAG, "[$timestamp] MIME type: $mimeType")
                
                fileExtension = when {
                    mimeType.contains("pdf") -> "pdf"
                    mimeType.contains("image/png") -> "png"
                    mimeType.contains("image/jpeg") || mimeType.contains("image/jpg") -> "jpg"
                    mimeType.contains("image/gif") -> "gif"
                    mimeType.contains("image") -> "jpg" // Default to jpg for images
                    else -> "pdf" // Default to pdf for documents
                }
                Log.d(TAG, "[$timestamp] Detected extension from MIME type: $fileExtension")
            }
            
            Log.d(TAG, "[$timestamp] File extension: $fileExtension")
            
            if (!supportedExtensions.contains(fileExtension)) {
                Log.e(TAG, "[$timestamp] ERROR: Unsupported file format: $fileExtension")
                return
            }
            
            Log.d(TAG, "[$timestamp] File format is supported, proceeding to copy...")
            
            // Copy file to cache
            val copiedFile = copyFileToCache(uri, fileName)
            val filePath = copiedFile.absolutePath
            
            Log.d(TAG, "[$timestamp] File copied to cache: $filePath")
            Log.d(TAG, "[$timestamp] File exists in cache: ${copiedFile.exists()}")
            Log.d(TAG, "[$timestamp] File is readable: ${copiedFile.canRead()}")
            
            // Send file path to Flutter via method channel
            sendOpenWithFileToFlutter(filePath, fileName, fileSize, timestamp)
            
            Log.d(TAG, "[$timestamp] === handleShareIntent completed successfully ===")
            
        } catch (e: Exception) {
            Log.e(TAG, "[$timestamp] ERROR: Exception in handleShareIntent: ${e.message}")
            Log.e(TAG, "[$timestamp] Stack trace: ${e.stackTraceToString()}")
        }
    }
    
    private fun handleOpenWithIntent(intent: Intent) {
        val timestamp = System.currentTimeMillis()
        Log.d(TAG, "[$timestamp] === handleOpenWithIntent called ===")
        Log.d(TAG, "[$timestamp] Intent action: ${intent.action}")
        Log.d(TAG, "[$timestamp] Intent flags: ${intent.flags}")
        
        // Only handle ACTION_VIEW intents (open with / view file)
        if (intent.action != Intent.ACTION_VIEW) {
            Log.d(TAG, "[$timestamp] Not an ACTION_VIEW intent, skipping. Action was: ${intent.action}")
            return
        }
        
        val uri = intent.data
        if (uri == null) {
            Log.e(TAG, "[$timestamp] ERROR: ACTION_VIEW intent but no URI data")
            return
        }
        
        try {
            Log.d(TAG, "[$timestamp] Processing ACTION_VIEW intent with URI: $uri")
            Log.d(TAG, "[$timestamp] URI scheme: ${uri.scheme}")
            Log.d(TAG, "[$timestamp] URI authority: ${uri.authority}")
            Log.d(TAG, "[$timestamp] URI path: ${uri.path}")
            
            val mimeType = intent.type ?: contentResolver.getType(uri) ?: "*/*"
            Log.d(TAG, "[$timestamp] MIME type: $mimeType")
            
            // Get file name and size
            val fileName = getFileName(uri)
            val fileSize = getFileSize(uri)
            
            Log.d(TAG, "[$timestamp] File name: $fileName")
            Log.d(TAG, "[$timestamp] File size: $fileSize bytes")
            
            // Validate file extension - be smart about it
            val supportedExtensions = listOf("pdf", "png", "jpg", "jpeg", "gif")
            var fileExtension = if (fileName.contains(".")) {
                fileName.substringAfterLast(".").lowercase()
            } else {
                "" // No dot means no extension
            }
            
            // If extension extraction failed, is empty, or is just a number, try to detect from MIME type
            if (fileExtension.isEmpty() || fileExtension.all { it.isDigit() }) {
                Log.d(TAG, "[$timestamp] No file extension found in '$fileName', trying MIME type detection")
                Log.d(TAG, "[$timestamp] MIME type: $mimeType")
                
                fileExtension = when {
                    mimeType.contains("pdf") -> "pdf"
                    mimeType.contains("image/png") -> "png"
                    mimeType.contains("image/jpeg") || mimeType.contains("image/jpg") -> "jpg"
                    mimeType.contains("image/gif") -> "gif"
                    mimeType.contains("image") -> "jpg" // Default to jpg for images
                    else -> "pdf" // Default to pdf for documents
                }
                Log.d(TAG, "[$timestamp] Detected extension from MIME type: $fileExtension")
            }
            
            Log.d(TAG, "[$timestamp] File extension: $fileExtension")
            
            if (!supportedExtensions.contains(fileExtension)) {
                Log.e(TAG, "[$timestamp] ERROR: Unsupported file format: $fileExtension")
                return
            }
            
            Log.d(TAG, "[$timestamp] File format is supported, proceeding to copy...")
            
            // Copy file to cache
            val copiedFile = copyFileToCache(uri, fileName)
            val filePath = copiedFile.absolutePath
            
            Log.d(TAG, "[$timestamp] File copied to cache: $filePath")
            Log.d(TAG, "[$timestamp] File exists in cache: ${copiedFile.exists()}")
            Log.d(TAG, "[$timestamp] File is readable: ${copiedFile.canRead()}")
            
            // Send file path to Flutter via method channel
            sendOpenWithFileToFlutter(filePath, fileName, fileSize, timestamp)
            
            Log.d(TAG, "[$timestamp] === handleOpenWithIntent completed successfully ===")
            
        } catch (e: Exception) {
            Log.e(TAG, "[$timestamp] ERROR: Exception in handleOpenWithIntent: ${e.message}")
            Log.e(TAG, "[$timestamp] Stack trace: ${e.stackTraceToString()}")
        }
    }
    
    private fun sendOpenWithFileToFlutter(filePath: String, fileName: String, fileSize: Long, timestamp: Long) {
        Log.d(TAG, "[$timestamp] --- sendOpenWithFileToFlutter called ---")
        Log.d(TAG, "[$timestamp] File: '$fileName' (length: ${fileName.length})")
        Log.d(TAG, "[$timestamp] Path: $filePath")
        Log.d(TAG, "[$timestamp] Size: $fileSize bytes")
        Log.d(TAG, "[$timestamp] Filename ends with: '${fileName.takeLast(10)}'")
        
        try {
            if (flutterEngine == null) {
                Log.e(TAG, "[$timestamp] ERROR: FlutterEngine is null, cannot send file to Flutter")
                return
            }
            
            val channel = MethodChannel(flutterEngine!!.dartExecutor.binaryMessenger, SHARE_INTENT_CHANNEL)
            Log.d(TAG, "[$timestamp] MethodChannel created for SHARE_INTENT_CHANNEL")
            
            Log.d(TAG, "[$timestamp] Invoking method 'openWithFile' with filePath: $filePath")
            channel.invokeMethod("openWithFile", filePath)
            
            Log.d(TAG, "[$timestamp] Method invocation completed - fileName was '$fileName'")
            Log.d(TAG, "[$timestamp] --- sendOpenWithFileToFlutter completed ---")
        } catch (e: Exception) {
            Log.e(TAG, "[$timestamp] ERROR: Exception in sendOpenWithFileToFlutter: ${e.message}")
            Log.e(TAG, "[$timestamp] Stack trace: ${e.stackTraceToString()}")
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        
        if (requestCode == REQUEST_CODE && pendingResult != null) {
            if (resultCode == Activity.RESULT_OK && data != null) {
                val uri: Uri? = data.data
                if (uri != null) {
                    try {
                        val fileName = getFileName(uri)
                        Log.d(TAG, "Selected file URI: $uri")
                        Log.d(TAG, "Selected file name: $fileName")
                        
                        // Validate file extension on native side
                        val supportedExtensions = listOf("pdf", "png", "jpg", "jpeg", "gif")
                        val fileExtension = fileName.substringAfterLast(".").lowercase()
                        
                        Log.d(TAG, "File extension: $fileExtension")
                        
                        if (!supportedExtensions.contains(fileExtension)) {
                            Log.d(TAG, "Unsupported file format: $fileExtension")
                            pendingResult?.error("UNSUPPORTED_FORMAT", "Unsupported file format: $fileExtension", null)
                            pendingResult = null
                            return
                        }
                        
                        val fileSize = getFileSize(uri)
                        Log.d(TAG, "File size: $fileSize bytes")
                        
                        val copiedFile = copyFileToCache(uri, fileName)
                        val filePath = copiedFile.absolutePath
                        
                        Log.d(TAG, "File copied to cache: $filePath")
                        Log.d(TAG, "File exists in cache: ${copiedFile.exists()}")
                        
                        pendingResult?.success(mapOf(
                            "filePath" to filePath,
                            "fileName" to fileName,
                            "fileSize" to fileSize
                        ))
                    } catch (e: Exception) {
                        Log.e(TAG, "Error processing file", e)
                        pendingResult?.error("ERROR", "Failed to process file: ${e.message}", null)
                    }
                } else {
                    Log.e(TAG, "No URI provided")
                    pendingResult?.error("NO_FILE", "No file selected", null)
                }
            } else {
                Log.d(TAG, "File selection cancelled or failed")
                pendingResult?.error("CANCELLED", "File selection cancelled", null)
            }
            pendingResult = null
        }
    }

    private fun getFileName(uri: Uri): String {
        var name = "unknown"
        try {
            Log.d(TAG, "getFileName: Starting for URI '$uri'")
            
            // For content:// URIs, query the MediaStore
            if (uri.scheme == "content") {
                // Try querying with MediaStore columns for files
                val projection = arrayOf(
                    android.provider.MediaStore.MediaColumns.DISPLAY_NAME,
                    android.provider.MediaStore.MediaColumns.TITLE,
                    android.provider.MediaStore.MediaColumns.DATA,
                    "_display_name"
                )
                
                contentResolver.query(uri, projection, null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        // Try DISPLAY_NAME first
                        var nameIndex = cursor.getColumnIndex(android.provider.MediaStore.MediaColumns.DISPLAY_NAME)
                        if (nameIndex >= 0) {
                            val displayName = cursor.getString(nameIndex)
                            if (displayName != null && displayName.isNotEmpty()) {
                                name = displayName.trim()
                                Log.d(TAG, "getFileName: Got DISPLAY_NAME: '$name' (length: ${name.length})")
                                return name
                            }
                        }
                        
                        // Try TITLE
                        nameIndex = cursor.getColumnIndex(android.provider.MediaStore.MediaColumns.TITLE)
                        if (nameIndex >= 0) {
                            val title = cursor.getString(nameIndex)
                            if (title != null && title.isNotEmpty()) {
                                name = title.trim()
                                Log.d(TAG, "getFileName: Got TITLE: '$name' (length: ${name.length})")
                                // Check if TITLE needs extension added
                                if (!name.contains(".")) {
                                    name = "$name.pdf"
                                    Log.d(TAG, "getFileName: TITLE has no extension, added .pdf: '$name'")
                                }
                                return name
                            }
                        }
                        
                        // Try DATA column (full path)
                        nameIndex = cursor.getColumnIndex(android.provider.MediaStore.MediaColumns.DATA)
                        if (nameIndex >= 0) {
                            val data = cursor.getString(nameIndex)
                            if (data != null && data.isNotEmpty()) {
                                name = data.substringAfterLast('/').trim()
                                Log.d(TAG, "getFileName: Got filename from DATA column: '$name' (length: ${name.length})")
                                return name
                            }
                        }
                    }
                }
            }
            
            // Fallback: try to extract from URI path
            val path = uri.path ?: ""
            if (path.isNotEmpty()) {
                val extracted = path.substringAfterLast('/').trim()
                if (extracted.isNotEmpty() && extracted != "97436" && !extracted.all { it.isDigit() }) {
                    name = extracted
                    Log.d(TAG, "getFileName: Got from URI path: '$name' (length: ${name.length})")
                    return name
                }
            }
            
            Log.w(TAG, "getFileName: Could not extract proper filename, defaulting to 'document.pdf'")
            name = "document.pdf"
        } catch (e: Exception) {
            Log.e(TAG, "getFileName: Exception $e, defaulting to 'document.pdf'")
            name = "document.pdf"
        }
        
        Log.d(TAG, "getFileName: Final result: '$name' (length: ${name.length})")
        return name
    }

    private fun getFileSize(uri: Uri): Long {
        var size: Long = 0
        try {
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val sizeIndex = cursor.getColumnIndex(android.provider.OpenableColumns.SIZE)
                cursor.moveToFirst()
                if (sizeIndex >= 0) {
                    size = cursor.getLong(sizeIndex)
                    if (size == 0L) {
                        Log.d(TAG, "getFileSize: SIZE returned 0, trying file stat")
                        val file = File(uri.path ?: "")
                        if (file.exists()) {
                            size = file.length()
                        }
                    }
                } else {
                    Log.d(TAG, "getFileSize: SIZE column not found")
                }
            } ?: run {
                Log.d(TAG, "getFileSize: Cursor was null, trying file stat")
                val file = File(uri.path ?: "")
                if (file.exists()) {
                    size = file.length()
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "getFileSize: Exception $e")
        }
        Log.d(TAG, "getFileSize: Got size $size bytes from URI '$uri'")
        return size
    }

    private fun copyFileToCache(uri: Uri, fileName: String): File {
        Log.d(TAG, "copyFileToCache: Starting with fileName='$fileName' (length: ${fileName.length})")
        
        val inputStream = contentResolver.openInputStream(uri)
            ?: throw Exception("Cannot open input stream for URI: $uri")
        
        val cacheDir = cacheDir
        val outputFile = File(cacheDir, fileName)
        
        Log.d(TAG, "copyFileToCache: Output file path: '${outputFile.absolutePath}'")
        Log.d(TAG, "copyFileToCache: Output file name: '${outputFile.name}' (length: ${outputFile.name.length})")
        
        inputStream.use { input ->
            outputFile.outputStream().use { output ->
                input.copyTo(output)
            }
        }
        
        Log.d(TAG, "copyFileToCache: File copied successfully")
        Log.d(TAG, "copyFileToCache: File exists: ${outputFile.exists()}")
        Log.d(TAG, "copyFileToCache: File size: ${outputFile.length()} bytes")
        Log.d(TAG, "copyFileToCache: Final file name in cache: '${outputFile.name}'")
        
        return outputFile
    }
}
