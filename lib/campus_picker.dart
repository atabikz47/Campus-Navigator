import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'assistant.dart';
import 'campuses.dart';
import 'theme.dart';
import 'widgets.dart';

/// Header chip showing the current campus; tap to switch.
class CampusSwitcher extends ConsumerWidget {
  const CampusSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final campus = ref.watch(currentCampusProvider);
    return Material(
      color: Colors.white.withValues(alpha: 0.12),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => showCampusPicker(context, ref),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.school_rounded, color: AppTheme.accent, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text('COMSATS ${campus.name}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showCampusPicker(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final selected = ref.watch(selectedCampusProvider);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: Text('Choose your campus', style: AppTheme.display(26)),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text('COMSATS University Islamabad campuses',
                      style: TextStyle(color: AppTheme.muted)),
                ),
                for (final c in campuses)
                  ListTile(
                    enabled: c.available,
                    leading: CircleAvatar(
                      backgroundColor: c.available
                          ? AppTheme.primary.withValues(alpha: c.id == selected ? 1 : 0.08)
                          : AppTheme.paper,
                      child: Icon(Icons.school_rounded,
                          color: c.id == selected
                              ? AppTheme.accent
                              : (c.available ? AppTheme.primary : AppTheme.muted)),
                    ),
                    title: Text('COMSATS ${c.name} Campus',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: c.available ? AppTheme.ink : AppTheme.muted,
                        )),
                    subtitle: Text(c.city),
                    trailing: !c.available
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.paper,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppTheme.line),
                            ),
                            child: const Text('Coming soon',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.muted)),
                          )
                        : (c.id == selected
                            ? const Icon(Icons.check_circle_rounded, color: AppTheme.accentDeep)
                            : const Icon(Icons.chevron_right_rounded)),
                    onTap: () {
                      Navigator.pop(ctx);
                      if (c.id == selected) return;
                      ref.read(selectedCampusProvider.notifier).select(c.id);
                      ref.read(assistantProvider.notifier).clear(); // a new campus, a new chat
                      toast(context, 'Switched to COMSATS ${c.name} Campus');
                    },
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
