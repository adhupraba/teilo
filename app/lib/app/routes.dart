import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/shell.dart';
import 'package:teilo/design/motion/teilo_page_route.dart';
import 'package:teilo/features/account/presentation/about_screen.dart';
import 'package:teilo/features/account/presentation/account_screen.dart';
import 'package:teilo/features/account/presentation/left_groups_screen.dart';
import 'package:teilo/features/account/presentation/notification_settings_screen.dart';
import 'package:teilo/features/account/presentation/profile_edit_screen.dart';
import 'package:teilo/features/activity/presentation/activity_screen.dart';
import 'package:teilo/features/auth/presentation/boot_screen.dart';
import 'package:teilo/features/auth/presentation/check_email_screen.dart';
import 'package:teilo/features/auth/presentation/forgot_password_screen.dart';
import 'package:teilo/features/auth/presentation/reset_password_screen.dart';
import 'package:teilo/features/auth/presentation/server_address_screen.dart';
import 'package:teilo/features/auth/presentation/sign_in_screen.dart';
import 'package:teilo/features/auth/presentation/sign_up_screen.dart';
import 'package:teilo/features/auth/presentation/welcome_screen.dart';
import 'package:teilo/features/expenses/presentation/add_expense_sheet.dart'
    show ExpenseEditRoute;
import 'package:teilo/features/expenses/presentation/expense_detail_screen.dart';
import 'package:teilo/features/friends/presentation/friend_detail_screen.dart';
import 'package:teilo/features/friends/presentation/friends_screen.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/groups/presentation/group_settings_screen.dart';
import 'package:teilo/features/groups/presentation/group_stats_screen.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';
import 'package:teilo/features/groups/presentation/members_screen.dart';
import 'package:teilo/features/invites/presentation/invite_expired_screen.dart';
import 'package:teilo/features/invites/presentation/join_preview_screen.dart';
import 'package:teilo/features/settle/presentation/settle_up_screen.dart';

/// Canonical route paths and builders shared by the router and features.
abstract final class TeiloRoutes {
  /// Initial boot/splash route.
  static const String boot = '/boot';

  /// Signed-out Welcome route.
  static const String welcome = '/welcome';

  /// Sign in route.
  static const String signIn = '/sign-in';

  /// Sign up route.
  static const String signUp = '/sign-up';

  /// Check email route.
  static const String checkEmail = '/check-email';

  /// Forgot password route.
  static const String forgotPassword = '/forgot-password';

  /// Reset password route.
  static const String resetPassword = '/reset-password';

  /// Signed-out server address route.
  static const String server = '/server';

  /// Auth callback route.
  static const String authCallback = '/auth/callback';

  /// Invite join preview route.
  static const String invite = '/invite';

  /// Web join route.
  static const String join = '/join';

  /// Invite expired/error route.
  static const String joinError = '/join-error';

  /// Groups branch root.
  static const String groups = '/groups';

  /// Friends branch root.
  static const String friends = '/friends';

  /// Activity branch root.
  static const String activity = '/activity';

  /// Account branch root.
  static const String account = '/account';

  /// Signed-in account server address route.
  static const String accountServer = '/account/server';

  /// Account profile edit route.
  static const String accountProfile = '/account/profile';

  /// Notification settings route.
  static const String accountNotifications = '/account/notifications';

  /// Left groups list route.
  static const String accountLeftGroups = '/account/left-groups';

  /// About route.
  static const String accountAbout = '/account/about';

  /// Returns the read-only left group detail location for [groupId].
  static String accountLeftGroup(String groupId) {
    return '$accountLeftGroups/${Uri.encodeComponent(groupId)}';
  }

  /// Returns the group detail location for [groupId] with optional [tab].
  static String group(String groupId, {String? tab}) {
    final base = '$groups/${Uri.encodeComponent(groupId)}';
    return tab == null ? base : '$base?tab=$tab';
  }

  /// Returns the group payments location for [groupId].
  static String groupPayments(String groupId) {
    return '$groups/${Uri.encodeComponent(groupId)}/payments';
  }

  /// Returns the Settle up location for [groupId].
  static String settle(String groupId) {
    return '$groups/${Uri.encodeComponent(groupId)}/settle';
  }

  /// Returns the Group stats location for [groupId].
  static String groupStats(String groupId) {
    return '$groups/${Uri.encodeComponent(groupId)}/stats';
  }

  /// Returns the Group settings location for [groupId].
  static String groupSettings(String groupId) {
    return '$groups/${Uri.encodeComponent(groupId)}/settings';
  }

  /// Returns the Members & invites location for [groupId].
  static String groupMembers(String groupId) {
    return '$groups/${Uri.encodeComponent(groupId)}/members';
  }

  /// Returns the expense detail location for [groupId] and [expenseId].
  static String expense(String groupId, String expenseId, {bool left = false}) {
    final base =
        '$groups/${Uri.encodeComponent(groupId)}/expenses/'
        '${Uri.encodeComponent(expenseId)}';
    return left ? '$base?left=1' : base;
  }

  /// Returns the edit-expense modal route location for [groupId] and
  /// [expenseId].
  static String expenseEdit(String groupId, String expenseId) {
    return '${expense(groupId, expenseId)}/edit';
  }

  /// Returns the friend detail location for [userId].
  static String friend(String userId) {
    return '$friends/${Uri.encodeComponent(userId)}';
  }
}

/// Returns the group detail route location for [groupId].
String goGroup(String groupId) => TeiloRoutes.group(groupId);

Page<void> _teiloRoutePage(
  GoRouterState state,
  Widget child, {
  required TeiloTransitionKind kind,
}) {
  final path = state.matchedLocation.isEmpty
      ? state.uri.path
      : state.matchedLocation;
  return teiloPage<void>(child: child, path: path, kind: kind);
}

String? _validTab(GoRouterState state) {
  final tab = state.uri.queryParameters['tab'];
  return tab == 'balances' || tab == 'payments' ? tab : null;
}

/// Builds Teilo's complete route table.
List<RouteBase> buildTeiloRoutes() {
  return <RouteBase>[
    GoRoute(path: '/', redirect: (_, _) => '/boot'),
    GoRoute(
      path: '/boot',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const BootScreen(),
        kind: TeiloTransitionKind.root,
      ),
    ),
    GoRoute(
      path: '/welcome',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const WelcomeScreen(),
        kind: TeiloTransitionKind.root,
      ),
    ),
    GoRoute(
      path: '/sign-in',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const SignInScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/sign-up',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const SignUpScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/check-email',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        CheckEmailScreen(
          email: state.uri.queryParameters['email'],
          linkExpired: state.uri.queryParameters['error'] == 'expired',
        ),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/forgot-password',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const ForgotPasswordScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/reset-password',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        ResetPasswordScreen(
          expired: state.uri.queryParameters['error'] == 'expired',
        ),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/server',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const ServerAddressScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(path: '/auth/callback', redirect: (_, _) => TeiloRoutes.checkEmail),
    GoRoute(
      path: '/invite/:token',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        JoinPreviewScreen(token: state.pathParameters['token']!),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/join/:token',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        JoinPreviewScreen(token: state.pathParameters['token']!),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/join-error',
      pageBuilder: (context, state) {
        final invalid = state.uri.queryParameters['reason'] == 'invalid';
        return _teiloRoutePage(
          state,
          InviteExpiredScreen(
            kind: invalid ? InviteErrorKind.invalid : InviteErrorKind.expired,
          ),
          kind: TeiloTransitionKind.push,
        );
      },
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return AppShell(navigationShell: navigationShell);
      },
      branches: <StatefulShellBranch>[
        StatefulShellBranch(
          initialLocation: '/groups',
          routes: <RouteBase>[
            GoRoute(
              path: '/groups',
              pageBuilder: (context, state) => _teiloRoutePage(
                state,
                const GroupsScreen(),
                kind: TeiloTransitionKind.root,
              ),
              routes: <RouteBase>[
                GoRoute(
                  path: ':groupId',
                  pageBuilder: (context, state) {
                    final groupId = state.pathParameters['groupId']!;
                    return _teiloRoutePage(
                      state,
                      GroupDetailScreen(
                        groupId: groupId,
                        initialTab: _validTab(state),
                      ),
                      kind: TeiloTransitionKind.push,
                    );
                  },
                  routes: <RouteBase>[
                    GoRoute(
                      path: 'payments',
                      pageBuilder: (context, state) {
                        final groupId = state.pathParameters['groupId']!;
                        final tab = _validTab(state) ?? 'payments';
                        return _teiloRoutePage(
                          state,
                          GroupDetailScreen(groupId: groupId, initialTab: tab),
                          kind: TeiloTransitionKind.push,
                        );
                      },
                    ),
                    GoRoute(
                      path: 'expenses/:expenseId/edit',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        ExpenseEditRoute(
                          groupId: state.pathParameters['groupId']!,
                          expenseId: state.pathParameters['expenseId']!,
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                    GoRoute(
                      path: 'expenses/:expenseId',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        ExpenseDetailScreen(
                          groupId: state.pathParameters['groupId']!,
                          expenseId: state.pathParameters['expenseId']!,
                          left: state.uri.queryParameters['left'] == '1',
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                    GoRoute(
                      path: 'settle',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        SettleUpScreen(
                          groupId: state.pathParameters['groupId']!,
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                    GoRoute(
                      path: 'stats',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        GroupStatsScreen(
                          groupId: state.pathParameters['groupId']!,
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                    GoRoute(
                      path: 'settings',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        GroupSettingsScreen(
                          groupId: state.pathParameters['groupId']!,
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                    GoRoute(
                      path: 'members',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        MembersScreen(
                          groupId: state.pathParameters['groupId']!,
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          initialLocation: '/friends',
          routes: <RouteBase>[
            GoRoute(
              path: '/friends',
              pageBuilder: (context, state) => _teiloRoutePage(
                state,
                const FriendsScreen(),
                kind: TeiloTransitionKind.root,
              ),
              routes: <RouteBase>[
                GoRoute(
                  path: ':userId',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    FriendDetailScreen(userId: state.pathParameters['userId']!),
                    kind: TeiloTransitionKind.push,
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          initialLocation: '/activity',
          routes: <RouteBase>[
            GoRoute(
              path: '/activity',
              pageBuilder: (context, state) => _teiloRoutePage(
                state,
                const ActivityScreen(),
                kind: TeiloTransitionKind.root,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          initialLocation: '/account',
          routes: <RouteBase>[
            GoRoute(
              path: '/account',
              pageBuilder: (context, state) => _teiloRoutePage(
                state,
                const AccountScreen(),
                kind: TeiloTransitionKind.root,
              ),
              routes: <RouteBase>[
                GoRoute(
                  path: 'profile',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    const ProfileEditScreen(),
                    kind: TeiloTransitionKind.push,
                  ),
                ),
                GoRoute(
                  path: 'notifications',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    const NotificationSettingsScreen(),
                    kind: TeiloTransitionKind.push,
                  ),
                ),
                GoRoute(
                  path: 'left-groups',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    const LeftGroupsScreen(),
                    kind: TeiloTransitionKind.push,
                  ),
                  routes: <RouteBase>[
                    GoRoute(
                      path: ':groupId',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        GroupDetailScreen(
                          groupId: state.pathParameters['groupId']!,
                          left: true,
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'about',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    const AboutScreen(),
                    kind: TeiloTransitionKind.push,
                  ),
                ),
                GoRoute(
                  path: 'server',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    const ServerAddressScreen(signedIn: true),
                    kind: TeiloTransitionKind.push,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    GoRoute(path: '/:pathMatch(.*)*', redirect: (_, _) => '/boot'),
  ];
}
