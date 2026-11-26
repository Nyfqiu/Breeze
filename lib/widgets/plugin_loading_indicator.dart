import 'package:material_ui/material_ui.dart';
import 'package:zephyr/plugin/bridge/recommend_bridge.dart';

/// 插件加载指示器：在原生转圈正下方淡显插件上报的实时进度小字（无需用户点击确认）。
class PluginLoadingIndicator extends StatelessWidget {
  const PluginLoadingIndicator({
    super.key,
    required this.pluginId,
  });

  final String pluginId;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ValueListenableBuilder<Map<String, String>>(
        valueListenable: pluginLoadingHintNotifier,
        builder: (context, hints, _) {
          final hint = (hints[pluginId.trim()] ?? '').trim();
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              if (hint.isNotEmpty) ...[
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Text(
                      hint,
                      key: ValueKey<String>(hint),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
