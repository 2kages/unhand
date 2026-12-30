package com.twokages.unhand

import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.GeneralSecurityException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import org.json.JSONObject

private const val STORE = "AndroidKeyStore"
private const val NAME = "account"
private const val CIPHER = "AES/GCM/NoPadding"

/** Keeps the [Account], encrypted with a key that never leaves the Android Keystore, and out of every backup. */
class Secrets(private val place: SharedPreferences, private val relay: String) {
    /** The account of this phone. The first time, or if it can't be read any more, that is a new one. */
    fun load(): Account = stored() ?: Account(relay).also(::save)

    fun save(account: Account) {
        val cipher = Cipher.getInstance(CIPHER).apply { init(Cipher.ENCRYPT_MODE, key()) }
        val text = JSONObject().put("id", account.id).put("secret", account.secret).put("key", account.key).toString()
        val data = cipher.iv + cipher.doFinal(text.toByteArray())
        place.edit().putString(NAME, Base64.encodeToString(data, Base64.NO_WRAP)).apply()
    }

    private fun stored(): Account? {
        val data = Base64.decode(place.getString(NAME, null) ?: return null, Base64.NO_WRAP)
        return try {
            val cipher = Cipher.getInstance(CIPHER).apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, data, 0, 12)) }
            // Addresses were longer once: an app from then keeps the start of its own.
            JSONObject(String(cipher.doFinal(data, 12, data.size - 12))).run { Account(relay, getString("id").take(10), getString("secret"), getString("key").take(16)) }
        } catch (_: GeneralSecurityException) {
            null // the Keystore has lost its key
        }
    }

    private fun key(): SecretKey {
        (KeyStore.getInstance(STORE).apply { load(null) }.getKey(NAME, null) as SecretKey?)?.let { return it }
        val what = KeyGenParameterSpec.Builder(NAME, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE).apply { init(what) }.generateKey()
    }
}
