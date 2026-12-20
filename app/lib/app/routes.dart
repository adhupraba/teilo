import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/shell.dart';
import 'package:teilo/design/motion/teilo_page_route.dart';
import 'package:teilo/features/account/presentation/about_placeholder.dart';
import 'package:teilo/features/account/presentation/account_placeholder.dart';
import 'package:teilo/features/account/presentation/account_server_placeholder.dart';
import 'package:teilo/features/account/presentation/left_group_detail_placeholder.dart';
import 'package:teilo/features/account/presentation/left_groups_placeholder.dart';
import 'package:teilo/features/account/presentation/notifications_placeholder.dart';
import 'package:teilo/features/account/presentation/profile_placeholder.dart';
import 'package:teilo/features/activity/presentation/activity_placeholder.dart';
import 'package:teilo/features/auth/presentation/auth_callback_placeholder.dart';
import 'package:teilo/features/auth/presentation/check_email_placeholder.dart';
import 'package:teilo/features/auth/presentation/forgot_password_placeholder.dart';
import 'package:teilo/features/auth/presentation/reset_password_placeholder.dart';
import 'package:teilo/features/auth/presentation/server_address_placeholder.dart';
import 'package:teilo/features/auth/presentation/sign_in_placeholder.dart';
import 'package:teilo/features/auth/presentation/sign_up_placeholder.dart';
import 'package:teilo/features/auth/presentation/welcome_placeholder.dart';
import 'package:teilo/features/boot/presentation/boot_placeholder.dart';
import 'package:teilo/features/expenses/presentation/expense_detail_placeholder.dart';
import 'package:teilo/features/friends/presentation/friend_detail_placeholder.dart';
import 'package:teilo/features/friends/presentation/friends_placeholder.dart';
import 'package:teilo/features/groups/presentation/group_detail_placeholder.dart';
import 'package:teilo/features/groups/presentation/group_members_placeholder.dart';
import 'package:teilo/features/groups/presentation/group_settings_placeholder.dart';
import 'package:teilo/features/groups/presentation/group_settle_placeholder.dart';
import 'package:teilo/features/groups/presentation/group_stats_placeholder.dart';
import 'package:teilo/features/groups/presentation/groups_placeholder.dart';
import 'package:teilo/features/invites/presentation/invite_join_placeholder.dart';
import 'package:teilo/features/invites/presentation/join_error_placeholder.dart';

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

  /// Returns the group detail location for [groupId] with optional [tab].
  static String group(String groupId, {String? tab}) {
    final base = '$groups/${Uri.encodeComponent(groupId)}';
    return tab == null ? base : '$base?tab=$tab';
  }

  /// Returns the group payments location for [groupId].
  static String groupPayments(String groupId) {
    return '$groups/${Uri.encodeComponent(groupId)}/payments';
  }

  /// Returns the expense detail location for [groupId] and [expenseId].
  static String expense(String groupId, String expenseId) {
    return '$groups/${Uri.encodeComponent(groupId)}/expenses/'
        '${Uri.encodeComponent(expenseId)}';
  }

  /// Returns the friend detail location for [userId].
  static String friend(String userId) {
    return '$friends/${Uri.encodeComponent(userId)}';
  }
}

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
        const BootPlaceholderScreen(),
        kind: TeiloTransitionKind.root,
      ),
    ),
    GoRoute(
      path: '/welcome',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const WelcomePlaceholderScreen(),
        kind: TeiloTransitionKind.root,
      ),
    ),
    GoRoute(
      path: '/sign-in',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const SignInPlaceholderScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/sign-up',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const SignUpPlaceholderScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/check-email',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const CheckEmailPlaceholderScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/forgot-password',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const ForgotPasswordPlaceholderScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/reset-password',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const ResetPasswordPlaceholderScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/server',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const ServerAddressPlaceholderScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/auth/callback',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const AuthCallbackPlaceholderScreen(),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/invite/:token',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        InviteJoinPlaceholderScreen(token: state.pathParameters['token']!),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/join/:token',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        InviteJoinPlaceholderScreen(token: state.pathParameters['token']!),
        kind: TeiloTransitionKind.push,
      ),
    ),
    GoRoute(
      path: '/join-error',
      pageBuilder: (context, state) => _teiloRoutePage(
        state,
        const JoinErrorPlaceholderScreen(),
        kind: TeiloTransitionKind.push,
      ),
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
                const GroupsPlaceholderScreen(),
                kind: TeiloTransitionKind.root,
              ),
              routes: <RouteBase>[
                GoRoute(
                  path: ':groupId',
                  pageBuilder: (context, state) {
                    final groupId = state.pathParameters['groupId']!;
                    return _teiloRoutePage(
                      state,
                      GroupDetailPlaceholderScreen(
                        groupId: groupId,
                        tab: _validTab(state),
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
                          GroupDetailPlaceholderScreen(
                            groupId: groupId,
                            tab: tab,
                          ),
                          kind: TeiloTransitionKind.push,
                        );
                      },
                    ),
                    GoRoute(
                      path: 'expenses/:expenseId',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        ExpenseDetailPlaceholderScreen(
                          groupId: state.pathParameters['groupId']!,
                          expenseId: state.pathParameters['expenseId']!,
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                    GoRoute(
                      path: 'settle',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        GroupSettlePlaceholderScreen(
                          groupId: state.pathParameters['groupId']!,
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                    GoRoute(
                      path: 'stats',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        GroupStatsPlaceholderScreen(
                          groupId: state.pathParameters['groupId']!,
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                    GoRoute(
                      path: 'settings',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        GroupSettingsPlaceholderScreen(
                          groupId: state.pathParameters['groupId']!,
                        ),
                        kind: TeiloTransitionKind.push,
                      ),
                    ),
                    GoRoute(
                      path: 'members',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        GroupMembersPlaceholderScreen(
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
                const FriendsPlaceholderScreen(),
                kind: TeiloTransitionKind.root,
              ),
              routes: <RouteBase>[
                GoRoute(
                  path: ':userId',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    FriendDetailPlaceholderScreen(
                      userId: state.pathParameters['userId']!,
                    ),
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
                const ActivityPlaceholderScreen(),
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
                const AccountPlaceholderScreen(),
                kind: TeiloTransitionKind.root,
              ),
              routes: <RouteBase>[
                GoRoute(
                  path: 'profile',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    const ProfilePlaceholderScreen(),
                    kind: TeiloTransitionKind.push,
                  ),
                ),
                GoRoute(
                  path: 'notifications',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    const NotificationsPlaceholderScreen(),
                    kind: TeiloTransitionKind.push,
                  ),
                ),
                GoRoute(
                  path: 'left-groups',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    const LeftGroupsPlaceholderScreen(),
                    kind: TeiloTransitionKind.push,
                  ),
                  routes: <RouteBase>[
                    GoRoute(
                      path: ':groupId',
                      pageBuilder: (context, state) => _teiloRoutePage(
                        state,
                        LeftGroupDetailPlaceholderScreen(
                          groupId: state.pathParameters['groupId']!,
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
                    const AboutPlaceholderScreen(),
                    kind: TeiloTransitionKind.push,
                  ),
                ),
                GoRoute(
                  path: 'server',
                  pageBuilder: (context, state) => _teiloRoutePage(
                    state,
                    const AccountServerPlaceholderScreen(),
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
