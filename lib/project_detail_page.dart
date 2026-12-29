import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:bastelprojekt_app/pro_features.dart';
import 'package:bastelprojekt_app/project_store.dart';

const _dpInk = Color(0xFF111827);
const _dpBlue = Color(0xFF0066FF);
const _dpBlueWash = Color(0xFFDAE1FF);
const _dpCanvas = Color(0xFFF3F6F5);
const _dpLine = Color(0xFFC0C6DB);
const _dpThread = Color(0xFFD2A94F);
const _dpMuted = Color(0xFF404758);

Color _dpStatusBgColor(ProjectStatus status) {
  switch (status) {
    case ProjectStatus.planned:
      return const Color(0xFFFFB800);
    case ProjectStatus.inWork:
      return const Color(0xFF0066FF);
    case ProjectStatus.paused:
      return const Color(0xFFFF2E63);
    case ProjectStatus.completed:
      return const Color(0xFF00C853);
  }
}

Color _dpStatusFgColor(ProjectStatus status) {
  switch (status) {
    case ProjectStatus.planned:
    case ProjectStatus.completed:
      return const Color(0xFF111827);
    case ProjectStatus.inWork:
    case ProjectStatus.paused:
      return Colors.white;
  }
}

String _dpT(BuildContext context, String de, String en) {
  final code = Localizations.maybeLocaleOf(context)?.languageCode ?? 'de';
  return code == 'en' ? en : de;
}

String _dpStatusLabel(BuildContext context, ProjectStatus status) {
  switch (status) {
    case ProjectStatus.planned:
      return _dpT(context, 'Geplant', 'Planned');
    case ProjectStatus.inWork:
      return _dpT(context, 'In Arbeit', 'In progress');
    case ProjectStatus.paused:
      return _dpT(context, 'Pausiert', 'Paused');
    case ProjectStatus.completed:
      return _dpT(context, 'Abgeschlossen', 'Completed');
  }
}

String _dpFormatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

String _dpFormatDateTime(DateTime d) =>
    '${_dpFormatDate(d)} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Vollseitige, mehrschichtige Projekt-Innenansicht mit Tabs,
/// sichtbarer Scrollbar, Arbeitsschritten, Fotos, Materialien,
/// Notizen, Anmerkungen (Kommentaren) und chronologischer Timeline.
class ProjectDetailPage extends StatefulWidget {
  const ProjectDetailPage({
    required this.initialProject,
    required this.store,
    required this.materials,
    required this.onProjectChanged,
    this.onEditProject,
    this.onDeleteProject,
    super.key,
  });

  final CraftProject initialProject;
  final ProjectStore store;
  final List<CraftMaterial> materials;
  final Future<void> Function(CraftProject updated) onProjectChanged;
  final Future<CraftProject?> Function(CraftProject current)? onEditProject;
  final Future<bool> Function(CraftProject current)? onDeleteProject;

  @override
  State<ProjectDetailPage> createState() => _ProjectDetailPageState();
}

class _ProjectDetailPageState extends State<ProjectDetailPage> {
  late CraftProject _project = widget.initialProject;
  List<Comment> _comments = [];
  List<ProjectNote> _notes = [];
  List<ProjectTimelineEntry> _timeline = [];
  bool _loadingActivity = true;

  final _newStepController = TextEditingController();
  DateTime? _newStepDueDate;
  late final _leftOffController = TextEditingController(
    text: widget.initialProject.whereILeftOff ?? '',
  );
  final _noteController = TextEditingController();
  final _commentController = TextEditingController();
  String? _selectedStepForComment;

  Timer? _sessionTimer;
  Duration _sessionElapsed = Duration.zero;
  bool _timerRunning = false;

  final _overviewScroll = ScrollController();
  final _notesScroll = ScrollController();
  final _commentsScroll = ScrollController();
  final _timelineScroll = ScrollController();

  bool _tagsHovered = false;
  bool _tagsPinned = false;

  @override
  void initState() {
    super.initState();
    _loadActivity();
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    _newStepController.dispose();
    _leftOffController.dispose();
    _noteController.dispose();
    _commentController.dispose();
    _overviewScroll.dispose();
    _notesScroll.dispose();
    _commentsScroll.dispose();
    _timelineScroll.dispose();
    super.dispose();
  }

  void _toggleTimer() {
    if (_timerRunning) {
      _sessionTimer?.cancel();
      setState(() => _timerRunning = false);
    } else {
      setState(() => _timerRunning = true);
      _sessionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _sessionElapsed += const Duration(seconds: 1));
      });
    }
  }

  Future<void> _logSessionTime() async {
    if (_sessionElapsed.inSeconds <= 0) return;
    _sessionTimer?.cancel();
    final addedHours = _sessionElapsed.inSeconds / 3600.0;
    final currentHours = _project.timeSpentHours ?? 0.0;
    final rounded = double.parse((currentHours + addedHours).toStringAsFixed(2));
    setState(() {
      _timerRunning = false;
      _sessionElapsed = Duration.zero;
    });
    await _updateProject(_project.copyWith(timeSpentHours: rounded));
  }

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Future<void> _saveWhereILeftOff() async {
    final text = _leftOffController.text.trim();
    await _updateProject(
      text.isEmpty
          ? _project.copyWith(clearWhereILeftOff: true)
          : _project.copyWith(whereILeftOff: text),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Stand gespeichert.'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  String _buildWorkshopMarkdown(BuildContext context) {
    final buf = StringBuffer()..writeln('# ${_project.title}')..writeln();
    buf.writeln('- **Status:** ${_dpStatusLabel(context, _project.status)}');
    if (_project.category != null && _project.category!.isNotEmpty) {
      buf.writeln('- **${_dpT(context, 'Kategorie', 'Category')}:** ${_project.category}');
    }
    if (_project.timeSpentHours != null) {
      buf.writeln('- **${_dpT(context, 'Zeitaufwand', 'Time spent')}:** ${_project.timeSpentHours} h');
    }
    if (_project.cost != null) {
      buf.writeln('- **${_dpT(context, 'Kosten', 'Cost')}:** ${_project.cost!.toStringAsFixed(2)} €');
    }
    if (_project.whereILeftOff != null && _project.whereILeftOff!.isNotEmpty) {
      buf.writeln('- **${_dpT(context, 'Stand', 'Where I left off')}:** ${_project.whereILeftOff}');
    }
    buf.writeln();

    if (_project.steps.isNotEmpty) {
      buf.writeln('## ${_dpT(context, 'Arbeitsschritte', 'Steps')}');
      for (final step in _project.steps) {
        final mark = step.isDone ? 'x' : ' ';
        final due = step.dueDate != null ? ' (${_dpFormatDate(step.dueDate!)})' : '';
        buf.writeln('- [$mark] ${step.title}$due');
      }
      buf.writeln();
    }

    if (_project.materials.isNotEmpty) {
      buf.writeln('## ${_dpT(context, 'Teileliste', 'Parts list')}');
      for (final usage in _project.materials) {
        final mat = widget.materials.where((m) => m.id == usage.materialId).firstOrNull;
        final name = mat?.name ?? usage.materialId;
        final unit = mat?.unit ?? '';
        buf.writeln('- $name: ${usage.quantity} $unit'.trimRight());
      }
      buf.writeln();
    }

    if (_notes.isNotEmpty) {
      buf.writeln('## ${_dpT(context, 'Notizen', 'Notes')}');
      for (final note in _notes) {
        buf.writeln('- ${note.content}');
      }
    }
    return buf.toString().trimRight();
  }

  Future<void> _exportWorkshopGuide() async {
    final markdown = _buildWorkshopMarkdown(context);
    await Clipboard.setData(ClipboardData(text: markdown));
    HapticFeedback.selectionClick();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_dpT(context, 'Bauanleitung (Markdown)', 'Workshop guide (Markdown)')),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: SelectableText(
              markdown,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(_dpT(context, 'Schließen', 'Close')),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: markdown));
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: Text(_dpT(context, 'Kopiert', 'Copied')),
          ),
        ],
      ),
    );
  }

  String _generateProjectCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random.secure();
    String pick(int len) =>
        List.generate(len, (_) => chars[rand.nextInt(chars.length)]).join();
    return '${pick(4)}-${pick(4)}-${pick(4)}-${pick(4)}';
  }

  Future<void> _shareWithProjectCode() async {
    var code = widget.store.customization.projectShareCodes[_project.id] ?? '';
    if (code.isEmpty) {
      code = _generateProjectCode();
      await widget.store.setProjectShareCode(_project.id, code);
    }
    var bundle = ProjectStore.exportEncryptedProjectBundle(_project, code);
    unawaited(widget.store.pushSharedProjectLive(_project));
    HapticFeedback.selectionClick();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(_dpT(context, 'Projekt mit Code teilen', 'Share with project code')),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _dpT(
                    context,
                    'Dein Hauptschlüssel bleibt geheim – Freunde entschlüsseln nur dieses eine Projekt.',
                    'Your main recovery key stays private – friends only unlock this project.',
                  ),
                  style: const TextStyle(fontSize: 12, color: _dpMuted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        '${_dpT(context, 'Projekt-Code', 'Project code')}: $code',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: _dpT(context, 'Code kopieren', 'Copy code'),
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: code));
                      },
                    ),
                    IconButton(
                      tooltip: _dpT(context, 'Neuer Code', 'New code'),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      onPressed: () async {
                        final next = _generateProjectCode();
                        await widget.store.setProjectShareCode(_project.id, next);
                        setDialogState(() {
                          code = next;
                          bundle = ProjectStore.exportEncryptedProjectBundle(
                            _project,
                            code,
                          );
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  constraints: const BoxConstraints(maxHeight: 140),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      bundle,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(_dpT(context, 'Schließen', 'Close')),
            ),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: bundle));
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              },
              icon: const Icon(Icons.copy_all_rounded, size: 18),
              label: Text(_dpT(context, 'Paket kopieren', 'Copy bundle')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _loadActivity() async {
    final comments = await widget.store.loadComments(_project.id);
    final notes = await widget.store.loadNotes(_project.id);
    final timeline = await widget.store.getProjectTimeline(_project.id);
    if (!mounted) return;
    setState(() {
      _comments = comments;
      _notes = notes;
      _timeline = timeline;
      _loadingActivity = false;
    });
  }

  Future<void> _updateProject(CraftProject next) async {
    final updated = next.copyWith(updatedAt: DateTime.now());
    setState(() => _project = updated);
    await widget.onProjectChanged(updated);
    if ((widget.store.customization.projectShareCodes[_project.id] ?? '')
        .isNotEmpty) {
      unawaited(widget.store.pushSharedProjectLive(updated));
    }
  }

  Future<void> _syncSharedProjectLive() async {
    try {
      final remote = await widget.store.pullSharedProjectLive(_project.id);
      if (!mounted) return;
      if (remote == null) {
        final pushed = await widget.store.pushSharedProjectLive(_project);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              pushed
                  ? 'Live-Version hochgeladen.'
                  : (widget.store.cloudSync.lastError ??
                      'Bitte zuerst im Cloud-Konto anmelden.'),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      final remoteTime =
          remote.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final localTime =
          _project.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      if (remoteTime.isAfter(localTime)) {
        setState(() => _project = remote);
        await widget.onProjectChanged(remote);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Änderungen von Freunden übernommen.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        await widget.store.pushSharedProjectLive(_project);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Projekt ist bereits aktuell (hochgeladen).'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Live-Sync fehlgeschlagen: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _cycleStatus() async {
    final idx = ProjectStatus.values.indexOf(_project.status);
    final next = ProjectStatus.values[(idx + 1) % ProjectStatus.values.length];
    await _updateProject(_project.copyWith(status: next));
  }

  Future<void> _addStep() async {
    final title = _newStepController.text.trim();
    if (title.isEmpty) return;
    final step = ProjectStep(title: title, dueDate: _newStepDueDate);
    _newStepController.clear();
    setState(() => _newStepDueDate = null);
    await _updateProject(_project.copyWith(steps: [..._project.steps, step]));
  }

  Future<void> _pickNewStepDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _newStepDueDate ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() => _newStepDueDate = picked);
    }
  }

  Future<void> _addPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    await _updateProject(
      _project.copyWith(photoPaths: [..._project.photoPaths, picked.path]),
    );
  }

  Future<void> _addNote() async {
    final text = _noteController.text.trim();
    if (text.isEmpty) return;
    final note = ProjectNote(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      projectId: _project.id,
      content: text,
      createdAt: DateTime.now(),
    );
    await widget.store.saveNote(_project.id, note);
    _noteController.clear();
    await _loadActivity();
  }

  Future<void> _editNote(ProjectNote note) async {
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => _DetailEditNoteDialog(initialContent: note.content),
    );
    if (updated == null || updated.isEmpty) return;
    await widget.store.updateNote(note.id, updated);
    await _loadActivity();
  }

  Future<void> _deleteNote(String noteId) async {
    await widget.store.deleteNote(noteId);
    await _loadActivity();
  }

  Future<void> _addComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    final authorId = widget.store.cloudSync.currentUserId ?? 'current_user';
    final authorName = widget.store.cloudSync.currentUser?.email ??
        widget.store.cloudSync.currentUserId ??
        'Ich';
    final comment = Comment(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      projectId: _project.id,
      stepId: _selectedStepForComment,
      authorId: authorId,
      authorName: authorName,
      text: text,
      createdAt: DateTime.now(),
    );
    await widget.store.saveComment(_project.id, comment);
    _commentController.clear();
    await _loadActivity();
  }

  Future<void> _deleteComment(String commentId) async {
    await widget.store.deleteComment(commentId);
    await _loadActivity();
  }

  Future<void> _assignMaterial() async {
    final unassigned = widget.materials
        .where((m) => !_project.materials.any((u) => u.materialId == m.id))
        .toList();
    if (unassigned.isEmpty) return;
    final added = await showDialog<ProjectMaterialUsage>(
      context: context,
      builder: (_) => _DetailAssignMaterialDialog(unassigned: unassigned),
    );
    if (added == null) return;
    await _updateProject(
      _project.copyWith(materials: [..._project.materials, added]),
    );
  }

  Future<void> _handleEdit() async {
    final editor = widget.onEditProject;
    if (editor == null) return;
    final edited = await editor(_project);
    if (edited != null && mounted) {
      await _updateProject(edited);
    }
  }

  Future<void> _handleDelete() async {
    final deleter = widget.onDeleteProject;
    if (deleter == null) return;
    final deleted = await deleter(_project);
    if (deleted && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final doneSteps = _project.steps.where((s) => s.isDone).length;
    final totalSteps = _project.steps.length;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _dpInk;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(
            _project.title,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.mic_none_rounded),
              tooltip: _dpT(context, 'Smart-Eingabe / Diktat', 'Smart input'),
              onPressed: () async {
                final parsed = await showDialog<SmartParseResult>(
                  context: context,
                  builder: (_) => const SmartQuickCaptureDialog(),
                );
                if (parsed == null || parsed.isEmpty || !mounted) return;
                final newSteps = [
                  ..._project.steps,
                  ...parsed.doneSteps
                      .map((t) => ProjectStep(title: t, isDone: true)),
                  ...parsed.openSteps
                      .map((t) => ProjectStep(title: t, isDone: false)),
                ];
                await _updateProject(_project.copyWith(steps: newSteps));
                for (final n in parsed.notes) {
                  await widget.store.saveNote(
                    _project.id,
                    ProjectNote(
                      id: 'sn-${DateTime.now().microsecondsSinceEpoch}',
                      projectId: _project.id,
                      content: n,
                      createdAt: DateTime.now(),
                    ),
                  );
                }
                await _loadActivity();
              },
            ),
            IconButton(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              tooltip: _dpT(
                context,
                'Baubericht (PDF/HTML) exportieren',
                'Export build report',
              ),
              onPressed: () async {
                try {
                  final file = await BuildReportExporter.saveReportFile(
                    project: _project,
                    materials: widget.materials,
                    notes: _notes,
                  );
                  await Clipboard.setData(ClipboardData(text: file.path));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Baubericht gespeichert (Pfad kopiert): ${file.path}',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Export fehlgeschlagen: $e'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
            ),
            if ((widget.store.customization.projectShareCodes[_project.id] ?? '')
                .isNotEmpty)
              IconButton(
                icon: const Icon(Icons.cloud_sync_rounded),
                tooltip: _dpT(
                  context,
                  'Live mit Freunden synchronisieren',
                  'Live sync with friends',
                ),
                onPressed: _syncSharedProjectLive,
              ),
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: _dpT(context, 'Mit Projekt-Code teilen', 'Share with project code'),
              onPressed: _shareWithProjectCode,
            ),
            IconButton(
              icon: const Icon(Icons.description_outlined),
              tooltip: _dpT(context, 'Bauanleitung exportieren', 'Export guide'),
              onPressed: _exportWorkshopGuide,
            ),
            if (widget.onEditProject != null)
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Projekt bearbeiten',
                onPressed: _handleEdit,
              ),
            if (widget.onDeleteProject != null)
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Color(0xFFFF2E63)),
                tooltip: 'Projekt löschen',
                onPressed: _handleDelete,
              ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(62),
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: isDark
                    ? scheme.surfaceContainerHigh
                    : const Color(0xFFEEF0FF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderStrong, width: 2),
              ),
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderStrong, width: 1.5),
                ),
                labelColor: Colors.white,
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
                unselectedLabelColor:
                    isDark ? Colors.white70 : _dpInk,
                unselectedLabelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
                tabs: [
                  Tab(
                    height: 40,
                    iconMargin: const EdgeInsets.only(bottom: 2),
                    icon: const Icon(Icons.layers_outlined, size: 16),
                    text:
                        '${_dpT(context, 'Übersicht', 'Overview')} ($doneSteps/$totalSteps)',
                  ),
                  Tab(
                    height: 40,
                    iconMargin: const EdgeInsets.only(bottom: 2),
                    icon: const Icon(Icons.sticky_note_2_outlined, size: 16),
                    text:
                        '${_dpT(context, 'Notizen', 'Notes')} (${_notes.length})',
                  ),
                  Tab(
                    height: 40,
                    iconMargin: const EdgeInsets.only(bottom: 2),
                    icon: const Icon(Icons.chat_bubble_outline, size: 16),
                    text:
                        '${_dpT(context, 'Anmerkungen', 'Comments')} (${_comments.length})',
                  ),
                  Tab(
                    height: 40,
                    iconMargin: const EdgeInsets.only(bottom: 2),
                    icon: const Icon(Icons.timeline_rounded, size: 16),
                    text: 'Timeline (${_timeline.length})',
                  ),
                ],
              ),
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _buildOverviewTab(context),
            _buildNotesTab(context),
            _buildCommentsTab(context),
            _buildTimelineTab(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroBanner(
    BuildContext context,
    int percent,
    int doneSteps,
    int totalSteps,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _dpInk;
    final hasPhoto = _project.photoPaths.isNotEmpty;
    final statusBg = _dpStatusBgColor(_project.status);
    final statusFg = _dpStatusFgColor(_project.status);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: hasPhoto
              ? [Colors.black87, scheme.primary.withValues(alpha: 0.85)]
              : [
                  scheme.primary,
                  Color.lerp(scheme.secondary, const Color(0xFFBD0041), 0.42)!,
                ],
        ),
        border: Border(
          bottom: BorderSide(color: borderStrong, width: 2),
        ),
      ),
      child: Stack(
        children: [
          if (hasPhoto)
            Positioned.fill(
              child: Image.file(
                File(_project.photoPaths.first),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
            ),
          if (hasPhoto)
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.25),
                      Colors.black.withValues(alpha: 0.72),
                    ],
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: _cycleStatus,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusBg,
                                    borderRadius: BorderRadius.circular(999),
                                    border:
                                        Border.all(color: _dpInk, width: 2),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: _dpInk,
                                        blurRadius: 0,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.refresh_rounded,
                                        size: 14,
                                        color: statusFg,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        _dpStatusLabel(
                                          context,
                                          _project.status,
                                        ),
                                        style: TextStyle(
                                          color: statusFg,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              _heroPill(
                                Icons.category_outlined,
                                _project.category ?? 'Allgemein',
                              ),
                              if (_project.targetDate != null)
                                _heroPill(
                                  Icons.event_outlined,
                                  'Ziel: ${_dpFormatDate(_project.targetDate!)}',
                                ),
                              if (_project.cost != null)
                                _heroPill(
                                  Icons.euro_outlined,
                                  '${_project.cost!.toStringAsFixed(2)} €',
                                ),
                              if (_project.timeSpentHours != null)
                                _heroPill(
                                  Icons.schedule_outlined,
                                  '${_project.timeSpentHours} Std.',
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: percent >= 100
                                ? const Color(0xFF00C853)
                                : const Color(0xFFFFB800),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _dpInk, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: _dpInk,
                                blurRadius: 0,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '$percent%',
                                style: const TextStyle(
                                  color: _dpInk,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  height: 1.05,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                '$doneSteps / $totalSteps',
                                style: const TextStyle(
                                  color: _dpInk,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      height: 14,
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827).withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _dpInk, width: 2),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: _project.progress,
                          minHeight: 10,
                          backgroundColor: Colors.transparent,
                          color: percent >= 100
                              ? const Color(0xFF00C853)
                              : const Color(0xFFFFB800),
                        ),
                      ),
                    ),
                    if (_project.tags.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      MouseRegion(
                        onEnter: (_) => setState(() => _tagsHovered = true),
                        onExit: (_) => setState(() => _tagsHovered = false),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () =>
                                  setState(() => _tagsPinned = !_tagsPinned),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _dpInk,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.28),
                                    width: 1.4,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.tag_rounded,
                                      size: 13,
                                      color: Color(0xFFFFB800),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '# Tags (${_project.tags.length})',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      (_tagsHovered || _tagsPinned)
                                          ? Icons.expand_less_rounded
                                          : Icons.expand_more_rounded,
                                      size: 14,
                                      color: Colors.white70,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.topLeft,
                              child: (_tagsHovered || _tagsPinned)
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: _project.tags
                                            .map(
                                              (t) => Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 9,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: _dpInk,
                                                  borderRadius:
                                                      BorderRadius.circular(999),
                                                  border: Border.all(
                                                    color: Colors.white
                                                        .withValues(alpha: 0.25),
                                                    width: 1.2,
                                                  ),
                                                ),
                                                child: Text(
                                                  '#$t',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroPill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _dpInk, width: 2),
        boxShadow: const [
          BoxShadow(
            color: _dpInk,
            blurRadius: 0,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: _dpInk),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: _dpInk,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabScrollView({
    required ScrollController controller,
    required List<Widget> children,
  }) {
    final doneSteps = _project.steps.where((s) => s.isDone).length;
    final totalSteps = _project.steps.length;
    final percent = (_project.progress * 100).round();
    return Scrollbar(
      controller: controller,
      thumbVisibility: true,
      interactive: true,
      child: ListView(
        controller: controller,
        padding: EdgeInsets.zero,
        children: [
          _buildHeroBanner(context, percent, doneSteps, totalSteps),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 24, 36),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── TAB 1: Übersicht, Schritte, Fotos & Materialien ────────────────────

  Widget _buildOverviewTab(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _dpInk;
    final tactileShadow = BoxShadow(
      color: isDark ? Colors.black.withValues(alpha: 0.55) : _dpInk,
      blurRadius: 0,
      offset: const Offset(0, 4),
    );
    final unassigned = widget.materials
        .where((m) => !_project.materials.any((u) => u.materialId == m.id))
        .toList();

    return _buildTabScrollView(
      controller: _overviewScroll,
      children: [
        // Stitch Amber-Soft Anker: „Wo ich aufgehört habe“
        Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF3A2A05) : const Color(0xFFFFDEA8),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderStrong, width: 2),
            boxShadow: [tactileShadow],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.bookmark_rounded,
                      color: isDark
                          ? const Color(0xFFFFB800)
                          : const Color(0xFF271900),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _dpT(
                          context,
                          'Wo ich aufgehört habe',
                          'Where I left off',
                        ),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: isDark
                                  ? const Color(0xFFFFDEA8)
                                  : const Color(0xFF271900),
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _dpInk,
                        foregroundColor: Colors.white,
                        side: BorderSide(
                          color: isDark ? Colors.white24 : _dpInk,
                          width: 2,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      onPressed: _saveWhereILeftOff,
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: Text(_dpT(context, 'Speichern', 'Save')),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _leftOffController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText:
                        'Nächster Schritt beim Weitermachen (z. B. „Reihe 14, Kante noch schleifen“)',
                    filled: true,
                    fillColor: isDark ? scheme.surface : Colors.white,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Stitch Werkzeuge: Dunkle Werkstatt-Stoppuhr + Taktiler Zähler
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            final timerCard = Container(
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.28)
                      : _dpInk,
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isDark ? Colors.black54 : scheme.primary,
                    blurRadius: 0,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.timer_rounded,
                          color: Color(0xFFFFB800),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _dpT(context, 'Session-Timer', 'Session timer'),
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: const Color(0xFFFFB800),
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ),
                        if (_timerRunning)
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Color(0xFF00C853),
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _formatDuration(_sessionElapsed),
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.0,
                          ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: _timerRunning
                                ? const Color(0xFFFF2E63)
                                : const Color(0xFF00C853),
                            foregroundColor:
                                _timerRunning ? Colors.white : _dpInk,
                            side: const BorderSide(
                              color: Colors.white24,
                              width: 2,
                            ),
                          ),
                          onPressed: _toggleTimer,
                          icon: Icon(
                            _timerRunning
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 18,
                          ),
                          label: Text(_timerRunning ? 'Pause' : 'Start'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: _sessionElapsed.inSeconds > 0
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.14),
                            foregroundColor: _sessionElapsed.inSeconds > 0
                                ? _dpInk
                                : Colors.white54,
                            side: const BorderSide(
                              color: Colors.white24,
                              width: 2,
                            ),
                          ),
                          onPressed: _sessionElapsed.inSeconds > 0
                              ? _logSessionTime
                              : null,
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Zeit übernehmen'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );

            final counterCard = Container(
              decoration: BoxDecoration(
                color: isDark ? scheme.surface : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderStrong, width: 2),
                boxShadow: [tactileShadow],
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.pin_outlined, color: scheme.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _dpT(context, 'Zähler', 'Counter'),
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                        ),
                        if (_project.counterValue > 0)
                          TextButton(
                            onPressed: () => _updateProject(
                              _project.copyWith(counterValue: 0),
                            ),
                            child: const Text('Reset'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: _project.counterValue > 0
                                ? const Color(0xFFFFD9DC)
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderStrong, width: 2),
                            boxShadow: isDark
                                ? null
                                : const [
                                    BoxShadow(
                                      color: _dpInk,
                                      blurRadius: 0,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                          ),
                          child: IconButton(
                            iconSize: 26,
                            color: _dpInk,
                            tooltip: _dpT(
                              context,
                              'Zähler verringern',
                              'Decrease counter',
                            ),
                            onPressed: _project.counterValue > 0
                                ? () => _updateProject(
                                      _project.copyWith(
                                        counterValue: _project.counterValue - 1,
                                      ),
                                    )
                                : null,
                            icon: const Icon(Icons.remove_rounded),
                          ),
                        ),
                        Text(
                          '${_project.counterValue}',
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                color: scheme.onSurface,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                        ),
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFB800),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderStrong, width: 2),
                            boxShadow: isDark
                                ? null
                                : const [
                                    BoxShadow(
                                      color: _dpInk,
                                      blurRadius: 0,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                          ),
                          child: IconButton(
                            iconSize: 26,
                            color: _dpInk,
                            tooltip: _dpT(
                              context,
                              'Zähler erhöhen',
                              'Increase counter',
                            ),
                            onPressed: () => _updateProject(
                              _project.copyWith(
                                counterValue: _project.counterValue + 1,
                              ),
                            ),
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );

            if (compact) {
              return Column(
                children: [
                  timerCard,
                  const SizedBox(height: 12),
                  counterCard,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: timerCard),
                const SizedBox(width: 12),
                Expanded(child: counterCard),
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // Metrik-Karten (Schicht 1: Kompakter Überblick)
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _MetricBadge(
              icon: Icons.check_circle_outline,
              label: 'Schritte',
              value:
                  '${_project.steps.where((s) => s.isDone).length}/${_project.steps.length}',
            ),
            _MetricBadge(
              icon: Icons.inventory_2_outlined,
              label: 'Materialien',
              value: '${_project.materials.length}',
            ),
            _MetricBadge(
              icon: Icons.photo_library_outlined,
              label: 'Fotos',
              value: '${_project.photoPaths.length}',
            ),
            _MetricBadge(
              icon: Icons.sticky_note_2_outlined,
              label: 'Notizen',
              value: '${_notes.length}',
            ),
            _MetricBadge(
              icon: Icons.chat_bubble_outline,
              label: 'Anmerkungen',
              value: '${_comments.length}',
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Schicht 2: Arbeitsschritte
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.checklist_rounded, color: _dpBlue),
                    const SizedBox(width: 8),
                    Text(
                      _dpT(context, 'Arbeitsschritte', 'Steps'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_project.steps.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Noch keine Arbeitsschritte angelegt.',
                      style: TextStyle(color: _dpMuted),
                    ),
                  )
                else
                  ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: true,
                    itemCount: _project.steps.length,
                    onReorder: (oldIndex, newIndex) async {
                      HapticFeedback.selectionClick();
                      final steps = List<ProjectStep>.from(_project.steps);
                      if (newIndex > oldIndex) {
                        newIndex -= 1;
                      }
                      final moved = steps.removeAt(oldIndex);
                      steps.insert(newIndex, moved);
                      await _updateProject(_project.copyWith(steps: steps));
                    },
                    itemBuilder: (context, i) {
                      final step = _project.steps[i];
                      final stepScheme = Theme.of(context).colorScheme;
                      final stepDark =
                          Theme.of(context).brightness == Brightness.dark;
                      final stepBorder = stepDark
                          ? Colors.white.withValues(alpha: 0.26)
                          : _dpInk;
                      final doneBg = stepDark
                          ? const Color(0xFF08381A)
                          : const Color(0xFFC6FFC6);
                      final doneFg = stepDark
                          ? const Color(0xFFC6FFC6)
                          : const Color(0xFF002108);
                      return Container(
                        key: ValueKey('step_${i}_${step.title}'),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: step.isDone
                              ? doneBg
                              : (stepDark
                                  ? stepScheme.surfaceContainerLow
                                  : Colors.white),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: stepBorder, width: 2),
                          boxShadow: stepDark
                              ? null
                              : const [
                                  BoxShadow(
                                    color: _dpInk,
                                    blurRadius: 0,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                        ),
                        child: ListTile(
                          dense: true,
                          leading: Semantics(
                            label: step.title,
                            child: Checkbox(
                              value: step.isDone,
                              activeColor: const Color(0xFF00C853),
                              checkColor: _dpInk,
                              side: BorderSide(color: stepBorder, width: 2),
                              onChanged: (v) async {
                                final checked = v ?? false;
                                final steps =
                                    List<ProjectStep>.from(_project.steps);
                                steps[i] = steps[i].copyWith(isDone: checked);
                                final allDone = steps.isNotEmpty &&
                                    steps.every((s) => s.isDone);
                                if (allDone && checked) {
                                  HapticFeedback.mediumImpact();
                                } else {
                                  HapticFeedback.lightImpact();
                                }
                                await _updateProject(
                                  _project.copyWith(steps: steps),
                                );
                                if (allDone && checked && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        _dpT(
                                          context,
                                          'Alle Arbeitsschritte erledigt! 🎉',
                                          'All steps completed! 🎉',
                                        ),
                                      ),
                                      behavior: SnackBarBehavior.floating,
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                          title: Text(
                            step.title,
                            style: TextStyle(
                              color: step.isDone ? doneFg : stepScheme.onSurface,
                              decoration: step.isDone
                                  ? TextDecoration.lineThrough
                                  : null,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: step.dueDate != null
                              ? Text(
                                  'Fällig: ${_dpFormatDate(step.dueDate!)}',
                                  style: const TextStyle(
                                      fontSize: 11, color: _dpMuted),
                                )
                              : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon:
                                    const Icon(Icons.calendar_today, size: 16),
                                tooltip: 'Fälligkeitsdatum wählen',
                                onPressed: () async {
                                  final now = DateTime.now();
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: step.dueDate ?? now,
                                    firstDate: DateTime(now.year - 5),
                                    lastDate: DateTime(now.year + 10),
                                  );
                                  if (picked != null) {
                                    final steps =
                                        List<ProjectStep>.from(_project.steps);
                                    steps[i] =
                                        steps[i].copyWith(dueDate: picked);
                                    await _updateProject(
                                      _project.copyWith(steps: steps),
                                    );
                                  }
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    size: 18, color: Colors.red),
                                tooltip: 'Schritt löschen',
                                onPressed: () async {
                                  final steps =
                                      List<ProjectStep>.from(_project.steps)
                                        ..removeAt(i);
                                  await _updateProject(
                                    _project.copyWith(steps: steps),
                                  );
                                },
                              ),
                              const SizedBox(width: 24),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newStepController,
                        decoration: InputDecoration(
                          hintText: 'Neuer Arbeitsschritt…',
                          border: const OutlineInputBorder(),
                          isDense: true,
                          suffixIcon: _newStepDueDate != null
                              ? IconButton(
                                  tooltip: _dpT(
                                    context,
                                    'Fälligkeitsdatum entfernen (${_dpFormatDate(_newStepDueDate!)})',
                                    'Clear due date (${_dpFormatDate(_newStepDueDate!)})',
                                  ),
                                  icon: Icon(
                                    Icons.event_available,
                                    size: 18,
                                    color: Theme.of(context).colorScheme.primary,
                                  ),
                                  onPressed: () =>
                                      setState(() => _newStepDueDate = null),
                                )
                              : null,
                        ),
                        onSubmitted: (_) => _addStep(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(Icons.calendar_today_outlined),
                      tooltip: 'Fälligkeitsdatum setzen',
                      onPressed: _pickNewStepDueDate,
                    ),
                    FilledButton.icon(
                      onPressed: _addStep,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Schritt'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Schicht 3: Materialien
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.inventory_2_outlined, color: _dpBlue),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Zugeordnete Materialien',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (unassigned.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: _assignMaterial,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Zuordnen'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_project.materials.isEmpty)
                  const Text(
                    'Keine Materialien zugeordnet.',
                    style: TextStyle(color: _dpMuted),
                  )
                else
                  for (final usage in _project.materials)
                    Builder(builder: (_) {
                      final mat = widget.materials
                          .where((m) => m.id == usage.materialId)
                          .firstOrNull;
                      final onHand = mat?.quantity ?? 0;
                      final missing = (usage.quantity - onHand)
                          .clamp(0, double.infinity)
                          .toDouble();
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          missing > 0
                              ? Icons.warning_amber_rounded
                              : Icons.check_circle_outline,
                          color: missing > 0 ? _dpThread : _dpBlue,
                        ),
                        title: Text(mat?.name ?? 'Unbekanntes Material'),
                        subtitle: Text(
                          '${usage.quantity} ${mat?.unit ?? ''} benötigt · '
                          '$onHand ${mat?.unit ?? ''} im Vorrat'
                          '${missing > 0 ? ' · $missing fehlen' : ''}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.remove_circle_outline,
                              color: Colors.red),
                          tooltip: 'Zuordnung entfernen',
                          onPressed: () async {
                            await _updateProject(
                              _project.copyWith(
                                materials: _project.materials
                                    .where((u) =>
                                        u.materialId != usage.materialId)
                                    .toList(),
                              ),
                            );
                          },
                        ),
                      );
                    }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Schicht 4: Fotos-Galerie
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.photo_library_outlined, color: _dpBlue),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Fotos',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _addPhoto,
                      icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                      label: const Text('Foto hinzufügen'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_project.photoPaths.isEmpty)
                  const Text(
                    'Noch keine Projektfotos vorhanden.',
                    style: TextStyle(color: _dpMuted),
                  )
                else
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (var i = 0; i < _project.photoPaths.length; i++)
                        Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.file(
                                File(_project.photoPaths[i]),
                                width: 112,
                                height: 112,
                                fit: BoxFit.cover,
                                semanticLabel:
                                    '${_dpT(context, 'Projektfoto', 'Project photo')} ${i + 1}',
                                errorBuilder: (context, error, stack) =>
                                    Container(
                                  width: 112,
                                  height: 112,
                                  color: _dpBlueWash,
                                  child: const Icon(
                                    Icons.broken_image_outlined,
                                    color: _dpBlue,
                                    size: 32,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 4,
                              right: 4,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () async {
                                    final photos = List<String>.from(
                                      _project.photoPaths,
                                    )..removeAt(i);
                                    await _updateProject(
                                      _project.copyWith(photoPaths: photos),
                                    );
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Icon(Icons.close,
                                        color: Colors.white, size: 16),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── TAB 2: Notizen ─────────────────────────────────────────────────────

  Widget _buildNotesTab(BuildContext context) {
    return _buildTabScrollView(
      controller: _notesScroll,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Neue Notiz',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Gedanken, Maße, Ideen oder nächste Schritte festhalten…',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _addNote,
                    icon: const Icon(Icons.note_add_outlined, size: 18),
                    label: const Text('Notiz speichern'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (_loadingActivity)
          const Center(child: CircularProgressIndicator())
        else if (_notes.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Noch keine Notizen zu diesem Projekt.',
                style: TextStyle(color: _dpMuted),
              ),
            ),
          )
        else
          for (final note in _notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.sticky_note_2_outlined,
                              size: 18, color: _dpBlue),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${_dpFormatDateTime(note.createdAt)}'
                              '${note.updatedAt != null ? ' · bearbeitet' : ''}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined,
                                size: 18, color: _dpBlue),
                            tooltip: 'Notiz bearbeiten',
                            onPressed: () => _editNote(note),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                size: 18, color: Colors.red),
                            tooltip: 'Notiz löschen',
                            onPressed: () => _deleteNote(note.id),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        note.content,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }

  // ── TAB 3: Anmerkungen (Kommentare) ────────────────────────────────────

  Widget _buildCommentsTab(BuildContext context) {
    return _buildTabScrollView(
      controller: _commentsScroll,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Neue Anmerkung',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (_project.steps.isNotEmpty) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: _selectedStepForComment,
                    decoration: const InputDecoration(
                      labelText: 'Bezug (optional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Gesamtes Projekt'),
                      ),
                      ..._project.steps.map(
                        (s) => DropdownMenuItem<String?>(
                          value: s.title,
                          child: Text('Schritt: ${s.title}'),
                        ),
                      ),
                    ],
                    onChanged: (v) =>
                        setState(() => _selectedStepForComment = v),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: _commentController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Anmerkung oder Rückmeldung schreiben…',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _addComment,
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Anmerkung hinzufügen'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (_loadingActivity)
          const Center(child: CircularProgressIndicator())
        else if (_comments.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Noch keine Anmerkungen zu diesem Projekt.',
                style: TextStyle(color: _dpMuted),
              ),
            ),
          )
        else
          for (final c in _comments)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: _dpBlueWash,
                            child: Text(
                              c.authorName.isNotEmpty
                                  ? c.authorName[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _dpBlue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.authorName,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontSize: 13),
                                ),
                                Text(
                                  _dpFormatDateTime(c.createdAt),
                                  style:
                                      Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (c.stepId != null && c.stepId!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: _DetailChip(
                                label: c.stepId!,
                                icon: Icons.subdirectory_arrow_right,
                              ),
                            ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                size: 18, color: Colors.red),
                            tooltip: 'Anmerkung löschen',
                            onPressed: () => _deleteComment(c.id),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SelectableText(
                        c.text,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }

  // ── TAB 4: Chronologische Timeline ─────────────────────────────────────

  Widget _buildTimelineTab(BuildContext context) {
    final entries = <ProjectTimelineEntry>[..._timeline];
    if (_project.updatedAt != null) {
      entries.add(
        ProjectTimelineEntry(
          type: 'milestone',
          timestamp: _project.updatedAt!,
          title: 'Zuletzt aktualisiert',
          subtitle: 'Status: ${_project.status.label}',
          content:
              '${_project.steps.where((s) => s.isDone).length} von ${_project.steps.length} Arbeitsschritten erledigt.',
        ),
      );
    }
    entries.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    return _buildTabScrollView(
      controller: _timelineScroll,
      children: [
        if (_loadingActivity)
          const Center(child: CircularProgressIndicator())
        else if (entries.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Noch keine Aktivitäten in der Timeline.',
                style: TextStyle(color: _dpMuted),
              ),
            ),
          )
        else
          for (var i = 0; i < entries.length; i++)
            _TimelineNode(
              entry: entries[i],
              isLast: i == entries.length - 1,
            ),
      ],
    );
  }
}

class _TimelineNode extends StatelessWidget {
  const _TimelineNode({required this.entry, required this.isLast});

  final ProjectTimelineEntry entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final isNote = entry.type == 'note';
    final isMilestone = entry.type == 'milestone';
    final scheme = Theme.of(context).colorScheme;
    final Color color = isMilestone
        ? scheme.secondary
        : isNote
            ? scheme.primary
            : Colors.teal;
    final IconData icon = isMilestone
        ? Icons.flag_outlined
        : isNote
            ? Icons.sticky_note_2_outlined
            : Icons.chat_bubble_outline;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 38,
            child: Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: color.withValues(alpha: 0.5)),
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: _dpLine,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.title,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontSize: 14),
                            ),
                          ),
                          Text(
                            _dpFormatDateTime(entry.timestamp),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                      if (entry.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          entry.subtitle,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _dpMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      SelectableText(
                        entry.content,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricBadge extends StatelessWidget {
  const _MetricBadge({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderStrong =
        isDark ? Colors.white.withValues(alpha: 0.26) : _dpInk;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? scheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderStrong, width: 2),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: _dpInk,
                  blurRadius: 0,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderStrong, width: 1.5),
            ),
            child: Icon(
              icon,
              size: 14,
              color: isDark ? Colors.white : _dpInk,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white70 : _dpMuted,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: scheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailChip extends StatelessWidget {
  const _DetailChip({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: _dpCanvas,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _dpLine),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: _dpMuted),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: _dpInk,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailEditNoteDialog extends StatefulWidget {
  const _DetailEditNoteDialog({required this.initialContent});

  final String initialContent;

  @override
  State<_DetailEditNoteDialog> createState() => _DetailEditNoteDialogState();
}

class _DetailEditNoteDialogState extends State<_DetailEditNoteDialog> {
  late final _controller = TextEditingController(text: widget.initialContent);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Notiz bearbeiten'),
      content: TextField(
        controller: _controller,
        maxLines: 4,
        decoration: const InputDecoration(border: OutlineInputBorder()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () {
            final text = _controller.text.trim();
            if (text.isNotEmpty) Navigator.of(context).pop(text);
          },
          child: const Text('Speichern'),
        ),
      ],
    );
  }
}

class _DetailAssignMaterialDialog extends StatefulWidget {
  const _DetailAssignMaterialDialog({required this.unassigned});

  final List<CraftMaterial> unassigned;

  @override
  State<_DetailAssignMaterialDialog> createState() =>
      _DetailAssignMaterialDialogState();
}

class _DetailAssignMaterialDialogState
    extends State<_DetailAssignMaterialDialog> {
  CraftMaterial? _selected;
  final _quantityController = TextEditingController(text: '1');

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Material zuordnen'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<CraftMaterial>(
            initialValue: _selected,
            hint: const Text('Material auswählen'),
            items: widget.unassigned
                .map((m) => DropdownMenuItem(
                      value: m,
                      child: Text('${m.name} (${m.quantity} ${m.unit})'),
                    ))
                .toList(),
            onChanged: (v) => setState(() => _selected = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _quantityController,
            decoration: const InputDecoration(labelText: 'Menge'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () {
            if (_selected == null) return;
            final qty = double.tryParse(
                  _quantityController.text.trim().replaceAll(',', '.'),
                ) ??
                0;
            if (qty <= 0) return;
            Navigator.of(context).pop(
              ProjectMaterialUsage(
                materialId: _selected!.id,
                quantity: qty,
              ),
            );
          },
          child: const Text('Zuordnen'),
        ),
      ],
    );
  }
}
