import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';

class AnnouncementsScreen extends ConsumerWidget {
  const AnnouncementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(campusProvider).announcements;
    return Scaffold(
      appBar: AppBar(title: const Text('Announcements')),
      body: list.isEmpty
          ? const EmptyState(
              icon: Icons.campaign_outlined,
              title: 'No announcements',
              message: 'Campus news from the admin office will appear here.',
            )
          : RefreshIndicator(
              onRefresh: ref.read(campusDataProvider.notifier).refresh,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) => AnnouncementCard(announcement: list[i]),
              ),
            ),
    );
  }
}

class AnnouncementCard extends StatelessWidget {
  final Announcement announcement;
  final VoidCallback? onTap;
  final bool compact;
  const AnnouncementCard({super.key, required this.announcement, this.onTap, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.campaign_rounded, color: AppTheme.accentDeep),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(announcement.title,
                              maxLines: compact ? 1 : 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 8),
                        Text(timeAgo(announcement.createdAt),
                            style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
                      ],
                    ),
                    if (announcement.body.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(announcement.body,
                          maxLines: compact ? 2 : null,
                          overflow: compact ? TextOverflow.ellipsis : null,
                          style: const TextStyle(fontSize: 14, color: AppTheme.muted, height: 1.35)),
                    ],
                  ],
                ),
              ),
              if (onTap != null) const Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
            ],
          ),
        ),
      ),
    );
  }
}

