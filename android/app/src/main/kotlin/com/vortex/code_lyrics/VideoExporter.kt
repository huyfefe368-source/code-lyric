package com.vortex.code_lyrics

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer

/**
 * Encoder native cho Android: nhận frame raw RGBA từ Dart, encode H.264
 * bằng MediaCodec (input NV12, pts theo frame), buffer sample rồi
 * mux cùng audio gốc bằng MediaMuxer. Gửi raw thay vì PNG để bỏ chi
 * phí nén/giải nén từng frame.
 */
class VideoExporter {
    private var codec: MediaCodec? = null
    private var width = 720
    private var height = 1280
    private var fps = 30
    private var bitrate = 6_000_000
    private var audioPath = ""
    private var outputPath = ""
    private var frameIndex = 0L
    private val videoSamples = mutableListOf<Pair<ByteArray, MediaCodec.BufferInfo>>()
    private var videoFormat: MediaFormat? = null

    companion object {
        fun register(flutterEngine: FlutterEngine) {
            val exporter = VideoExporter()
            MethodChannel(
                flutterEngine.dartExecutor.binaryMessenger,
                "com.vortex.code_lyrics/export"
            ).setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "startExport" -> {
                            exporter.start(
                                width = call.argument<Int>("width") ?: 720,
                                height = call.argument<Int>("height") ?: 1280,
                                fps = call.argument<Int>("fps") ?: 30,
                                bitrate = call.argument<Int>("bitrate") ?: 6_000_000,
                                audioPath = call.argument<String>("audioPath") ?: "",
                                outputPath = call.argument<String>("outputPath") ?: ""
                            )
                            result.success(true)
                        }
                        "sendFrame" -> {
                            val rgba = call.argument<ByteArray>("rgba")
                                ?: throw IllegalArgumentException("Thiếu frame RGBA")
                            exporter.appendFrame(rgba)
                            result.success(true)
                        }
                        "finishExport" -> result.success(exporter.finish())
                        "cancelExport" -> {
                            exporter.cancel()
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("EXPORT_ERROR", e.message, null)
                }
            }
        }
    }

    private fun start(width: Int, height: Int, fps: Int, bitrate: Int, audioPath: String, outputPath: String) {
        this.width = width
        this.height = height
        this.fps = fps
        this.bitrate = bitrate
        this.audioPath = audioPath
        this.outputPath = outputPath
        this.frameIndex = 0
        videoSamples.clear()
        videoFormat = null

        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            setInteger(MediaFormat.KEY_BIT_RATE, bitrate)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 2)
            setInteger(
                MediaFormat.KEY_COLOR_FORMAT,
                MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible
            )
        }
        codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC).apply {
            configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            start()
        }
    }

    private fun appendFrame(rgba: ByteArray) {
        val codec = codec ?: throw IllegalStateException("Chưa startExport")
        if (rgba.size < width * height * 4) {
            throw IllegalArgumentException("Frame RGBA thiếu dữ liệu")
        }
        val nv12 = rgbaToNv12(rgba, width, height)

        val inputIndex = codec.dequeueInputBuffer(10_000)
        if (inputIndex < 0) throw IllegalStateException("Encoder không có input buffer")
        val inputBuffer = codec.getInputBuffer(inputIndex)
            ?: throw IllegalStateException("Input buffer null")
        inputBuffer.clear()
        inputBuffer.put(nv12)
        val ptsUs = frameIndex * 1_000_000L / fps
        codec.queueInputBuffer(inputIndex, 0, nv12.size, ptsUs, 0)
        frameIndex++
        drainEncoder(endOfStream = false)
    }

    private fun drainEncoder(endOfStream: Boolean) {
        val codec = codec ?: return
        if (endOfStream) {
            val inputIndex = codec.dequeueInputBuffer(10_000)
            if (inputIndex >= 0) {
                codec.queueInputBuffer(
                    inputIndex, 0, 0,
                    frameIndex * 1_000_000L / fps,
                    MediaCodec.BUFFER_FLAG_END_OF_STREAM
                )
            }
        }
        val info = MediaCodec.BufferInfo()
        while (true) {
            val outIndex = codec.dequeueOutputBuffer(info, 10_000)
            when {
                outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    videoFormat = codec.outputFormat
                }
                outIndex >= 0 -> {
                    val buffer = codec.getOutputBuffer(outIndex)
                    if (buffer != null && info.size > 0) {
                        val copy = ByteArray(info.size)
                        buffer.position(info.offset)
                        buffer.limit(info.offset + info.size)
                        buffer.get(copy)
                        val infoCopy = MediaCodec.BufferInfo().apply {
                            set(0, copy.size, info.presentationTimeUs, info.flags)
                        }
                        videoSamples.add(copy to infoCopy)
                    }
                    codec.releaseOutputBuffer(outIndex, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
                else -> return
            }
        }
    }

    private fun finish(): String {
        val codec = codec ?: throw IllegalStateException("Chưa startExport")
        drainEncoder(endOfStream = true)
        codec.stop()
        codec.release()
        this.codec = null
        val vFormat = videoFormat
            ?: MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height)

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        if (outFile.exists()) outFile.delete()
        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val videoTrack = muxer.addTrack(vFormat)

        var audioTrack = -1
        var extractor: MediaExtractor? = null
        var audioSamples = listOf<Pair<ByteArray, MediaCodec.BufferInfo>>()
        try {
            extractor = MediaExtractor()
            extractor.setDataSource(audioPath)
            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    extractor.selectTrack(i)
                    audioTrack = muxer.addTrack(fmt)
                    audioSamples = readAudioSamples(extractor)
                    break
                }
            }
        } catch (_: Exception) {
            // Không đọc được audio thì xuất video không tiếng.
            audioTrack = -1
        } finally {
            extractor?.release()
        }

        muxer.start()
        // Ghi xen kẽ theo pts để file phát đúng trên mọi player.
        val merged = mutableListOf<Triple<Int, ByteArray, MediaCodec.BufferInfo>>()
        for ((data, info) in videoSamples) merged.add(Triple(videoTrack, data, info))
        if (audioTrack >= 0) {
            for ((data, info) in audioSamples) merged.add(Triple(audioTrack, data, info))
        }
        merged.sortBy { it.third.presentationTimeUs }
        for ((track, data, info) in merged) {
            muxer.writeSampleData(track, ByteBuffer.wrap(data), info)
        }
        muxer.stop()
        muxer.release()
        videoSamples.clear()
        return outputPath
    }

    private fun readAudioSamples(extractor: MediaExtractor): List<Pair<ByteArray, MediaCodec.BufferInfo>> {
        val samples = mutableListOf<Pair<ByteArray, MediaCodec.BufferInfo>>()
        val buffer = ByteBuffer.allocate(1024 * 1024)
        while (true) {
            val size = extractor.readSampleData(buffer, 0)
            if (size < 0) break
            val data = ByteArray(size)
            buffer.position(0)
            buffer.get(data)
            val info = MediaCodec.BufferInfo().apply {
                set(0, size, extractor.sampleTime, extractor.sampleFlags)
            }
            samples.add(data to info)
            extractor.advance()
        }
        return samples
    }

    private fun cancel() {
        try {
            codec?.stop()
            codec?.release()
        } catch (_: Exception) {
        }
        codec = null
        videoSamples.clear()
    }

    /** Chuyển raw RGBA thành NV12 (YUV420 semi-planar). */
    private fun rgbaToNv12(rgba: ByteArray, w: Int, h: Int): ByteArray {
        val ySize = w * h
        val out = ByteArray(ySize + ySize / 2)
        var yIndex = 0
        var uvIndex = ySize
        for (j in 0 until h) {
            for (i in 0 until w) {
                val o = (j * w + i) * 4
                val r = rgba[o].toInt() and 0xFF
                val g = rgba[o + 1].toInt() and 0xFF
                val b = rgba[o + 2].toInt() and 0xFF
                val y = ((66 * r + 129 * g + 25 * b + 128) shr 8) + 16
                out[yIndex++] = y.coerceIn(0, 255).toByte()
                if (j % 2 == 0 && i % 2 == 0) {
                    val u = ((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128
                    val v = ((112 * r - 94 * g - 18 * b + 128) shr 8) + 128
                    out[uvIndex++] = u.coerceIn(0, 255).toByte()
                    out[uvIndex++] = v.coerceIn(0, 255).toByte()
                }
            }
        }
        return out
    }
}
