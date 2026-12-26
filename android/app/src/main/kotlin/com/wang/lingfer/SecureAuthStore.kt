package com.wang.lingfer

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Hardware-backed AndroidKeyStore AES-256-GCM store for user account session tokens.
 * Active in both debug and release builds, isolated from debug-only [SecureDevStore].
 */
internal object SecureAuthStore {
    private const val KEY_ALIAS = "lingfer_auth_aes_v1"
    private const val PREF_FILE = "lingfer_auth_secure_prefs"

    private fun getOrCreateKey(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = ks.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry
        if (existing != null) return existing.secretKey

        val keyGen = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore",
        )
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        keyGen.init(spec)
        return keyGen.generateKey()
    }

    fun write(context: Context, key: String, value: String) {
        val prefs = context.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE)
        if (value.isEmpty()) {
            check(prefs.edit().remove(key).commit())
            return
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateKey())
        val ct = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val ivStr = Base64.encodeToString(cipher.iv, Base64.NO_WRAP)
        val ctStr = Base64.encodeToString(ct, Base64.NO_WRAP)
        check(prefs.edit().putString(key, "$ivStr:$ctStr").commit())
    }

    fun read(context: Context, key: String): String {
        val prefs = context.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE)
        val raw = prefs.getString(key, null) ?: return ""
        val sep = raw.indexOf(':')
        if (sep <= 0) return ""
        return try {
            val iv = Base64.decode(raw.substring(0, sep), Base64.NO_WRAP)
            val ct = Base64.decode(raw.substring(sep + 1), Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateKey(), GCMParameterSpec(128, iv))
            String(cipher.doFinal(ct), Charsets.UTF_8)
        } catch (_: Exception) {
            ""
        }
    }

    fun delete(context: Context, key: String) {
        val prefs = context.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE)
        check(prefs.edit().remove(key).commit())
    }

    fun clearAll(context: Context) {
        val prefs = context.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE)
        check(prefs.edit().clear().commit())
    }
}
