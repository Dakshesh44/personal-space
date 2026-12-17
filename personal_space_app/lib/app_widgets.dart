import 'package:flutter/material.dart';

// ── Colour tokens ────────────────────────────────────────────────────────────
const appBackground = Color(0xFF111310);
const appPanel = Color(0xFF191B18);
const appPanelLight = Color(0xFF242720);
const appBorder = Color(0xFF36392F);
const appText = Color(0xFFF1F0E9);
const appPurple = Color(0xFF77C69B);
const appCyan = Color(0xFF61C8B2);
const appGreen = Color(0xFF8CCF8A);
const appMuted = Color(0xFFACAE9F);
const appAmber = Color(0xFFF0BB72);
const appRed = Color(0xFFF18F91);
const appRose = Color(0xFFE995BB);
const appLavender = Color(0xFFC8C078);
const appTeal = Color(0xFF59BDAA);
const appCoral = Color(0xFFEF987E);

Color moduleAccent(String module) => switch (module.toLowerCase()) {
  'home' => appPurple,
  'tasks' => appAmber,
  'goals' || 'goals & habits' || 'habits' => appGreen,
  'roadmaps' => appTeal,
  'exams' => appCoral,
  'health' => appRose,
  'timeline' => appAmber,
  'calendar' => appCyan,
  'notes' => appLavender,
  'ai space' => appGreen,
  'analytics' => appTeal,
  'expenses' => appGreen,
  'shopping list' => appAmber,
  _ => appPurple,
};

// ── Spacing & geometry tokens ─────────────────────────────────────────────────────────────
const sp4 = 4.0;
const sp8 = 8.0;
const sp12 = 12.0;
const sp16 = 16.0;
const sp20 = 20.0;
const sp24 = 24.0;
const sp32 = 32.0;

const appRadiusSm = 8.0;
const appRadius = 12.0;
const appRadiusLg = 16.0;

const kPagePaddingH = 30.0;
const kPagePaddingV = 28.0;
const kPagePadding = EdgeInsets.symmetric(
  horizontal: kPagePaddingH,
  vertical: kPagePaddingV,
);
const kContentMaxWidth = 1440.0;

const kSectionGap = SizedBox(height: 24);
const kItemGap = SizedBox(height: 12);
const kInlineGap = SizedBox(width: 8);

// ── Date helpers ──────────────────────────────────────────────────────────────
String formatDateTime(dynamic value) {
  if (value == null) return 'No date set';
  final date = DateTime.tryParse(value.toString());
  if (date == null) return value.toString();
  final local = date.toLocal();
  final month = _months[local.month - 1];
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '$month ${local.day} · $hour:$minute $period';
}

String formatDate(dynamic value) {
  if (value == null) return 'No target date';
  final date = DateTime.tryParse(value.toString());
  if (date == null) return value.toString();
  return '${_months[date.month - 1]} ${date.day}, ${date.year}';
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

// ── Native Input Helpers ──────────────────────────────────────────────────────
class AppPickers {
  static Future<DateTime?> pickDate(
    BuildContext context, {
    DateTime? initialDate,
  }) async {
    return showDatePicker(
      context: context,
      initialDate: initialDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: appPurple,
            onPrimary: Colors.white,
            surface: appPanel,
            onSurface: appText,
          ),
        ),
        child: child!,
      ),
    );
  }

  static Future<TimeOfDay?> pickTime(
    BuildContext context, {
    TimeOfDay? initialTime,
  }) async {
    return showTimePicker(
      context: context,
      initialTime: initialTime ?? TimeOfDay.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: appPurple,
            onPrimary: Colors.white,
            surface: appPanel,
            onSurface: appText,
          ),
        ),
        child: child!,
      ),
    );
  }
}

// ── Page scaffold helpers ─────────────────────────────────────────────────────

/// Standard scrollable page body with consistent padding and max-width.
class PageBody extends StatelessWidget {
  const PageBody({required this.child, this.padding = kPagePadding, super.key});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontalPadding = width < 700
        ? sp16
        : width < 1000
        ? sp20
        : kPagePaddingH;
    return SingleChildScrollView(
      padding: padding == kPagePadding
          ? EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: kPagePaddingV,
            )
          : padding,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
          child: child,
        ),
      ),
    );
  }
}

/// A page-level loading state that occupies the normal content flow rather
/// than the centre of the viewport. This prevents a visible vertical jump
/// when an async page or filtered section resolves.
class PageLoadingState extends StatelessWidget {
  const PageLoadingState({super.key});

  @override
  Widget build(BuildContext context) => PageBody(
    child: const Panel(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: sp12),
          Text('Loading…', style: TextStyle(color: appMuted)),
        ],
      ),
    ),
  );
}

// ── Section widgets ───────────────────────────────────────────────────────────

/// Section heading with an optional action (e.g. "Add" button).
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    required this.subtitle,
    this.action,
    super.key,
  });

  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: sp20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final heading = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontSize: 30, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(color: appMuted, fontSize: 13),
              ),
            ],
          );

          if (action != null && constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [heading, const SizedBox(height: 12), action!],
            );
          }

          return Row(
            children: [
              Expanded(child: heading),
              ?action,
            ],
          );
        },
      ),
    );
  }
}

/// Lightweight label row — icon + text, no card.
class InlineLabel extends StatelessWidget {
  const InlineLabel({
    required this.icon,
    required this.label,
    this.color = appMuted,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: color, fontSize: 12)),
      ],
    );
  }
}

/// Thin horizontal divider with optional label for visual section separation.
class SectionDivider extends StatelessWidget {
  const SectionDivider({this.label, super.key});

  final String? label;

  @override
  Widget build(BuildContext context) {
    if (label == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Divider(color: appBorder, height: 1),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          const Expanded(child: Divider(color: appBorder, height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              label!,
              style: const TextStyle(
                color: appMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const Expanded(child: Divider(color: appBorder, height: 1)),
        ],
      ),
    );
  }
}

// ── Card / Panel ──────────────────────────────────────────────────────────────

/// Surface panel — use for grouped content blocks.
class Panel extends StatelessWidget {
  const Panel({required this.child, this.padding = 16, super.key});

  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: appPanel,
      elevation: 1,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(appRadiusLg),
        side: const BorderSide(color: appBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: double.infinity,
        child: Padding(padding: EdgeInsets.all(padding), child: child),
      ),
    );
  }
}

/// Compact metric tile — smaller than the old MetricCard.
class MetricCard extends StatelessWidget {
  const MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    super.key,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: appPanelLight,
          borderRadius: BorderRadius.circular(appRadius),
          border: Border.all(color: appBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(color: appMuted, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Status / badge ────────────────────────────────────────────────────────────

/// Tiny coloured badge for status/priority labels.
class StatusBadge extends StatelessWidget {
  const StatusBadge({required this.label, required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

// ── Loading / Empty / Error states ────────────────────────────────────────────

class SkeletonLoader extends StatefulWidget {
  const SkeletonLoader({
    this.height = 100,
    this.width = double.infinity,
    super.key,
  });
  final double height;
  final double width;

  @override
  State<SkeletonLoader> createState() => _SkeletonLoaderState();
}

class _SkeletonLoaderState extends State<SkeletonLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Opacity(
        opacity: 0.2 + (_controller.value * 0.3),
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: appBorder,
            borderRadius: BorderRadius.circular(appRadius),
          ),
        ),
      ),
    );
  }
}

class LoadFailure extends StatelessWidget {
  const LoadFailure({required this.message, required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, color: Colors.orangeAccent),
            const SizedBox(height: 12),
            Text(message),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(
        color: appPanel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: appBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 450;

          final iconWidget = Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: appPurple.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: appPurple, size: 24),
          );

          final titleWidget = Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
            textAlign: isNarrow ? TextAlign.center : TextAlign.start,
          );

          final messageWidget = Text(
            message,
            style: const TextStyle(color: appMuted, fontSize: 13, height: 1.4),
            textAlign: isNarrow ? TextAlign.center : TextAlign.start,
          );

          final actionBtn = (actionLabel != null && onAction != null)
              ? FilledButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(actionLabel!),
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                )
              : null;

          if (isNarrow) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                iconWidget,
                const SizedBox(height: 16),
                titleWidget,
                const SizedBox(height: 4),
                messageWidget,
                if (actionBtn != null) ...[
                  const SizedBox(height: 16),
                  actionBtn,
                ],
              ],
            );
          }

          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    iconWidget,
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          titleWidget,
                          const SizedBox(height: 4),
                          messageWidget,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (actionBtn != null) ...[const SizedBox(width: 16), actionBtn],
            ],
          );
        },
      ),
    );
  }
}

// ── Snack-bar helper ──────────────────────────────────────────────────────────

Future<void> showAppMessage(
  BuildContext context,
  String message, {
  bool isError = false,
}) async {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            if (isError) ...[
              const Icon(
                Icons.warning_amber_rounded,
                color: appAmber,
                size: 22,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: appText, height: 1.35, fontSize: 14),
              ),
            ),
          ],
        ),
        backgroundColor: isError ? const Color(0xFF29251F) : appPanelLight,
        behavior: SnackBarBehavior.floating,
        showCloseIcon: true,
        closeIconColor: appMuted,
        duration: const Duration(seconds: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(appRadius),
          side: BorderSide(
            color: isError ? appAmber.withValues(alpha: 0.45) : appBorder,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        margin: const EdgeInsets.all(20),
        elevation: 8,
      ),
    );
}
