import 'dart:async';

import 'package:flutter/material.dart';

import '../../features/shell/presentation/app_top_bar.dart';
import '../data/paged.dart';
import '../network/api_exception.dart';
import '../theme/app_colors.dart';

/// The building blocks the web's phone pages for CRM, My Quotes, Renewals and
/// InsureSnap share: a big page heading with a coral action, white figure
/// tiles, a search box, status pills and the tinted empty state.

const coral = Color(0xFFFF5F52);
const coralInk = Color(0xFF1F2937);

/// A work page: the shared top bar when it is a bottom-nav tab, a plain app
/// bar with a back arrow when pushed from a home tile; pull to refresh; room
/// under the content for the floating nav.
class WorkScaffold extends StatelessWidget {
  const WorkScaffold({
    super.key,
    required this.asTab,
    required this.title,
    required this.onRefresh,
    required this.children,
    this.controller,
    this.onEndReached,
  });

  final bool asTab;
  final String title;
  final Future<void> Function() onRefresh;
  final List<Widget> children;
  final ScrollController? controller;

  /// Called near the bottom of the list, to load the next page.
  final VoidCallback? onEndReached;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Clear of the floating nav (a tab) or the phone's own navigation bar.
    final bottom = (asTab ? 112 : 32) + MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: asTab ? const AppTopBar() : AppBar(title: Text(title)),
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (onEndReached != null &&
              n.metrics.pixels > n.metrics.maxScrollExtent - 400) {
            onEndReached!();
          }
          return false;
        },
        child: RefreshIndicator(
          color: coral,
          onRefresh: onRefresh,
          child: GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: ListView(
              controller: controller,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 18, 16, bottom),
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// "CRM" / "My Quotes" / "Renewal Register": a 26px heading, a muted line
/// under it, and the page's main action on the right.
class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.eyebrow,
  });

  final String title;
  final String? subtitle;
  final String? eyebrow;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[
                Text(
                  eyebrow!.toUpperCase(),
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                title,
                style: TextStyle(
                  color: colors.textMain,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                  letterSpacing: -0.4,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    );
  }
}

/// The coral action button the pages use ("Add New Contact", "Upload",
/// "Apply"): dark text on coral, 12px corners.
class CoralButton extends StatelessWidget {
  const CoralButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = false,
    this.busy = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool expand;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: coralInk),
          )
        else if (icon != null)
          Icon(icon, size: 19, color: coralInk),
        if (busy || icon != null) const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: coralInk,
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
    return Material(
      color: onPressed == null ? coral.withValues(alpha: 0.45) : coral,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: child,
        ),
      ),
    );
  }
}

/// A white card with the pages' soft border and shadow.
class WorkCard extends StatelessWidget {
  const WorkCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.radius = 16,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: colors.border),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            offset: Offset(0, 4),
            blurRadius: 14,
          ),
        ],
      ),
      child: Material(
        color: color ?? colors.bgCard,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// One figure tile: a tinted icon square, a label and a big number.
class KpiTile extends StatelessWidget {
  const KpiTile({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.tint = const Color(0xFFFDECEA),
    this.iconColor,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color tint;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return WorkCard(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: dark ? tint.withValues(alpha: 0.14) : tint,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 18, color: iconColor ?? colors.textMain),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tiles two to a row.
class KpiGrid extends StatelessWidget {
  const KpiGrid({super.key, required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      rows.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[i]),
                const SizedBox(width: 10),
                Expanded(
                  child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox(),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

/// My Quotes' "Total Quotations" / Renewals' "Total tracked": a blue-tinted
/// headline over a row of smaller figures split by thin rules.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.cells,
    this.caption,
    this.iconColor = coral,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String? caption;
  final List<(String, String)> cells;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: colors.bgCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: dark ? const Color(0x1F3B82F6) : const Color(0xFFEEF4FD),
            padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color:
                        dark
                            ? colors.bgCard
                            : iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 21, color: iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 13,
                          letterSpacing: 0.2,
                        ),
                      ),
                      if (caption != null)
                        Text(
                          caption!,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.border),
          IntrinsicHeight(
            child: Row(
              children: [
                for (var i = 0; i < cells.length; i++) ...[
                  if (i > 0) VerticalDivider(width: 1, color: colors.border),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      child: Column(
                        children: [
                          Text(
                            cells[i].$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            cells[i].$2,
                            style: TextStyle(
                              color: colors.textMain,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The search box: searches after a short pause in typing, or on submit.
class SearchBox extends StatefulWidget {
  const SearchBox({
    super.key,
    required this.hint,
    required this.onSearch,
    this.initial = '',
  });

  final String hint;
  final String initial;
  final ValueChanged<String> onSearch;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  late final _text = TextEditingController(text: widget.initial);
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => widget.onSearch(v.trim()),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextField(
      controller: _text,
      onChanged: _changed,
      onSubmitted: (v) {
        _debounce?.cancel();
        widget.onSearch(v.trim());
      },
      textInputAction: TextInputAction.search,
      style: TextStyle(color: colors.textMain, fontSize: 14),
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: Icon(Icons.search, size: 20, color: colors.textMuted),
        suffixIcon:
            _text.text.isEmpty
                ? null
                : IconButton(
                  tooltip: 'Clear',
                  icon: Icon(Icons.close, size: 18, color: colors.textMuted),
                  onPressed: () {
                    _text.clear();
                    _changed('');
                  },
                ),
        filled: true,
        fillColor: colors.bgCard,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: coral, width: 1.4),
        ),
      ),
    );
  }
}

/// A row of filter pills that scrolls sideways ("All", "New", "Contacted"…).
class FilterPills extends StatelessWidget {
  const FilterPills({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.allLabel = 'All',
  });

  final List<Choice> choices;
  final String selected;
  final ValueChanged<String> onSelected;
  final String? allLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final all = [if (allLabel != null) Choice('', allLabel!), ...choices];
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: all.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final c = all[i];
          final on = c.value == selected;
          return ChoiceChip(
            label: Text(c.label),
            selected: on,
            showCheckmark: false,
            onSelected: (_) => onSelected(c.value),
            labelStyle: TextStyle(
              color: on ? coralInk : colors.textSecondary,
              fontSize: 12.5,
              fontWeight: on ? FontWeight.w800 : FontWeight.w600,
            ),
            selectedColor: coral.withValues(alpha: 0.22),
            backgroundColor: colors.bgCard,
            side: BorderSide(color: on ? coral : colors.border),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            visualDensity: VisualDensity.compact,
          );
        },
      ),
    );
  }
}

/// "Contact ledger" … "3 shown".
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: colors.textMain,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (trailing != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.border),
            ),
            child: Text(
              trailing!,
              style: TextStyle(color: colors.textSecondary, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

/// A small rounded status label in the status's own colour.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// The tinted empty state: an icon square, a title, a line, an action.
class EmptyStateCard extends StatelessWidget {
  const EmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.tint = const Color(0xFFFDECEA),
    this.action,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return WorkCard(
      padding: const EdgeInsets.fromLTRB(20, 36, 20, 36),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: dark ? tint.withValues(alpha: 0.14) : tint,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon, size: 28, color: colors.textMain),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.textMain,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 13.5,
              height: 1.45,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}

/// Loading, error and "load more" states around a list.
class ListStatus extends StatelessWidget {
  const ListStatus({
    super.key,
    required this.controller,
    required this.onRetry,
  });

  final PagedListController<dynamic> controller;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (controller.phase == LoadPhase.loading ||
        controller.phase == LoadPhase.idle) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator(color: coral)),
      );
    }
    if (controller.phase == LoadPhase.error) {
      return EmptyStateCard(
        icon: Icons.cloud_off_outlined,
        title: 'Could not load',
        message: controller.error ?? 'Something went wrong.',
        action: CoralButton(label: 'Try again', onPressed: onRetry),
      );
    }
    if (controller.loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2, color: coral),
          ),
        ),
      );
    }
    if (controller.hasNext) {
      return TextButton(
        onPressed: controller.loadMore,
        child: Text('Load more', style: TextStyle(color: colors.textMain)),
      );
    }
    return const SizedBox.shrink();
  }
}

/// A short message at the bottom of the screen.
void showNote(BuildContext context, String text, {bool error = false}) {
  final colors = context.colors;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? colors.danger : null,
      ),
    );
}

/// Runs a server action, turning an [ApiException] into a red note and
/// success into [done]. Returns whether it worked.
Future<bool> runAction(
  BuildContext context,
  Future<void> Function() action, {
  String? done,
}) async {
  try {
    await action();
    if (done != null && context.mounted) showNote(context, done);
    return true;
  } on ApiException catch (e) {
    if (context.mounted) showNote(context, e.message, error: true);
    return false;
  }
}

/// Opens [url] outside the app, with a note when the device cannot.
Future<void> openLink(BuildContext context, String url) async {
  final ok = await openExternal(url);
  if (!ok && context.mounted) {
    showNote(context, 'No app on this phone can open that link.', error: true);
  }
}

/// Parses the backend's `#rrggbb` colours (pipeline segments).
Color hexColor(String hex, {Color fallback = coral}) {
  final h = hex.replaceFirst('#', '');
  final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
  return v == null ? fallback : Color(v);
}

/// A thin stacked bar with a legend: "Saved 3 (60%) · Sent 2 (40%)".
class PipelineBar extends StatelessWidget {
  const PipelineBar({super.key, required this.title, required this.segments});

  final String title;
  final List<({String label, int count, num pct, Color color})> segments;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final total = segments.fold<int>(0, (s, e) => s + e.count);
    return WorkCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: colors.textMain,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 10,
              child:
                  total == 0
                      ? ColoredBox(color: colors.bgControl)
                      : Row(
                        children: [
                          for (final s in segments)
                            if (s.count > 0)
                              Expanded(
                                flex: s.count,
                                child: ColoredBox(color: s.color),
                              ),
                        ],
                      ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final s in segments)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: s.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text.rich(
                      TextSpan(
                        text: '${s.label} ',
                        children: [
                          TextSpan(
                            text: '${s.count}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          TextSpan(
                            text: '  (${s.pct.round()}%)',
                            style: TextStyle(color: colors.textMuted),
                          ),
                        ],
                      ),
                      style: TextStyle(color: colors.textMain, fontSize: 12.5),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A labelled detail line in a sheet or detail page.
class DetailRow extends StatelessWidget {
  const DetailRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(color: colors.textMuted, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: TextStyle(
                color: colors.textMain,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Round call / WhatsApp buttons on a row.
class ContactButtons extends StatelessWidget {
  const ContactButtons({
    super.key,
    this.callLink,
    this.whatsappLink,
    this.onWhatsApp,
  });

  final String? callLink;
  final String? whatsappLink;

  /// Called after the WhatsApp link is opened (Renewals marks Contacted).
  final VoidCallback? onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget button(
      String tooltip,
      Widget icon,
      String url, [
      VoidCallback? after,
    ]) => Tooltip(
      message: tooltip,
      child: Material(
        color: colors.bgCard,
        shape: CircleBorder(side: BorderSide(color: colors.border)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () async {
            await openLink(context, url);
            after?.call();
          },
          child: SizedBox(width: 38, height: 38, child: Center(child: icon)),
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (callLink != null && callLink!.isNotEmpty)
          button(
            'Call',
            Icon(Icons.call_outlined, size: 18, color: colors.textMain),
            callLink!,
          ),
        if (whatsappLink != null && whatsappLink!.isNotEmpty) ...[
          const SizedBox(width: 8),
          button(
            'WhatsApp',
            const Text(
              'WA',
              style: TextStyle(
                color: Color(0xFF16A34A),
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            whatsappLink!,
            onWhatsApp,
          ),
        ],
      ],
    );
  }
}
