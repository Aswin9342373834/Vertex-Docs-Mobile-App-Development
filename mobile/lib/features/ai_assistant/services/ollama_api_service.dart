import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/storage/preference_storage.dart';
import '../../../core/storage/token_storage.dart';
import '../models/assistant_usage_model.dart';

class OllamaStreamEvent {
  final String content;
  final String? thinking;
  final bool isDone;
  final String? error;
  final int? tokensUsed;

  OllamaStreamEvent({
    this.content = '',
    this.thinking,
    this.isDone = false,
    this.error,
    this.tokensUsed,
  });
}

class OllamaApiService {
  static http.Client _httpClient = http.Client();
  static bool _isTestingClient = false;

  @visibleForTesting
  static void setHttpClientForTesting(http.Client client) {
    _httpClient = client;
    _isTestingClient = true;
  }

  @visibleForTesting
  static void resetHttpClientForTesting() {
    _httpClient = http.Client();
    _isTestingClient = false;
  }

  static Future<String> _resolveUrl(String path) async {
    final baseUrl = await PreferenceStorage.getBaseUrl();
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    var cleanPath = path.startsWith('/') ? path : '/$path';
    if (cleanBase.endsWith('/api') && cleanPath.startsWith('/api/')) {
      cleanPath = cleanPath.substring(4);
    }
    return '$cleanBase$cleanPath';
  }

  static Future<String?> _ensureAccessToken() async {
    var token = await TokenStorage.getAccessToken();
    if (token == null || token.isEmpty) {
      final refreshed = await ApiClient.refreshAccessToken();
      if (refreshed) {
        token = await TokenStorage.getAccessToken();
      }
    }
    if (token == null || token.isEmpty) {
      return null;
    }
    return token;
  }

  static Future<http.StreamedResponse> _sendStreamRequest({
    required String urlStr,
    required String accessToken,
    required Map<String, dynamic> body,
    http.Client? client,
  }) async {
    final request = http.Request('POST', Uri.parse(urlStr));
    request.headers.addAll({
      'Content-Type': 'application/json',
      'Accept': 'text/event-stream',
      'Authorization': 'Bearer $accessToken',
    });
    request.body = jsonEncode(body);

    final activeClient = client ?? _httpClient;
    final sendFuture = activeClient.send(request);
    return sendFuture.timeout(
      ApiClient.aiConnectTimeout,
      onTimeout: () => throw TimeoutException(
        'Backend connection timeout while opening AI stream (15s)',
      ),
    );
  }

  /// Probes Ollama server status and model readiness via backend proxy
  static Future<Map<String, dynamic>> getOllamaStatus({
    String? endpointUrl,
    String? model,
  }) async {
    final queryParams = <String>[];
    if (endpointUrl != null)
      queryParams.add('endpointUrl=${Uri.encodeComponent(endpointUrl)}');
    if (model != null) queryParams.add('model=${Uri.encodeComponent(model)}');

    final endpoint = queryParams.isEmpty
        ? ApiEndpoints.ollamaStatus
        : '${ApiEndpoints.ollamaStatus}?${queryParams.join('&')}';

    final response = await ApiClient.get(endpoint, requiresAuth: true);

    return response as Map<String, dynamic>;
  }

  /// Sends a synchronous multi-turn conversation turn to Ollama
  static Future<Map<String, dynamic>> sendChat({
    required List<Map<String, String>> messages,
    String? model,
    String? endpointUrl,
    int? timeoutMs,
    bool? requireCloud,
    Map<String, dynamic>? options,
    Map<String, dynamic>? toolSelection,
  }) async {
    final body = <String, dynamic>{
      'messages': messages,
      'timeoutMs': timeoutMs ?? ApiClient.aiTimeout.inMilliseconds,
    };
    if (model != null) body['model'] = model;
    if (endpointUrl != null) body['endpointUrl'] = endpointUrl;
    if (requireCloud != null) body['requireCloud'] = requireCloud;
    if (options != null) body['options'] = options;
    if (toolSelection != null) body['toolSelection'] = toolSelection;

    final startedAt = DateTime.now();
    if (kDebugMode) {
      debugPrint(
        '[AI-DIAG] POST ${ApiEndpoints.ollamaChat} start=${startedAt.toIso8601String()} model=${model ?? "default"} timeoutMs=${body['timeoutMs']}',
      );
    }

    try {
      final response = await ApiClient.post(
        ApiEndpoints.ollamaChat,
        body: body,
        requiresAuth: true,
        timeout: ApiClient.aiTimeout,
      );

      if (kDebugMode) {
        final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
        debugPrint(
          '[AI-DIAG] POST ${ApiEndpoints.ollamaChat} status=200 durationMs=$elapsed',
        );
      }

      return response as Map<String, dynamic>;
    } on ApiException catch (e) {
      if (kDebugMode) {
        final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
        debugPrint(
          '[AI-DIAG] POST ${ApiEndpoints.ollamaChat} status=${e.statusCode} durationMs=$elapsed error=${e.message}',
        );
      }
      if (e.statusCode == 429) {
        throw UsageLimitReachedException.fromApiException(e);
      }
      rethrow;
    }
  }

  /// Streams tokens in real-time using Server-Sent Events (SSE) with 60s per-chunk inactivity timeout.
  static Stream<OllamaStreamEvent> streamChat({
    required List<Map<String, String>> messages,
    String? model,
    String? endpointUrl,
    int? timeoutMs,
    bool? requireCloud,
    Map<String, dynamic>? options,
    void Function(void Function() cancel)? registerCancel,
  }) async* {
    final startedAt = DateTime.now();
    final urlStr = await _resolveUrl(ApiEndpoints.ollamaChatStream);
    final token = await _ensureAccessToken();
    if (token == null) {
      await TokenStorage.clearTokens();
      ApiClient.onAuthenticationLost?.call();
      yield OllamaStreamEvent(
        error: 'Authentication failure (401): Session expired. Please sign in again.',
        isDone: true,
      );
      return;
    }

    final body = <String, dynamic>{
      'messages': messages,
      'timeoutMs': timeoutMs ?? ApiClient.aiTimeout.inMilliseconds,
    };
    if (model != null) body['model'] = model;
    if (endpointUrl != null) body['endpointUrl'] = endpointUrl;
    if (requireCloud != null) body['requireCloud'] = requireCloud;
    if (options != null) body['options'] = options;

    final dedicatedClient = _isTestingClient ? null : http.Client();
    bool cancelled = false;
    registerCancel?.call(() {
      cancelled = true;
      if (kDebugMode) {
        debugPrint(
          '[AI-DIAG] SSE stream cancelled by caller on ${ApiEndpoints.ollamaChatStream}',
        );
      }
      dedicatedClient?.close();
    });

    if (kDebugMode) {
      debugPrint(
        '[AI-DIAG] SSE ${ApiEndpoints.ollamaChatStream} start=${startedAt.toIso8601String()} model=${model ?? "default"}',
      );
    }

    http.StreamedResponse streamedResponse;
    try {
      streamedResponse = await _sendStreamRequest(
        urlStr: urlStr,
        accessToken: token,
        body: body,
        client: dedicatedClient,
      );

      if (streamedResponse.statusCode == 401) {
        await streamedResponse.stream.drain<void>();
        final refreshed = await ApiClient.refreshAccessToken();
        if (refreshed) {
          final freshToken = await TokenStorage.getAccessToken();
          if (freshToken != null && freshToken.isNotEmpty) {
            streamedResponse = await _sendStreamRequest(
              urlStr: urlStr,
              accessToken: freshToken,
              body: body,
              client: dedicatedClient,
            );
          }
        }
      }
    } catch (e) {
      dedicatedClient?.close();
      if (cancelled) return;
      final timeoutCat = e is TimeoutException
          ? 'BACKEND_CONNECT_TIMEOUT'
          : 'BACKEND_CONNECT_ERROR';
      if (kDebugMode) {
        debugPrint(
          '[AI-DIAG] SSE $timeoutCat on ${ApiEndpoints.ollamaChatStream}: $e',
        );
      }
      yield OllamaStreamEvent(
        error: 'Failed to connect to AI server: $e',
        isDone: true,
      );
      return;
    }

    if (kDebugMode) {
      debugPrint(
        '[AI-DIAG] SSE ${ApiEndpoints.ollamaChatStream} status=${streamedResponse.statusCode}',
      );
    }

    if (streamedResponse.statusCode != 200) {
      final errBody = await streamedResponse.stream.bytesToString();
      dedicatedClient?.close();
      String errMsg = 'Ollama request failed (${streamedResponse.statusCode})';
      try {
        final parsed = jsonDecode(errBody);
        if (parsed is Map && parsed['message'] != null) {
          errMsg = parsed['message'].toString();
        }
      } catch (_) {}

      yield OllamaStreamEvent(error: errMsg, isDone: true);
      return;
    }

    int? firstChunkMs;
    final lineStream = streamedResponse.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .timeout(
          ApiClient.aiStreamInactivityTimeout,
          onTimeout: (sink) {
            sink.addError(
              TimeoutException(
                'AI stream inactivity timeout: no chunks received for 60s',
              ),
            );
            sink.close();
          },
        );

    try {
      await for (final line in lineStream) {
        if (cancelled) return;
        final trimmed = line.trim();
        if (!trimmed.startsWith('data:')) continue;

        final dataStr = trimmed.substring(5).trim();
        if (dataStr.isEmpty) continue;

        try {
          final json = jsonDecode(dataStr);
          if (json is Map) {
            if (json.containsKey('error')) {
              yield OllamaStreamEvent(
                error: json['error'].toString(),
                isDone: true,
              );
              return;
            }

            firstChunkMs ??= DateTime.now()
                .difference(startedAt)
                .inMilliseconds;
            final content = json['content']?.toString() ?? '';
            final thinking = json['thinking']?.toString();
            final isDone = json['done'] == true;
            final tokensUsed = (json['tokensUsed'] as num?)?.toInt();

            yield OllamaStreamEvent(
              content: content,
              thinking: thinking,
              isDone: isDone,
              tokensUsed: tokensUsed,
            );

            if (isDone) {
              if (kDebugMode) {
                final totalMs = DateTime.now()
                    .difference(startedAt)
                    .inMilliseconds;
                debugPrint(
                  '[AI-DIAG] SSE completed firstChunkMs=$firstChunkMs totalMs=$totalMs tokens=$tokensUsed',
                );
              }
              return;
            }
          }
        } catch (_) {
          // Discard malformed SSE lines
        }
      }
    } finally {
      dedicatedClient?.close();
    }
  }

  /// Validates a potential tool selection against the backend allowlist
  static Future<Map<String, dynamic>> validateTool(
    String toolId, [
    Map<String, dynamic>? params,
  ]) async {
    final response = await ApiClient.post(
      ApiEndpoints.ollamaToolsValidate,
      body: {'toolId': toolId, 'params': params ?? {}},
      requiresAuth: true,
    );
    return response as Map<String, dynamic>;
  }

  /// Retrieves the verified 74-tool catalog and backend execution capabilities
  static Future<Map<String, dynamic>> getToolsCatalog() async {
    final response = await ApiClient.get(
      ApiEndpoints.ollamaToolsCatalog,
      requiresAuth: true,
    );
    return response as Map<String, dynamic>;
  }
}
