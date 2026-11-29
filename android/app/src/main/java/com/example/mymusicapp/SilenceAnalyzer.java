package com.example.mymusicapp;

import android.media.AudioFormat;
import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;

/**
 * 오디오 파일 앞·뒤 무음 길이를 측정하는 분석기.
 *
 * 파일 전체가 아닌 처음·끝 일정 구간만 MediaCodec으로 디코딩해 50ms 단위 RMS를 계산하고,
 * 임계값을 넘는 첫·마지막 구간으로 앞 무음과 뒤 무음을 구함.
 * Dart의 SilenceAnalyzer가 tunestash/app 채널로 호출하며 가사 싱크 자동 보정에 사용.
 */
final class SilenceAnalyzer {
    /** RMS 계산 단위(마이크로초). */
    private static final long FRAME_US = 50_000;

    /** 소리로 판정하는 RMS 임계값 (약 -45 dBFS). */
    private static final double LOUD_RMS = 0.0056;

    private SilenceAnalyzer() {}

    /** 측정 결과 (밀리초). */
    static final class Result {
        final long leadingMs;
        final long trailingMs;
        final long durationMs;

        Result(long leadingMs, long trailingMs, long durationMs) {
            this.leadingMs = leadingMs;
            this.trailingMs = trailingMs;
            this.durationMs = durationMs;
        }
    }

    /** 구간 스캔 결과 (마이크로초). 소리가 없으면 -1. */
    private static final class Scan {
        long firstLoudUs = -1;
        long lastLoudEndUs = -1;
    }

    /** path 파일의 앞·뒤 windowMs 구간을 분석해 무음 길이 반환. */
    static Result measure(String path, long windowMs) throws IOException {
        final long windowUs = windowMs * 1000;
        MediaExtractor extractor = new MediaExtractor();
        try {
            extractor.setDataSource(path);
            int track = -1;
            MediaFormat format = null;
            for (int i = 0; i < extractor.getTrackCount(); i++) {
                MediaFormat f = extractor.getTrackFormat(i);
                String mime = f.getString(MediaFormat.KEY_MIME);
                if (mime != null && mime.startsWith("audio/")) {
                    track = i;
                    format = f;
                    break;
                }
            }
            if (track < 0) throw new IOException("No audio track");
            extractor.selectTrack(track);

            if (!format.containsKey(MediaFormat.KEY_DURATION)) {
                throw new IOException("Unknown duration");
            }
            final long durationUs = format.getLong(MediaFormat.KEY_DURATION);

            // 앞 구간
            extractor.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC);
            Scan head = scan(extractor, format, 0, Math.min(windowUs, durationUs));
            long leadingUs = head.firstLoudUs < 0 ? Math.min(windowUs, durationUs) : head.firstLoudUs;

            // 뒤 구간
            long tailStartUs = Math.max(0, durationUs - windowUs);
            extractor.seekTo(tailStartUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC);
            Scan tail = scan(extractor, format, tailStartUs, Long.MAX_VALUE);
            long trailingUs = tail.lastLoudEndUs < 0
                    ? durationUs - tailStartUs
                    : Math.max(0, durationUs - tail.lastLoudEndUs);

            return new Result(leadingUs / 1000, trailingUs / 1000, durationUs / 1000);
        } finally {
            extractor.release();
        }
    }

    /** extractor 현재 위치부터 디코딩하며 [fromUs, toUs] 구간의 소리 위치를 탐색. */
    private static Scan scan(MediaExtractor extractor, MediaFormat format, long fromUs, long toUs)
            throws IOException {
        Scan scan = new Scan();
        String mime = format.getString(MediaFormat.KEY_MIME);
        MediaCodec codec = MediaCodec.createDecoderByType(mime);
        try {
            codec.configure(format, null, null, 0);
            codec.start();

            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            boolean inputDone = false;
            boolean outputDone = false;
            int sampleRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE);
            int channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
            int encoding = AudioFormat.ENCODING_PCM_16BIT;

            // 50ms 프레임 누적값
            double frameSum = 0;
            long frameCount = 0;
            long frameStartUs = -1;

            while (!outputDone) {
                if (!inputDone) {
                    int inIndex = codec.dequeueInputBuffer(10_000);
                    if (inIndex >= 0) {
                        ByteBuffer in = codec.getInputBuffer(inIndex);
                        int size = in == null ? -1 : extractor.readSampleData(in, 0);
                        long pts = extractor.getSampleTime();
                        if (size < 0 || pts > toUs) {
                            codec.queueInputBuffer(inIndex, 0, 0, 0,
                                    MediaCodec.BUFFER_FLAG_END_OF_STREAM);
                            inputDone = true;
                        } else {
                            codec.queueInputBuffer(inIndex, 0, size, pts, 0);
                            extractor.advance();
                        }
                    }
                }

                int outIndex = codec.dequeueOutputBuffer(info, 10_000);
                if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    MediaFormat out = codec.getOutputFormat();
                    sampleRate = out.getInteger(MediaFormat.KEY_SAMPLE_RATE);
                    channels = out.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
                    if (out.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                        encoding = out.getInteger(MediaFormat.KEY_PCM_ENCODING);
                    }
                } else if (outIndex >= 0) {
                    ByteBuffer out = codec.getOutputBuffer(outIndex);
                    if (out != null && info.size > 0) {
                        out.position(info.offset);
                        out.limit(info.offset + info.size);
                        out.order(ByteOrder.nativeOrder());
                        int bytesPerSample = encoding == AudioFormat.ENCODING_PCM_FLOAT ? 4 : 2;
                        int totalSamples = info.size / bytesPerSample;
                        long samplesPerFrame = Math.max(1, sampleRate * channels / 20);
                        for (int i = 0; i < totalSamples; i++) {
                            double v = encoding == AudioFormat.ENCODING_PCM_FLOAT
                                    ? out.getFloat()
                                    : out.getShort() / 32768.0;
                            long t = info.presentationTimeUs
                                    + (long) (i / channels) * 1_000_000L / sampleRate;
                            if (t < fromUs) continue;
                            if (t > toUs) break;
                            if (frameStartUs < 0) frameStartUs = t;
                            frameSum += v * v;
                            frameCount++;
                            if (frameCount >= samplesPerFrame) {
                                double rms = Math.sqrt(frameSum / frameCount);
                                if (rms > LOUD_RMS) {
                                    if (scan.firstLoudUs < 0) scan.firstLoudUs = frameStartUs;
                                    scan.lastLoudEndUs = frameStartUs + FRAME_US;
                                }
                                frameSum = 0;
                                frameCount = 0;
                                frameStartUs = -1;
                            }
                        }
                    }
                    codec.releaseOutputBuffer(outIndex, false);
                    if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        outputDone = true;
                    }
                }
            }
        } finally {
            try {
                codec.stop();
            } catch (IllegalStateException ignored) {
                // 시작 전 실패 시 무시
            }
            codec.release();
        }
        return scan;
    }
}
