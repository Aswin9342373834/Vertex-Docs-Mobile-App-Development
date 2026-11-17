package com.jmvertex.vertexdoxs;

import android.os.Environment;
import android.os.StatFs;
import androidx.annotation.NonNull;
import io.flutter.embedding.android.FlutterFragmentActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import java.io.File;
import java.util.HashMap;
import java.util.Map;

public class MainActivity extends FlutterFragmentActivity {
    private static final String CHANNEL = "com.jmvertex.vertexdoxs/device_storage";

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        try {
            new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
                .setMethodCallHandler((call, result) -> {
                    if ("getDeviceStorage".equals(call.method)) {
                        try {
                            File dataDir = Environment.getDataDirectory();
                            StatFs stat = new StatFs(dataDir.getPath());
                            long totalBytes = stat.getTotalBytes();
                            long availableBytes = stat.getAvailableBytes();
                            long usedBytes = totalBytes - availableBytes;

                            Map<String, Object> data = new HashMap<>();
                            data.put("totalBytes", totalBytes);
                            data.put("availableBytes", availableBytes);
                            data.put("usedBytes", usedBytes);
                            result.success(data);
                        } catch (Exception e) {
                            result.error("STORAGE_ERROR", e.getMessage(), null);
                        }
                    } else {
                        result.notImplemented();
                    }
                });
        } catch (Exception e) {
            e.printStackTrace();
        }
    }
}
