package com.mybudget.tracker

import android.app.Activity
import android.app.KeyguardManager
import android.content.Intent
import android.os.Bundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.SecretKeyFactory

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val prefs by lazy { getSharedPreferences("security", MODE_PRIVATE) }
    private val guard by lazy { getSystemService(KeyguardManager::class.java) }
    private var cover: FrameLayout? = null
    private var documentReply: MethodChannel.Result? = null
    private var encryptedFile: ByteArray? = null
    private val fileLimit = 24 * 1024 * 1024
    private var challenge = false
    private var promptOnResume = false
    private var toggle: MethodChannel.Result? = null

    override fun onCreate(state: Bundle?) {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(state)
    }

    private fun protect() {
        if (cover != null || !prefs.getBoolean("locked", false)) return
        val screen = FrameLayout(this)
        screen.setBackgroundColor(0xff102439.toInt())
        screen.isClickable = true
        screen.addView(Button(this).apply {
            text = "Unlock MyBudget"
            setOnClickListener { authenticate() }
        }, FrameLayout.LayoutParams(-2, -2, android.view.Gravity.CENTER))
        addContentView(screen, android.view.ViewGroup.LayoutParams(-1,-1))
        cover = screen
        findViewById<android.view.View>(FlutterActivity.FLUTTER_VIEW_ID)?.visibility = android.view.View.INVISIBLE
    }

    override fun onStart() {
        super.onStart()
        promptOnResume = !challenge
        protect()
    }

    override fun onStop() {
        protect()
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        if (cover != null && promptOnResume) authenticate()
        promptOnResume = false
    }

    @Suppress("DEPRECATION")
    private fun authenticate() {
        if (challenge) return
        val intent = guard.createConfirmDeviceCredentialIntent("MyBudget", "Confirm your screen lock")
        if (intent == null) {
            toggle?.error("credential","Set up an Android screen lock first.",null)
            toggle = null
            android.widget.Toast.makeText(this,"Set up a screen lock in Android settings.",android.widget.Toast.LENGTH_LONG).show()
            return
        }
        challenge = true
        startActivityForResult(intent, 710)
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger,"mybudget/private").setMethodCallHandler { call, result ->
            when(call.method) {
                "localKey" -> runTask(result) { localKey() }
                "derive" -> if(android.os.Build.VERSION.SDK_INT<26) result.error("unsupported",null,null) else runTask(result) {
                    val spec = PBEKeySpec(call.argument<String>("password")!!.toCharArray(),
                        call.argument<ByteArray>("salt")!!,600000,256)
                    try { SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded }
                    finally { spec.clearPassword() }
                }
                "locked" -> result.success(prefs.getBoolean("locked",false))
                "toggle" -> {
                    if (challenge) result.error("busy",null,null)
                    else { toggle = result; authenticate() }
                }
                "exportBackup", "importBackup" -> {
                    if (documentReply != null) {
                        result.error("busy", null, null)
                        return@setMethodCallHandler
                    }
                    val save = call.method == "exportBackup"
                    val bytes = call.arguments as? ByteArray
                    if (save && (bytes == null || bytes.size !in 50..fileLimit ||
                            !bytes.copyOfRange(0,5).contentEquals(byteArrayOf(77,66,65,75,1)))) {
                        result.error("invalid", "Expected an encrypted MyBudget backup", null)
                        return@setMethodCallHandler
                    }
                    val picker = Intent(if (save) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
                    picker.addCategory(Intent.CATEGORY_OPENABLE)
                    picker.type = if (save) "application/octet-stream" else "*/*"
                    if (save) picker.putExtra(Intent.EXTRA_TITLE, "MyBudget-${System.currentTimeMillis()}.mbak")
                    documentReply = result
                    encryptedFile = bytes
                    try {
                        startActivityForResult(picker, if (save) 711 else 712)
                    } catch (e: Exception) {
                        documentReply = null
                        encryptedFile = null
                        result.error("picker", null, null)
                    }
                }
                "backupRoot" -> result.success(noBackupFilesDir.absolutePath)
                else -> result.notImplemented()
            }
        }
    }

    private fun runTask(result:MethodChannel.Result, task:()->Any) {
        worker.execute {
            try { val value=task(); runOnUiThread { result.success(value) } }
            catch(e:Exception){ runOnUiThread { result.error("storage","Unable to complete secure operation",null) } }
        }
    }

    private fun localKey(): ByteArray {
        val alias = "mybudget.database.v1"
        val file = File(noBackupFilesDir,"vault.key")
        val keys = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        if (file.exists()) {
            val sealed = file.readBytes()
            cipher.init(Cipher.DECRYPT_MODE,keys.getKey(alias,null) as SecretKey,GCMParameterSpec(128,sealed.copyOfRange(0,12)))
            return cipher.doFinal(sealed,12,sealed.size-12)
        }
        check(!File(applicationInfo.dataDir,"app_flutter/active.v1").exists())
        val gen=KeyGenerator.getInstance("AES","AndroidKeyStore")
        gen.init(KeyGenParameterSpec.Builder(alias,KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256).build())
        cipher.init(Cipher.ENCRYPT_MODE,gen.generateKey())
        val raw=ByteArray(32).also { SecureRandom().nextBytes(it) }
        val tmp=File(noBackupFilesDir,"vault.tmp")
        tmp.outputStream().use { it.write(cipher.iv+cipher.doFinal(raw)); it.fd.sync() }
        check(tmp.renameTo(file))
        return raw
    }

    @Deprecated("Android callback")
    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?) {
        super.onActivityResult(requestCode,resultCode,data)
        if(requestCode==710 && challenge){
            challenge=false
            promptOnResume=false
            val change=toggle
            toggle=null
            if(resultCode==Activity.RESULT_OK) {
                if(change!=null) prefs.edit().putBoolean("locked",!prefs.getBoolean("locked",false)).commit()
                cover?.let { (it.parent as? android.view.ViewGroup)?.removeView(it) }
                findViewById<android.view.View>(FlutterActivity.FLUTTER_VIEW_ID)?.visibility = android.view.View.VISIBLE
                cover=null
            }
            change?.success(prefs.getBoolean("locked",false))
        }
        if (requestCode !in 711..712) return
        val reply = documentReply ?: return
        val bytes = encryptedFile
        documentReply = null
        encryptedFile = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            reply.success(null)
            return
        }
        if (uri.scheme != "content") {
            reply.error("provider", null, null)
            return
        }
        runTask(reply) {
            if (requestCode == 711) {
                requireNotNull(contentResolver.openOutputStream(uri, "w")).use {
                    it.write(requireNotNull(bytes))
                }
                true
            } else {
                val buffer = ByteArrayOutputStream()
                requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                    val chunk = ByteArray(65536)
                    while (true) {
                        val count = input.read(chunk)
                        if (count < 0) break
                        require(buffer.size() + count <= fileLimit)
                        buffer.write(chunk, 0, count)
                    }
                }
                buffer.toByteArray()
            }
        }
    }
}
