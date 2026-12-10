package com.example.android

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "borderpass/secure_vault"
        private const val DOC_IO_CHANNEL = "borderpass/document_io"
        private const val REQUEST_PICK_DOCUMENT = 49102
        private const val MAX_PICKED_BYTES = 15 * 1024 * 1024
        private const val KEYSTORE_PROVIDER = "AndroidKeyStore"
        private const val KEY_ALIAS = "borderpass_aes_master_key"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_IV_LENGTH = 12
        private const val GCM_TAG_BITS = 128
    }

    private var pendingPickResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "putSecret" -> {
                        val key = call.argument<String>("key") ?: ""
                        val value = call.argument<String>("value") ?: ""
                        putEncryptedSecret(key, value)
                        result.success(true)
                    }
                    "getSecret" -> {
                        val key = call.argument<String>("key") ?: ""
                        result.success(getEncryptedSecret(key))
                    }
                    "deleteSecret" -> {
                        val key = call.argument<String>("key") ?: ""
                        deleteEncryptedSecret(key)
                        result.success(true)
                    }
                    "writeDocFile" -> {
                        val userScope = call.argument<String>("userScope") ?: ""
                        val docKey = call.argument<String>("docKey") ?: ""
                        val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
                        writeEncryptedDoc(userScope, docKey, bytes)
                        result.success(true)
                    }
                    "readDocFile" -> {
                        val userScope = call.argument<String>("userScope") ?: ""
                        val docKey = call.argument<String>("docKey") ?: ""
                        result.success(readEncryptedDoc(userScope, docKey))
                    }
                    "clearUserDocs" -> {
                        val userScope = call.argument<String>("userScope") ?: ""
                        clearUserDocs(userScope)
                        result.success(true)
                    }
                    "clearAll" -> {
                        clearAllVaultData()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("SECURE_VAULT_ERROR", e.message, null)
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DOC_IO_CHANNEL).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "pickDocumentFile" -> {
                        if (pendingPickResult != null) {
                            result.error("PICKER_ACTIVE", "A file picker request is already open.", null)
                            return@setMethodCallHandler
                        }
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/pdf", "image/jpeg", "image/png", "image/jpg"))
                        }
                        startActivityForResult(intent, REQUEST_PICK_DOCUMENT)
                    }
                    "renderPdfFirstPage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null || bytes.isEmpty()) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        result.success(renderPdfPageOne(bytes))
                    }
                    "saveToDownloads" -> {
                        val fileName = call.argument<String>("fileName") ?: "borderpass_document"
                        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                        val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
                        val location = saveFileToDownloads(fileName, mimeType, bytes)
                        result.success(location)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("DOC_IO_ERROR", e.message, null)
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQUEST_PICK_DOCUMENT) {
            val callback = pendingPickResult
            pendingPickResult = null
            if (callback == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }
            try {
                val uri: Uri = data.data!!
                val displayName = resolveDisplayName(uri) ?: "certificate"
                val mimeType = contentResolver.getType(uri) ?: ""
                val bytes = contentResolver.openInputStream(uri)?.use { stream ->
                    val buffer = ByteArrayOutputStream()
                    val chunk = ByteArray(8192)
                    var total = 0
                    while (true) {
                        val read = stream.read(chunk)
                        if (read <= 0) break
                        total += read
                        if (total > MAX_PICKED_BYTES) {
                            throw IllegalArgumentException("Selected file exceeds 15 MB limit.")
                        }
                        buffer.write(chunk, 0, read)
                    }
                    buffer.toByteArray()
                } ?: throw IllegalStateException("Unable to read selected file.")
                callback.success(
                    mapOf(
                        "name" to displayName,
                        "mimeType" to mimeType,
                        "bytes" to bytes
                    )
                )
            } catch (e: Exception) {
                callback.error("PICK_READ_ERROR", e.message, null)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun resolveDisplayName(uri: Uri): String? {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) return cursor.getString(idx)
            }
        }
        return uri.lastPathSegment
    }

    private fun renderPdfPageOne(pdfBytes: ByteArray): Map<String, Any>? {
        val tempFile = File.createTempFile("bp_preview_", ".pdf", cacheDir)
        return try {
            tempFile.writeBytes(pdfBytes)
            ParcelFileDescriptor.open(tempFile, ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
                PdfRenderer(pfd).use { renderer ->
                    val count = renderer.pageCount
                    if (count <= 0) return null
                    renderer.openPage(0).use { page ->
                        val targetWidth = minOf(1080, maxOf(page.width * 2, 720))
                        val scale = targetWidth.toFloat() / maxOf(page.width, 1)
                        val targetHeight = maxOf(1, (page.height * scale).toInt())
                        val bitmap = Bitmap.createBitmap(targetWidth, targetHeight, Bitmap.Config.ARGB_8888)
                        val canvas = Canvas(bitmap)
                        canvas.drawColor(Color.WHITE)
                        page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        val out = ByteArrayOutputStream()
                        bitmap.compress(Bitmap.CompressFormat.PNG, 92, out)
                        bitmap.recycle()
                        mapOf(
                            "pngBytes" to out.toByteArray(),
                            "pageCount" to count
                        )
                    }
                }
            }
        } catch (_: Exception) {
            null
        } finally {
            if (tempFile.exists()) tempFile.delete()
        }
    }

    private fun saveFileToDownloads(fileName: String, mimeType: String, bytes: ByteArray): String {
        val safeName = fileName.replace(Regex("[^A-Za-z0-9._-]"), "_")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, safeName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/BorderPass")
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Could not create Downloads entry.")
            contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("Could not write to Downloads.")
            return "Downloads/BorderPass/$safeName"
        }
        val dir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: filesDir
        val bpDir = File(dir, "BorderPass").apply { if (!exists()) mkdirs() }
        val outFile = File(bpDir, safeName)
        outFile.writeBytes(bytes)
        return outFile.absolutePath
    }

    private fun getOrCreateMasterKey(): SecretKey {
        val keyStore = KeyStore.getInstance(KEYSTORE_PROVIDER)
        keyStore.load(null)
        val existing = keyStore.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry
        if (existing != null) {
            return existing.secretKey
        }
        val keyGenerator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE_PROVIDER)
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        keyGenerator.init(spec)
        return keyGenerator.generateKey()
    }

    private fun encrypt(plainBytes: ByteArray): ByteArray {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateMasterKey())
        val iv = cipher.iv
        val ciphertext = cipher.doFinal(plainBytes)
        val combined = ByteArray(iv.size + ciphertext.size)
        System.arraycopy(iv, 0, combined, 0, iv.size)
        System.arraycopy(ciphertext, 0, combined, iv.size, ciphertext.size)
        return combined
    }

    private fun decrypt(combined: ByteArray): ByteArray {
        if (combined.size <= GCM_IV_LENGTH) {
            throw IllegalArgumentException("Corrupted ciphertext")
        }
        val iv = combined.copyOfRange(0, GCM_IV_LENGTH)
        val ciphertext = combined.copyOfRange(GCM_IV_LENGTH, combined.size)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, getOrCreateMasterKey(), GCMParameterSpec(GCM_TAG_BITS, iv))
        return cipher.doFinal(ciphertext)
    }

    private fun sha256Hex(raw: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(raw.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }

    private fun secretsDir(): File {
        val dir = File(filesDir, "bp_keystore_secrets")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    private fun userDocsDir(userScope: String): File {
        val root = File(filesDir, "bp_encrypted_docs")
        val scoped = File(root, sha256Hex(userScope))
        if (!scoped.exists()) scoped.mkdirs()
        return scoped
    }

    private fun putEncryptedSecret(key: String, value: String) {
        val file = File(secretsDir(), "${sha256Hex(key)}.enc")
        file.writeBytes(encrypt(value.toByteArray(Charsets.UTF_8)))
    }

    private fun getEncryptedSecret(key: String): String? {
        val file = File(secretsDir(), "${sha256Hex(key)}.enc")
        if (!file.exists()) return null
        return try {
            String(decrypt(file.readBytes()), Charsets.UTF_8)
        } catch (_: Exception) {
            file.delete()
            null
        }
    }

    private fun deleteEncryptedSecret(key: String) {
        val file = File(secretsDir(), "${sha256Hex(key)}.enc")
        if (file.exists()) file.delete()
    }

    private fun writeEncryptedDoc(userScope: String, docKey: String, bytes: ByteArray) {
        if (userScope.isBlank()) throw IllegalArgumentException("userScope is required")
        val file = File(userDocsDir(userScope), "${sha256Hex(docKey)}.enc")
        file.writeBytes(encrypt(bytes))
    }

    private fun readEncryptedDoc(userScope: String, docKey: String): ByteArray? {
        if (userScope.isBlank()) return null
        val file = File(userDocsDir(userScope), "${sha256Hex(docKey)}.enc")
        if (!file.exists()) return null
        return try {
            decrypt(file.readBytes())
        } catch (_: Exception) {
            file.delete()
            null
        }
    }

    private fun clearUserDocs(userScope: String) {
        if (userScope.isBlank()) return
        val dir = userDocsDir(userScope)
        if (dir.exists()) dir.deleteRecursively()
    }

    private fun clearAllVaultData() {
        File(filesDir, "bp_keystore_secrets").deleteRecursively()
        File(filesDir, "bp_encrypted_docs").deleteRecursively()
    }
}
