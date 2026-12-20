import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';

import '../../support/golden.dart';
import 'component_test_helpers.dart';

const _navTabs = <TeiloNavTab>[
  TeiloNavTab(icon: LucideIcons.layoutGrid, label: 'Groups'),
  TeiloNavTab(icon: LucideIcons.users, label: 'Friends'),
  TeiloNavTab(icon: LucideIcons.activity, label: 'Activity'),
  TeiloNavTab(icon: LucideIcons.circleUser, label: 'Account'),
];

Widget _fullScreen(Widget child) =>
    ColoredBox(color: TeiloColors.graphite, child: child);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('primitive goldens', () {
    goldenTest(
      'components_tile',
      (context) => goldenStage(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 320,
              child: TeiloTile(
                padding: EdgeInsets.all(16),
                child: Text('Lisbon Weekend'),
              ),
            ),
            SizedBox(height: 10),
            SizedBox(
              width: 320,
              child: TeiloTile(
                paper: true,
                padding: EdgeInsets.all(16),
                child: Text('Paper hero'),
              ),
            ),
          ],
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_tile_scale200',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: TeiloTile(
            padding: EdgeInsets.all(16),
            child: Text('Lisbon Weekend'),
          ),
        ),
      ),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_key',
      (context) => goldenStage(
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            TeiloKey('Default'),
            TeiloKey('Signal', variant: TeiloKeyVariant.signal),
            TeiloKey('Danger', variant: TeiloKeyVariant.danger),
            TeiloKey('Small', size: TeiloKeySize.small),
            TeiloKey('Tall', size: TeiloKeySize.tall),
            TeiloKey('Disabled', enabled: false),
            TeiloKey('Icon', icon: LucideIcons.plus),
          ],
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_key_scale200',
      (context) => goldenStage(
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            TeiloKey('Default'),
            TeiloKey('Signal', variant: TeiloKeyVariant.signal),
            TeiloKey('Tall', size: TeiloKeySize.tall),
          ],
        ),
      ),
      textScale: 2,
      phases: const [0],
    );

    final ctaPreview = goldenStage(
      const SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TeiloCta('Sign in'),
            SizedBox(height: 12),
            TeiloCta(
              'Sign in',
              state: TeiloCtaState.busy,
              onBusyLabel: 'Signing in…',
            ),
            SizedBox(height: 12),
            TeiloCta('Save', state: TeiloCtaState.disabled),
            SizedBox(height: 12),
            TeiloCta('Delete', state: TeiloCtaState.danger),
            SizedBox(height: 12),
            TeiloCta('Saved', state: TeiloCtaState.saved),
          ],
        ),
      ),
    );
    goldenTest(
      'components_cta',
      (context) => ctaPreview,
      phaseDuration: TeiloMotion.checkDelay + TeiloMotion.check,
    );
    goldenTest(
      'components_cta_reduced',
      (context) => ctaPreview,
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_cta_scale200',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloCta('Sign in'),
              SizedBox(height: 12),
              TeiloCta('Saved', state: TeiloCtaState.saved),
            ],
          ),
        ),
      ),
      textScale: 2,
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'components_text_button',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloTextButton('Forgot password?'),
              TeiloTextButton('Server', variant: TeiloTextButtonVariant.quiet),
              Text.rich(
                TextSpan(
                  text: 'New to Teilo? ',
                  children: [
                    WidgetSpan(
                      child: TeiloTextButton(
                        'Create an account',
                        variant: TeiloTextButtonVariant.inline,
                      ),
                    ),
                  ],
                ),
              ),
              TeiloTextButton(
                'Delete expense',
                variant: TeiloTextButtonVariant.danger,
              ),
              TeiloTextButton(
                'Record a payment',
                variant: TeiloTextButtonVariant.linkrow,
              ),
            ],
          ),
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_text_button_scale200',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloTextButton('Forgot password?'),
              TeiloTextButton('Server', variant: TeiloTextButtonVariant.quiet),
            ],
          ),
        ),
      ),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_field',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _FieldPreview(label: 'Email', initialText: 'bob@example.com'),
              _FieldPreview(
                label: 'Email',
                placeholder: 'you@example.com',
                helperText: 'We never share your email',
              ),
              _FieldPreview(
                label: 'Email · read-only',
                initialText: 'bob@example.com',
                readOnly: true,
              ),
              _FieldPreview(label: 'Amount', errorText: 'Required'),
            ],
          ),
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_field_scale200',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: _FieldPreview(
            label: 'Email',
            initialText: 'bob@example.com',
            helperText: 'We never share your email',
          ),
        ),
      ),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_search',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SearchPreview(placeholder: 'Search friends'),
              SizedBox(height: 10),
              _SearchPreview(initialText: 'bob', placeholder: 'Search friends'),
            ],
          ),
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_search_scale200',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: _SearchPreview(
            initialText: 'bob',
            placeholder: 'Search friends',
          ),
        ),
      ),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_segmented',
      (context) =>
          goldenStage(const SizedBox(width: 340, child: _SegmentedPreview())),
      phaseAction: (tester, phase) async {
        tester
            .state<_SegmentedPreviewState>(find.byType(_SegmentedPreview))
            .select('Percent');
        await tester.pump();
        await tester.pump(TeiloMotion.pop * phase);
      },
    );
    goldenTest(
      'components_segmented_reduced',
      (context) =>
          goldenStage(const SizedBox(width: 340, child: _SegmentedPreview())),
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_segmented_scale200',
      (context) =>
          goldenStage(const SizedBox(width: 340, child: _SegmentedPreview())),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_toggle',
      (context) => goldenStage(
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TogglePreview(),
            SizedBox(width: 24),
            TeiloToggle(true, _ignoreBool),
          ],
        ),
      ),
      phaseAction: (tester, phase) async {
        tester
            .state<_TogglePreviewState>(find.byType(_TogglePreview))
            .setValue(true);
        await tester.pump();
        await tester.pump(TeiloMotion.pop * phase);
      },
    );
    goldenTest(
      'components_toggle_reduced',
      (context) => goldenStage(
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TeiloToggle(false, _ignoreBool),
            SizedBox(width: 24),
            TeiloToggle(true, _ignoreBool),
          ],
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'components_checkbox',
      (context) => goldenStage(
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _CheckboxPreview(),
            SizedBox(width: 24),
            TeiloCheckbox(true, _ignoreBool),
          ],
        ),
      ),
      phaseAction: (tester, phase) async {
        tester
            .state<_CheckboxPreviewState>(find.byType(_CheckboxPreview))
            .setValue(true);
        await tester.pump();
        await tester.pump(TeiloMotion.standard * phase);
      },
    );
    goldenTest(
      'components_checkbox_reduced',
      (context) => goldenStage(
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TeiloCheckbox(false, _ignoreBool),
            SizedBox(width: 24),
            TeiloCheckbox(true, _ignoreBool),
          ],
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'components_stepper',
      (context) => goldenStage(
        const Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: [
            TeiloStepper('25%', _ignoreVoid, _ignoreVoid),
            TeiloStepper('€1.00', _ignoreVoid, _ignoreVoid, canInc: false),
          ],
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_stepper_scale200',
      (context) =>
          goldenStage(const TeiloStepper('25%', _ignoreVoid, _ignoreVoid)),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_amount_keypad',
      (context) => goldenStage(
        const SizedBox(
          width: 355,
          child: _KeypadPreview(initialText: '100', currencySymbol: '€'),
        ),
      ),
      phaseDuration: TeiloMotion.pulse,
    );
    goldenTest(
      'components_amount_keypad_reduced',
      (context) => goldenStage(
        const SizedBox(
          width: 355,
          child: _KeypadPreview(initialText: '100', currencySymbol: '€'),
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_amount_keypad_scale200',
      (context) => goldenStage(
        const SizedBox(
          width: 355,
          child: _KeypadPreview(initialText: '100', currencySymbol: '€'),
        ),
      ),
      textScale: 2,
      phases: const [0],
    );
  });

  group('display goldens', () {
    goldenTest(
      'components_avatar',
      (context) => goldenStage(
        const Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            TeiloAvatar('AL', TeiloTone.sig),
            TeiloAvatar('BO', TeiloTone.paper),
            TeiloAvatar('CD', TeiloTone.acid),
            TeiloAvatar('EF', TeiloTone.rose),
            TeiloAvatar('GH', TeiloTone.dim),
            TeiloAvatar('IJ', TeiloTone.sig, size: TeiloSizes.avatarSmall),
            TeiloAvatar('KL', TeiloTone.rose, size: TeiloSizes.avatarLarge),
          ],
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_avatar_scale200',
      (context) => goldenStage(
        const Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            TeiloAvatar('AL', TeiloTone.sig),
            TeiloAvatar('BO', TeiloTone.rose, size: TeiloSizes.avatarLarge),
          ],
        ),
      ),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_group_tile',
      (context) => goldenStage(
        const Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            TeiloGroupTile(code: 'LW', tone: TeiloTone.sig),
            TeiloGroupTile(code: 'TO'),
            TeiloGroupTile(code: 'FL', tone: TeiloTone.acid),
            TeiloGroupTile(code: 'DI', tone: TeiloTone.rose),
            TeiloGroupTile(
              icon: LucideIcons.plane,
              tone: TeiloTone.acid,
              size: TeiloSizes.groupTileLarge,
            ),
            TeiloGroupTile(
              code: 'S',
              tone: TeiloTone.dim,
              size: TeiloSizes.groupTileSmall,
            ),
            TeiloGroupTile(
              code: 'XL',
              tone: TeiloTone.sig,
              size: TeiloSizes.groupTileXl,
            ),
          ],
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_group_tile_scale200',
      (context) =>
          goldenStage(const TeiloGroupTile(code: 'LW', tone: TeiloTone.sig)),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_category_tile',
      (context) => goldenStage(
        const Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            TeiloCategoryTile('GN', TeiloTone.code),
            TeiloCategoryTile('FD', TeiloTone.sig),
            TeiloCategoryTile('GR', TeiloTone.paper),
            TeiloCategoryTile('TR', TeiloTone.acid),
            TeiloCategoryTile('EN', TeiloTone.rose),
            TeiloCategoryTile(
              'FD',
              TeiloTone.sig,
              size: TeiloSizes.categoryTileSmall,
            ),
          ],
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_category_tile_scale200',
      (context) => goldenStage(const TeiloCategoryTile('FD', TeiloTone.sig)),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_balance_chip',
      (context) => goldenStage(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TeiloBalanceChip('+€32.00', TeiloTone.acid),
            SizedBox(height: 4),
            TeiloBalanceChip('−¥3,050', TeiloTone.rose),
            SizedBox(height: 4),
            TeiloBalanceChip('€0.00', TeiloTone.code),
          ],
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_balance_chip_scale200',
      (context) =>
          goldenStage(const TeiloBalanceChip('+€32.00', TeiloTone.acid)),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_sync_pill',
      (context) => goldenStage(
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            TeiloSyncPill(TeiloSyncStatus.idle, 'Synced'),
            TeiloSyncPill(TeiloSyncStatus.syncing, 'Syncing'),
            TeiloSyncPill(TeiloSyncStatus.pending, '3 pending'),
            TeiloSyncPill(TeiloSyncStatus.offline, 'Offline'),
            TeiloSyncPill(TeiloSyncStatus.retrying, 'Retrying'),
          ],
        ),
      ),
      phaseDuration: TeiloMotion.pulse,
    );
    goldenTest(
      'components_sync_pill_scale200',
      (context) => goldenStage(
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            TeiloSyncPill(TeiloSyncStatus.idle, 'Synced'),
            TeiloSyncPill(TeiloSyncStatus.pending, '3 pending'),
          ],
        ),
      ),
      textScale: 2,
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_sync_pill_reduced',
      (context) => goldenStage(
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TeiloSyncPill(TeiloSyncStatus.syncing, 'Syncing'),
            TeiloSyncPill(TeiloSyncStatus.retrying, 'Retrying'),
          ],
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'components_offline_strip',
      (context) => goldenStage(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 320,
              child: TeiloOfflineStrip(
                'Offline — changes are saved on this device',
              ),
            ),
            SizedBox(height: 10),
            SizedBox(
              width: 320,
              child: TeiloOfflineStrip(
                'Could not reach the server — retrying in the background.',
                error: true,
              ),
            ),
          ],
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_offline_strip_scale200',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: TeiloOfflineStrip(
            'Offline — changes are saved on this device',
          ),
        ),
      ),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_notice_toast',
      (context) => goldenStage(
        const SizedBox(
          width: 340,
          child: TeiloNoticeToast(
            'Dinner was changed by Bob; your edit was not applied.',
            _ignoreVoid,
          ),
        ),
      ),
      phaseDuration: TeiloMotion.banner,
    );
    goldenTest(
      'components_notice_toast_reduced',
      (context) => goldenStage(
        const SizedBox(
          width: 340,
          child: TeiloNoticeToast(
            'Dinner was changed by Bob; your edit was not applied.',
            _ignoreVoid,
          ),
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_notice_toast_scale200',
      (context) => goldenStage(
        const SizedBox(
          width: 340,
          child: TeiloNoticeToast(
            'Dinner was changed by Bob; your edit was not applied.',
            _ignoreVoid,
          ),
        ),
      ),
      textScale: 2,
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'components_empty_card',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: TeiloEmptyCard(
            'No groups yet',
            'Create a group for a trip, a flat or a dinner. '
                'Every group keeps its own currency and its own ledger — '
                'nothing is added up across currencies.',
            action: TeiloKey('New group', variant: TeiloKeyVariant.signal),
          ),
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_empty_card_scale200',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: TeiloEmptyCard(
            'No groups yet',
            'Create a group for a trip, a flat or a dinner.',
            action: TeiloKey('New group', variant: TeiloKeyVariant.signal),
          ),
        ),
      ),
      textScale: 2,
      phases: const [0],
    );

    goldenTest(
      'components_split_bar',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloSplitBar([
                TeiloSplitSegment(tone: TeiloTone.sig, value: 0.5),
                TeiloSplitSegment(tone: TeiloTone.paper, value: 0.3),
                TeiloSplitSegment(tone: TeiloTone.acid, value: 0.2),
              ]),
              SizedBox(height: 16),
              TeiloSplitBar([TeiloSplitSegment(tone: TeiloTone.sig, value: 1)]),
            ],
          ),
        ),
      ),
      phaseDuration: TeiloMotion.splitBar,
    );
    goldenTest(
      'components_split_bar_reduced',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: TeiloSplitBar([
            TeiloSplitSegment(tone: TeiloTone.sig, value: 0.5),
            TeiloSplitSegment(tone: TeiloTone.rose, value: 0.5),
          ]),
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'components_stat_bar',
      (context) => goldenStage(
        const SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloStatBar(0.75, leading: true),
              SizedBox(height: 12),
              TeiloStatBar(0.45),
            ],
          ),
        ),
      ),
      phaseDuration: TeiloMotion.barGrowX,
    );
    goldenTest(
      'components_stat_bar_reduced',
      (context) => goldenStage(
        const SizedBox(width: 320, child: TeiloStatBar(0.75, leading: true)),
      ),
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'components_banner',
      (context) => goldenStage(
        const SizedBox(
          width: 360,
          child: TeiloBanner(
            title: 'Bob · Lisbon Weekend',
            body: 'Commented on Dinner at Time Out Market',
            time: 'now',
            initials: 'BO',
          ),
        ),
      ),
      phaseDuration: TeiloMotion.banner,
    );
    goldenTest(
      'components_banner_reduced',
      (context) => goldenStage(
        const SizedBox(
          width: 360,
          child: TeiloBanner(
            title: 'Bob · Lisbon Weekend',
            body: 'Commented on Dinner at Time Out Market',
            time: 'now',
            initials: 'BO',
          ),
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_banner_scale200',
      (context) => goldenStage(
        const SizedBox(
          width: 360,
          child: TeiloBanner(
            title: 'Bob · Lisbon Weekend',
            body: 'Commented on Dinner at Time Out Market',
            time: 'now',
            initials: 'BO',
          ),
        ),
      ),
      textScale: 2,
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'components_skeleton',
      (context) => goldenStage(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TeiloSkeleton(width: 320, height: 150),
            SizedBox(height: 10),
            TeiloSkeleton(width: 320, height: 80),
            SizedBox(height: 10),
            TeiloSkeleton(width: 160, height: 80, paper: true),
          ],
        ),
      ),
      phaseDuration: TeiloMotion.sweep * 0.5,
    );
    goldenTest(
      'components_skeleton_reduced',
      (context) => goldenStage(const TeiloSkeleton(width: 320, height: 150)),
      reducedMotion: true,
      phases: const [0],
    );
  });

  group('sheet goldens', () {
    goldenTest(
      'components_sheet_ios',
      (context) => _fullScreen(
        const TeiloSheet(
          title: 'New group',
          cancelLabel: 'Cancel',
          meta: 'EUR',
          onCancel: _ignoreVoid,
          onDismiss: _ignoreVoid,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 8),
              _FieldPreview(label: 'Name', initialText: 'Lisbon Weekend'),
              SizedBox(height: 12),
              Text('EUR', style: TeiloTypography.labelMono),
              SizedBox(height: 16),
              TeiloCta('Create group', onTap: _ignoreVoid),
            ],
          ),
        ),
      ),
      phaseDuration: TeiloMotion.sheet,
    );
    goldenTest(
      'components_sheet_ios_reduced',
      (context) => _fullScreen(
        const TeiloSheet(
          title: 'New group',
          cancelLabel: 'Cancel',
          onDismiss: _ignoreVoid,
          child: _FieldPreview(label: 'Name', initialText: 'Lisbon Weekend'),
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_sheet_ios_scale200',
      (context) => _fullScreen(
        const TeiloSheet(
          title: 'New group',
          cancelLabel: 'Cancel',
          meta: 'EUR',
          onDismiss: _ignoreVoid,
          child: _FieldPreview(label: 'Name', initialText: 'Lisbon Weekend'),
        ),
      ),
      textScale: 2,
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_sheet_android',
      (context) => _fullScreen(
        const TeiloSheet(
          title: 'New group',
          cancelLabel: 'Cancel',
          meta: 'EUR',
          onDismiss: _ignoreVoid,
          child: _FieldPreview(label: 'Name', initialText: 'Lisbon Weekend'),
        ),
      ),
      platforms: const [TargetPlatform.android],
      phaseDuration: TeiloMotion.sheetAndroid,
    );
    goldenTest(
      'components_sheet_android_reduced',
      (context) => _fullScreen(
        const TeiloSheet(
          title: 'New group',
          cancelLabel: 'Cancel',
          onDismiss: _ignoreVoid,
          child: _FieldPreview(label: 'Name', initialText: 'Lisbon Weekend'),
        ),
      ),
      platforms: const [TargetPlatform.android],
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_sheet_android_scale200',
      (context) => _fullScreen(
        const TeiloSheet(
          title: 'New group',
          cancelLabel: 'Cancel',
          onDismiss: _ignoreVoid,
          child: _FieldPreview(label: 'Name', initialText: 'Lisbon Weekend'),
        ),
      ),
      platforms: const [TargetPlatform.android],
      textScale: 2,
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'components_hsheet_ios',
      (context) => _fullScreen(
        const TeiloHSheet(
          onDismiss: _ignoreVoid,
          child: Padding(
            padding: EdgeInsets.all(4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Sync status', style: TeiloTypography.titleSheet),
                SizedBox(height: 12),
                TeiloCta('Sync now', onTap: _ignoreVoid),
                SizedBox(height: 10),
                TeiloKey('Cancel', size: TeiloKeySize.tall, fullWidth: true),
              ],
            ),
          ),
        ),
      ),
      phaseDuration: TeiloMotion.hsheet,
    );
    goldenTest(
      'components_hsheet_ios_reduced',
      (context) => _fullScreen(
        const TeiloHSheet(
          onDismiss: _ignoreVoid,
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Text('Sync status', style: TeiloTypography.titleSheet),
          ),
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_hsheet_ios_scale200',
      (context) => _fullScreen(
        const TeiloHSheet(
          onDismiss: _ignoreVoid,
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Text('Sync status', style: TeiloTypography.titleSheet),
          ),
        ),
      ),
      textScale: 2,
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_hsheet_android',
      (context) => _fullScreen(
        const TeiloHSheet(
          onDismiss: _ignoreVoid,
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Text('Sync status', style: TeiloTypography.titleSheet),
          ),
        ),
      ),
      platforms: const [TargetPlatform.android],
      phaseDuration: TeiloMotion.hsheetAndroid,
    );
    goldenTest(
      'components_hsheet_android_scale200',
      (context) => _fullScreen(
        const TeiloHSheet(
          onDismiss: _ignoreVoid,
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Text('Sync status', style: TeiloTypography.titleSheet),
          ),
        ),
      ),
      platforms: const [TargetPlatform.android],
      textScale: 2,
      reducedMotion: true,
      phases: const [0],
    );
    goldenTest(
      'components_hsheet_android_reduced',
      (context) => _fullScreen(
        const TeiloHSheet(
          onDismiss: _ignoreVoid,
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Text('Sync status', style: TeiloTypography.titleSheet),
          ),
        ),
      ),
      platforms: const [TargetPlatform.android],
      reducedMotion: true,
      phases: const [0],
    );
  });

  group('nav goldens', () {
    goldenTest(
      'components_ios_nav',
      (context) => _fullScreen(const _IosNavPreview()),
      phaseAction: (tester, phase) async {
        tester
            .state<_IosNavPreviewState>(find.byType(_IosNavPreview))
            .setCondensed(true);
        await tester.pump();
        await tester.pump(TeiloMotion.sheet * phase);
      },
    );
    goldenTest(
      'components_ios_nav_tinted',
      (context) => _fullScreen(
        const IosLiquidGlassNav(
          tabs: _navTabs,
          currentIndex: 1,
          onTap: _ignoreInt,
          glassStyle: GlassStyle.tinted,
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_ios_nav_solid',
      (context) => _fullScreen(
        const IosLiquidGlassNav(
          tabs: _navTabs,
          currentIndex: 1,
          onTap: _ignoreInt,
          glassStyle: GlassStyle.solid,
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_ios_nav_contrast',
      (context) => _fullScreen(
        const IosLiquidGlassNav(
          tabs: _navTabs,
          currentIndex: 1,
          onTap: _ignoreInt,
          glassStyle: GlassStyle.contrast,
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_ios_nav_scale200',
      (context) => _fullScreen(
        const IosLiquidGlassNav(
          tabs: _navTabs,
          currentIndex: 0,
          onTap: _ignoreInt,
        ),
      ),
      textScale: 2,
      phases: const [0],
    );
    goldenTest(
      'components_ios_nav_condensed',
      (context) => _fullScreen(
        const IosLiquidGlassNav(
          tabs: _navTabs,
          currentIndex: 1,
          onTap: _ignoreInt,
          condensed: true,
        ),
      ),
      phases: const [0],
    );
    goldenTest(
      'components_ios_nav_reduced',
      (context) => _fullScreen(
        const IosLiquidGlassNav(
          tabs: _navTabs,
          currentIndex: 0,
          onTap: _ignoreInt,
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'components_android_nav',
      (context) => _fullScreen(const _AndroidNavPreview()),
      platforms: const [TargetPlatform.android],
      phaseAction: (tester, phase) async {
        tester
            .state<_AndroidNavPreviewState>(find.byType(_AndroidNavPreview))
            .setHidden(true);
        await tester.pump();
        await tester.pump(TeiloMotion.navHide * phase);
      },
    );
    goldenTest(
      'components_android_nav_scale200',
      (context) => _fullScreen(
        const AndroidKernBar(
          tabs: _navTabs,
          currentIndex: 0,
          onTap: _ignoreInt,
        ),
      ),
      platforms: const [TargetPlatform.android],
      textScale: 2,
      phases: const [0],
    );
    goldenTest(
      'components_android_nav_tinted',
      (context) => _fullScreen(
        const AndroidKernBar(
          tabs: _navTabs,
          currentIndex: 1,
          onTap: _ignoreInt,
          glassStyle: GlassStyle.tinted,
        ),
      ),
      platforms: const [TargetPlatform.android],
      phases: const [0],
    );
    goldenTest(
      'components_android_nav_solid',
      (context) => _fullScreen(
        const AndroidKernBar(
          tabs: _navTabs,
          currentIndex: 1,
          onTap: _ignoreInt,
          glassStyle: GlassStyle.solid,
        ),
      ),
      platforms: const [TargetPlatform.android],
      phases: const [0],
    );
    goldenTest(
      'components_android_nav_contrast',
      (context) => _fullScreen(
        const AndroidKernBar(
          tabs: _navTabs,
          currentIndex: 1,
          onTap: _ignoreInt,
          glassStyle: GlassStyle.contrast,
        ),
      ),
      platforms: const [TargetPlatform.android],
      phases: const [0],
    );
    goldenTest(
      'components_android_nav_reduced',
      (context) => _fullScreen(
        const AndroidKernBar(
          tabs: _navTabs,
          currentIndex: 0,
          onTap: _ignoreInt,
        ),
      ),
      platforms: const [TargetPlatform.android],
      reducedMotion: true,
      phases: const [0],
    );
  });
}

void _ignoreBool(bool _) {}

void _ignoreVoid() {}

void _ignoreInt(int _) {}

class _FieldPreview extends StatefulWidget {
  const new({
    required this.label,
    this.initialText = '',
    this.placeholder,
    this.readOnly = false,
    this.errorText,
    this.helperText,
  });

  final String label;
  final String initialText;
  final String? placeholder;
  final bool readOnly;
  final String? errorText;
  final String? helperText;

  @override
  State<_FieldPreview> createState() => _FieldPreviewState();
}

class _FieldPreviewState extends State<_FieldPreview> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TeiloField(
      widget.label,
      _controller,
      placeholder: widget.placeholder,
      readOnly: widget.readOnly,
      errorText: widget.errorText,
      helperText: widget.helperText,
    );
  }
}

class _SearchPreview extends StatefulWidget {
  const new({this.initialText = '', this.placeholder});

  final String initialText;
  final String? placeholder;

  @override
  State<_SearchPreview> createState() => _SearchPreviewState();
}

class _SearchPreviewState extends State<_SearchPreview> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TeiloSearch(_controller, placeholder: widget.placeholder);
  }
}

class _KeypadPreview extends StatefulWidget {
  const new({this.initialText = '', this.currencySymbol});

  final String initialText;
  final String? currencySymbol;

  @override
  State<_KeypadPreview> createState() => _KeypadPreviewState();
}

class _KeypadPreviewState extends State<_KeypadPreview> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TeiloAmountKeypad(
      _controller,
      currencySymbol: widget.currencySymbol,
    );
  }
}

class _SegmentedPreview extends StatefulWidget {
  const new();

  @override
  State<_SegmentedPreview> createState() => _SegmentedPreviewState();
}

class _SegmentedPreviewState extends State<_SegmentedPreview> {
  String _selected = 'Equally';

  void select(String value) {
    setState(() => _selected = value);
  }

  @override
  Widget build(BuildContext context) {
    return TeiloSegmented<String>(
      const [
        TeiloSegmentOption(value: 'Equally', label: 'Equally'),
        TeiloSegmentOption(value: 'Percent', label: 'Percent'),
        TeiloSegmentOption(value: 'Shares', label: 'Shares'),
        TeiloSegmentOption(value: 'Exact', label: 'Exact'),
      ],
      _selected,
      select,
    );
  }
}

class _TogglePreview extends StatefulWidget {
  const new();

  @override
  State<_TogglePreview> createState() => _TogglePreviewState();
}

class _TogglePreviewState extends State<_TogglePreview> {
  bool _value = false;

  void setValue(bool value) {
    setState(() => _value = value);
  }

  @override
  Widget build(BuildContext context) {
    return TeiloToggle(_value, setValue, semanticLabel: 'Toggle preview');
  }
}

class _CheckboxPreview extends StatefulWidget {
  const new();

  @override
  State<_CheckboxPreview> createState() => _CheckboxPreviewState();
}

class _CheckboxPreviewState extends State<_CheckboxPreview> {
  bool _value = false;

  void setValue(bool value) {
    setState(() => _value = value);
  }

  @override
  Widget build(BuildContext context) {
    return TeiloCheckbox(_value, setValue, semanticLabel: 'Checkbox preview');
  }
}

class _IosNavPreview extends StatefulWidget {
  const new();

  @override
  State<_IosNavPreview> createState() => _IosNavPreviewState();
}

class _IosNavPreviewState extends State<_IosNavPreview> {
  bool _condensed = false;

  void setCondensed(bool value) {
    setState(() => _condensed = value);
  }

  @override
  Widget build(BuildContext context) {
    return IosLiquidGlassNav(
      tabs: _navTabs,
      currentIndex: 1,
      onTap: _ignoreInt,
      condensed: _condensed,
    );
  }
}

class _AndroidNavPreview extends StatefulWidget {
  const new();

  @override
  State<_AndroidNavPreview> createState() => _AndroidNavPreviewState();
}

class _AndroidNavPreviewState extends State<_AndroidNavPreview> {
  bool _hidden = false;

  void setHidden(bool value) {
    setState(() => _hidden = value);
  }

  @override
  Widget build(BuildContext context) {
    return AndroidKernBar(
      tabs: _navTabs,
      currentIndex: 1,
      onTap: _ignoreInt,
      hidden: _hidden,
    );
  }
}
