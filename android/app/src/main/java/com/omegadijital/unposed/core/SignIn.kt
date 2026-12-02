package com.omegadijital.unposed.core

import android.app.Activity
import android.util.Log
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.omegadijital.unposed.BuildConfig
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.auth.providers.Apple
import io.github.jan.supabase.auth.providers.Google
import io.github.jan.supabase.auth.providers.builtin.IDToken
import java.security.MessageDigest
import java.util.UUID

/**
 * Giriş: Google (Credential Manager → Supabase signInWith(IDToken)) ve Apple (Supabase OAuth web akışı,
 * dönüş unposed://auth-callback). Başarılı girişte oturum Supabase'e yazılır; AppModel oturum değişikliğini dinler.
 * Dönen değer kullanıcıya gösterilecek mesajdır; null = başarılı ya da kullanıcı vazgeçti.
 */
object SignIn {
  suspend fun google(activity: Activity): String? {
    if (!Backend.configured) return "Sunucu ayarı eksik."
    val webClientId = BuildConfig.GOOGLE_WEB_CLIENT_ID
    if (webClientId.isEmpty()) return "Google ile giriş bu derlemede henüz ayarlanmadı."
    // Supabase ham nonce'u, Google özetini bekler.
    val rawNonce = UUID.randomUUID().toString()
    val hashed = MessageDigest.getInstance("SHA-256").digest(rawNonce.toByteArray()).joinToString("") { "%02x".format(it) }
    val option = GetSignInWithGoogleOption.Builder(webClientId).setNonce(hashed).build()
    val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
    return try {
      val credential = CredentialManager.create(activity).getCredential(activity, request).credential
      if (credential !is CustomCredential || credential.type != GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
        return "Google ile giriş tamamlanamadı."
      }
      val token = GoogleIdTokenCredential.createFrom(credential.data).idToken
      Backend.client.auth.signInWith(IDToken) {
        idToken = token
        provider = Google
        nonce = rawNonce
      }
      null
    } catch (_: GetCredentialCancellationException) {
      null
    } catch (_: NoCredentialException) {
      "Bu cihazda Google hesabı bulunamadı. Ayarlar'dan bir hesap ekleyip yeniden dene."
    } catch (e: GetCredentialException) {
      if (BuildConfig.DEBUG) Log.w("Unposed", "Google sign-in", e)
      "Google ile giriş tamamlanamadı. Yeniden dene."
    } catch (e: Throwable) {
      AppError.from(e).description
    }
  }

  /** Tarayıcı sekmesinde Apple girişi açılır; dönüşte MainActivity bağlantıyı Supabase'e verir. */
  suspend fun apple(): String? {
    if (!Backend.configured) return "Sunucu ayarı eksik."
    return try {
      Backend.client.auth.signInWith(Apple)
      null
    } catch (e: Throwable) {
      if (BuildConfig.DEBUG) Log.w("Unposed", "Apple sign-in", e)
      "Apple ile giriş açılamadı. Yeniden dene."
    }
  }
}
