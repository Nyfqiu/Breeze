import 'package:material_ui/material_ui.dart';
import 'package:zephyr/type/enum.dart';
import 'package:zephyr/type/pipe.dart';
import 'package:zephyr/util/context/context_extensions.dart';
import 'package:zephyr/util/json/json_value.dart';
import 'package:zephyr/util/text/chinese_convert.dart';
import 'package:zephyr/widgets/comic_simplify_entry/cover.dart';
import 'package:zephyr/widgets/section_header.dart';

/// 推荐页全局已隐藏 / 已标记已看的作品键集合（跨 Tab 即时同步折叠隐藏）。
final ValueNotifier<Set<String>> dismissedRecommendKeysNotifier =
    ValueNotifier<Set<String>>(const <String>{});

void markRecommendKeyDismissed(String key) {
  final clean = key.trim();
  if (clean.isEmpty) return;
  final current = dismissedRecommendKeysNotifier.value;
  if (current.contains(clean)) return;
  dismissedRecommendKeysNotifier.value = <String>{...current, clean};
}

void clearSessionDismissedRecommendKeys() {
  if (dismissedRecommendKeysNotifier.value.isNotEmpty) {
    dismissedRecommendKeysNotifier.value = const <String>{};
  }
}

bool _isActionableMap(Map<String, dynamic> action) {
  final type = action['type']?.toString().trim() ?? '';
  return type.isNotEmpty && type != 'none';
}

String _firstNonEmpty(Map<String, dynamic> map, List<String> keys) {
  for (final k in keys) {
    final val = map[k]?.toString().trim() ?? '';
    if (val.isNotEmpty) return val;
  }
  return '';
}

List<String> _stringList(dynamic raw, {int max = 4}) {
  final list = asJsonList(raw);
  final out = <String>[];
  for (final item in list) {
    final text = item?.toString().trim() ?? '';
    if (text.isNotEmpty && !out.contains(text)) {
      out.add(text);
      if (out.length >= max) break;
    }
  }
  return out;
}

class _RecommendCover extends StatelessWidget {
  const _RecommendCover({
    required this.item,
    required this.width,
    required this.height,
    this.borderRadius = 12,
  });

  final Map<String, dynamic> item;
  final double width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.theme.colorScheme;
    final coverUrl = _firstNonEmpty(item, const ['coverUrl', 'url']);
    final coverPath = _firstNonEmpty(item, const ['coverPath', 'path']);
    final comicId = _firstNonEmpty(item, const ['comicId', 'id']);
    final source = _firstNonEmpty(item, const ['source']);
    final ratingText = _firstNonEmpty(item, const ['ratingText']);
    final externalCover = item['externalCover'] == true;

    final useNetworkImage =
        externalCover ||
        (coverUrl.startsWith('http') &&
            (source.isEmpty ||
                source.startsWith('bgm:') ||
                source.startsWith('anilist:')));

    Widget imageChild;
    if (useNetworkImage && coverUrl.isNotEmpty) {
      imageChild = Image.network(
        coverUrl,
        width: width,
        height: height,
        fit: BoxFit.cover,
        headers: const <String, String>{
          'User-Agent': 'breeze-recommend/0.6 (https://github.com/Nyfqiu/Breeze)',
        },
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) {
            return child;
          }
          return _CoverPlaceholder(
            width: width,
            height: height,
            colorScheme: colorScheme,
            loading: true,
          );
        },
        errorBuilder: (context, _, _) => _CoverPlaceholder(
          width: width,
          height: height,
          colorScheme: colorScheme,
          loading: false,
        ),
      );
    } else if (source.isNotEmpty && (coverUrl.isNotEmpty || coverPath.isNotEmpty)) {
      imageChild = CoverWidget(
        fileServer: coverUrl,
        path: coverPath,
        id: comicId.isNotEmpty ? comicId : coverUrl,
        pictureType: PictureType.cover,
        from: source,
        roundedCorner: false,
        width: width,
        height: height,
      );
    } else {
      imageChild = _CoverPlaceholder(
        width: width,
        height: height,
        colorScheme: colorScheme,
        loading: false,
      );
    }

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius),
            child: Container(
              color: colorScheme.surfaceContainerHighest,
              child: imageChild,
            ),
          ),
          if (ratingText.isNotEmpty)
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  ratingText.let(convertChineseForDisplay),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder({
    required this.width,
    required this.height,
    required this.colorScheme,
    required this.loading,
  });

  final double width;
  final double height;
  final ColorScheme colorScheme;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      color: colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        loading ? Icons.auto_stories_outlined : Icons.menu_book_outlined,
        size: 26,
        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    required this.text,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String text;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text.let(convertChineseForDisplay),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: foregroundColor,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          height: 1.15,
        ),
      ),
    );
  }
}

/// 顶部极简口味/状态横幅（支持快捷「换一批」胶囊）。
class RecommendBannerWidget extends StatelessWidget {
  const RecommendBannerWidget({
    super.key,
    required this.data,
    required this.onAction,
  });

  final Map<String, dynamic> data;
  final Future<void> Function(Map<String, dynamic> action) onAction;

  @override
  Widget build(BuildContext context) {
    final text = _firstNonEmpty(data, const ['text', 'title']);
    if (text.isEmpty) {
      return const SizedBox.shrink();
    }
    final subtext = _firstNonEmpty(data, const ['subtext', 'subtitle']);
    final actionLabel = _firstNonEmpty(data, const ['actionLabel']);
    final action = asJsonMap(data['action']);
    final colorScheme = context.theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.auto_awesome_outlined,
              size: 18,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    text.let(convertChineseForDisplay),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  if (subtext.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtext.let(convertChineseForDisplay),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (actionLabel.isNotEmpty && _isActionableMap(action)) ...[
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => onAction(action),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    actionLabel.let(convertChineseForDisplay),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 杂志风今日主推 Hero 大卡。
class RecommendHeroCardWidget extends StatelessWidget {
  const RecommendHeroCardWidget({
    super.key,
    required this.item,
    required this.onAction,
  });

  final Map<String, dynamic> item;
  final Future<void> Function(Map<String, dynamic> action) onAction;

  @override
  Widget build(BuildContext context) {
    if (item.isEmpty) {
      return const SizedBox.shrink();
    }
    final cardKey = _firstNonEmpty(item, const ['key']);

    return ValueListenableBuilder<Set<String>>(
      valueListenable: dismissedRecommendKeysNotifier,
      builder: (context, dismissed, _) {
        final isDismissed = cardKey.isNotEmpty && dismissed.contains(cardKey);
        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: isDismissed
              ? const SizedBox.shrink()
              : _buildCard(context, cardKey),
        );
      },
    );
  }

  Widget _buildCard(BuildContext context, String cardKey) {
    final colorScheme = context.theme.colorScheme;
    final title = _firstNonEmpty(item, const ['title']);
    final author = _firstNonEmpty(item, const ['author']);
    final sourceBadge = _firstNonEmpty(item, const ['sourceBadge', 'sourceName']);
    final eyebrow = _firstNonEmpty(item, const ['eyebrow']);
    final reason = _firstNonEmpty(item, const ['reason']);
    final ctaLabel = _firstNonEmpty(item, const ['ctaLabel']);
    final direct = item['directReadable'] == true;
    final tags = _stringList(item['tags'], max: 3);
    final action = asJsonMap(item['action']);
    final dismissAction = asJsonMap(item['dismissAction']);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Material(
        color: colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _isActionableMap(action) ? () => onAction(action) : null,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _BadgePill(
                      text: eyebrow.isNotEmpty ? eyebrow : '今日主推',
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                    ),
                    if (sourceBadge.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      _BadgePill(
                        text: sourceBadge,
                        backgroundColor: direct
                            ? colorScheme.primaryContainer
                            : colorScheme.secondaryContainer,
                        foregroundColor: direct
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onSecondaryContainer,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _RecommendCover(
                      item: item,
                      width: 106,
                      height: 148,
                      borderRadius: 12,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title.let(convertChineseForDisplay),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          if (author.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              author.let(convertChineseForDisplay),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          if (tags.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: tags
                                  .map(
                                    (tag) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colorScheme
                                            .surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        tag.let(convertChineseForDisplay),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                          if (reason.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.only(left: 8),
                              decoration: BoxDecoration(
                                border: Border(
                                  left: BorderSide(
                                    color: colorScheme.primary,
                                    width: 3,
                                  ),
                                ),
                              ),
                              child: Text(
                                reason.let(convertChineseForDisplay),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.35,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (_isActionableMap(dismissAction)) ...[
                      _MiniGhostButton(
                        icon: Icons.check_circle_outline,
                        label: '已看',
                        onTap: () {
                          markRecommendKeyDismissed(cardKey);
                          onAction(dismissAction);
                        },
                      ),
                      const SizedBox(width: 8),
                      _MiniGhostButton(
                        icon: Icons.close,
                        label: '换掉',
                        onTap: () {
                          markRecommendKeyDismissed(cardKey);
                          onAction(dismissAction);
                        },
                      ),
                    ],
                    const Spacer(),
                    if (_isActionableMap(action))
                      FilledButton.tonalIcon(
                        onPressed: () => onAction(action),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                        ),
                        icon: Icon(
                          direct ? Icons.menu_book_outlined : Icons.search,
                          size: 16,
                        ),
                        label: Text(
                          (ctaLabel.isNotEmpty
                                  ? ctaLabel
                                  : (direct ? '立即阅读' : '搜源阅读'))
                              .let(convertChineseForDisplay),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 精致横向专题书架：封面干净不糊字，下方两行清晰标题 + 来源与评分徽章。
class RecommendShelfWidget extends StatelessWidget {
  const RecommendShelfWidget({
    super.key,
    required this.section,
    required this.onAction,
  });

  final Map<String, dynamic> section;
  final Future<void> Function(Map<String, dynamic> action) onAction;

  @override
  Widget build(BuildContext context) {
    final title = _firstNonEmpty(section, const ['title']);
    final subtitle = _firstNonEmpty(section, const ['subtitle']);
    final headerAction = asJsonMap(section['action']);
    final rawItems = asJsonList(section['items'])
        .map((e) => asJsonMap(e))
        .where((e) => e.isNotEmpty)
        .toList();
    if (rawItems.isEmpty) {
      return const SizedBox.shrink();
    }

    return ValueListenableBuilder<Set<String>>(
      valueListenable: dismissedRecommendKeysNotifier,
      builder: (context, dismissed, _) {
        final items = rawItems.where((item) {
          final k = _firstNonEmpty(item, const ['key']);
          return k.isEmpty || !dismissed.contains(k);
        }).toList();
        if (items.isEmpty) {
          return const SizedBox.shrink();
        }
        final colorScheme = context.theme.colorScheme;
        return Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title.isNotEmpty)
                SectionHeader(
                  title: title.let(convertChineseForDisplay),
                  subtitle: subtitle.let(convertChineseForDisplay),
                  margin: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                  onTap: _isActionableMap(headerAction)
                      ? () => onAction(headerAction)
                      : null,
                ),
              SizedBox(
                height: 224,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 11),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final itemTitle = _firstNonEmpty(item, const ['title']);
                    final sourceName = _firstNonEmpty(item, const ['sourceName']);
                    final tags = _stringList(item['tags'], max: 1);
                    final caption = [
                      if (sourceName.isNotEmpty) sourceName,
                      if (tags.isNotEmpty) tags.first,
                    ].join(' · ');
                    final itemAction = asJsonMap(item['action']);

                    return SizedBox(
                      width: 120,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _isActionableMap(itemAction)
                            ? () => onAction(itemAction)
                            : null,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _RecommendCover(
                              item: item,
                              width: 120,
                              height: 160,
                              borderRadius: 11,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              itemTitle.let(convertChineseForDisplay),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                height: 1.22,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            if (caption.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                caption.let(convertChineseForDisplay),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 杂志风竖向图文信息流（评分/标签/推荐理由/一键已看/不喜欢）。
class RecommendFeedWidget extends StatelessWidget {
  const RecommendFeedWidget({
    super.key,
    required this.section,
    required this.onAction,
  });

  final Map<String, dynamic> section;
  final Future<void> Function(Map<String, dynamic> action) onAction;

  @override
  Widget build(BuildContext context) {
    final title = _firstNonEmpty(section, const ['title']);
    final subtitle = _firstNonEmpty(section, const ['subtitle']);
    final headerAction = asJsonMap(section['action']);
    final rawItems = asJsonList(section['items'])
        .map((e) => asJsonMap(e))
        .where((e) => e.isNotEmpty)
        .toList();
    if (rawItems.isEmpty) {
      return const SizedBox.shrink();
    }

    return ValueListenableBuilder<Set<String>>(
      valueListenable: dismissedRecommendKeysNotifier,
      builder: (context, dismissed, _) {
        final visibleItems = rawItems.where((item) {
          final k = _firstNonEmpty(item, const ['key']);
          return k.isEmpty || !dismissed.contains(k);
        }).toList();
        if (visibleItems.isEmpty) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title.isNotEmpty)
              SectionHeader(
                title: title.let(convertChineseForDisplay),
                subtitle: subtitle.let(convertChineseForDisplay),
                margin: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                onTap: _isActionableMap(headerAction)
                    ? () => onAction(headerAction)
                    : null,
              ),
            for (final item in rawItems)
              _EditorialFeedCard(
                item: item,
                dismissed: dismissed.contains(_firstNonEmpty(item, const ['key'])),
                onAction: onAction,
              ),
          ],
        );
      },
    );
  }
}

class _EditorialFeedCard extends StatelessWidget {
  const _EditorialFeedCard({
    required this.item,
    required this.dismissed,
    required this.onAction,
  });

  final Map<String, dynamic> item;
  final bool dismissed;
  final Future<void> Function(Map<String, dynamic> action) onAction;

  @override
  Widget build(BuildContext context) {
    final cardKey = _firstNonEmpty(item, const ['key']);
    final colorScheme = context.theme.colorScheme;
    final title = _firstNonEmpty(item, const ['title']);
    final author = _firstNonEmpty(item, const ['author']);
    final sourceBadge = _firstNonEmpty(item, const ['sourceBadge', 'sourceName']);
    final reason = _firstNonEmpty(item, const ['reason']);
    final ctaLabel = _firstNonEmpty(item, const ['ctaLabel']);
    final direct = item['directReadable'] == true;
    final tags = _stringList(item['tags'], max: 3);
    final action = asJsonMap(item['action']);
    final dismissAction = asJsonMap(item['dismissAction']);

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: dismissed
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Material(
                color: colorScheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.42),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _isActionableMap(action)
                      ? () => onAction(action)
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _RecommendCover(
                          item: item,
                          width: 88,
                          height: 124,
                          borderRadius: 10,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      title.let(convertChineseForDisplay),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        height: 1.25,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  if (sourceBadge.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    _BadgePill(
                                      text: sourceBadge,
                                      backgroundColor: direct
                                          ? colorScheme.primaryContainer
                                          : colorScheme.secondaryContainer,
                                      foregroundColor: direct
                                          ? colorScheme.onPrimaryContainer
                                          : colorScheme.onSecondaryContainer,
                                    ),
                                  ],
                                ],
                              ),
                              if (author.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  author.let(convertChineseForDisplay),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              if (tags.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 5,
                                  runSpacing: 4,
                                  children: tags
                                      .map(
                                        (tag) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6.5,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colorScheme
                                                .surfaceContainerHighest,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            tag.let(convertChineseForDisplay),
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                              if (reason.isNotEmpty) ...[
                                const SizedBox(height: 7),
                                Container(
                                  padding: const EdgeInsets.only(left: 7),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      left: BorderSide(
                                        color: colorScheme.primary.withValues(
                                          alpha: 0.85,
                                        ),
                                        width: 2.5,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    reason.let(convertChineseForDisplay),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.32,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  if (_isActionableMap(dismissAction)) ...[
                                    _MiniGhostButton(
                                      icon: Icons.check_circle_outline,
                                      label: '已看',
                                      onTap: () {
                                        markRecommendKeyDismissed(cardKey);
                                        onAction(dismissAction);
                                      },
                                    ),
                                    const SizedBox(width: 6),
                                    _MiniGhostButton(
                                      icon: Icons.close,
                                      label: '不喜欢',
                                      onTap: () {
                                        markRecommendKeyDismissed(cardKey);
                                        onAction(dismissAction);
                                      },
                                    ),
                                  ],
                                  const Spacer(),
                                  if (_isActionableMap(action))
                                    Text(
                                      '${ctaLabel.isNotEmpty ? ctaLabel : (direct ? '直达阅读' : '搜源阅读')} ›'
                                          .let(convertChineseForDisplay),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _MiniGhostButton extends StatelessWidget {
  const _MiniGhostButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: colorScheme.onSurfaceVariant),
            const SizedBox(width: 3),
            Text(
              label.let(convertChineseForDisplay),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
