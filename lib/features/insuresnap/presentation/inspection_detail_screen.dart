import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/data/paged.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/work_ui.dart';
import '../data/insuresnap_repository.dart';
import '../domain/inspection.dart';

/// One inspection: status, the customer's upload link and what can be done
/// with it (send on WhatsApp, copy, regenerate, cancel), and the photos.
/// Approve and reject stay on the website, where staff review.
class InspectionDetailScreen extends StatefulWidget {
  const InspectionDetailScreen({
    super.key,
    required this.repository,
    required this.id,
    required this.title,
  });

  final InsuresnapRepository repository;
  final int id;
  final String title;

  @override
  State<InspectionDetailScreen> createState() => _InspectionDetailScreenState();
}

class _InspectionDetailScreenState extends State<InspectionDetailScreen> {
  Inspection? _i;
  String? _error;
  bool _busy = false;
  Map<String, String> _headers = const {};

  InsuresnapRepository get _repo => widget.repository;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final results = await Future.wait([
        _repo.detail(widget.id),
        _repo.photoHeaders(),
      ]);
      if (!mounted) return;
      setState(() {
        _i = results[0] as Inspection;
        _headers = results[1] as Map<String, String>;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _act(Future<void> Function() action, {String? done}) async {
    setState(() => _busy = true);
    await runAction(context, action, done: done);
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  Future<void> _send() => _act(() async {
    final link = await _repo.send(widget.id);
    if (mounted) await openLink(context, link);
  });

  Future<void> _regenerate() => _act(() async {
    final message = await _repo.regenerate(widget.id);
    if (mounted) showNote(context, message);
  });

  Future<void> _cancel() async {
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (d) => AlertDialog(
            title: const Text('Cancel inspection?'),
            content: const Text(
              'The customer link stops working and the request is closed.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Keep'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Cancel inspection'),
              ),
            ],
          ),
    );
    if (yes == true) {
      await _act(() => _repo.cancel(widget.id), done: 'Inspection cancelled.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final i = _i;
    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(title: Text(widget.title)),
      body: RefreshIndicator(
        color: coral,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            if (_error != null)
              EmptyStateCard(
                icon: Icons.cloud_off_outlined,
                title: 'Could not load the inspection',
                message: _error!,
                action: CoralButton(label: 'Try again', onPressed: _load),
              )
            else if (i == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator(color: coral)),
              )
            else ...[
              WorkCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            i.registrationNumber,
                            style: TextStyle(
                              color: colors.textMain,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        StatusPill(
                          label: i.statusLabel,
                          color: inspectionStatusColor(i.status),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    DetailRow(label: 'Customer', value: i.customerName),
                    DetailRow(label: 'Mobile', value: i.customerMobile),
                    DetailRow(label: 'Email', value: i.customerEmail),
                    DetailRow(label: 'Vehicle type', value: i.vehicleTypeLabel),
                    DetailRow(
                      label: 'Created',
                      value:
                          i.createdAt == null
                              ? ''
                              : '${formatDay(i.createdAt)} ${formatTime(i.createdAt!)}'
                                  '${i.createdBy.isEmpty ? '' : ' · ${i.createdBy}'}',
                    ),
                    DetailRow(
                      label: 'Link valid until',
                      value:
                          i.tokenExpires == null
                              ? ''
                              : '${formatDay(i.tokenExpires)} ${formatTime(i.tokenExpires!)}'
                                  '${i.linkExpired ? ' (expired)' : ''}',
                    ),
                    if (i.reviewerNotes.isNotEmpty)
                      DetailRow(
                        label: 'Reviewer notes',
                        value: i.reviewerNotes,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _Actions(
                inspection: i,
                busy: _busy,
                onSend: _send,
                onRegenerate: _regenerate,
                onCancel: _cancel,
              ),
              const SizedBox(height: 18),
              Text(
                'Photos (${i.photos.length})',
                style: TextStyle(
                  color: colors.textMain,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              if (i.photosCleared)
                Text(
                  'The photos for this inspection have been cleared.',
                  style: TextStyle(color: colors.textMuted),
                )
              else if (i.photos.isEmpty)
                Text(
                  'No photos yet. They appear here once the customer uploads.',
                  style: TextStyle(color: colors.textMuted),
                )
              else
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.95,
                  children: [
                    for (final p in i.photos)
                      _PhotoTile(photo: p, headers: _headers),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.inspection,
    required this.busy,
    required this.onSend,
    required this.onRegenerate,
    required this.onCancel,
  });

  final Inspection inspection;
  final bool busy;
  final VoidCallback onSend;
  final VoidCallback onRegenerate;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final i = inspection;
    final sendBlocked = i.sendBlockedReason;
    final regenBlocked =
        i.closed ? 'This inspection is closed.' : i.regenerateBlockedReason;
    Widget reason(String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: TextStyle(color: colors.textMuted, fontSize: 12.5),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoralButton(
          label: 'Send link on WhatsApp',
          icon: Icons.chat_outlined,
          expand: true,
          busy: busy,
          onPressed: sendBlocked == null ? onSend : null,
        ),
        if (sendBlocked != null) reason(sendBlocked),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed:
                    sendBlocked != null || i.uploadUrl.isEmpty
                        ? null
                        : () async {
                          await Clipboard.setData(
                            ClipboardData(text: i.uploadUrl),
                          );
                          if (context.mounted) {
                            showNote(context, 'Upload link copied.');
                          }
                        },
                icon: const Icon(Icons.link, size: 18),
                label: const Text('Copy link'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy || regenBlocked != null ? null : onRegenerate,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('New link'),
              ),
            ),
          ],
        ),
        if (regenBlocked != null && !i.closed) reason(regenBlocked),
        if (i.canCancel) ...[
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: busy ? null : onCancel,
            icon: Icon(Icons.close, size: 18, color: colors.danger),
            label: Text(
              'Cancel inspection',
              style: TextStyle(color: colors.danger),
            ),
          ),
        ],
      ],
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.photo, required this.headers});

  final InspectionPhoto photo;
  final Map<String, String> headers;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final image = Image.network(
      photo.url,
      headers: headers,
      fit: BoxFit.cover,
      errorBuilder:
          (_, __, ___) => ColoredBox(
            color: colors.bgControl,
            child: Icon(Icons.broken_image_outlined, color: colors.textMuted),
          ),
    );
    return GestureDetector(
      onTap:
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder:
                  (_) => Scaffold(
                    backgroundColor: Colors.black,
                    appBar: AppBar(
                      title: Text(photo.angleLabel),
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                    ),
                    body: Center(
                      child: InteractiveViewer(
                        child: Image.network(photo.url, headers: headers),
                      ),
                    ),
                  ),
            ),
          ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            image,
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x99000000)],
                  ),
                ),
                child: Text(
                  photo.angleLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
