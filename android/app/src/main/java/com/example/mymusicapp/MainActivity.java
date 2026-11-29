package com.example.mymusicapp;

import androidx.annotation.NonNull;

import com.ryanheise.audioservice.AudioServiceFragmentActivity;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends AudioServiceFragmentActivity {
    /** Dart의 AppNavigator와 공유하는 채널 이름. */
    private static final String CHANNEL = "tunestash/app";

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        // 루트 화면에서 뒤로가기 시 앱을 종료하지 않고 백그라운드로 이동.
        // 액티비티가 파괴되면 일시정지 상태에서는 엔진·플레이어까지 해제되어 재생 큐가 사라지므로,
        // 음악 앱 관례대로 태스크만 뒤로 보냄.
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
                .setMethodCallHandler((call, result) -> {
                    if ("moveTaskToBack".equals(call.method)) {
                        result.success(moveTaskToBack(true));
                    } else {
                        result.notImplemented();
                    }
                });
    }
}
