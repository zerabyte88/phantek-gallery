import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/providers/media_provider.dart';
import '../../../../core/providers/trash_provider.dart';
import '../../../../core/widgets/bouncy_tap.dart';
import '../../../../core/widgets/feedback_pill.dart';

class SelectionSelectAllButton extends StatelessWidget {
  const SelectionSelectAllButton({
    super.key,
    required this.selectedCount,
    required this.totalCount,
    required this.onPressed,
  });

  final int selectedCount;
  final int totalCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final allSelected = totalCount > 0 && selectedCount >= totalCount;
    final partialSelected = selectedCount > 0 && !allSelected;
    final filled = allSelected || partialSelected;

    return BouncyTap(
      scaleDown: 0.88,
      child: IconButton(
        key: const ValueKey('selection_select_all_button'),
        tooltip: context.tr.selectAll,
        onPressed: onPressed,
        icon: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: filled ? cs.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: filled
                  ? cs.primary
                  : cs.onSurface.withValues(alpha: 0.65),
              width: 1.8,
            ),
          ),
          alignment: Alignment.center,
          child: allSelected
              ? Icon(Icons.check_rounded, size: 16, color: cs.onPrimary)
              : partialSelected
                  ? Icon(Icons.remove_rounded, size: 16, color: cs.onPrimary)
                  : null,
        ),
      ),
    );
  }
}

/// Multi-selection bottom action bar (Share | Favorite | Move/Copy | Delete).
class SelectionActionBar extends StatelessWidget {
  const SelectionActionBar({
    super.key,
    required this.enabled,
    this.visible = true,
    this.onShare,
    this.onFavorite,
    this.isAllFavorited = false,
    this.onMoveCopy,
    this.onDelete,
  });

  final bool enabled;
  final bool visible;
  final VoidCallback? onShare;
  final VoidCallback? onFavorite;
  final bool isAllFavorited;
  final VoidCallback? onMoveCopy;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return ClipRect(
      child: AnimatedAlign(
        alignment: Alignment.topCenter,
        heightFactor: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: IgnorePointer(
          ignoring: !visible,
          child: AnimatedSlide(
            offset: visible ? Offset.zero : const Offset(0, 0.35),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: visible ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              child: Container(
                key: const ValueKey('selection_bottom_action_bar'),
                decoration: BoxDecoration(
                  color: cs.surface,
                  border: Border(
                    top: BorderSide(
                      color: cs.outlineVariant
                          .withValues(alpha: isDark ? 0.25 : 0.45),
                      width: 0.8,
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        if (onShare != null)
                          Expanded(
                            child: _SelectionBarButton(
                              key: const ValueKey('selection_bar_share'),
                              icon: Icons.share_outlined,
                              label: context.tr.share,
                              enabled: enabled,
                              onTap: onShare!,
                            ),
                          ),
                        if (onFavorite != null)
                          Expanded(
                            child: _SelectionBarButton(
                              key: const ValueKey('selection_bar_favorite'),
                              icon: isAllFavorited
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              iconColor:
                                  isAllFavorited ? Colors.redAccent : null,
                              label: context.tr.favorite,
                              enabled: enabled,
                              onTap: onFavorite!,
                            ),
                          ),
                        if (onMoveCopy != null)
                          Expanded(
                            child: _SelectionBarButton(
                              key: const ValueKey('selection_bar_move_copy'),
                              icon: Icons.library_add_outlined,
                              label: context.tr.moveOrCopy,
                              enabled: enabled,
                              onTap: onMoveCopy!,
                            ),
                          ),
                        if (onDelete != null)
                          Expanded(
                            child: _SelectionBarButton(
                              key: const ValueKey('selection_bar_delete'),
                              icon: Icons.delete_outline_rounded,
                              label: context.tr.delete,
                              enabled: enabled,
                              onTap: onDelete!,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionBarButton extends StatelessWidget {
  const _SelectionBarButton({
    super.key,
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = enabled
        ? (iconColor ?? cs.onSurface)
        : cs.onSurface.withValues(alpha: 0.34);
    final labelColor =
        enabled ? cs.onSurface : cs.onSurface.withValues(alpha: 0.34);

    return BouncyTap(
      scaleDown: 0.92,
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: fg),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: labelColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows a 5s Undo SnackBar; captures notifiers up-front so it survives route pops.
void showTrashUndoSnackBar({
  required BuildContext context,
  required WidgetRef ref,
  required List<String> trashedIds,
  required String message,
}) {
  if (trashedIds.isEmpty) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  final trashNotifier = ref.read(trashProvider.notifier);
  final mediaNotifier = ref.read(mediaListProvider.notifier);
  final undoLabel = context.tr.undo;
  final restoredLabel = context.tr.restoredFromTrash;
  final cs = Theme.of(context).colorScheme;

  messenger.hideCurrentSnackBar();
  late final ScaffoldFeatureController<SnackBar, SnackBarClosedReason>
      controller;
  controller = messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      dismissDirection: DismissDirection.horizontal,
      duration: const Duration(seconds: 5),
      content: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) > 150) {
            controller.close();
          }
        },
        child: Text(message),
      ),
      action: SnackBarAction(
        label: undoLabel,
        textColor: cs.primary,
        onPressed: () async {
          for (final id in trashedIds) {
            try {
              await trashNotifier.restore(id);
            } catch (_) {}
          }
          mediaNotifier.restoreItems(trashedIds);
          await mediaNotifier.refresh(forceNew: true);
          final ctx = messenger.context;
          if (ctx.mounted) {
            showFeedbackPill(
              ctx,
              message: restoredLabel,
              icon: Icons.restore_rounded,
            );
          }
        },
      ),
    ),
  );
  // Enforce 5s auto-dismiss despite action button or accessibility services.
  final autoCloseTimer = Timer(const Duration(seconds: 5), () {
    controller.close();
  });
  controller.closed.whenComplete(autoCloseTimer.cancel);
}
