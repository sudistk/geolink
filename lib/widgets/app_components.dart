import 'package:flutter/material.dart';

// Small reusable components to unify app UI without changing colors.
// - AppCard: consistent card style (elevation, shape, margin)
// - AppListTile: ListTile wrapped to apply consistent padding/text styles
// - AvatarWidget: Circular avatar used across screens with optional status dot
// - InfoField: label+value row with optional trailing action button

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;
  const AppCard({super.key, required this.child, this.margin = const EdgeInsets.symmetric(vertical: 6.0, horizontal: 4.0), this.padding = const EdgeInsets.all(0)});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      margin: margin,
      child: Padding(padding: padding, child: child),
    );
  }
}

class AvatarWidget extends StatelessWidget {
  final String text;
  final bool showStatus;
  final Color? statusColor;
  const AvatarWidget({super.key, required this.text, this.showStatus = false, this.statusColor});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          backgroundColor: cs.primary,
          child: Text(text, style: TextStyle(color: cs.onPrimary)),
        ),
        if (showStatus)
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: statusColor ?? cs.primary,
                shape: BoxShape.circle,
                border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

class AppListTile extends StatelessWidget {
  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const AppListTile({super.key, this.leading, required this.title, this.subtitle, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      leading: leading,
      title: DefaultTextStyle(style: Theme.of(context).textTheme.titleMedium ?? const TextStyle(fontSize: 16), child: title),
      subtitle: subtitle,
      trailing: trailing,
      onTap: onTap,
    );
  }
}

class InfoField extends StatelessWidget {
  final Widget title;
  final String value;
  final Widget? trailing;
  const InfoField({super.key, required this.title, required this.value, this.trailing});

  @override
  Widget build(BuildContext context) {
    // Render label and value on a single row with the action button on the right, followed by a divider.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          title: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: DefaultTextStyle(style: Theme.of(context).textTheme.bodyMedium ?? const TextStyle(), child: title)),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
                ),
              ),
            ],
          ),
          trailing: trailing,
        ),
        Divider(height: 1, thickness: 1, color: Theme.of(context).dividerColor.withAlpha((0.8 * 255).round())),
      ],
    );
  }
}

class AppSectionTitle extends StatelessWidget {
  final String text;
  const AppSectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}

// ----------------------
// Skeleton / loading UI
// ----------------------

// A small, dependency-free pulsing animation used by skeletons.
class _AnimatedPulse extends StatefulWidget {
  final Widget child;
  const _AnimatedPulse({required this.child});

  @override
  State<_AnimatedPulse> createState() => _AnimatedPulseState();
}

class _AnimatedPulseState extends State<_AnimatedPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 800))..repeat(reverse: true);
  late final Animation<double> _anim = Tween<double>(begin: 0.4, end: 0.9).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) => Opacity(opacity: _anim.value, child: child),
      child: widget.child,
    );
  }
}

// Simple rectangular skeleton block
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double? height;
  final BorderRadiusGeometry? borderRadius;
  final EdgeInsetsGeometry? margin;
  const SkeletonBox({super.key, this.width, this.height = 12, this.borderRadius, this.margin});

  @override
  Widget build(BuildContext context) {
    final base = Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        color: Theme.of(context).dividerColor.withAlpha((0.2 * 255).round()),
        borderRadius: borderRadius ?? BorderRadius.circular(6),
      ),
    );
    return _AnimatedPulse(child: base);
  }
}

// Skeleton that mirrors the small list tile used in the app (avatar + two lines)
class SkeletonListTile extends StatelessWidget {
  final double height;
  const SkeletonListTile({super.key, this.height = 56});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          // avatar
          SkeletonBox(width: 40, height: 40, borderRadius: BorderRadius.circular(999)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                SkeletonBox(width: double.infinity, height: 12),
                SizedBox(height: 8),
                SkeletonBox(width: 120, height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Small helper to render a vertical list of skeleton tiles inside a ListView
class SkeletonList extends StatelessWidget {
  final int count;
  final EdgeInsetsGeometry padding;
  const SkeletonList({super.key, this.count = 6, this.padding = const EdgeInsets.all(8)});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      itemCount: count + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          // header skeleton: chips placeholder
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: const [
                SkeletonBox(width: 80, height: 24, borderRadius: BorderRadius.all(Radius.circular(20))),
                SkeletonBox(width: 160, height: 24, borderRadius: BorderRadius.all(Radius.circular(20))),
              ],
            ),
          );
        }
        return Card(elevation: 2, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), margin: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 4.0), child: SkeletonListTile());
      },
    );
  }
}
