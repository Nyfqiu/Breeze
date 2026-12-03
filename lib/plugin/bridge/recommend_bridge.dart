import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:zephyr/main.dart';
import 'package:zephyr/network/http/plugin/unified_comic_plugin.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/page/comic_info/models/unified_plugin_detail.dart';
import 'package:zephyr/page/search_result/models/unified_plugin_search.dart';
import 'package:zephyr/util/json/json_value.dart';

typedef DartBridgeRegisterFn = void Function(
  String functionName,
  FutureOr<String> Function(String) dartCallback,
);

/// 各插件当前加载转圈下方的轻量进度提示（key = pluginId，空串表示清除）。
final ValueNotifier<Map<String, String>> pluginLoadingHintNotifier =
    ValueNotifier<Map<String, String>>(const <String, String>{});

const int _kRecommendBridgeProtocolVersion = 5;
const int _kDefaultHistoryLimit = 30;
const int _kMaxHistoryLimit = 50;
const int _kMaxBackfillPerRequest = 5;

const Map<String, String> _kCanonicalTagMap = <String, String>{
  '纯爱': '纯爱',
  '純愛': '纯爱',
  '恋爱': '恋爱',
  '戀愛': '恋爱',
  '愛情': '恋爱',
  '爱情': '恋爱',
  '校园': '校园',
  '校園': '校园',
  '韩漫': '韩漫',
  '韓漫': '韩漫',
  '日漫': '日漫',
  '单行本': '单行本',
  '單行本': '单行本',
  '单本': '单行本',
  '單本': '单行本',
  '完结': '完结',
  '完結': '完结',
  '全彩': '全彩',
  '彩漫': '全彩',
  '彩色': '全彩',
  '长篇': '长篇',
  '長篇': '长篇',
  '短篇': '短篇',
  '汉化': '汉化',
  '漢化': '汉化',
  '无修正': '无修正',
  '無修正': '无修正',
  '无码': '无修正',
  '無碼': '无修正',
  '奇幻': '奇幻',
  '幻想': '奇幻',
  '异世界': '异世界',
  '異世界': '异世界',
  '百合': '百合',
  'yuri': '百合',
  '搞笑': '搞笑',
  '喜剧': '搞笑',
  '喜劇': '搞笑',
  '歡樂向': '搞笑',
  '职场': '职场',
  '職場': '职场',
  '悬疑': '悬疑',
  '懸疑': '悬疑',
  '科幻': '科幻',
  '同人': '同人',
  '同人志': '同人',
  '同人誌': '同人',
  '日常': '日常',
  '生活': '日常',
  '治愈': '治愈',
  '治癒': '治愈',
  '后宫': '后宫',
  '後宮': '后宫',
  '青梅竹马': '青梅竹马',
  '青梅竹馬': '青梅竹马',
  '热血': '热血',
  '熱血': '热血',
  '战斗': '战斗',
  '戰鬥': '战斗',
  '冒险': '冒险',
  '冒險': '冒险',
  '动作': '动作',
  '動作': '动作',
};

const Set<String> _kNoiseTags = <String>{
  '禁漫汉化组',
  '禁漫漢化組',
  '汉化组',
  '漢化組',
  '官方',
  '其他',
  '未分类',
  '未分類',
  '无',
  '無',
};

final RegExp _kDigitsOnly = RegExp(r'^\d+$');
final RegExp _kJmIdPattern = RegExp(r'^jm\d+$', caseSensitive: false);

void registerRecommendBridge(DartBridgeRegisterFn register) {
  register('dart.recommend.getCapabilities', (_) async {
    final infos = await database.plugins.listInfos();
    final installed = infos
        .where((info) => !info.isDeleted)
        .map((info) => <String, dynamic>{
              'uuid': info.uuid,
              'name': _extractPluginName(info),
              'version': info.version,
              'enabled': info.isEnabled,
            })
        .toList();

    return jsonEncode(<String, dynamic>{
      'supported': true,
      'protocolVersion': _kRecommendBridgeProtocolVersion,
      'historySummary': true,
      'readHistoryKeys': true,
      'homeRefresh': true,
      'richRecommendUi': true,
      'aggregateSearch': true,
      'silentPluginFunction': true,
      'sourceSearch': true,
      'sourceDetail': true,
      'sourceComments': true,
      'loadingHint': true,
      'installedSources': installed,
    });
  });

  /// 仅返回本地「真正读过章节」的漫画 key 列表（不含未读收藏），
  /// 仅用于本机去重，不会返回书名或标签，也不会外发给外部模型。
  register('dart.recommend.getReadComicKeys', (String rawArgs) async {
    final parsed = _parseBridgeArgs(rawArgs);
    final payload = parsed.payload;
    final requestedSources = asJsonList(payload['sources'])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toSet();

    final activeHistories = await database.histories.listActive();
    final filtered = activeHistories.where((h) {
      if (h.deleted) return false;
      final src = h.source.trim();
      final cid = h.comicId.trim();
      if (src.isEmpty || cid.isEmpty) return false;
      if (requestedSources.isEmpty) return true;
      return requestedSources.contains(src);
    });

    final readComicKeys = filtered
        .map((h) => '${h.source.trim()}:${h.comicId.trim()}')
        .toSet()
        .toList();
    final readComicIds = filtered
        .map((h) => h.comicId.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    return jsonEncode(<String, dynamic>{
      'ok': true,
      'readComicKeys': readComicKeys,
      'readComicIds': readComicIds,
    });
  });

  register('dart.recommend.getHistorySummary', (String rawArgs) async {
    final parsed = _parseBridgeArgs(rawArgs);
    final payload = parsed.payload;

    if (payload['consent'] != true) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'consent_required',
      });
    }

    final singleSource = payload['source']?.toString().trim() ?? '';
    final requestedSources = asJsonList(payload['sources'])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    if (singleSource.isNotEmpty && requestedSources.isEmpty) {
      requestedSources.add(singleSource);
    }

    final limit = _clampInt(
      payload['limit'],
      fallback: _kDefaultHistoryLimit,
      min: 1,
      max: _kMaxHistoryLimit,
    );
    final backfillMissing = payload['backfillMissing'] == true;
    final maxBackfill = _clampInt(
      payload['maxBackfill'],
      fallback: _kMaxBackfillPerRequest,
      min: 0,
      max: _kMaxBackfillPerRequest,
    );

    final activeHistories = await database.histories.listActive();
    final filtered = activeHistories
        .where((h) {
          if (h.deleted) return false;
          final src = h.source.trim();
          if (src.isEmpty) return false;
          if (requestedSources.isEmpty) return true;
          return requestedSources.contains(src);
        })
        .toList()
      ..sort((a, b) => b.lastReadAt.compareTo(a.lastReadAt));

    final readComicKeys = filtered
        .map((h) => '${h.source.trim()}:${h.comicId.trim()}')
        .where((k) => !k.endsWith(':'))
        .toSet()
        .toList();
    final readComicIds = filtered
        .map((h) => h.comicId.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    final sampled = filtered.take(limit).toList();
    final enabledCache = <String, bool>{};

    var taggedCount = 0;
    var backfilledCount = 0;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final buckets = <String, _TagBucket>{};

    for (var idx = 0; idx < sampled.length; idx++) {
      final record = sampled[idx];
      final recSource = record.source.trim();
      var tags = _extractGenreTagsFromMetadataJson(record.metadata);

      if (tags.isEmpty &&
          backfillMissing &&
          backfilledCount < maxBackfill &&
          recSource.isNotEmpty &&
          record.comicId.trim().isNotEmpty) {
        final isEnabled = enabledCache.putIfAbsent(
          recSource,
          () => false,
        );
        final resolvedEnabled = enabledCache.containsKey(recSource) && isEnabled
            ? true
            : await _isPluginEnabled(recSource);
        enabledCache[recSource] = resolvedEnabled;
        if (resolvedEnabled) {
          final backfilled = await _fetchDetailGenreTags(
            source: recSource,
            comicId: record.comicId.trim(),
          );
          if (backfilled.isNotEmpty) {
            tags = backfilled;
            backfilledCount++;
          }
        }
      }

      if (tags.isEmpty) {
        continue;
      }
      taggedCount++;

      final readMs = record.lastReadAt.toUtc().millisecondsSinceEpoch;
      final ageDays = readMs > 0
          ? math.max(0.0, (nowMs - readMs) / 86400000.0)
          : idx * 2.0;
      final recencyWeight = math.max(0.35, math.pow(0.5, ageDays / 14.0).toDouble());
      final seenInWork = <String>{};

      for (final rawTag in tags) {
        final canonical = _normalizeCanonicalTag(rawTag);
        if (canonical.isEmpty || !seenInWork.add(canonical)) {
          continue;
        }
        final bucket = buckets.putIfAbsent(canonical, () => _TagBucket(canonical));
        bucket.count += 1;
        bucket.score += recencyWeight;
        if (readMs > bucket.lastReadMs) {
          bucket.lastReadMs = readMs;
        }
        bucket.originalCounts[rawTag] = (bucket.originalCounts[rawTag] ?? 0) + 1;
      }
    }

    final aggregatedTags = buckets.values.map((bucket) {
      final freqBonus = 1.0 + (math.log(bucket.count) / math.ln2) * 0.45;
      final finalScore = double.parse((bucket.score * freqBonus).toStringAsFixed(3));
      return <String, dynamic>{
        'canonical': bucket.canonical,
        'originalTag': bucket.bestOriginalTag(),
        'score': finalScore,
        'count': bucket.count,
        if (bucket.lastReadMs > 0)
          'lastReadAt': DateTime.fromMillisecondsSinceEpoch(
            bucket.lastReadMs,
            isUtc: true,
          ).toIso8601String(),
      };
    }).toList()
      ..sort((a, b) {
        final scoreCmp = (b['score'] as double).compareTo(a['score'] as double);
        if (scoreCmp != 0) return scoreCmp;
        final countCmp = (b['count'] as int).compareTo(a['count'] as int);
        if (countCmp != 0) return countCmp;
        return (a['canonical'] as String).compareTo(b['canonical'] as String);
      });

    final sampledCount = sampled.length;
    final tagCoverage = sampledCount > 0
        ? double.parse((taggedCount / sampledCount).toStringAsFixed(3))
        : 0.0;

    return jsonEncode(<String, dynamic>{
      'ok': true,
      'source': singleSource,
      'sources': requestedSources.toList(),
      'totalActiveCount': filtered.length,
      'sampledCount': sampledCount,
      'taggedCount': taggedCount,
      'tagCoverage': tagCoverage,
      'backfilledCount': backfilledCount,
      'tags': aggregatedTags,
      'readComicIds': readComicIds,
      'readComicKeys': readComicKeys,
    });
  });

  register('dart.recommend.searchSource', (String rawArgs) async {
    final parsed = _parseBridgeArgs(rawArgs);
    final payload = parsed.payload;

    final targetSource = payload['source']?.toString().trim() ?? '';
    final keyword = payload['keyword']?.toString().trim() ?? '';
    final page = _clampInt(payload['page'], fallback: 1, min: 1, max: 20);
    final sortBy = _clampInt(payload['sortBy'], fallback: 2, min: 1, max: 4);

    if (targetSource.isEmpty) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'source_required',
      });
    }
    if (parsed.callerPluginId.isNotEmpty && parsed.callerPluginId == targetSource) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'self_recursion_blocked',
      });
    }
    if (!await _isPluginEnabled(targetSource)) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'source_not_enabled',
      });
    }

    final extern = Map<String, dynamic>.from(asJsonMap(payload['extern']));
    extern.putIfAbsent('sortBy', () => sortBy);

    try {
      final response = await callUnifiedComicPlugin(
        pluginId: targetSource,
        fnPath: 'searchComic',
        core: <String, dynamic>{
          'keyword': keyword,
          'page': page,
          'isSearchAggregate': false,
        },
        extern: extern,
        suppressNeedLoginEvent: true,
      ).timeout(const Duration(seconds: 4));

      final searchResponse = UnifiedPluginSearchResponse.fromMap(
        response.data,
        source: response.source,
      );
      final items = searchResponse.items
          .map((item) => <String, dynamic>{
                ...item.data,
                'source': targetSource,
              })
          .toList();

      return jsonEncode(<String, dynamic>{
        'ok': true,
        'source': targetSource,
        'items': items,
        'total': searchResponse.paging.total,
        'hasReachedMax': searchResponse.paging.hasReachedMax,
      });
    } catch (e) {
      logger.w('dart.recommend.searchSource failed: $targetSource', error: e);
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'source': targetSource,
        'error': e.toString(),
      });
    }
  });

  register('dart.recommend.getComicDetail', (String rawArgs) async {
    final parsed = _parseBridgeArgs(rawArgs);
    final payload = parsed.payload;

    final targetSource = payload['source']?.toString().trim() ?? '';
    final comicId = payload['comicId']?.toString().trim() ?? '';
    if (targetSource.isEmpty || comicId.isEmpty) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'source_and_comicId_required',
      });
    }
    if (!await _isPluginEnabled(targetSource)) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'error': 'source_not_enabled',
      });
    }

    try {
      final response = await callUnifiedComicPlugin(
        pluginId: targetSource,
        fnPath: 'getComicDetail',
        core: <String, dynamic>{'comicId': comicId},
        extern: const <String, dynamic>{},
        suppressNeedLoginEvent: true,
      ).timeout(const Duration(seconds: 6));
      final detail = UnifiedPluginDetailResponse.fromMap(
        response.data,
        source: response.source,
      );
      final comicInfo = asJsonMap(detail.normal['comicInfo']);
      final metadata = asJsonList(comicInfo['metadata']);
      final tags = _extractGenreTagsFromMetadataList(metadata);
      final authors = _extractNamedGroupValues(metadata, const {'author', '作者'});
      final eps = asJsonList(detail.normal['eps']);

      return jsonEncode(<String, dynamic>{
        'ok': true,
        'source': targetSource,
        'comicId': comicId,
        'title': comicInfo['title']?.toString().trim() ?? '',
        'description': comicInfo['description']?.toString().trim() ?? '',
        'tags': tags,
        'author': authors,
        'chapterCount': eps.length,
        'readable': eps.isNotEmpty,
      });
    } catch (e) {
      logger.d('dart.recommend.getComicDetail failed: $targetSource:$comicId', error: e);
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'source': targetSource,
        'comicId': comicId,
        'error': e.toString(),
      });
    }
  });

  register('dart.recommend.getComicComments', (String rawArgs) async {
    final parsed = _parseBridgeArgs(rawArgs);
    final payload = parsed.payload;

    final targetSource = payload['source']?.toString().trim() ?? '';
    final comicId = payload['comicId']?.toString().trim() ?? '';
    final limit = _clampInt(payload['limit'], fallback: 8, min: 1, max: 20);
    if (targetSource.isEmpty || comicId.isEmpty) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'comments': const <String>[],
      });
    }
    if (!await _isPluginEnabled(targetSource)) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'comments': const <String>[],
      });
    }

    try {
      final response = await callUnifiedComicPlugin(
        pluginId: targetSource,
        fnPath: 'getCommentFeed',
        core: <String, dynamic>{'comicId': comicId, 'page': 1},
        extern: const <String, dynamic>{},
        suppressNeedLoginEvent: true,
      ).timeout(const Duration(seconds: 5));
      final data = asJsonMap(response.data['data']);
      final items = asJsonList(
        data['items'] ?? data['comments'] ?? response.data['items'],
      );
      final comments = <String>[];
      for (final raw in items) {
        final map = asJsonMap(raw);
        final text = (map['content'] ?? map['message'] ?? map['comment'] ?? '')
            .toString()
            .trim();
        if (text.isNotEmpty) {
          comments.add(text);
          if (comments.length >= limit) break;
        }
      }
      return jsonEncode(<String, dynamic>{
        'ok': true,
        'source': targetSource,
        'comicId': comicId,
        'comments': comments,
      });
    } catch (_) {
      return jsonEncode(<String, dynamic>{
        'ok': false,
        'comments': const <String>[],
      });
    }
  });

  register('dart.recommend.setLoadingHint', (String rawArgs) async {
    final parsed = _parseBridgeArgs(rawArgs);
    final caller = parsed.callerPluginId.trim();
    if (caller.isEmpty) {
      return jsonEncode(<String, dynamic>{'ok': false});
    }
    final hint = parsed.payload['hint']?.toString().trim() ?? '';
    final next = Map<String, String>.from(pluginLoadingHintNotifier.value);
    if (hint.isEmpty) {
      next.remove(caller);
    } else {
      next[caller] = hint;
    }
    pluginLoadingHintNotifier.value = next;
    return jsonEncode(<String, dynamic>{'ok': true});
  });
}

class _ParsedBridgeArgs {
  const _ParsedBridgeArgs({
    required this.callerPluginId,
    required this.payload,
  });

  final String callerPluginId;
  final Map<String, dynamic> payload;
}

_ParsedBridgeArgs _parseBridgeArgs(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      final caller = decoded.isNotEmpty ? decoded[0]?.toString().trim() ?? '' : '';
      final dynamic second = decoded.length >= 2 ? decoded[1] : null;
      return _ParsedBridgeArgs(
        callerPluginId: caller,
        payload: _decodePayloadMap(second),
      );
    }
    return _ParsedBridgeArgs(
      callerPluginId: '',
      payload: _decodePayloadMap(decoded),
    );
  } catch (_) {
    return const _ParsedBridgeArgs(
      callerPluginId: '',
      payload: <String, dynamic>{},
    );
  }
}

Map<String, dynamic> _decodePayloadMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  if (value is String && value.trim().isNotEmpty) {
    try {
      final parsed = jsonDecode(value);
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
    } catch (_) {}
  }
  return const <String, dynamic>{};
}

String _extractPluginName(PluginInfo info) {
  final raw = info.getInfoJson.trim();
  if (raw.isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final name = decoded['name']?.toString().trim() ?? '';
        if (name.isNotEmpty) return name;
      }
    } catch (_) {}
  }
  return info.uuid;
}

Future<bool> _isPluginEnabled(String uuid) async {
  final info = await database.plugins.getInfoByUuid(uuid);
  return info != null && !info.isDeleted && info.isEnabled;
}

Future<List<String>> _fetchDetailGenreTags({
  required String source,
  required String comicId,
}) async {
  try {
    final response = await callUnifiedComicPlugin(
      pluginId: source,
      fnPath: 'getComicDetail',
      core: <String, dynamic>{'comicId': comicId},
      extern: const <String, dynamic>{},
      suppressNeedLoginEvent: true,
    );
    final detail = UnifiedPluginDetailResponse.fromMap(
      response.data,
      source: response.source,
    );
    final comicInfo = asJsonMap(detail.normal['comicInfo']);
    return _extractGenreTagsFromMetadataList(asJsonList(comicInfo['metadata']));
  } catch (_) {
    return const <String>[];
  }
}

List<String> _extractGenreTagsFromMetadataJson(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const <String>[];
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is List) {
      return _extractGenreTagsFromMetadataList(decoded);
    }
  } catch (_) {}
  return const <String>[];
}

List<String> _extractGenreTagsFromMetadataList(List<dynamic> list) {
  const genreTypes = <String>{
    'tags',
    'tag',
    'categories',
    'category',
    'genre',
    'genres',
  };
  const genreNames = <String>{'标签', '標籤', '分类', '分類'};

  final out = <String>[];
  final seen = <String>{};

  for (final item in list) {
    final map = asJsonMap(item);
    final type = map['type']?.toString().trim().toLowerCase() ?? '';
    final name = map['name']?.toString().trim() ?? '';
    if (!genreTypes.contains(type) && !genreNames.contains(name)) {
      continue;
    }
    for (final val in asJsonList(map['value'])) {
      final text = _cleanTag(
        val is Map ? (val['name']?.toString() ?? '') : val.toString(),
      );
      if (_isNoiseTag(text)) continue;
      if (seen.add(text)) {
        out.add(text);
      }
    }
  }
  return out;
}

List<String> _extractNamedGroupValues(List<dynamic> list, Set<String> keys) {
  final out = <String>[];
  final seen = <String>{};
  for (final item in list) {
    final map = asJsonMap(item);
    final type = map['type']?.toString().trim().toLowerCase() ?? '';
    final name = map['name']?.toString().trim() ?? '';
    if (!keys.contains(type) && !keys.contains(name)) continue;
    for (final val in asJsonList(map['value'])) {
      final text = _cleanTag(
        val is Map ? (val['name']?.toString() ?? '') : val.toString(),
      );
      if (text.isNotEmpty && seen.add(text)) {
        out.add(text);
      }
    }
  }
  return out;
}

String _cleanTag(String raw) {
  return raw.replaceFirst(RegExp(r'^#+'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool _isNoiseTag(String tag) {
  if (tag.isEmpty || tag.length > 24) return true;
  if (_kDigitsOnly.hasMatch(tag) || _kJmIdPattern.hasMatch(tag)) return true;
  return _kNoiseTags.contains(tag);
}

String _normalizeCanonicalTag(String raw) {
  final cleaned = _cleanTag(raw);
  if (cleaned.isEmpty) return '';
  return _kCanonicalTagMap[cleaned] ??
      _kCanonicalTagMap[cleaned.toLowerCase()] ??
      cleaned;
}

int _clampInt(
  dynamic value, {
  required int fallback,
  required int min,
  required int max,
}) {
  final parsed = value is num
      ? value.toInt()
      : int.tryParse(value?.toString() ?? '');
  if (parsed == null) return fallback;
  return parsed.clamp(min, max);
}

class _TagBucket {
  _TagBucket(this.canonical);

  final String canonical;
  double score = 0;
  int count = 0;
  int lastReadMs = 0;
  final Map<String, int> originalCounts = <String, int>{};

  String bestOriginalTag() {
    var best = canonical;
    var bestCount = -1;
    originalCounts.forEach((tag, cnt) {
      if (cnt > bestCount) {
        bestCount = cnt;
        best = tag;
      }
    });
    return best;
  }
}
