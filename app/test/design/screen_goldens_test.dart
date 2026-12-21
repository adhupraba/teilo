import 'dart:io';
import 'dart:typed_data';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a relative path to a committed feature golden.
String _g(String feature, String file) =>
    'features/$feature/goldens/linux/$file';

/// Committed screen golden inventory covering the Task 16 brief and
/// `docs/design/ui-spec.md` §3.9/§8.
///
/// Every entry lists the committed golden files for the screen/state. Unless a
/// golden is an auth motion-phase capture with an explicit `_reduced` sibling,
/// feature goldens are captured with `reducedMotion: true`; the manifest test
/// verifies that invariant from the golden test sources. Key list/detail
/// screens include 200% text-scale captures.
final Map<String, List<String>> screenGoldenInventory = <String, List<String>>{
  'Welcome': <String>[
    _g('auth', 'auth_welcome_ios_t1.png'),
    _g('auth', 'auth_welcome_android_t1.png'),
    _g('auth', 'auth_welcome_reduced_ios.png'),
    _g('auth', 'auth_welcome_reduced_android.png'),
  ],
  'Sign in': <String>[
    _g('auth', 'auth_sign_in_ios_t1.png'),
    _g('auth', 'auth_sign_in_android_t1.png'),
    _g('auth', 'auth_sign_in_reduced_ios.png'),
    _g('auth', 'auth_sign_in_reduced_android.png'),
  ],
  'Sign up': <String>[
    _g('auth', 'auth_sign_up_ios_t1.png'),
    _g('auth', 'auth_sign_up_android_t1.png'),
    _g('auth', 'auth_sign_up_reduced_ios.png'),
    _g('auth', 'auth_sign_up_reduced_android.png'),
  ],
  'Check email': <String>[
    _g('auth', 'auth_check_email_ios_t1.png'),
    _g('auth', 'auth_check_email_android_t1.png'),
    _g('auth', 'auth_check_email_reduced_ios.png'),
    _g('auth', 'auth_check_email_reduced_android.png'),
  ],
  'Forgot password': <String>[
    _g('auth', 'auth_forgot_password_ios_t1.png'),
    _g('auth', 'auth_forgot_password_android_t1.png'),
    _g('auth', 'auth_forgot_password_reduced_ios.png'),
    _g('auth', 'auth_forgot_password_reduced_android.png'),
  ],
  'Reset password': <String>[
    _g('auth', 'auth_reset_password_ios_t1.png'),
    _g('auth', 'auth_reset_password_android_t1.png'),
    _g('auth', 'auth_reset_password_reduced_ios.png'),
    _g('auth', 'auth_reset_password_reduced_android.png'),
  ],
  'Server address': <String>[
    _g('auth', 'auth_server_ios_t1.png'),
    _g('auth', 'auth_server_android_t1.png'),
    _g('auth', 'auth_server_reduced_ios.png'),
    _g('auth', 'auth_server_reduced_android.png'),
    _g('auth', 'auth_server_signed_in_ios_t1.png'),
    _g('auth', 'auth_server_signed_in_android_t1.png'),
    _g('auth', 'auth_server_signed_in_reduced_ios.png'),
    _g('auth', 'auth_server_signed_in_reduced_android.png'),
  ],
  'Boot': <String>[
    _g('auth', 'auth_boot_ios_t0.png'),
    _g('auth', 'auth_boot_ios_t0.5.png'),
    _g('auth', 'auth_boot_android_t0.png'),
    _g('auth', 'auth_boot_android_t0.5.png'),
    _g('auth', 'auth_boot_reduced_ios.png'),
    _g('auth', 'auth_boot_reduced_android.png'),
  ],
  'Groups home': <String>[
    _g('groups', 'groups_home_content_ios.png'),
    _g('groups', 'groups_home_content_android.png'),
    _g('groups', 'groups_home_empty_ios.png'),
    _g('groups', 'groups_home_empty_android.png'),
    _g('groups', 'groups_home_offline_ios.png'),
    _g('groups', 'groups_home_offline_android.png'),
    _g('groups', 'groups_home_retrying_ios.png'),
    _g('groups', 'groups_home_retrying_android.png'),
    _g('groups', 'groups_home_pending_ios.png'),
    _g('groups', 'groups_home_pending_android.png'),
    _g('groups', 'groups_home_content_scale200_ios.png'),
    _g('groups', 'groups_home_content_scale200_android.png'),
  ],
  'New group sheet': <String>[
    _g('groups', 'new_group_sheet_ios_t0.png'),
    _g('groups', 'new_group_sheet_android_t0.png'),
  ],
  'Group detail expenses': <String>[
    _g('groups', 'group_detail_expenses_ios_t0.png'),
    _g('groups', 'group_detail_expenses_android_t0.png'),
    _g('groups', 'group_detail_empty_ios_t0.png'),
    _g('groups', 'group_detail_empty_android_t0.png'),
    _g('groups', 'group_detail_search_ios_t0.png'),
    _g('groups', 'group_detail_search_android_t0.png'),
    _g('groups', 'group_detail_readonly_ios_t0.png'),
    _g('groups', 'group_detail_readonly_android_t0.png'),
    _g('groups', 'group_detail_expenses_scale200_ios_t0.png'),
    _g('groups', 'group_detail_expenses_scale200_android_t0.png'),
  ],
  'Group detail balances': <String>[
    _g('settle', 'balances_content_ios_t0.png'),
    _g('settle', 'balances_content_android_t0.png'),
    _g('settle', 'balances_all_square_ios_t0.png'),
    _g('settle', 'balances_all_square_android_t0.png'),
    _g('settle', 'balances_content_scale200_ios_t0.png'),
    _g('settle', 'balances_content_scale200_android_t0.png'),
  ],
  'Group detail payments': <String>[
    _g('settle', 'payments_content_ios_t0.png'),
    _g('settle', 'payments_content_android_t0.png'),
    _g('settle', 'payments_empty_ios_t0.png'),
    _g('settle', 'payments_empty_android_t0.png'),
    _g('settle', 'payments_pending_ios_t0.png'),
    _g('settle', 'payments_pending_android_t0.png'),
    _g('settle', 'payments_content_scale200_ios_t0.png'),
    _g('settle', 'payments_content_scale200_android_t0.png'),
  ],
  'Expense detail': <String>[
    _g('expenses', 'expense_detail_content_ios_t0.png'),
    _g('expenses', 'expense_detail_content_android_t0.png'),
    _g('expenses', 'expense_detail_note_ios_t0.png'),
    _g('expenses', 'expense_detail_note_android_t0.png'),
    _g('expenses', 'expense_detail_pending_ios_t0.png'),
    _g('expenses', 'expense_detail_pending_android_t0.png'),
    _g('expenses', 'expense_detail_left_ios_t0.png'),
    _g('expenses', 'expense_detail_left_android_t0.png'),
    _g('expenses', 'expense_detail_history_loading_ios_t0.png'),
    _g('expenses', 'expense_detail_history_loading_android_t0.png'),
    _g('expenses', 'expense_detail_history_error_ios_t0.png'),
    _g('expenses', 'expense_detail_history_error_android_t0.png'),
    _g('expenses', 'expense_detail_content_scale200_ios_t0.png'),
    _g('expenses', 'expense_detail_content_scale200_android_t0.png'),
  ],
  'Add/Edit expense': <String>[
    _g('expenses', 'add_expense_equal_ios_t0.png'),
    _g('expenses', 'add_expense_equal_android_t0.png'),
    _g('expenses', 'add_expense_percent_ios_t0.png'),
    _g('expenses', 'add_expense_percent_android_t0.png'),
    _g('expenses', 'add_expense_shares_ios_t0.png'),
    _g('expenses', 'add_expense_shares_android_t0.png'),
    _g('expenses', 'add_expense_exact_ios_t0.png'),
    _g('expenses', 'add_expense_exact_android_t0.png'),
    _g('expenses', 'add_expense_multi_payer_ios_t0.png'),
    _g('expenses', 'add_expense_multi_payer_android_t0.png'),
    _g('expenses', 'add_expense_validation_error_ios_t0.png'),
    _g('expenses', 'add_expense_validation_error_android_t0.png'),
    _g('expenses', 'add_expense_equal_scale200_ios_t0.png'),
    _g('expenses', 'add_expense_equal_scale200_android_t0.png'),
    _g('expenses', 'edit_expense_ios_t0.png'),
    _g('expenses', 'edit_expense_android_t0.png'),
  ],
  'Settle up': <String>[
    _g('settle', 'settle_simplified_ios_t0.png'),
    _g('settle', 'settle_simplified_android_t0.png'),
    _g('settle', 'settle_direct_ios_t0.png'),
    _g('settle', 'settle_direct_android_t0.png'),
    _g('settle', 'settle_all_square_ios_t0.png'),
    _g('settle', 'settle_all_square_android_t0.png'),
    _g('settle', 'settle_record_all_overlay_ios_t0.png'),
    _g('settle', 'settle_record_all_overlay_android_t0.png'),
    _g('settle', 'settle_simplified_scale200_ios_t0.png'),
    _g('settle', 'settle_simplified_scale200_android_t0.png'),
  ],
  'Record payment': <String>[
    _g('settle', 'record_one_payment_sheet_ios_t0.png'),
    _g('settle', 'record_one_payment_sheet_android_t0.png'),
    _g('settle', 'custom_payment_sheet_ios_t0.png'),
    _g('settle', 'custom_payment_sheet_android_t0.png'),
    _g('settle', 'settlement_edit_sheet_ios_t0.png'),
    _g('settle', 'settlement_edit_sheet_android_t0.png'),
    _g('settle', 'confirm_delete_payment_ios_t0.png'),
    _g('settle', 'confirm_delete_payment_android_t0.png'),
  ],
  'Group stats': <String>[
    _g('groups', 'group_stats_content_ios_t0.png'),
    _g('groups', 'group_stats_content_android_t0.png'),
    _g('groups', 'group_stats_empty_ios_t0.png'),
    _g('groups', 'group_stats_empty_android_t0.png'),
    _g('groups', 'group_stats_content_scale200_ios_t0.png'),
    _g('groups', 'group_stats_content_scale200_android_t0.png'),
  ],
  'Group settings': <String>[
    _g('groups', 'group_settings_locked_ios_t0.png'),
    _g('groups', 'group_settings_locked_android_t0.png'),
    _g('groups', 'group_settings_editable_ios_t0.png'),
    _g('groups', 'group_settings_editable_android_t0.png'),
    _g('groups', 'group_settings_disabled_ios_t0.png'),
    _g('groups', 'group_settings_disabled_android_t0.png'),
  ],
  'Members & invites': <String>[
    _g('groups', 'members_content_ios_t0.png'),
    _g('groups', 'members_content_android_t0.png'),
    _g('groups', 'members_empty_ios_t0.png'),
    _g('groups', 'members_empty_android_t0.png'),
    _g('groups', 'members_confirm_remove_ios_t0.png'),
    _g('groups', 'members_confirm_remove_android_t0.png'),
    _g('groups', 'members_content_scale200_ios_t0.png'),
    _g('groups', 'members_content_scale200_android_t0.png'),
  ],
  'Add member': <String>[
    _g('groups', 'add_member_sheet_ios_t0.png'),
    _g('groups', 'add_member_sheet_android_t0.png'),
  ],
  'Share invite sheet': <String>[
    _g('groups', 'share_invite_ios_t0.png'),
    _g('groups', 'share_invite_android_t0.png'),
  ],
  'Confirm sheet': <String>[
    _g('auth', 'auth_confirm_leave_ios_t1.png'),
    _g('auth', 'auth_confirm_leave_android_t1.png'),
    _g('auth', 'auth_confirm_leave_reduced_ios.png'),
    _g('auth', 'auth_confirm_leave_reduced_android.png'),
    _g('auth', 'auth_confirm_leave_scale200_ios.png'),
    _g('auth', 'auth_confirm_leave_scale200_android.png'),
    _g('groups', 'members_confirm_remove_ios_t0.png'),
    _g('groups', 'members_confirm_remove_android_t0.png'),
    _g('settle', 'confirm_delete_payment_ios_t0.png'),
    _g('settle', 'confirm_delete_payment_android_t0.png'),
  ],
  'Join preview': <String>[
    _g('invites', 'join_preview_content_ios_t0.png'),
    _g('invites', 'join_preview_content_android_t0.png'),
    _g('invites', 'join_preview_network_error_ios_t0.png'),
    _g('invites', 'join_preview_network_error_android_t0.png'),
    _g('invites', 'join_preview_content_scale200_ios_t0.png'),
    _g('invites', 'join_preview_content_scale200_android_t0.png'),
  ],
  'Invite expired': <String>[
    _g('invites', 'invite_expired_ios.png'),
    _g('invites', 'invite_expired_android.png'),
    _g('invites', 'invite_invalid_ios.png'),
    _g('invites', 'invite_invalid_android.png'),
  ],
  'Friends': <String>[
    _g('friends', 'friends_content_ios_t0.png'),
    _g('friends', 'friends_content_android_t0.png'),
    _g('friends', 'friends_empty_ios_t0.png'),
    _g('friends', 'friends_empty_android_t0.png'),
    _g('friends', 'friends_no_match_ios_t0.png'),
    _g('friends', 'friends_no_match_android_t0.png'),
    _g('friends', 'friends_content_scale200_ios_t0.png'),
    _g('friends', 'friends_content_scale200_android_t0.png'),
  ],
  'Friend detail': <String>[
    _g('friends', 'friend_detail_content_ios_t0.png'),
    _g('friends', 'friend_detail_content_android_t0.png'),
    _g('friends', 'friend_detail_empty_ios_t0.png'),
    _g('friends', 'friend_detail_empty_android_t0.png'),
    _g('friends', 'friend_detail_content_scale200_ios_t0.png'),
    _g('friends', 'friend_detail_content_scale200_android_t0.png'),
  ],
  'Activity': <String>[
    _g('activity', 'activity_content_ios_t0.png'),
    _g('activity', 'activity_content_android_t0.png'),
    _g('activity', 'activity_filter_ios_t0.png'),
    _g('activity', 'activity_filter_android_t0.png'),
    _g('activity', 'activity_empty_ios_t0.png'),
    _g('activity', 'activity_empty_android_t0.png'),
    _g('activity', 'activity_loading_ios_t0.png'),
    _g('activity', 'activity_loading_android_t0.png'),
    _g('activity', 'activity_error_ios_t0.png'),
    _g('activity', 'activity_error_android_t0.png'),
    _g('activity', 'activity_no_events_filter_ios_t0.png'),
    _g('activity', 'activity_no_events_filter_android_t0.png'),
    _g('activity', 'activity_pending_ios_t0.png'),
    _g('activity', 'activity_pending_android_t0.png'),
    _g('activity', 'activity_offline_ios_t0.png'),
    _g('activity', 'activity_offline_android_t0.png'),
    _g('activity', 'activity_content_scale200_ios_t0.png'),
    _g('activity', 'activity_content_scale200_android_t0.png'),
  ],
  'Account': <String>[
    _g('account', 'account_content_ios_t0.png'),
    _g('account', 'account_content_android_t0.png'),
    _g('account', 'account_content_scale200_ios_t0.png'),
    _g('account', 'account_content_scale200_android_t0.png'),
  ],
  'Profile edit': <String>[
    _g('account', 'profile_content_ios_t0.png'),
    _g('account', 'profile_content_android_t0.png'),
    _g('account', 'profile_content_scale200_ios_t0.png'),
    _g('account', 'profile_content_scale200_android_t0.png'),
  ],
  'Notification settings': <String>[
    _g('account', 'notifications_content_ios_t0.png'),
    _g('account', 'notifications_content_android_t0.png'),
    _g('account', 'notifications_content_scale200_ios_t0.png'),
    _g('account', 'notifications_content_scale200_android_t0.png'),
  ],
  'Left groups': <String>[
    _g('account', 'left_groups_content_ios_t0.png'),
    _g('account', 'left_groups_content_android_t0.png'),
    _g('account', 'left_groups_empty_ios_t0.png'),
    _g('account', 'left_groups_empty_android_t0.png'),
    _g('account', 'left_groups_content_scale200_ios_t0.png'),
    _g('account', 'left_groups_content_scale200_android_t0.png'),
  ],
  'Left group read-only': <String>[
    _g('account', 'left_group_detail_ios_t0.png'),
    _g('account', 'left_group_detail_android_t0.png'),
    _g('groups', 'group_detail_readonly_ios_t0.png'),
    _g('groups', 'group_detail_readonly_android_t0.png'),
    _g('expenses', 'expense_detail_left_ios_t0.png'),
    _g('expenses', 'expense_detail_left_android_t0.png'),
  ],
  'About': <String>[
    _g('account', 'about_content_ios_t0.png'),
    _g('account', 'about_content_android_t0.png'),
  ],
  'Sync status sheet': <String>[
    _g('common', 'sync_status_idle_ios_t0.png'),
    _g('common', 'sync_status_idle_android_t0.png'),
    _g('common', 'sync_status_syncing_ios_t0.png'),
    _g('common', 'sync_status_syncing_android_t0.png'),
    _g('common', 'sync_status_pending_ios_t0.png'),
    _g('common', 'sync_status_pending_android_t0.png'),
    _g('common', 'sync_status_offline_ios_t0.png'),
    _g('common', 'sync_status_offline_android_t0.png'),
    _g('common', 'sync_status_retrying_ios_t0.png'),
    _g('common', 'sync_status_retrying_android_t0.png'),
  ],
  'Sign out sheet': <String>[
    _g('common', 'signout_pending_ios_t0.png'),
    _g('common', 'signout_pending_android_t0.png'),
    _g('common', 'signout_clean_ios_t0.png'),
    _g('common', 'signout_clean_android_t0.png'),
  ],
  'Notice toast': <String>[
    _g('common', 'notice_toast_ios_t0.png'),
    _g('common', 'notice_toast_android_t0.png'),
  ],
  'In-app banner': <String>[
    _g('common', 'in_app_banner_ios_t0.png'),
    _g('common', 'in_app_banner_android_t0.png'),
  ],
};

/// Screens that must have 200% text-scale captures.
const Set<String> keyTextScaleScreens = <String>{
  'Groups home',
  'Group detail expenses',
  'Group detail balances',
  'Group detail payments',
  'Expense detail',
  'Add/Edit expense',
  'Settle up',
  'Group stats',
  'Members & invites',
  'Friends',
  'Friend detail',
  'Activity',
  'Account',
  'Profile edit',
  'Notification settings',
  'Left groups',
  'Join preview',
  'Confirm sheet',
};

const List<int> _pngSignature = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
];

void _expectValidGolden(String relativePath) {
  final file = File('test/$relativePath');
  expect(file.existsSync(), isTrue, reason: 'Missing golden $relativePath');
  final bytes = file.readAsBytesSync();
  expect(bytes.length, greaterThan(1000), reason: relativePath);
  expect(
    bytes.sublist(0, 8),
    _pngSignature,
    reason: 'Not a PNG: $relativePath',
  );
  final data = ByteData.sublistView(bytes);
  expect(data.getUint32(16), 780, reason: 'width $relativePath');
  expect(data.getUint32(20), 1688, reason: 'height $relativePath');
}

class _GoldenTestCall {
  const new({
    required this.file,
    required this.name,
    required this.reducedMotion,
    required this.scope,
    required this.firstArgSource,
  });

  final String file;
  final String? name;
  final bool reducedMotion;
  final Object? scope;
  final String firstArgSource;
}

class _GoldenCallVisitor extends RecursiveAstVisitor<void> {
  new(this.file);

  final String file;
  final List<_GoldenTestCall> calls = <_GoldenTestCall>[];
  final List<ForStatement> _loopStack = <ForStatement>[];

  @override
  void visitForStatement(ForStatement node) {
    _loopStack.add(node);
    super.visitForStatement(node);
    _loopStack.removeLast();
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'goldenTest') {
      final args = node.argumentList.arguments;
      var name = '';
      var firstArgSource = '';
      if (args.isNotEmpty && args.first is! NamedArgument) {
        final expression = args.first.argumentExpression;
        firstArgSource = expression.toSource();
        if (expression is SimpleStringLiteral) {
          name = expression.value;
        } else if (expression is StringInterpolation) {
          final buffer = StringBuffer();
          for (final element in expression.elements) {
            if (element is InterpolationString) {
              buffer.write(element.value);
            } else {
              buffer.write(r'${}');
            }
          }
          name = buffer.toString();
        }
      }
      var reduced = false;
      for (final argument in args) {
        if (argument is NamedArgument &&
            argument.name.lexeme == 'reducedMotion') {
          final value = argument.argumentExpression;
          reduced = value is BooleanLiteral && value.value;
        }
      }
      calls.add(
        _GoldenTestCall(
          file: file,
          name: name.isEmpty ? null : name,
          reducedMotion: reduced,
          scope: _loopStack.isEmpty ? null : _loopStack.last,
          firstArgSource: firstArgSource,
        ),
      );
    }
    super.visitMethodInvocation(node);
  }
}

/// Loop-generated auth golden names, mapped explicitly so the manifest checks
/// them against committed files without accepting arbitrary unnamed calls.
const Map<String, List<String>> explicitDynamicGoldenNames =
    <String, List<String>>{
      'test/features/auth/auth_screens_test.dart': <String>[
        'auth_welcome',
        'auth_sign_in',
        'auth_sign_up',
        'auth_check_email',
        'auth_forgot_password',
        'auth_reset_password',
        'auth_server',
        'auth_server_signed_in',
        'auth_confirm_leave',
      ],
    };

String _goldenBaseName(String relativePath) {
  final filename = relativePath
      .split('/')
      .last
      .replaceFirst(RegExp(r'\.png$'), '');
  return filename.replaceFirst(RegExp(r'_(?:ios|android)(?:_t[0-9.]+)?$'), '');
}

List<String> _reducedMotionViolationsInSource(String source, String filePath) {
  final parsed = parseString(
    content: source,
    path: filePath,
    throwIfDiagnostics: false,
  );
  if (parsed.errors.isNotEmpty) {
    throw StateError('Could not parse $filePath: ${parsed.errors}');
  }
  final visitor = _GoldenCallVisitor(filePath);
  parsed.unit.accept(visitor);
  bool inSameScope(_GoldenTestCall a, _GoldenTestCall b) {
    if (a.scope == null || b.scope == null) {
      return a.scope == null && b.scope == null;
    }
    return identical(a.scope, b.scope);
  }

  final violations = <String>[];
  for (final call in visitor.calls) {
    if (call.reducedMotion ||
        (call.name != null && call.name!.endsWith('_reduced'))) {
      continue;
    }
    final scopeCalls = visitor.calls
        .where((other) => inSameScope(call, other))
        .toList();
    final name = call.name;
    if (name != null && !name.contains(r'${}')) {
      final companion = '${name}_reduced';
      if (scopeCalls.any(
        (other) => other.reducedMotion && other.name == companion,
      )) {
        continue;
      }
      violations.add('${call.file}: golden "$name" lacks reduced');
      continue;
    }
    final baseSource = call.firstArgSource;
    final hasDynamicCompanion =
        baseSource.isNotEmpty &&
        scopeCalls.any(
          (other) =>
              other.reducedMotion &&
              other.firstArgSource.contains(baseSource) &&
              other.firstArgSource.contains('_reduced'),
        );
    if (!hasDynamicCompanion) {
      violations.add(
        '${call.file}: dynamic golden "$baseSource" lacks a same-loop '
        'reduced companion',
      );
    }
  }
  return violations;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('screen golden inventory', () {
    test('manifest covers all required screens and states', () {
      const required = <String>{
        'Welcome',
        'Sign in',
        'Sign up',
        'Check email',
        'Forgot password',
        'Reset password',
        'Server address',
        'Boot',
        'Groups home',
        'New group sheet',
        'Group detail expenses',
        'Group detail balances',
        'Group detail payments',
        'Group stats',
        'Add/Edit expense',
        'Expense detail',
        'Settle up',
        'Record payment',
        'Group settings',
        'Members & invites',
        'Add member',
        'Share invite sheet',
        'Confirm sheet',
        'Join preview',
        'Invite expired',
        'Friends',
        'Friend detail',
        'Activity',
        'Account',
        'Profile edit',
        'Notification settings',
        'Left groups',
        'Left group read-only',
        'About',
        'Sync status sheet',
        'Sign out sheet',
        'Notice toast',
        'In-app banner',
      };
      expect(
        screenGoldenInventory.keys,
        containsAll(required),
        reason: 'Missing required screen/state inventory entries',
      );
    });

    test('every committed feature golden is listed and valid PNG', () {
      final listed = <String>{
        for (final files in screenGoldenInventory.values) ...files,
      };
      final onDisk = <String>{};
      final featureRoot = Directory('test/features');
      for (final entity in featureRoot.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.png')) {
          continue;
        }
        final relative = entity.path
            .replaceAll(RegExp(r'\\'), '/')
            .replaceFirst(RegExp('^test/'), '');
        onDisk.add(relative);
      }

      expect(
        listed.difference(onDisk),
        isEmpty,
        reason: 'Manifest lists goldens that are not committed',
      );
      expect(
        onDisk.difference(listed),
        isEmpty,
        reason: 'Committed feature goldens are missing from the manifest',
      );

      listed.forEach(_expectValidGolden);
    });

    test('every screen has iOS and Android coverage where chrome differs', () {
      for (final entry in screenGoldenInventory.entries) {
        final hasIos = entry.value.any((path) => path.contains('_ios'));
        final hasAndroid = entry.value.any((path) => path.contains('_android'));
        expect(hasIos, isTrue, reason: '${entry.key} needs an iOS golden');
        expect(
          hasAndroid,
          isTrue,
          reason: '${entry.key} needs an Android golden',
        );
      }
    });

    test('key list/detail screens have 200% text-scale goldens', () {
      for (final screen in keyTextScaleScreens) {
        final files = screenGoldenInventory[screen]!;
        final scale = files.where((path) => path.contains('_scale200_'));
        expect(
          scale,
          isNotEmpty,
          reason: '$screen needs a 200% text-scale golden',
        );
        expect(
          scale.any((path) => path.contains('_ios')),
          isTrue,
          reason: '$screen needs a 200% iOS golden',
        );
        expect(
          scale.any((path) => path.contains('_android')),
          isTrue,
          reason: '$screen needs a 200% Android golden',
        );
      }
    });

    test('every golden call is reduced-motion or has a _reduced companion', () {
      final root = Directory('test/features');
      final files = root
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('_test.dart'))
          .toList();
      final violations = <String>[];
      for (final file in files) {
        final source = file.readAsStringSync();
        if (!source.contains('goldenTest(')) {
          continue;
        }
        violations.addAll(_reducedMotionViolationsInSource(source, file.path));
      }
      expect(
        violations,
        isEmpty,
        reason:
            'Feature goldens must pass reducedMotion: true or have a '
            '_reduced companion in the same scope:\n${violations.join('\n')}',
      );
    });

    test('reduced-motion dynamic pairing is scoped to its loop', () {
      const loopSource = r'''
void paired(List<String> entries) {
  for (final entry in entries) {
    goldenTest(entry.key, (context) => const SizedBox());
    goldenTest('${entry.key}_reduced', (context) => const SizedBox(),
        reducedMotion: true);
  }
}
''';
      expect(
        _reducedMotionViolationsInSource(loopSource, 'synthetic/paired.dart'),
        isEmpty,
      );

      const bypassSource = r'''
void pairedWithStray(List<String> entries, dynamic stray) {
  for (final entry in entries) {
    goldenTest(entry.key, (context) => const SizedBox());
    goldenTest('${entry.key}_reduced', (context) => const SizedBox(),
        reducedMotion: true);
  }
  goldenTest(stray, (context) => const SizedBox());
}
''';
      final violations = _reducedMotionViolationsInSource(
        bypassSource,
        'synthetic/bypass.dart',
      );
      expect(violations, hasLength(1));
      expect(violations.single, contains('dynamic golden "stray"'));
    });

    test('manifest golden names match current goldenTest invocations', () {
      final root = Directory('test/features');
      final files = root
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('_test.dart'))
          .toList();
      final declared = <String>{};
      for (final file in files) {
        final source = file.readAsStringSync();
        if (!source.contains('goldenTest(')) {
          continue;
        }
        final parsed = parseString(
          content: source,
          path: file.path,
          throwIfDiagnostics: false,
        );
        final visitor = _GoldenCallVisitor(file.path);
        parsed.unit.accept(visitor);
        for (final call in visitor.calls) {
          final name = call.name;
          if (name == null || name.contains(r'${}')) {
            continue;
          }
          if (name.endsWith('_reduced')) {
            // Reduced variants are declared via their base pairing; still
            // record them for direct file-name checks.
            declared.add(name);
          } else {
            declared.add(name);
          }
        }
        final dynamicNames = explicitDynamicGoldenNames[file.path];
        if (dynamicNames != null) {
          for (final base in dynamicNames) {
            expect(
              source.contains("'$base'"),
              isTrue,
              reason:
                  '${file.path} explicit dynamic golden "$base" is not a '
                  'literal entry in the test source',
            );
            expect(
              source.contains(r'${entry.key}_reduced'),
              isTrue,
              reason: '${file.path} must generate ${base}_reduced in its loop',
            );
            declared
              ..add(base)
              ..add('${base}_reduced');
          }
        }
        final expectedDynamicFiles = explicitDynamicGoldenNames.keys;
        if (!expectedDynamicFiles.contains(file.path)) {
          expect(
            visitor.calls.any(
              (call) => call.name == null || call.name!.contains(r'${}'),
            ),
            isFalse,
            reason:
                '${file.path} has dynamic goldenTest names not mapped in '
                'explicitDynamicGoldenNames',
          );
        }
      }

      final manifestBases = <String>{
        for (final files in screenGoldenInventory.values)
          for (final path in files) _goldenBaseName(path),
      };
      expect(
        manifestBases.difference(declared),
        isEmpty,
        reason:
            'Manifest lists goldens with no current goldenTest invocation: '
            '${manifestBases.difference(declared)}',
      );
      expect(
        declared.difference(manifestBases),
        isEmpty,
        reason:
            'goldenTest invocations have no committed golden in the manifest: '
            '${declared.difference(manifestBases)}',
      );
    });

    test('golden base names strip platform and phase suffixes', () {
      expect(
        _goldenBaseName('features/auth/goldens/linux/auth_boot_ios_t0.5.png'),
        'auth_boot',
      );
      expect(
        _goldenBaseName(
          'features/auth/goldens/linux/auth_welcome_reduced_android.png',
        ),
        'auth_welcome_reduced',
      );
      expect(
        _goldenBaseName(
          'features/groups/goldens/linux/groups_home_content_ios.png',
        ),
        'groups_home_content',
      );
    });
  });
}
