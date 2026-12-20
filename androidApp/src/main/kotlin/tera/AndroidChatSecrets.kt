package tera.android

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import tera.chat.ChatSecrets

internal class AndroidChatSecrets(context: Context) : ChatSecrets {
    private val preferences = context.getSharedPreferences("chat_credentials", Context.MODE_PRIVATE)

    override fun load(id: String): String? {
        val value = preferences.getString(id, null) ?: return null
        val (iv, data) = value.split(':', limit = 2)
        return Cipher.getInstance("AES/GCM/NoPadding").run {
            init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, Base64.decode(iv, Base64.NO_WRAP)))
            updateAAD(id.toByteArray())
            doFinal(Base64.decode(data, Base64.NO_WRAP)).toString(Charsets.UTF_8)
        }
    }

    override fun save(id: String, key: String?) {
        val editor = preferences.edit()
        if (key.isNullOrEmpty()) {
            editor.remove(id)
        } else {
            val (iv, data) = Cipher.getInstance("AES/GCM/NoPadding").run {
                init(Cipher.ENCRYPT_MODE, key())
                updateAAD(id.toByteArray())
                iv to doFinal(key.toByteArray())
            }
            editor.putString(id, Base64.encodeToString(iv, Base64.NO_WRAP) + ":" +
                Base64.encodeToString(data, Base64.NO_WRAP))
        }
        check(editor.commit()) { "Could not save the API credential." }
    }

    @Synchronized
    private fun key(): SecretKey {
        val alias = "tera-chat-credentials"
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        return store.getKey(alias, null) as? SecretKey
            ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
                init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build())
                generateKey()
            }
    }
}
