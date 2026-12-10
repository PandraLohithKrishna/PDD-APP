package com.example.android

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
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
        private const val KEYSTORE_PROVIDER = "AndroidKeyStore"
        private const val KEY_ALIAS = "borderpass_aes_master_key"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_IV_LENGTH = 12
        private const val GCM_TAG_BITS = 128
    }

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
