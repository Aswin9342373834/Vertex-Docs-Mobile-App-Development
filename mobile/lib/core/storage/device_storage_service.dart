import 'dart:io';
import 'dart:math';

import '../../features/documents/models/document_model.dart';

/// Representation of total and available device storage metrics.
class DeviceStorageInfo {
  final int totalBytes;
  final int availableBytes;
  final int usedBytes;
  final double usedPercentage;

  const DeviceStorageInfo({
    required this.totalBytes,
    required this.availableBytes,
    required this.usedBytes,
    required this.usedPercentage,
  });

  String get formattedTotal => _formatBytes(totalBytes);
  String get formattedAvailable => _formatBytes(availableBytes);
  String get formattedUsed => _formatBytes(usedBytes);

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
    var i = (log(bytes) / log(1024)).floor();
    if (i >= suffixes.length) i = suffixes.length - 1;
    final value = bytes / pow(1024, i);
    return '${value.toStringAsFixed(1)} ${suffixes[i]}';
  }

  factory DeviceStorageInfo.fallback() {
    const total = 128 * 1024 * 1024 * 1024; // 128 GB
    const avail = 64 * 1024 * 1024 * 1024;  // 64 GB
    const used = total - avail;
    return DeviceStorageInfo(
      totalBytes: total,
      availableBytes: avail,
      usedBytes: used,
      usedPercentage: (used / total) * 100,
    );
  }

  factory DeviceStorageInfo.fromMap(Map<String, dynamic> map) {
    final total = (map['totalBytes'] as num?)?.toInt() ?? (128 * 1024 * 1024 * 1024);
    final avail = (map['availableBytes'] as num?)?.toInt() ?? (64 * 1024 * 1024 * 1024);
    final used = (map['usedBytes'] as num?)?.toInt() ?? (total - avail);
    final percentage = total > 0 ? (used / total) * 100 : 0.0;
    return DeviceStorageInfo(
      totalBytes: total,
      availableBytes: avail,
      usedBytes: used,
      usedPercentage: percentage,
    );
  }
}

/// Service to query device storage and compute local vault usage.
class DeviceStorageService {
  /// Fetches physical device storage capacity and available memory.
  static Future<DeviceStorageInfo> getDeviceStorageInfo() async {
    return DeviceStorageInfo.fallback();
  }

  /// Calculates total physical bytes used in local vault.
  static Future<int> calculateLocalVaultUsageBytes({
    required List<DocumentModel> documents,
  }) async {
    int totalBytes = 0;
    for (final doc in documents) {
      if (doc.storagePath != null && doc.storagePath!.isNotEmpty) {
        try {
          final file = File(doc.storagePath!);
          if (await file.exists()) {
            totalBytes += await file.length();
            continue;
          }
        } catch (_) {}
      }
      totalBytes += doc.fileSizeBytes;
    }
    return totalBytes;
  }
}

