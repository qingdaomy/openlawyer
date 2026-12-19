package com.openlawyer.android

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.MediaStore
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.common.model.RemoteModelManager
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.TranslateRemoteModel
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.Translator
import com.google.mlkit.nl.translate.TranslatorOptions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer
import java.io.BufferedInputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.math.max
import kotlin.math.sqrt
import java.util.zip.ZipInputStream

// MARK: - 录音模式与状态

enum class RecordingMode(val key: String, val title: String, val symbol: String) {
    SCREEN_OFF("screen_off", "熄屏录音", "moon.fill"),
    INTERPRET("interpret", "同声传译", "character.bubble.fill"),
}

enum class SpeechLang(val key: String, val label: String, val flag: String) {
    ZH("zh", "中文", "中"),
    EN("en", "English", "EN");

    val other: SpeechLang get() = if (this == ZH) EN else ZH
}

data class RecordedSegment(
    val id: String,
    val text: String,
    val translation: String? = null,
    val translating: Boolean = false,
)

data class RecordingUiState(
    val recording: Boolean = false,
    val finishing: Boolean = false,
    val mode: RecordingMode? = null,
    val sourceLang: SpeechLang = SpeechLang.ZH,
    val elapsedSeconds: Int = 0,
    val level: Float = 0f,
    val partial: String = "",
    val segments: List<RecordedSegment> = emptyList(),
    val savedAudioPath: String? = null,
    val savedTextPath: String? = null,
    val savedAudioName: String = "",
    val savedAudioSeconds: Int = 0,
    val error: String? = null,
)

object RecordingStore {
    private val mainHandler = Handler(Looper.getMainLooper())
    var state by mutableStateOf(RecordingUiState())

    fun update(transform: (RecordingUiState) -> RecordingUiState) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            state = transform(state)
        } else {
            mainHandler.post { state = transform(state) }
        }
    }

    fun reset() {
        state = RecordingUiState()
    }
}

// MARK: - 离线模型准备（Vosk 语音识别 + ML Kit 离线翻译）

object RecordingModels {
    private const val CN_URL = "https://alphacephei.com/vosk/models/vosk-model-small-cn-0.22.zip"
    private const val EN_URL = "https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip"

    fun modelDir(context: Context, lang: SpeechLang): File =
        File(context.filesDir, "vosk-models/${lang.key}")

    fun isVoskReady(context: Context, lang: SpeechLang): Boolean {
        val dir = modelDir(context, lang)
        return File(dir, "am/final.mdl").exists() && File(dir, "conf").isDirectory && File(dir, "conf/model.conf").exists()
    }

    suspend fun ensureVoskModel(
        context: Context,
        lang: SpeechLang,
        onProgress: (Float?) -> Unit,
    ): File = withContext(Dispatchers.IO) {
        val target = modelDir(context, lang)
        if (isVoskReady(context, lang)) return@withContext target
        val url = if (lang == SpeechLang.ZH) CN_URL else EN_URL
        val zip = File(context.cacheDir, "vosk-${lang.key}.zip")
        val tmp = File(context.cacheDir, "vosk-${lang.key}-tmp")
        try {
            if (zip.exists()) zip.delete()
            downloadModelFile(url, zip, onProgress)
            onProgress(null)
            if (tmp.exists()) tmp.deleteRecursively()
            tmp.mkdirs()
            unzip(zip, tmp)
            var found: File? = null
            val candidates = mutableListOf<File>()
            fun collect(dir: File, depth: Int) {
                if (depth > 2) return
                dir.listFiles()?.forEach { child ->
                    if (child.isDirectory) {
                        if (File(child, "am").isDirectory && File(child, "conf").isDirectory) candidates.add(child)
                        else collect(child, depth + 1)
                    }
                }
            }
            collect(tmp, 0)
            found = candidates.firstOrNull()
                ?: if (File(tmp, "am").isDirectory && File(tmp, "conf").isDirectory) tmp else null
            if (found == null) throw IOException("语音模型解压后缺少识别文件")
            val tempTarget = File(target.parentFile, "${target.name}-new")
            if (tempTarget.exists()) tempTarget.deleteRecursively()
            tempTarget.parentFile?.mkdirs()
            if (found == tmp) {
                if (!tmp.renameTo(tempTarget)) tmp.copyRecursively(tempTarget, overwrite = true)
            } else {
                if (!found.renameTo(tempTarget)) found.copyRecursively(tempTarget, overwrite = true)
            }
            if (target.exists()) target.deleteRecursively()
            if (!tempTarget.renameTo(target)) {
                tempTarget.copyRecursively(target, overwrite = true)
                tempTarget.deleteRecursively()
            }
            if (!isVoskReady(context, lang)) throw IOException("语音模型校验失败")
            onProgress(1f)
            target
        } catch (e: Exception) {
            zip.delete()
            tmp.deleteRecursively()
            throw e
        }
    }

    private fun downloadModelFile(url: String, dest: File, onProgress: (Float?) -> Unit) {
        // 先探测大小与是否支持 Range，支持时并行分块下载以提升国内网络下的下载速度
        var total = -1L
        var acceptRanges = false
        runCatching {
            val head = (URL(url).openConnection() as HttpURLConnection).apply {
                requestMethod = "HEAD"
                connectTimeout = 15_000
                readTimeout = 20_000
                instanceFollowRedirects = true
                setRequestProperty("User-Agent", "OpenLawyer/1.0")
            }
            head.connect()
            if (head.responseCode in 200..299) {
                total = head.contentLengthLong
                acceptRanges = head.getHeaderField("Accept-Ranges")?.contains("bytes", ignoreCase = true) == true
            }
            head.disconnect()
        }
        if (total > 1_000_000 && acceptRanges) {
            try {
                parallelDownload(url, dest, total, onProgress)
                return
            } catch (_: Exception) {
                // 并行下载失败时回退到单连接下载
            }
        }
        singleDownload(url, dest, onProgress)
    }

    private fun singleDownload(url: String, dest: File, onProgress: (Float?) -> Unit) {
        val conn = (URL(url).openConnection() as HttpURLConnection).apply {
            connectTimeout = 20_000
            readTimeout = 60_000
            instanceFollowRedirects = true
            setRequestProperty("User-Agent", "OpenLawyer/1.0")
        }
        conn.connect()
        if (conn.responseCode !in 200..299) {
            val code = conn.responseCode
            conn.disconnect()
            throw IOException("语音模型下载失败（HTTP $code）")
        }
        val total = conn.contentLengthLong
        conn.inputStream.use { input ->
            FileOutputStream(dest).use { output ->
                val buffer = ByteArray(64 * 1024)
                var done = 0L
                var lastReported = 0L
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    output.write(buffer, 0, read)
                    done += read
                    if (done - lastReported > 200 * 1024 || (total > 0 && done >= total)) {
                        lastReported = done
                        onProgress(if (total > 0) (done.toFloat() / total).coerceIn(0f, 1f) else null)
                    }
                }
            }
        }
        conn.disconnect()
        onProgress(1f)
    }

    private fun parallelDownload(url: String, dest: File, total: Long, onProgress: (Float?) -> Unit) {
        val chunkSize = 1024L * 1024L
        val chunkCount = ((total + chunkSize - 1) / chunkSize).toInt()
        val nextChunk = AtomicInteger(0)
        val downloaded = AtomicLong(0)
        val lastReported = AtomicLong(0)
        var failure: Throwable? = null
        RandomAccessFile(dest, "rw").use { it.setLength(total) }
        val threadCount = 8
        val pool = Executors.newFixedThreadPool(threadCount)
        val latch = CountDownLatch(threadCount)
        repeat(threadCount) {
            pool.execute {
                try {
                    while (failure == null) {
                        val index = nextChunk.getAndIncrement()
                        if (index >= chunkCount) break
                        val start = index * chunkSize
                        val end = minOf(total - 1, start + chunkSize - 1)
                        val conn = (URL(url).openConnection() as HttpURLConnection).apply {
                            connectTimeout = 20_000
                            readTimeout = 60_000
                            instanceFollowRedirects = true
                            setRequestProperty("User-Agent", "OpenLawyer/1.0")
                            setRequestProperty("Range", "bytes=$start-$end")
                        }
                        conn.connect()
                        if (conn.responseCode != HttpURLConnection.HTTP_PARTIAL) {
                            val code = conn.responseCode
                            conn.disconnect()
                            throw IOException("HTTP $code")
                        }
                        try {
                            RandomAccessFile(dest, "rw").use { raf ->
                                raf.seek(start)
                                conn.inputStream.use { input ->
                                    val buffer = ByteArray(32 * 1024)
                                    var remaining = end - start + 1
                                    while (remaining > 0) {
                                        val read = input.read(buffer, 0, minOf(buffer.size.toLong(), remaining).toInt())
                                        if (read < 0) break
                                        raf.write(buffer, 0, read)
                                        remaining -= read
                                        val done = downloaded.addAndGet(read.toLong())
                                        val prev = lastReported.get()
                                        if (done - prev > 256 * 1024 && lastReported.compareAndSet(prev, done)) {
                                            onProgress((done.toFloat() / total).coerceIn(0f, 1f))
                                        }
                                    }
                                    if (remaining > 0) throw IOException("下载不完整")
                                }
                            }
                        } finally {
                            conn.disconnect()
                        }
                    }
                } catch (e: Throwable) {
                    failure = e
                } finally {
                    latch.countDown()
                }
            }
        }
        latch.await()
        pool.shutdownNow()
        failure?.let { throw IOException("语音模型下载失败：${it.message}") }
        if (downloaded.get() < total) throw IOException("语音模型下载不完整")
        onProgress(1f)
    }

    suspend fun ensureTranslator(source: SpeechLang, target: SpeechLang) {
        val translator = translatorFor(source, target)
        try {
            suspendCancellableCoroutine<Unit> { continuation ->
                translator.downloadModelIfNeeded(DownloadConditions.Builder().build())
                    .addOnSuccessListener { if (continuation.isActive) continuation.resume(Unit) }
                    .addOnFailureListener { e ->
                        if (continuation.isActive) continuation.resumeWithException(e)
                    }
            }
        } finally {
            runCatching { translator.close() }
        }
    }

    suspend fun isTranslatorReady(source: SpeechLang, target: SpeechLang): Boolean {
        val manager = RemoteModelManager.getInstance()
        suspend fun downloaded(lang: SpeechLang): Boolean = suspendCancellableCoroutine { continuation ->
            val code = if (lang == SpeechLang.ZH) TranslateLanguage.CHINESE else TranslateLanguage.ENGLISH
            manager.isModelDownloaded(TranslateRemoteModel.Builder(code).build())
                .addOnSuccessListener { value -> if (continuation.isActive) continuation.resume(value) }
                .addOnFailureListener { if (continuation.isActive) continuation.resume(false) }
        }
        return runCatching { downloaded(source) && downloaded(target) }.getOrDefault(false)
    }

    fun translatorFor(source: SpeechLang, target: SpeechLang): Translator {
        val options = TranslatorOptions.Builder()
            .setSourceLanguage(if (source == SpeechLang.ZH) TranslateLanguage.CHINESE else TranslateLanguage.ENGLISH)
            .setTargetLanguage(if (target == SpeechLang.ZH) TranslateLanguage.CHINESE else TranslateLanguage.ENGLISH)
            .build()
        return Translation.getClient(options)
    }

    private fun unzip(zip: File, dest: File) {
        val canonicalDest = dest.canonicalFile
        ZipInputStream(BufferedInputStream(FileInputStream(zip))).use { zis ->
            while (true) {
                val entry = zis.nextEntry ?: break
                val outFile = File(dest, entry.name)
                if (!outFile.canonicalPath.startsWith(canonicalDest.path + File.separator)) {
                    zis.closeEntry()
                    continue
                }
                if (entry.isDirectory) {
                    outFile.mkdirs()
                } else {
                    outFile.parentFile?.mkdirs()
                    FileOutputStream(outFile).use { out -> zis.copyTo(out) }
                }
                zis.closeEntry()
            }
        }
    }
}

// MARK: - WAV 录音文件

class WavWriter(
    private val file: File,
    private val sampleRate: Int,
    private val channels: Int,
    private val bitsPerSample: Int,
) : java.io.Closeable {
    private val out = RandomAccessFile(file, "rw")
    private var dataBytes = 0L

    init {
        file.parentFile?.mkdirs()
        out.setLength(0)
        out.write(ByteArray(44))
    }

    fun write(samples: ShortArray, count: Int) {
        val buffer = ByteBuffer.allocate(count * 2).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until count) buffer.putShort(samples[i])
        val bytes = buffer.array()
        out.write(bytes)
        dataBytes += bytes.size
    }

    private fun writeHeader() {
        val byteRate = sampleRate * channels * bitsPerSample / 8
        val blockAlign = channels * bitsPerSample / 8
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray(Charsets.US_ASCII))
        header.putInt((36 + dataBytes).toInt())
        header.put("WAVE".toByteArray(Charsets.US_ASCII))
        header.put("fmt ".toByteArray(Charsets.US_ASCII))
        header.putInt(16)
        header.putShort(1)
        header.putShort(channels.toShort())
        header.putInt(sampleRate)
        header.putInt(byteRate)
        header.putShort(blockAlign.toShort())
        header.putShort(bitsPerSample.toShort())
        header.put("data".toByteArray(Charsets.US_ASCII))
        header.putInt(dataBytes.toInt())
        out.seek(0)
        out.write(header.array())
        out.setLength(44 + dataBytes)
    }

    override fun close() {
        try {
            writeHeader()
        } finally {
            out.close()
        }
    }
}

// MARK: - 录音前台服务（熄屏 / 后台持续录音 + 实时识别）

class RecordingService : Service() {
    companion object {
        const val ACTION_START = "com.openlawyer.android.record.START"
        const val ACTION_STOP = "com.openlawyer.android.record.STOP"
        const val EXTRA_MODE = "mode"
        const val EXTRA_SOURCE = "source"
        const val EXTRA_MODEL_PATH = "model_path"
        private const val CHANNEL_ID = "openlawyer_recording"
        private const val NOTIFICATION_ID = 4711

        fun start(context: Context, mode: RecordingMode, sourceLang: SpeechLang, modelPath: String) {
            val intent = Intent(context, RecordingService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_MODE, mode.key)
                putExtra(EXTRA_SOURCE, sourceLang.key)
                putExtra(EXTRA_MODEL_PATH, modelPath)
            }
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            val intent = Intent(context, RecordingService::class.java).apply {
                action = ACTION_STOP
            }
            runCatching { context.startService(intent) }
        }

        fun normalizeVoskText(raw: String, lang: SpeechLang): String {
            var text = raw.trim().replace(Regex("\\s+"), " ")
            if (lang == SpeechLang.ZH) {
                text = text
                    .replace(Regex("(?<=[\\u4e00-\\u9fff])\\s+(?=[\\u4e00-\\u9fff])"), "")
                    .replace(Regex("(?<=[\\u4e00-\\u9fff])\\s+(?=[，。！？、；：])"), "")
                    .replace(Regex("(?<=[，。！？、；：])\\s+(?=[\\u4e00-\\u9fff])"), "")
            }
            return text.trim()
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile private var stopRequested = false
    private var worker: Thread? = null
    private var audioRecord: AudioRecord? = null
    private var wakeLock: PowerManager.WakeLock? = null
    @Volatile private var startedAt = 0L
    @Volatile private var currentMode = RecordingMode.SCREEN_OFF
    @Volatile private var currentSource = SpeechLang.ZH
    private var timerRunnable: Runnable? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopRequested = true
                if (worker == null) stopSelf()
                return START_NOT_STICKY
            }
            ACTION_START -> {
                if (worker != null) return START_NOT_STICKY
                val mode = RecordingMode.entries.firstOrNull { it.key == intent.getStringExtra(EXTRA_MODE) }
                    ?: RecordingMode.SCREEN_OFF
                val source = SpeechLang.entries.firstOrNull { it.key == intent.getStringExtra(EXTRA_SOURCE) }
                    ?: SpeechLang.ZH
                val modelPath = intent.getStringExtra(EXTRA_MODEL_PATH).orEmpty()
                currentMode = mode
                currentSource = source
                stopRequested = false
                startForegroundCompat(
                    buildNotification(mode, 0, "正在准备录音…", stopping = false)
                )
                acquireWakeLock()
                startForegroundTimer()
                worker = Thread({ runRecording(mode, source, modelPath) }, "openlawyer-recording").apply {
                    start()
                }
            }
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        stopTimer()
        stopRequested = true
        runCatching { audioRecord?.stop() }
        releaseWakeLock()
        super.onDestroy()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "录音",
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = "录音与同声传译进行中的常驻通知"
                    setShowBadge(false)
                }
                manager.createNotificationChannel(channel)
            }
        }
    }

    private fun buildNotification(
        mode: RecordingMode,
        elapsedSeconds: Int,
        text: String,
        stopping: Boolean,
    ): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPending = PendingIntent.getActivity(
            this, 0, openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val stopIntent = Intent(this, RecordingService::class.java).apply { action = ACTION_STOP }
        val stopPending = PendingIntent.getService(
            this, 1, stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val time = String.format(Locale.US, "%02d:%02d", elapsedSeconds / 60, elapsedSeconds % 60)
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle(if (mode == RecordingMode.INTERPRET) "同声传译进行中" else "熄屏录音进行中")
            .setContentText(if (stopping) text else "$text · $time")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openPending)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
        if (!stopping) {
            builder.addAction(0, "停止并保存", stopPending)
        }
        return builder.build()
    }

    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun updateNotification(elapsed: Int, stopping: Boolean = false) {
        val text = when {
            stopping -> "正在保存音频与文字稿…"
            currentMode == RecordingMode.INTERPRET -> "正在同声传译"
            else -> "正在录音"
        }
        runCatching {
            val manager = getSystemService(NotificationManager::class.java)
            manager.notify(NOTIFICATION_ID, buildNotification(currentMode, elapsed, text, stopping))
        }
    }

    private fun startForegroundTimer() {
        startedAt = SystemClock.elapsedRealtime()
        stopTimer()
        val runnable = object : Runnable {
            override fun run() {
                val elapsed = ((SystemClock.elapsedRealtime() - startedAt) / 1000L).toInt()
                if (RecordingStore.state.recording) {
                    RecordingStore.update { it.copy(elapsedSeconds = elapsed) }
                    updateNotification(elapsed)
                }
                mainHandler.postDelayed(this, 1000L)
            }
        }
        timerRunnable = runnable
        mainHandler.postDelayed(runnable, 1000L)
    }

    private fun stopTimer() {
        timerRunnable?.let { mainHandler.removeCallbacks(it) }
        timerRunnable = null
    }

    private fun acquireWakeLock() {
        runCatching {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            val lock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "OpenLawyer:recording")
            lock.setReferenceCounted(false)
            lock.acquire(6 * 60 * 60 * 1000L)
            wakeLock = lock
        }
    }

    private fun releaseWakeLock() {
        runCatching {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        }
        wakeLock = null
    }

    private fun runRecording(mode: RecordingMode, source: SpeechLang, modelPath: String) {
        val sampleRate = 16000
        val lock = Any()
        val segments = mutableListOf<RecordedSegment>()
        var segmentCounter = 0
        var translator: Translator? = null
        var translationExecutor: java.util.concurrent.ExecutorService? = null
        var model: Model? = null
        var recognizer: Recognizer? = null
        var writer: WavWriter? = null
        var record: AudioRecord? = null
        val stamp = SimpleDateFormat("yyyyMMdd-HHmmss", Locale.CHINA).format(Date())
        val baseName = (if (mode == RecordingMode.INTERPRET) "同传-" else "录音-") + stamp
        val workDir = File(filesDir, "recordings").apply { mkdirs() }
        val workWav = File(workDir, "$baseName.wav")
        val alertHandler = Handler(Looper.getMainLooper())

        fun publish(partial: String, level: Float) {
            val snapshot = synchronized(lock) { segments.toList() }
            RecordingStore.update {
                it.copy(
                    recording = true,
                    finishing = false,
                    mode = mode,
                    sourceLang = source,
                    partial = partial,
                    level = level,
                    segments = snapshot,
                )
            }
        }

        fun translateSegment(segment: RecordedSegment) {
            val trans = translator ?: return
            val executor = translationExecutor ?: return
            executor.execute {
                val latch = CountDownLatch(1)
                var translated: String? = null
                runCatching {
                    trans.translate(segment.text)
                        .addOnSuccessListener { value ->
                            translated = value
                            latch.countDown()
                        }
                        .addOnFailureListener { latch.countDown() }
                }.onFailure { latch.countDown() }
                latch.await(4, TimeUnit.SECONDS)
                synchronized(lock) {
                    val index = segments.indexOfFirst { it.id == segment.id }
                    if (index >= 0) {
                        segments[index] = segments[index].copy(
                            translation = translated,
                            translating = false,
                        )
                    }
                }
                val snapshot = synchronized(lock) { segments.toList() }
                RecordingStore.update { it.copy(segments = snapshot) }
            }
        }

        fun commit(rawText: String): Boolean {
            val normalized = normalizeVoskText(rawText, source)
            if (normalized.isEmpty()) return false
            val id = "seg-${segmentCounter++}"
            val segment = RecordedSegment(
                id = id,
                text = normalized,
                translating = mode == RecordingMode.INTERPRET,
            )
            synchronized(lock) { segments.add(segment) }
            publish("", RecordingStore.state.level)
            if (mode == RecordingMode.INTERPRET) translateSegment(segment)
            return true
        }

        try {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                throw IOException("没有麦克风权限，无法录音")
            }
            if (modelPath.isEmpty() || !File(modelPath, "conf").isDirectory) {
                throw IOException("离线语音模型尚未准备好")
            }
            if (mode == RecordingMode.INTERPRET) {
                translator = RecordingModels.translatorFor(source, source.other)
                translationExecutor = Executors.newSingleThreadExecutor()
            }
            model = Model(modelPath)
            recognizer = Recognizer(model, sampleRate.toFloat())
            writer = WavWriter(workWav, sampleRate, 1, 16)

            val minBuffer = AudioRecord.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            )
            if (minBuffer <= 0) throw IOException("设备不支持 16kHz 录音")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                record = AudioRecord(
                    MediaRecorder.AudioSource.VOICE_RECOGNITION,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    max(minBuffer, sampleRate * 2)
                )
            } else {
                record = AudioRecord(
                    MediaRecorder.AudioSource.MIC,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    max(minBuffer, sampleRate * 2)
                )
            }
            if (record.state != AudioRecord.STATE_INITIALIZED) {
                throw IOException("麦克风初始化失败")
            }
            audioRecord = record
            record.startRecording()
            if (record.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                throw IOException("无法开始录音")
            }
            publish("", 0f)

            val buffer = ShortArray(1600) // 100ms @ 16kHz
            var lastPartialUpdate = 0L
            var lastLevelUpdate = 0L
            while (!stopRequested) {
                val read = record.read(buffer, 0, buffer.size)
                if (read <= 0) {
                    if (read < 0) throw IOException("录音读取失败（$read）")
                    continue
                }
                writer.write(buffer, read)
                // 音频电平
                var sum = 0.0
                for (i in 0 until read) {
                    val value = buffer[i].toDouble()
                    sum += value * value
                }
                val rms = sqrt(sum / read) / 32768.0
                val level = (rms * 14.0).toFloat().coerceIn(0f, 1f)
                // 语音识别
                val accepted = recognizer.acceptWaveForm(buffer, read)
                val now = SystemClock.elapsedRealtime()
                if (accepted) {
                    val raw = runCatching { JSONObject(recognizer.result).optString("text") }.getOrDefault("")
                    commit(raw)
                    lastPartialUpdate = 0L
                } else {
                    if (now - lastPartialUpdate >= 140) {
                        val partial = runCatching {
                            val json = JSONObject(recognizer.partialResult).optString("partial")
                            normalizeVoskText(json, source)
                        }.getOrDefault("")
                        if (now - lastLevelUpdate >= 90) {
                            lastLevelUpdate = now
                            publish(partial, level)
                        }
                        lastPartialUpdate = now
                    }
                }
            }

            // 结束录音：提交最后结果
            val finalRaw = runCatching { JSONObject(recognizer.finalResult).optString("text") }.getOrDefault("")
            if (finalRaw.isNotBlank()) commit(finalRaw)
            val levelBeforeStop = RecordingStore.state.level
            publish("", levelBeforeStop)

            runCatching { record.stop() }
            runCatching { record.release() }
            audioRecord = null
            runCatching { recognizer.close() }
            recognizer = null
            runCatching { model.close() }
            model = null
            runCatching { writer.close() }
            writer = null

            // 等待翻译队列收尾
            stopTimer()
            alertHandler.post { updateNotification(0, stopping = true) }
            RecordingStore.update { it.copy(recording = false, finishing = true, partial = "", level = 0f) }
            translationExecutor?.let { executor ->
                executor.shutdown()
                runCatching { executor.awaitTermination(3, TimeUnit.SECONDS) }
            }
            runCatching { translator?.close() }
            translator = null

            val finalSegments = synchronized(lock) { segments.toList() }
            val durationSeconds = ((SystemClock.elapsedRealtime() - startedAt) / 1000L).toInt()
            val transcript = buildTranscript(mode, source, finalSegments, durationSeconds)
            val textFile = File(workDir, "$baseName.txt")
            textFile.writeText(transcript, Charsets.UTF_8)
            copyToDownloads(this, workWav, "audio/x-wav", "录音/$baseName.wav")
            copyToDownloads(this, textFile, "text/plain", "录音/$baseName.txt")

            RecordingStore.update {
                it.copy(
                    recording = false,
                    finishing = false,
                    partial = "",
                    level = 0f,
                    segments = finalSegments,
                    savedAudioPath = workWav.absolutePath,
                    savedTextPath = textFile.absolutePath,
                    savedAudioName = "$baseName.wav",
                    savedAudioSeconds = ((SystemClock.elapsedRealtime() - startedAt) / 1000L).toInt(),
                )
            }
        } catch (e: Throwable) {
            runCatching { audioRecord?.stop(); audioRecord?.release() }
            audioRecord = null
            runCatching { recognizer?.close() }
            runCatching { model?.close() }
            runCatching { writer?.close() }
            translationExecutor?.let { runCatching { it.shutdownNow() } }
            runCatching { translator?.close() }
            val message = e.message ?: "录音失败"
            RecordingStore.update {
                it.copy(
                    recording = false,
                    finishing = false,
                    partial = "",
                    level = 0f,
                    error = message,
                )
            }
        } finally {
            stopTimer()
            alertHandler.post {
                stopForegroundCompatRemove()
                stopSelf()
            }
            worker = null
            releaseWakeLock()
        }
    }

    private fun stopForegroundCompatRemove() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    private fun copyToDownloads(context: Context, file: File, mime: String, relativePath: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        runCatching {
            val resolver = context.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, file.name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/OpenLawyer/录音")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return
            resolver.openOutputStream(uri)?.use { out ->
                file.inputStream().use { input -> input.copyTo(out) }
            }
            val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
            resolver.update(uri, done, null, null)
        }
    }

    private fun buildTranscript(mode: RecordingMode, source: SpeechLang, segments: List<RecordedSegment>, durationSeconds: Int): String {
        val now = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.CHINA).format(Date())
        val header = buildString {
            appendLine("OpenLawyer 录音文字稿")
            if (mode == RecordingMode.INTERPRET) {
                appendLine("模式：同声传译（${source.label} → ${source.other.label}）")
            } else {
                appendLine("模式：熄屏录音")
            }
            appendLine("时间：$now")
            appendLine("时长：${String.format(Locale.US, "%02d:%02d", durationSeconds / 60, durationSeconds % 60)}")
            appendLine()
        }
        val body = if (mode == RecordingMode.INTERPRET) {
            segments.joinToString("\n\n") { seg ->
                if (!seg.translation.isNullOrBlank()) {
                    "原文：${seg.text}\n译文：${seg.translation}"
                } else {
                    "原文：${seg.text}"
                }
            }
        } else {
            segments.joinToString("\n") { it.text }
        }
        return header + body + "\n"
    }
}
