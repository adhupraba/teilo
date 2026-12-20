import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart';
import 'package:teilo/features/expenses/presentation/widgets/expense_party.dart';
import 'package:teilo/features/groups/data/groups_repository.dart'
    show groupsClockProvider;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Comments card on Expense detail with composer and own-comment actions.
class CommentsSection extends ConsumerStatefulWidget {
  /// Creates the comments card for [expenseId].
  const new({
    super.key,
    required this.expenseId,
    required this.profiles,
    required this.currentUserId,
    required this.readOnly,
  });

  /// Owning expense id.
  final String expenseId;

  /// Cached profiles used for commenter names and avatars.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Whether the group is read-only (left) so composer and actions are hidden.
  final bool readOnly;

  @override
  ConsumerState<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends ConsumerState<CommentsSection> {
  final TextEditingController _composerController = TextEditingController();
  final TextEditingController _editController = TextEditingController();
  String? _editingId;
  String? _error;
  String? _busyId;
  final Map<String, ExpenseCommentRowData> _exitingRows =
      <String, ExpenseCommentRowData>{};
  final Map<String, int> _exitingIndices = <String, int>{};
  final Set<String> _exitingIds = <String>{};

  @override
  void initState() {
    super.initState();
    _composerController.addListener(_onComposerChanged);
    _editController.addListener(_onComposerChanged);
  }

  @override
  void dispose() {
    _composerController
      ..removeListener(_onComposerChanged)
      ..dispose();
    _editController
      ..removeListener(_onComposerChanged)
      ..dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CommentsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expenseId != oldWidget.expenseId) {
      _editingId = null;
      _error = null;
      _busyId = null;
      _exitingRows.clear();
      _exitingIndices.clear();
      _exitingIds.clear();
    }
    if (widget.readOnly && !oldWidget.readOnly) {
      _editingId = null;
      _error = null;
      _busyId = null;
    }
  }

  void _onComposerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  bool _validBody(String raw) {
    final trimmed = raw.trim();
    return trimmed.isNotEmpty && trimmed.runes.length <= 2000;
  }

  Future<void> _post() async {
    final body = _composerController.text;
    if (widget.readOnly || !_validBody(body) || _busyId != null) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busyId = 'composer';
      _error = null;
    });
    try {
      await ref
          .read(expensesRepositoryProvider)
          .createComment(widget.expenseId, body);
      if (!mounted) {
        return;
      }
      _composerController.clear();
      setState(() {
        _busyId = null;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _busyId = null;
        _error = l10n.errorUnknown;
      });
    }
  }

  void _startEdit(ExpenseCommentRowData row) {
    if (widget.readOnly) {
      return;
    }
    setState(() {
      _editingId = row.comment.id;
      _editController.text = row.comment.body;
      _editController.selection = TextSelection.collapsed(
        offset: row.comment.body.length,
      );
      _error = null;
    });
  }

  void _cancelEdit() {
    setState(() {
      _editingId = null;
      _editController.clear();
      _error = null;
    });
  }

  Future<void> _saveEdit(ExpenseCommentRowData row) async {
    final body = _editController.text;
    if (widget.readOnly || !_validBody(body) || _busyId != null) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busyId = row.comment.id;
      _error = null;
    });
    try {
      await ref
          .read(expensesRepositoryProvider)
          .updateComment(row.comment.id, body, row.comment.serverVersion);
      if (!mounted) {
        return;
      }
      setState(() {
        _busyId = null;
        _editingId = null;
        _editController.clear();
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _busyId = null;
        _error = l10n.errorUnknown;
      });
    }
  }

  Future<void> _delete(ExpenseCommentRowData row, {required int index}) async {
    if (widget.readOnly || _busyId != null) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final id = row.comment.id;
    setState(() {
      _busyId = id;
      _error = null;
      _exitingRows[id] = row;
      _exitingIndices[id] = index;
      _exitingIds.add(id);
    });
    try {
      await ref
          .read(expensesRepositoryProvider)
          .deleteComment(id, row.comment.serverVersion);
      if (!mounted) {
        return;
      }
      final reducedMotion = TeiloMotion.resolve(context).reducedMotion;
      setState(() {
        _busyId = null;
        if (_editingId == id) {
          _editingId = null;
          _editController.clear();
        }
      });
      if (reducedMotion) {
        _finishExit(id);
      }
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _busyId = null;
        _error = l10n.errorUnknown;
        _exitingIds.remove(id);
        _exitingRows.remove(id);
        _exitingIndices.remove(id);
      });
    }
  }

  void _finishExit(String id) {
    if (!mounted) {
      return;
    }
    if (!_exitingIds.contains(id) && !_exitingRows.containsKey(id)) {
      return;
    }
    setState(() {
      _exitingIds.remove(id);
      _exitingRows.remove(id);
      _exitingIndices.remove(id);
      if (_editingId == id) {
        _editingId = null;
        _editController.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rows =
        ref.watch(expenseCommentsProvider(widget.expenseId)).value ??
        const <ExpenseCommentRowData>[];
    final now = ref.watch(groupsClockProvider).now().toLocal();
    final composerValid = _validBody(_composerController.text);
    final displayRows =
        <({ExpenseCommentRowData row, bool exiting, int order})>[];
    final seenIds = <String>{};
    for (var index = 0; index < rows.length; index++) {
      final row = rows[index];
      final id = row.comment.id;
      seenIds.add(id);
      displayRows.add((
        row: row,
        exiting: _exitingIds.contains(id),
        order: index,
      ));
    }
    final pendingExits =
        _exitingRows.entries
            .where((entry) => !seenIds.contains(entry.key))
            .toList()
          ..sort((first, second) {
            final a = _exitingIndices[first.key] ?? 0;
            final b = _exitingIndices[second.key] ?? 0;
            return a.compareTo(b);
          });
    for (final entry in pendingExits) {
      final raw = _exitingIndices[entry.key] ?? displayRows.length;
      final target = raw.clamp(0, displayRows.length);
      displayRows.insert(target, (row: entry.value, exiting: true, order: raw));
    }
    return TeiloTile(
      key: const Key('expense-detail-comments'),
      borderRadius: TeiloRadii.xl,
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x8,
        TeiloSpacing.x7,
        TeiloSpacing.x8,
        TeiloSpacing.x5,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.expenseCommentsTitle.toUpperCase(),
                  style: TeiloTypography.labelMono.copyWith(
                    color: TeiloColors.paper,
                  ),
                ),
              ),
              Text(
                rows.length.toString().padLeft(2, '0'),
                key: const Key('comments-count'),
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.faint,
                ),
              ),
            ],
          ),
          const SizedBox(height: TeiloSpacing.x2),
          if (displayRows.isEmpty)
            const SizedBox(height: TeiloSpacing.x2)
          else
            for (final item in displayRows)
              _CommentMotion(
                key: ValueKey<String>('comment-motion-${item.row.comment.id}'),
                exiting: item.exiting,
                onExitComplete: () => _finishExit(item.row.comment.id),
                child: FlashOnChange(
                  trigger:
                      '${item.row.comment.updatedAt.microsecondsSinceEpoch}:'
                      '${item.row.pending}',
                  highlight: item.exiting,
                  borderRadius: TeiloBorders.all(TeiloRadii.xl),
                  child: _CommentRow(
                    key: ValueKey<String>('comment-row-${item.row.comment.id}'),
                    row: item.row,
                    profiles: widget.profiles,
                    currentUserId: widget.currentUserId,
                    readOnly: widget.readOnly || item.exiting,
                    now: now,
                    editing:
                        !widget.readOnly &&
                        !item.exiting &&
                        _editingId == item.row.comment.id,
                    editController: _editController,
                    busy: _busyId != null || item.exiting,
                    canSaveEdit:
                        !widget.readOnly &&
                        !item.exiting &&
                        _validBody(_editController.text) &&
                        _busyId == null,
                    onStartEdit: () => _startEdit(item.row),
                    onSaveEdit: () => unawaited(_saveEdit(item.row)),
                    onCancelEdit: _cancelEdit,
                    onDelete: () =>
                        unawaited(_delete(item.row, index: item.order)),
                  ),
                ),
              ),
          if (!widget.readOnly) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x4),
            Row(
              children: <Widget>[
                Expanded(
                  child: _CommentInputField(
                    key: const Key('comment-composer-field'),
                    fieldKey: const Key('comment-input'),
                    controller: _composerController,
                    semanticLabel: l10n.expenseCommentInputLabel,
                    placeholder: l10n.expenseCommentPlaceholder,
                    onSubmitted: () => unawaited(_post()),
                  ),
                ),
                const SizedBox(width: TeiloSpacing.x4),
                TeiloKey(
                  l10n.expenseCommentPost,
                  key: const Key('comment-post'),
                  variant: TeiloKeyVariant.signal,
                  enabled: composerValid && _busyId == null,
                  onTap: composerValid ? () => unawaited(_post()) : null,
                ),
              ],
            ),
          ] else ...<Widget>[
            const SizedBox(height: TeiloSpacing.x4),
            Text(
              l10n.expenseCommentReadOnlyNote,
              key: const Key('comments-readonly-note'),
              style: TeiloTypography.hintText,
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x4),
            Text(
              _error!,
              key: const Key('comment-error'),
              style: TeiloTypography.labelMonoSmall.copyWith(
                color: TeiloColors.rose,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CommentRow extends StatelessWidget {
  const new({
    super.key,
    required this.row,
    required this.profiles,
    required this.currentUserId,
    required this.readOnly,
    required this.now,
    required this.editing,
    required this.editController,
    required this.busy,
    required this.canSaveEdit,
    required this.onStartEdit,
    required this.onSaveEdit,
    required this.onCancelEdit,
    required this.onDelete,
  });

  final ExpenseCommentRowData row;
  final Map<String, Profile> profiles;
  final String currentUserId;
  final bool readOnly;
  final DateTime now;
  final bool editing;
  final TextEditingController editController;
  final bool busy;
  final bool canSaveEdit;
  final VoidCallback onStartEdit;
  final VoidCallback onSaveEdit;
  final VoidCallback onCancelEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final comment = row.comment;
    final own = comment.authorId == currentUserId;
    final name = expenseMemberName(
      userId: comment.authorId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    );
    const bubbleRadius = BorderRadius.only(
      topLeft: Radius.elliptical(
        TeiloRadii.commentBubble,
        TeiloRadii.commentBubble,
      ),
      topRight: Radius.elliptical(TeiloRadii.lg, TeiloRadii.lg),
      bottomLeft: Radius.elliptical(TeiloRadii.lg, TeiloRadii.lg),
      bottomRight: Radius.elliptical(TeiloRadii.lg, TeiloRadii.lg),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: TeiloSpacing.x4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExpenseMemberAvatar(
            userId: comment.authorId,
            profiles: profiles,
            currentUserId: currentUserId,
          ),
          const SizedBox(width: TeiloSpacing.x5),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                TeiloSpacing.x6,
                TeiloSpacing.x5,
                TeiloSpacing.x6,
                TeiloSpacing.x5,
              ),
              decoration: BoxDecoration(
                color: TeiloColors.graphite,
                borderRadius: bubbleRadius,
                border: Border.all(color: TeiloColors.lineHairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: TeiloSpacing.x3,
                    runSpacing: TeiloSpacing.x1,
                    children: <Widget>[
                      Text(name, style: TeiloTypography.expenseCommentName),
                      Text(
                        _whenLabel(comment.createdAt, now),
                        style: TeiloTypography.labelMonoSmall.copyWith(
                          color: TeiloColors.faint,
                        ),
                      ),
                      if (row.pending)
                        Row(
                          key: ValueKey<String>(
                            'comment-pending-${comment.id}',
                          ),
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: TeiloComponentMetrics.dotSize,
                              height: TeiloComponentMetrics.dotSize,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: TeiloColors.signal,
                              ),
                            ),
                            const SizedBox(width: TeiloSpacing.x2),
                            Text(
                              l10n.syncSyncing.toUpperCase(),
                              style: TeiloTypography.labelMonoSmall.copyWith(
                                color: TeiloColors.signal,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: TeiloSpacing.x2),
                  if (editing && !readOnly)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _CommentInputField(
                          key: const Key('comment-edit-field'),
                          fieldKey: const Key('comment-edit-input'),
                          controller: editController,
                          semanticLabel: l10n.expenseCommentEditInputLabel,
                          placeholder: l10n.expenseCommentPlaceholder,
                          onSubmitted: canSaveEdit ? onSaveEdit : null,
                        ),
                        const SizedBox(height: TeiloSpacing.x3),
                        Wrap(
                          spacing: TeiloSpacing.x4,
                          runSpacing: TeiloSpacing.x2,
                          children: <Widget>[
                            TeiloTextButton(
                              l10n.expenseCommentSave,
                              key: const Key('comment-edit-save'),
                              variant: TeiloTextButtonVariant.quiet,
                              onTap: canSaveEdit ? onSaveEdit : null,
                            ),
                            TeiloTextButton(
                              l10n.cancel,
                              key: const Key('comment-edit-cancel'),
                              variant: TeiloTextButtonVariant.quiet,
                              onTap: busy ? null : onCancelEdit,
                            ),
                          ],
                        ),
                      ],
                    )
                  else ...<Widget>[
                    Text(
                      comment.body,
                      key: ValueKey<String>('comment-body-${comment.id}'),
                      style: TeiloTypography.expenseCommentBody,
                    ),
                    if (own && !readOnly) ...<Widget>[
                      const SizedBox(height: TeiloSpacing.x1),
                      Wrap(
                        spacing: TeiloSpacing.x4,
                        runSpacing: TeiloSpacing.x1,
                        children: <Widget>[
                          TeiloTextButton(
                            l10n.expenseCommentEdit,
                            key: ValueKey<String>('comment-edit-${comment.id}'),
                            variant: TeiloTextButtonVariant.quiet,
                            onTap: busy ? null : onStartEdit,
                          ),
                          TeiloTextButton(
                            l10n.expenseCommentDelete,
                            key: ValueKey<String>(
                              'comment-delete-${comment.id}',
                            ),
                            variant: TeiloTextButtonVariant.danger,
                            onTap: busy ? null : onDelete,
                          ),
                        ],
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentMotion extends StatelessWidget {
  const new({
    super.key,
    required this.exiting,
    required this.onExitComplete,
    required this.child,
  });

  final bool exiting;
  final VoidCallback onExitComplete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    final duration = exiting ? motion.exit : motion.standard;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: exiting ? 1 : 0, end: exiting ? 0 : 1),
      duration: duration,
      curve: motion.easeStandard,
      onEnd: exiting ? onExitComplete : null,
      builder: (context, value, child) {
        final t = value.clamp(0.0, 1.0);
        return SizeTransition(
          sizeFactor: AlwaysStoppedAnimation<double>(t),
          alignment: Alignment.topCenter,
          child: FadeTransition(
            opacity: AlwaysStoppedAnimation<double>(t),
            child: Transform.translate(
              offset: Offset(0, TeiloSpacing.x4 * (1 - t)),
              child: child,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

class _CommentInputField extends StatelessWidget {
  const new({
    super.key,
    required this.fieldKey,
    required this.controller,
    required this.semanticLabel,
    required this.placeholder,
    this.onSubmitted,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String semanticLabel;
  final String placeholder;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      child: Container(
        height: TeiloSizes.commentInputHeight,
        padding: const EdgeInsets.symmetric(horizontal: TeiloSpacing.x7),
        decoration: BoxDecoration(
          color: TeiloColors.graphite,
          borderRadius: TeiloBorders.all(TeiloRadii.key),
          border: Border.all(color: TeiloColors.lineHairline),
        ),
        alignment: Alignment.center,
        child: Material(
          type: MaterialType.transparency,
          child: TextField(
            key: fieldKey,
            controller: controller,
            textInputAction: TextInputAction.send,
            onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
            style: TeiloTypography.fieldValue,
            cursorColor: TeiloColors.signal,
            decoration: InputDecoration.collapsed(
              hintText: placeholder,
              hintStyle: TeiloTypography.fieldPlaceholder,
            ),
          ),
        ),
      ),
    );
  }
}

String _whenLabel(DateTime createdAt, DateTime now) {
  final local = createdAt.toLocal();
  final sameDay =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  final pattern = sameDay ? 'HH:mm' : 'd MMM';
  return DateFormat(pattern, 'en_US').format(local).toUpperCase();
}
