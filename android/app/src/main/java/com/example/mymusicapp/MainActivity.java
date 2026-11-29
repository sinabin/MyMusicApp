package com.example.mymusicapp;

import android.os.Handler;
import android.os.Looper;

import androidx.annotation.NonNull;

import com.ryanheise.audioservice.AudioServiceFragmentActivity;

import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends AudioServiceFragmentActivity {
    /** Dart의 AppNavigator·SilenceAnalyzer와 공유하는 채널 이름. */
    private static final String CHANNEL = "tunestash/app";

    /** 오디오 분석용 백그라운드 스레드 (UI 스레드 차단 방지). */
    private static final ExecutorService ANALYZER = Executors.newSingleThreadExecutor();

    private final Handler mainHandler = new Handler(Looper.getMainLooper());

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
                .setMethodCallHandler((call, result) -> {
                    switch (call.method) {
                        case "moveTaskToBack":
                            // 루트 화면에서 뒤로가기 시 앱을 종료하지 않고 백그라운드로 이동.
                            // 액티비티가 파괴되면 일시정지 상태에서는 엔진·플레이어까지 해제되어
                            // 재생 큐가 사라지므로, 음악 앱 관례대로 태스크만 뒤로 보냄.
                            result.success(moveTaskToBack(true));
                            break;
                        case "measureSilence": {
                            // 가사 싱크 자동 보정용 앞·뒤 무음 측정
                            String path = call.argument("path");
                            Number window = call.argument("windowMs");
                            long windowMs = window == null ? 15_000 : window.longValue();
                            ANALYZER.execute(() -> {
                                try {
                                    SilenceAnalyzer.Result r = SilenceAnalyzer.measure(path, windowMs);
                                    Map<String, Object> map = new HashMap<>();
                                    map.put("leadingMs", r.leadingMs);
                                    map.put("trailingMs", r.trailingMs);
                                    map.put("durationMs", r.durationMs);
                                    mainHandler.post(() -> result.success(map));
                                } catch (Exception e) {
                                    mainHandler.post(() ->
                                            result.error("ANALYZE_FAILED", e.getMessage(), null));
                                }
                            });
                            break;
                        }
                        default:
                            result.notImplemented();
                    }
                });
    }
}
