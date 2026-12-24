package de.tafkardarso.ttalternativ

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.provider.Settings
import android.system.Os
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.util.concurrent.Executors

/** Stiftzugriff über das Storage Access Framework, dazu Updates und "Speichern unter". */
class MainActivity : FlutterActivity() {
    private lateinit var kanal: MethodChannel
    private val arbeit = Executors.newSingleThreadExecutor()
    private val haupt = Handler(Looper.getMainLooper())
    private var antwort: MethodChannel.Result? = null
    private var quelle: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        kanal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ttalternativ/platform")
        kanal.setMethodCallHandler { a, r ->
            when (a.method) {
                "stiftWaehlen" -> waehlen(r, 1)
                "ordnerWaehlen" -> waehlen(r, 2)
                "stiftGemerkt" -> r.success(contentResolver.persistedUriPermissions
                    .filter { it.isWritePermission }.maxByOrNull { it.persistedTime }?.uri?.toString())
                "speichern" -> {
                    antwort?.success(false)
                    antwort = r
                    quelle = a.argument<String>("pfad")
                    startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = a.argument<String>("typ")
                        putExtra(Intent.EXTRA_TITLE, a.argument<String>("name"))
                    }, 3)
                }
                "speicherEinstellungen" -> {
                    startActivity(Intent(Settings.ACTION_INTERNAL_STORAGE_SETTINGS))
                    r.success(true)
                }
                "darfInstallieren" -> r.success(
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls())
                "installierenErlauben" -> {
                    installationErlauben()
                    r.success(null)
                }
                "wach" -> {
                    val f = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (a.arguments == true) window.addFlags(f) else window.clearFlags(f)
                    r.success(null)
                }
                "cacheDir" -> r.success(cacheDir.absolutePath)
                "installApk" -> apk(a, r)
                else -> arbeit.execute {
                    try {
                        val w = stift(a)
                        haupt.post { if (w === FEHLT) r.notImplemented() else r.success(w) }
                    } catch (e: Exception) {
                        haupt.post { r.error("stift", e.message ?: e.toString(), null) }
                    }
                }
            }
        }
    }

    private fun waehlen(r: MethodChannel.Result, nr: Int) {
        antwort?.success(null)
        antwort = r
        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), nr)
    }

    @Deprecated("FlutterActivity nutzt noch die alte Schnittstelle")
    override fun onActivityResult(nr: Int, code: Int, daten: Intent?) {
        if (nr !in 1..3) {
            super.onActivityResult(nr, code, daten)
            return
        }
        val r = antwort ?: return
        antwort = null
        val uri = daten?.data?.takeIf { code == Activity.RESULT_OK }
        if (nr == 3) {
            val p = quelle
            if (uri == null || p == null) return r.success(false)
            arbeit.execute {
                try {
                    FileInputStream(p).use { e -> contentResolver.openOutputStream(uri, "wt")!!.use { e.copyTo(it) } }
                    haupt.post { r.success(true) }
                } catch (e: Exception) {
                    haupt.post { r.error("speichern", e.message, null) }
                }
            }
            return
        }
        if (uri != null && nr == 1) {
            val f = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            // Nur die Freigabe für den Stift dauerhaft behalten
            contentResolver.persistedUriPermissions.forEach {
                if (it.uri != uri) contentResolver.releasePersistableUriPermission(it.uri, f)
            }
            contentResolver.takePersistableUriPermission(uri, f)
        }
        r.success(uri?.toString())
    }

    private fun wurzel(baum: Uri) =
        DocumentsContract.buildDocumentUriUsingTree(baum, DocumentsContract.getTreeDocumentId(baum))

    private fun kind(baum: Uri, name: String): Uri {
        val w = DocumentsContract.getTreeDocumentId(baum)
        return DocumentsContract.buildDocumentUriUsingTree(baum, if (w.endsWith(":")) w + name else "$w/$name")
    }

    private fun gibt(u: Uri): Boolean = try {
        contentResolver.query(u, arrayOf(Document.COLUMN_DOCUMENT_ID), null, null, null)?.use { it.moveToFirst() } ?: false
    } catch (e: Exception) {
        false
    }

    private fun laenge(u: Uri): Long =
        contentResolver.query(u, arrayOf(Document.COLUMN_SIZE), null, null, null)?.use {
            if (it.moveToFirst()) it.getLong(0) else -1L
        } ?: -1L

    private fun kopiere(e: InputStream, a: OutputStream): Long {
        val b = ByteArray(1 shl 18)
        var n = 0L
        var gemeldet = 0L
        while (true) {
            val k = e.read(b)
            if (k < 0) break
            a.write(b, 0, k)
            n += k
            if (n - gemeldet > 1 shl 20) {
                gemeldet = n
                haupt.post { kanal.invokeMethod("fortschritt", n) }
            }
        }
        return n
    }

    private fun stift(a: MethodCall): Any? {
        val baum = Uri.parse(a.argument<String>("baum") ?: return FEHLT)
        val name = a.argument<String>("name") ?: ""
        return when (a.method) {
            "da" -> gibt(wurzel(baum))
            "platz" -> try {
                contentResolver.openFileDescriptor(wurzel(baum), "r")!!.use {
                    val s = Os.fstatvfs(it.fileDescriptor)
                    listOf(s.f_blocks * s.f_frsize, s.f_bavail * s.f_frsize)
                }
            } catch (e: Exception) {
                platzUeberDatei(baum)
            }
            "liste" -> {
                val aus = ArrayList<Map<String, Any>>()
                val k = DocumentsContract.buildChildDocumentsUriUsingTree(baum, DocumentsContract.getTreeDocumentId(baum))
                contentResolver.query(k, arrayOf(Document.COLUMN_DISPLAY_NAME, Document.COLUMN_SIZE, Document.COLUMN_MIME_TYPE),
                    null, null, null)?.use {
                    while (it.moveToNext()) {
                        if (it.getString(2) != Document.MIME_TYPE_DIR) {
                            aus.add(mapOf("name" to it.getString(0), "groesse" to it.getLong(1)))
                        }
                    }
                }
                aus
            }
            "lies" -> try {
                contentResolver.openFileDescriptor(kind(baum, name), "r")?.use { fd ->
                    val it = FileInputStream(fd.fileDescriptor)
                    it.channel.position((a.argument<Number>("ab") ?: 0).toLong())
                    val b = ByteArray(a.argument<Int>("bytes")!!)
                    var n = 0
                    while (n < b.size) {
                        val k = it.read(b, n, b.size - n)
                        if (k < 0) break
                        n += k
                    }
                    b.copyOf(n)
                }
            } catch (e: Exception) {
                null
            }
            "hin" -> {
                val datei = File(a.argument<String>("pfad")!!)
                val teilName = "$name.part"
                if (gibt(kind(baum, teilName))) DocumentsContract.deleteDocument(contentResolver, kind(baum, teilName))
                val teil = DocumentsContract.createDocument(contentResolver, wurzel(baum), "application/octet-stream", teilName)
                    ?: throw Exception("Auf den Stift kann nicht geschrieben werden.")
                try {
                    contentResolver.openFileDescriptor(teil, "w")!!.use { fd ->
                        FileInputStream(datei).use { e ->
                            FileOutputStream(fd.fileDescriptor).use {
                                kopiere(e, it)
                                it.flush()
                                fd.fileDescriptor.sync()
                            }
                        }
                    }
                    if (laenge(teil) != datei.length()) throw Exception("Beim Kopieren ging etwas verloren.")
                    if (gibt(kind(baum, name))) DocumentsContract.deleteDocument(contentResolver, kind(baum, name))
                    DocumentsContract.renameDocument(contentResolver, teil, name)
                } catch (e: Exception) {
                    try {
                        DocumentsContract.deleteDocument(contentResolver, teil)
                    } catch (_: Exception) {
                    }
                    throw e
                }
                null
            }
            "weg" -> {
                val soll = laenge(kind(baum, name))
                val n = contentResolver.openInputStream(kind(baum, name))!!.use { e ->
                    FileOutputStream(a.argument<String>("pfad")!!).use { kopiere(e, it) }
                }
                if (soll >= 0 && n != soll) throw Exception("Beim Kopieren ging etwas verloren.")
                null
            }
            "merkzettel" -> {
                val u = kind(baum, name)
                val daten = a.argument<ByteArray>("daten")!!
                if (gibt(u)) {
                    if (daten.isEmpty()) DocumentsContract.deleteDocument(contentResolver, u)
                    else contentResolver.openOutputStream(u, "wt")!!.use { it.write(daten) }
                }
                null
            }
            "loeschen" -> {
                if (!DocumentsContract.deleteDocument(contentResolver, kind(baum, name))) {
                    throw Exception("$name ließ sich nicht löschen.")
                }
                null
            }
            else -> FEHLT
        }
    }

    /** Manche Geräte öffnen keine Ordner; dann hilft eine beliebige Datei auf dem Stift. */
    private fun platzUeberDatei(baum: Uri): List<Long> {
        for (n in listOf("tiptoi.ico", ".tiptoi.log")) {
            try {
                contentResolver.openFileDescriptor(kind(baum, n), "r")!!.use {
                    val s = Os.fstatvfs(it.fileDescriptor)
                    return listOf(s.f_blocks * s.f_frsize, s.f_bavail * s.f_frsize)
                }
            } catch (_: Exception) {
            }
        }
        return listOf(0L, 0L)
    }

    /** Update aus dem GitHub-Release: System-Installer zeigen */
    private fun apk(a: MethodCall, r: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            installationErlauben()
            r.success(false)
            return
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", File(a.argument<String>("path")!!))
        startActivity(Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        })
        r.success(true)
    }

    private fun installationErlauben() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
        }
    }

    companion object {
        private val FEHLT = Any()
    }
}
